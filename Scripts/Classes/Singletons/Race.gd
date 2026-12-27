extends Node
## Races through any level, against the computer and other players, up to eight in all. Alone and online everyone goes
## through their own copy of the level. Several players on one device share it, and the first one at the goal ends it.
## The computer players follow the ways in LevelMaps. How fast they are only depends on the seed, so every device knows it.
## Messages go through OnlinePlay with the t "r", and their "k" says what they are. From the host: vote {o, w, ..}, stop {},
## go {l, by, ..}, fin {i, c}, gone {i}, end {c}, where .. is {seed, p: [[id, name, look]..], b, s, m}. To the host: pick {l}, fin {c}, gone {}.

const LevelMaps := preload("res://Scripts/Parts/LevelMaps.gd")
const RaceHud := preload("res://Scripts/UI/RaceHud.gd")
const RaceMenu := preload("res://Scripts/UI/RaceMenu.gd")
const RaceRunner := preload("res://Scripts/Parts/RaceRunner.gd")
const MOST := 8
const NOBODY := -1

## Who chooses the level: whoever starts the race, everyone out of four, or everyone out of all of them.
enum Choice { HOST, VOTE, ALL }
const OPTIONS := 4
## How long everyone has for that online, in seconds.
const VOTE_TIME := 20.0
const PICK_TIME := 60.0
const DRAWN_TIME := 2.5

const COUNT_FROM := 3
## Once someone has finished online, the others have this long.
const LAST_CALL := 30.0
const COME_BACK := 1.6
## Compared with a perfect run, from the slowest to the fastest, for each strength.
const PACES := [[0.42, 0.58], [0.56, 0.74], [0.72, 0.92]]
## How often they make a mistake, once in so many seconds, and how much time it costs.
const MISTAKES := [9.0, 14.0, 24.0]
const MISTAKE_TIME := [0.6, 2.4]

signal changed
## Someone else in the room wants to race.
signal called

## Whether a race goes on, which can also be one that only the others still run.
var active := false
## Whether I am in it, or looking at how it ended.
var playing := false
var online := false
var in_charge := true
## Everyone has a portal gun. That is decided where the race was started.
var portals := false
## Whether several players share this device.
var shared := false
var voting := false
var options: Array = []
var picks: Dictionary[int, String] = {}
## Who still has to choose on this device.
var voters: Array[int] = []
var vote_left := 0.0
var level := ""
var route := {}
## Everyone: {id, name, look, bot, finish, gone, progress, runs, plan, runner}. A finish below 0 is none.
var racers: Array[Dictionary] = []
var me := 0
var clock := 0.0
var counting := false
var started := false
var over := false
## Computer players who weren't there by then only count with how far they were.
var end_clock := INF
var last_call := INF
## By name, for as long as the same ones go on racing.
var wins: Dictionary[String, int] = {}
var look_wait := 0.0
## Where I last stood safely, the newest last: {scene, at}
var safe_spots: Array[Dictionary] = []
var last_fall := -100.0
var hud: RaceHud
var menu: RaceMenu

func _enter_tree() -> void:
	Global.race = self

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud = RaceHud.new()
	layer.add_child(hud)
	var above := CanvasLayer.new()
	above.layer = 5
	add_child(above)
	menu = RaceMenu.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	above.add_child(menu)
	OnlinePlay.changed.connect(room_changed)

# --- The levels ---

static var every_level: Array = []

static func all_levels() -> Array:
	if every_level.is_empty():
		every_level = LevelMaps.data().routes.keys()
		every_level.sort()
	return every_level

static func is_boo(which: String) -> bool:
	return which.get_file().begins_with("Boo")

## "1-1" of "SMB1/World1/1-1", and "A-1" of the tenth world.
static func short_label(which: String) -> String:
	var place := which.get_file().trim_prefix("Boo")
	var world := int(place.get_slice("-", 0))
	if world >= 10:
		place = "%s-%s" % [LevelTransition.LETTER_WORLDS[world % 10], place.get_slice("-", 1)]
	return "Boo " + place if is_boo(which) else place

const GAMES := {"SMB1": "Super Mario Bros.", "SMBLL": "Lost Levels", "SMBS": "Special", "SMBANN": "All Night Nippon"}

static func label(which: String) -> String:
	return "%s %s" % [GAMES[which.get_slice("/", 0)], short_label(which)]

# --- Settings ---

func option(name: String, least: int, most: int) -> int:
	return clampi(int(Settings.file.game.get("race_" + name, least)), least, most)

func set_option(name: String, value: Variant) -> void:
	Settings.file.game["race_" + name] = value
	Settings.save_settings()

func chosen_level() -> String:
	var kept := str(Settings.file.game.get("race_level", ""))
	return kept if kept in all_levels() else "SMB1/World1/1-1"

## How many real players there would be.
func real_count() -> int:
	return people().size()

## [id, name, character]. The id says who it is in the room, or which player on this device.
func people() -> Array:
	var found := []
	if OnlinePlay.in_room():
		found.append([OnlinePlay.my_id, OnlinePlay.my_name, look_of(0)])
		for id: int in OnlinePlay.players:
			# Whoever is in the middle of something else is left alone.
			var is_racing := playing and online and racers.any(func(racer: Dictionary): return racer.id == id and not racer.gone)
			if found.size() < MOST and (is_racing or str(OnlinePlay.players[id].state.get("w", "")) == ""):
				found.append([id, OnlinePlay.players[id].name, 0])
	else:
		for id in LocalMultiplayer.player_count():
			found.append([id, LocalMultiplayer.player_name(id) if LocalMultiplayer.together() else "", look_of(id)])
	return found

func look_of(id: int) -> int:
	return clampi(int(Global.player_characters[id]), 0, 3)

func about_racers() -> Dictionary:
	var real := people()
	return {"t": "r", "seed": randi(), "p": real, "b": clampi(option("bots", 0, MOST - 1), 0, MOST - real.size()), "s": option("strength", 0, 2), "m": Global.portal_game}

# --- Choosing the level ---

func begin() -> void:
	if OnlinePlay.in_room() and not OnlinePlay.hosting:
		return
	var message := about_racers()
	if option("choice", 0, 2) == Choice.HOST:
		launch(message, chosen_level(), NOBODY)
		return
	message.k = "vote"
	message.o = []
	if option("choice", 0, 2) == Choice.VOTE:
		var left := all_levels().duplicate()
		for i in OPTIONS:
			message.o.append(left.pop_at(randi() % left.size()))
	message.w = 0.0 if not OnlinePlay.in_room() else VOTE_TIME if not message.o.is_empty() else PICK_TIME
	OnlinePlay.pass_on(message)
	open_vote(message)

func open_vote(message: Dictionary) -> void:
	set_up(message)
	voting = true
	options = message.o
	vote_left = float(message.w) if message.w > 0 else INF
	picks.clear()
	voters.clear()
	for i in racers.size():
		if not racers[i].bot and (shared or not online or i == me):
			voters.append(i)
	called.emit()
	menu.show_vote()

func pick(which: String) -> void:
	if not voting or voters.is_empty() or not which in all_levels():
		return
	var who: int = voters.pop_front()
	picks[who] = which
	AudioManager.play_global_sfx("switch")
	if in_charge:
		count_votes()
	else:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "r", "k": "pick", "l": which})
	if voting:
		menu.show_vote()

func count_votes() -> void:
	if voting and in_charge and range(racers.size()).all(func(i: int): return racers[i].bot or racers[i].gone or picks.has(i)):
		decide()

func decide() -> void:
	for i in racers.size():
		if racers[i].bot:
			picks[i] = (options if not options.is_empty() else all_levels()).pick_random()
	var message := {"t": "r", "seed": randi(), "p": last_people, "b": last_bots, "s": last_strength, "m": portals}
	if picks.is_empty():
		launch(message, (options if not options.is_empty() else all_levels()).pick_random(), NOBODY)
	elif options.is_empty():
		# Everyone's choice has the same chance.
		var who: int = picks.keys().pick_random()
		launch(message, picks[who], who)
	else:
		var votes := {}
		for who in picks:
			votes[picks[who]] = votes.get(picks[who], 0) + 1
		var most: int = votes.values().max()
		launch(message, votes.keys().filter(func(one: String): return votes[one] == most).pick_random(), MOST)

## The host changed their mind before it began.
func stop_vote() -> void:
	if not voting:
		return
	voting = false
	if in_charge and online:
		OnlinePlay.pass_on({"t": "r", "k": "stop"})
	if not playing:
		active = false

# --- Starting ---

var last_people: Array = []
var last_bots := 0
var last_strength := 1

## By says whose choice it was, and with MOST it was a vote.
func launch(message: Dictionary, which: String, by: int) -> void:
	message.k = "go"
	message.l = which
	message.by = by
	OnlinePlay.pass_on(message)
	start(message)

func start(message: Dictionary) -> void:
	set_up(message)
	voting = false
	level = message.l
	route = LevelMaps.route_of(level)
	for i in racers.size():
		if racers[i].bot:
			plan_run(racers[i], hash([int(message.seed), i, level]), int(message.s))
	if me == NOBODY:
		return
	called.emit()
	playing = true
	if int(message.by) != NOBODY:
		menu.show_drawn(int(message.by))
		await get_tree().create_timer(DRAWN_TIME).timeout
		if not playing or level != message.l:
			return
	enter()

## Everything about a race that doesn't depend on being in it.
func set_up(message: Dictionary) -> void:
	online = OnlinePlay.in_room()
	in_charge = not online or OnlinePlay.hosting
	shared = not online and LocalMultiplayer.together()
	last_people = message.p
	last_bots = int(message.b)
	last_strength = int(message.s)
	portals = message.get("m") is bool and message.m
	forget_runners()
	racers.clear()
	for one: Array in message.p:
		racers.append({"id": int(one[0]), "name": str(one[1]).left(OnlinePlay.NAME_LENGTH), "look": int(one[2]), "bot": false})
	for i in last_bots:
		racers.append({"id": NOBODY, "name": "CPU %d" % (i + 1), "look": (int(message.seed) / 7 + i) % 4, "bot": true})
	for racer in racers:
		racer.merge({"finish": -1.0, "gone": false, "progress": 0.0, "runs": 0.0, "plan": [], "runner": null})
	me = 0 if not online else racers.find_custom(func(racer: Dictionary): return racer.id == OnlinePlay.my_id)
	active = true
	started = false
	counting = false
	over = false
	clock = 0.0
	end_clock = INF
	last_call = INF
	safe_spots.clear()
	hud.note = ""

## When a computer player is how far: [[race clock, time of the route], ..], from the start to the goal.
func plan_run(racer: Dictionary, from_seed: int, strength: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = from_seed
	var pace := random.randf_range(PACES[strength][0], PACES[strength][1])
	var at := random.randf_range(0.1, 0.5)
	var done := 0.0
	racer.plan = [[0.0, 0.0], [at, 0.0]]
	while done < route.time:
		var part := minf(random.randf_range(1.5, 4.0), route.time - done)
		done += part
		at += part / (pace * random.randf_range(0.88, 1.12))
		racer.plan.append([at, done])
		if done < route.time - 1.0 and random.randf() < part / MISTAKES[strength]:
			at += random.randf_range(MISTAKE_TIME[0], MISTAKE_TIME[1])
			racer.plan.append([at, done])
	racer.finish = at

func run_of(racer: Dictionary, now: float) -> float:
	var plan: Array = racer.plan
	for i in range(1, plan.size()):
		if now < plan[i][0]:
			return remap(now, plan[i - 1][0], plan[i][0], plan[i - 1][1], plan[i][1])
	return route.time

func enter() -> void:
	menu.shut()
	get_tree().paused = false
	Global.game_paused = false
	Settings.file.visuals.resource_packs.erase(Global.custom_pack)
	Global.custom_pack = ""
	Global.current_custom_campaign = ""
	SaveManager.saves_progress = false
	SpeedrunHandler.show_timer = false
	Global.current_game_mode = Global.GameMode.RACE
	Global.second_quest = false
	Global.clear_saved_values()
	Global.reset_values()
	Global.death_load = false
	while Global.transitioning_scene:
		await get_tree().process_frame
	if not playing:
		return
	choose_level()
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")
	changed.emit()

func choose_level() -> void:
	Global.set_game(level.get_slice("/", 0))
	Global.portal_game = portals
	var place := level.get_file().trim_prefix("Boo")
	Global.world_num = int(place.get_slice("-", 0))
	Global.level_num = int(place.get_slice("-", 1))
	Checkpoint.passed_checkpoints.clear()
	Level.first_load = true
	LevelPersistance.reset_states()
	PipeCutscene.seen_cutscene = true
	LevelTransition.level_to_transition_to = LevelMaps.FOLDER + level + ".tscn"

## What the screen before the level says.
func title() -> String:
	return short_label(level)

# --- Ending ---

func leave() -> void:
	if voting:
		stop_vote()
	if not playing:
		return
	playing = false
	menu.shut()
	forget_runners()
	if not online:
		active = false
	elif in_charge:
		is_gone(me)
	else:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "r", "k": "gone"})
	changed.emit()

func quit() -> void:
	get_tree().paused = false
	Global.game_paused = false
	Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")

func is_gone(who: int) -> void:
	if who == NOBODY or who >= racers.size():
		return
	racers[who].gone = true
	if in_charge:
		OnlinePlay.pass_on({"t": "r", "k": "gone", "i": who})
		count_votes()
		look_if_over()
	changed.emit()

func room_changed() -> void:
	if not active or not online:
		return
	if not OnlinePlay.in_room():
		# Whoever kept track of us is gone, so everyone goes on alone.
		online = false
		in_charge = true
		for i in racers.size():
			if i != me and not racers[i].bot:
				racers[i].gone = true
		if voting:
			voting = false
			menu.shut()
			menu.closed.emit()
		if not playing:
			active = false
		elif started and racers[me].finish >= 0:
			look_if_over()
	elif in_charge:
		for i in racers.size():
			if i != me and not racers[i].bot and not racers[i].gone and not OnlinePlay.players.has(racers[i].id):
				is_gone(i)

## One of the players here touched the flagpole or the axe.
func reached(player: Player) -> void:
	if not playing or over:
		return
	var who := player.player_id if shared else me
	if racers[who].finish >= 0:
		return
	finished(who, clock)
	if shared:
		end_clock = clock
		end()
	elif in_charge:
		look_if_over()
	else:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "r", "k": "fin", "c": clock})

func finished(who: int, at: float) -> void:
	racers[who].finish = at
	racers[who].progress = 1.0
	if online and in_charge:
		OnlinePlay.pass_on({"t": "r", "k": "fin", "i": who, "c": at})
		if last_call == INF:
			last_call = LAST_CALL
	if who != me and playing and not shared:
		hud.show_note(tr("RACE_FINISHED").replace("{NAME}", name_of(who)))
	changed.emit()

func look_if_over() -> void:
	if over or not in_charge or not racers.all(func(racer: Dictionary): return racer.bot or racer.gone or racer.finish >= 0):
		return
	OnlinePlay.pass_on({"t": "r", "k": "end", "c": -1})
	end()

func end() -> void:
	if over:
		return
	over = true
	last_call = INF
	var first := name_of(order()[0])
	wins[first] = wins.get(first, 0) + 1
	if not playing:
		active = false
	elif racers[me].finish < 0 and not shared:
		stop_running()
	changed.emit()

## Time is up for those who are still on their way.
func stop_running() -> void:
	while Global.transitioning_scene:
		await get_tree().process_frame
	if playing and over:
		if Global.game_paused:
			get_tree().call_group("StoryPauses", "close")
		show_result()

## The level is over for me, so there is time to see how everyone did.
func level_done() -> void:
	show_result()

func show_result() -> void:
	if menu.visible:
		return
	get_tree().paused = true
	menu.show_result()

# --- Who is where ---

func name_of(who: int) -> String:
	if who < 0 or who >= racers.size():
		return "?"
	return racers[who].name if racers[who].name != "" else tr("BATTLE_YOU")

func colour_of(who: int) -> Color:
	return LocalMultiplayer.COLOURS[who % LocalMultiplayer.COLOURS.size()]

## Whether someone is there already, by the clock that counts.
func is_there(racer: Dictionary) -> bool:
	return racer.finish >= 0 and (not racer.bot or racer.finish <= (end_clock if over else clock))

## Everyone from the first to the last.
func order() -> Array:
	var found := range(racers.size())
	found.sort_custom(func(a: int, b: int):
		var one := racers[a]
		var two := racers[b]
		if is_there(one) != is_there(two):
			return is_there(one)
		if is_there(one):
			return one.finish < two.finish if one.finish != two.finish else a < b
		if one.gone != two.gone:
			return two.gone
		return one.progress > two.progress if one.progress != two.progress else a < b)
	return found

func place_of(who: int) -> int:
	return order().find(who) + 1

func in_level() -> bool:
	return playing and is_instance_valid(Global.current_level) and Global.current_level.is_inside_tree() and not Global.transitioning_scene and not Global.in_title_screen

func my_player() -> Player:
	for player in LocalMultiplayer.players_of(Global.current_level) if is_instance_valid(Global.current_level) else []:
		if player.player_id == 0:
			return player
	return null

func _process(delta: float) -> void:
	hud.visible = playing and is_instance_valid(Global.current_level) and Global.current_level.is_inside_tree() and not Global.in_title_screen
	if voting and vote_left != INF:
		vote_left = maxf(0.0, vote_left - delta)
		if vote_left <= 0.0 and in_charge:
			decide()
	if not active:
		return
	if playing and not started and not counting and in_level() and Global.current_game_mode == Global.GameMode.RACE:
		count_down()
	if playing and started and (online or not Global.game_paused) and not (get_tree().paused and menu.visible and not online):
		clock += delta
	if last_call != INF:
		last_call -= delta
		if last_call <= 0.0 and in_charge and not over:
			end_clock = clock if playing else INF
			OnlinePlay.pass_on({"t": "r", "k": "end", "c": end_clock if playing else -1.0})
			end()
	if playing and started:
		show_runners()
		look_wait -= delta
		if look_wait <= 0.0:
			look_wait = 0.2
			look_around()

func count_down() -> void:
	counting = true
	var players := LocalMultiplayer.players_of(Global.current_level)
	get_tree().paused = false
	Global.can_time_tick = false
	for player in players:
		player.state_machine.transition_to("Freeze")
	var handler: BooRaceHandler = null
	for node in Global.current_level.find_children("*", "BooRaceHandler", true, false):
		handler = node
	AudioManager.play_global_sfx("countdown")
	for i in COUNT_FROM:
		hud.count = str(COUNT_FROM - i)
		await get_tree().create_timer(1.0, online).timeout
		if not playing or not counting:
			hud.count = ""
			return
	hud.count = tr("RACE_GO")
	counting = false
	started = true
	Global.can_time_tick = true
	for player in players:
		if is_instance_valid(player):
			player.state_machine.transition_to("Normal")
	if is_instance_valid(handler):
		handler.race_begins()
	await get_tree().create_timer(0.8).timeout
	hud.count = ""

## How far everyone is, and where I would come back.
func look_around() -> void:
	for i in racers.size():
		var racer := racers[i]
		if racer.bot:
			racer.progress = run_of(racer, clock) / route.time
		elif racer.finish >= 0:
			racer.progress = 1.0
		elif shared or i == me:
			var player: Player = null
			for one in LocalMultiplayer.players_of(Global.current_level) if in_level() else []:
				if one.player_id == (racer.id if shared else 0):
					player = one
			if player != null and not player.is_dead:
				racer.progress = progress_at(LevelMaps.name_of(Global.current_level.scene_file_path), player.global_position, racer.progress)
		elif OnlinePlay.players.has(racer.id):
			var state: Dictionary = OnlinePlay.players[racer.id].state
			racer.look = maxi(0, Player.CHARACTERS.slice(0, 4).find(state.get("c", "")))
			if state.has("x") and state.get("l") is String:
				racer.progress = progress_at(LevelMaps.name_of(state.l.get_slice("|", 1)), Vector2(state.x, state.y), racer.progress)
	if not shared:
		remember_spot()

func progress_at(scene: String, at: Vector2, before: float) -> float:
	var best := INF
	var found := before
	for part: Dictionary in route.parts:
		if part.scene != scene:
			continue
		for i in range(1, part.points.size()):
			var from: Vector2 = part.points[i - 1].at
			var to: Vector2 = part.points[i].at
			var near := Geometry2D.get_closest_point_to_segment(at, from, to)
			var away := absf(near.x - at.x) + absf(near.y - at.y) * 0.3
			if away < best:
				best = away
				var length := from.distance_to(to)
				var share := from.distance_to(near) / length if length > 0 else 1.0
				found = (part.points[i].begins + part.points[i].takes * share) / route.time
	return found

# --- The computer players in my level ---

func show_runners() -> void:
	var scene: String = LevelMaps.name_of(Global.current_level.scene_file_path) if in_level() else ""
	for i in racers.size():
		var racer := racers[i]
		if not racer.bot:
			continue
		var now := run_of(racer, clock)
		var spot: Dictionary = LevelMaps.place_on(route, now)
		var is_here: bool = scene != "" and spot.scene == scene and clock < racer.finish + 0.4
		if is_here and not is_instance_valid(racer.runner):
			racer.runner = RaceRunner.new()
			# With only the number, several next to each other stay readable.
			racer.runner.setup(racer.name.trim_prefix("CPU "), colour_of(i).lightened(0.3), {"c": Player.CHARACTERS[racer.look], "x": spot.at.x, "y": spot.at.y})
			Global.current_level.add_child(racer.runner)
		elif not is_here and is_instance_valid(racer.runner):
			racer.runner.leave(clock >= racer.finish)
			racer.runner = null
		if is_here:
			racer.runner.show_at(spot, now > racer.runs, clock)
		racer.runs = now

func forget_runners() -> void:
	for racer in racers:
		if is_instance_valid(racer.get("runner")):
			racer.runner.queue_free()

# --- Losing a life, which only costs time ---

func remember_spot() -> void:
	var player := my_player() if in_level() else null
	if player == null or player.is_dead or not LocalMultiplayer.is_safe(player) or player.get_platform_velocity() != Vector2.ZERO:
		return
	var spot := {"level": Global.current_level, "at": player.global_position, "when": clock}
	if not safe_spots.is_empty() and safe_spots[-1].level == spot.level and safe_spots[-1].at.distance_to(spot.at) < 24:
		return
	safe_spots.append(spot)
	if safe_spots.size() > 30:
		safe_spots.pop_front()

func fell(player: Player, pit: bool) -> void:
	player.stop_all_timers()
	Global.player_power_states[player.player_id] = "0"
	Global.p_switch_active = false
	Global.p_switch_timer = 0
	var mask := player.collision_mask
	var from: Level = Global.current_level
	player.state_machine.transition_to("Dead", {"Pit": pit})
	await get_tree().create_timer(COME_BACK, false).timeout
	if not is_instance_valid(player) or not player.is_inside_tree() or Global.current_level != from or not playing or over:
		return
	player.collision_mask = mask
	LocalMultiplayer.bring_back(player, player)
	player.gravity_vector = Vector2.DOWN
	player.global_rotation = 0.0
	player.global_position = spot_to_come_back(player, from)
	player.reset_physics_interpolation()
	last_fall = clock
	LocalMultiplayer.focus_camera(player)
	for other in LocalMultiplayer.players_of(from):
		if other != player and not other.is_dead:
			LocalMultiplayer.move_to_partner(other, player)

## The last one a moment before it happened. When the same place goes wrong again, one before that.
func spot_to_come_back(player: Player, from: Level) -> Vector2:
	safe_spots = safe_spots.filter(func(spot: Dictionary): return is_instance_valid(spot.level) and spot.level == from)
	if clock - last_fall < 4.0:
		safe_spots.pop_back()
	while not safe_spots.is_empty():
		var spot := safe_spots[-1]
		var ground := Transform2D(0, spot.at - Vector2(0, 1))
		if (clock - spot.when > COME_BACK + 0.4 or safe_spots.size() == 1) and player.test_move(ground, Vector2(0, 6)) and not player.test_move(ground, Vector2.ZERO):
			return spot.at - Vector2(0, 1)
		safe_spots.pop_back()
	return from.get_meta("race_start", player.global_position)

# --- With others ---

static func is_number(value: Variant, least: float, most: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= least and value <= most

## A message from the host, or for the host from one of the others. It comes from someone else's game, so nothing about it is certain.
func hear(from: int, message: Dictionary) -> void:
	if not message.get("k") is String:
		return
	if OnlinePlay.hosting:
		hear_player(from, message)
	else:
		hear_host(message)

func hear_player(id: int, message: Dictionary) -> void:
	if not active or not online or not in_charge:
		return
	var who := racers.find_custom(func(racer: Dictionary): return racer.id == id and not racer.bot)
	if who == NOBODY or racers[who].gone:
		return
	match message.k:
		"pick":
			if voting and message.get("l") is String and message.l in (options if not options.is_empty() else all_levels()):
				picks[who] = message.l
				count_votes()
				changed.emit()
		"fin":
			if not voting and not over and racers[who].finish < 0 and is_number(message.get("c"), 1.0, 36000.0):
				finished(who, message.c)
				look_if_over()
		"gone": is_gone(who)

func is_start(message: Dictionary) -> bool:
	var everyone: Variant = message.get("p")
	return is_number(message.get("seed"), 0, 1 << 32) and is_number(message.get("b"), 0, MOST) and is_number(message.get("s"), 0, 2) \
		and everyone is Array and not everyone.is_empty() and everyone.size() + int(message.b) <= MOST \
		and everyone.all(func(one: Variant): return one is Array and one.size() == 3 and is_number(one[0], 1, 1000) and one[1] is String and is_number(one[2], 0, 3)) \
		and everyone.any(func(one: Array): return int(one[0]) == OnlinePlay.my_id)

func hear_host(message: Dictionary) -> void:
	match message.k:
		"vote":
			var list: Variant = message.get("o")
			if can_be_called() and is_start(message) and list is Array and list.size() in [0, OPTIONS] and list.all(func(one: Variant): return one in all_levels()) and is_number(message.get("w"), 0, 600):
				open_vote(message)
			return
		"go":
			if can_be_called() and is_start(message) and message.get("l") in all_levels() and is_number(message.get("by"), NOBODY, MOST):
				start(message)
			return
	if not active or not online:
		return
	match message.k:
		"stop":
			if voting:
				stop_vote()
				if playing:
					menu.show_result()
				else:
					menu.shut()
					menu.closed.emit()
		"fin":
			if is_number(message.get("i"), 0, racers.size() - 1) and is_number(message.get("c"), 1.0, 36000.0) and int(message.i) != me:
				finished(int(message.i), message.c)
		"gone":
			if is_number(message.get("i"), 0, racers.size() - 1):
				is_gone(int(message.i))
		"end":
			if is_number(message.get("c"), -1, 36000.0):
				end_clock = message.c if message.c >= 0 else INF
				end()

func can_be_called() -> bool:
	return voting or (playing and (over or racers[me].finish >= 0)) or (not playing and OnlinePlay.is_waiting_in_lobby())
