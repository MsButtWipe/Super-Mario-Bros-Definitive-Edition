extends Node
## Super Mario Bros. 35: up to 35 players go through the same levels at the same time, each in their own copy, against a
## clock that only goes up by defeating enemies. Those then walk into someone else's level. The last one standing wins.
## Computer players take the places that nobody else has. They only exist as numbers here, so they cost next to nothing.
## Whoever hosts the room keeps track of everyone, and without a room that is this device.
## Messages go through OnlinePlay with the t "b", and their "k" says what they are. To the host: ask {}, s {d: [time, coins, aim]},
## hit {to, e}, out {}, gone {}. From the host: go {seed, g: levels, p: [[id, name]..]}, d {d: [time, coins, aim, ..]}, hit {from, e},
## out {s, p, by}, end {s}.

const BattleHud := preload("res://Scripts/UI/BattleHud.gd")
const BattleMenu := preload("res://Scripts/UI/BattleMenu.gd")
const BattlePreviews := preload("res://Scripts/UI/BattlePreviews.gd")
const BattleView := preload("res://Scripts/Parts/BattleView.gd")
const LevelMaps := preload("res://Scripts/Parts/LevelMaps.gd")
const GREY := preload("res://Resources/BattleGrey.gdshader")
const CAMPAIGN := "SMB35"
const PLACES := 35
const NOBODY := -1

const START_TIME := 35.0
const MAX_TIME := 400.0
const HURRY_TIME := 15
const LEVEL_BONUS := 15
const SPARE_BONUS := 15
const LIFE_BONUS := 15
const KO_BONUS := 15
const MAX_COMBO := 8
## Defeats this close to each other, in seconds, count as one combo.
const COMBO_TIME := 1.0
## How fast the clock runs once so many seconds are over, and once so few are left.
const FASTER_AFTER := {0: 1.0, 180: 1.25, 300: 1.5, 420: 2.0, 540: 3.0}
const FASTER_LEFT := {10: 0.25, 5: 0.5, 2: 0.5}

const ITEM_COST := 20
const ITEMS := ["Mushroom", "Flower", "Star", "Pow"]
const ITEM_CHANCES := [40, 25, 15, 20]
const ROLL_TIME := 1.2

## Which game the levels come from. All mixes them, and Random draws one of the others.
enum Levels { SMB1, SMBLL, SMBS, ALL, RANDOM }
const GAMES := ["SMB1", "SMBLL", "SMBS"]
const LEVELS := ["CAMPAIGN_SMB1", "PORTAL_LOST_LEVELS", "PORTAL_SPECIAL", "BATTLE_LEVELS_ALL", "BATTLE_AIM_RANDOM"]
const WORLDS := [8, 13, 8]
## The mazes and the last castles take too long to find the way, and World 9 is only for looking around.
const LEFT_OUT := [["4-4", "7-4", "8-4"], ["3-4", "5-3", "6-4", "7-2", "8-4", "9-1", "9-2", "9-3", "9-4", "13-4"], ["8-4"]]

enum Aim { RANDOM, LEAST_TIME, MOST_COINS, ATTACKERS, SOMEONE }
const AIMS := ["BATTLE_AIM_RANDOM", "BATTLE_AIM_TIME", "BATTLE_AIM_COINS", "BATTLE_AIM_ATTACKERS"]

const ENEMIES := "res://Scenes/Prefabs/Entities/Enemies/%s.tscn"
## The enemies that can go to someone else. Their number here is how they are sent.
const KINDS := ["Goomba", "GreenKoopaTroopa", "RedKoopaTroopa", "GreenKoopaParaTroopa", "BuzzyBeetle", "Spiny", "HammerBro",
	"Blooper", "RedCheepCheep", "GreenCheepCheep", "BulletBill", "Lakitu", "StaticPiranhaPlant", "Bowser"]
const IN_THE_AIR := ["Blooper", "RedCheepCheep", "GreenCheepCheep", "BulletBill", "Lakitu"]
## Enemies that arrive as another one, because they need something from their own level.
const SENT_AS := {"RedKoopaParaTroopa": "GreenKoopaParaTroopa", "GreenParaKoopaHori": "GreenKoopaParaTroopa", "PiranhaPlant": "StaticPiranhaPlant",
	"PipePlantBase": "StaticPiranhaPlant", "RedPiranhaPlant": "StaticPiranhaPlant", "LeapingCheepCheep": "RedCheepCheep", "TrueBowser": "Bowser", "HammerBowser": "Bowser", "BowsersBro": "Bowser"}
const TIMES := {"HammerBro": 2, "Lakitu": 2, "Bowser": 5}
const MAX_WAITING := 60
## How many of them are here at once, and how long until the next. It gets fuller for four minutes.
const MAX_HERE := [3, 7]
const SPAWN_WAIT := [2.0, 0.7]
const FULL_AFTER := 240.0

## How good the computer players are, from the worst to the best.
const SKILLS := [[0.0, 0.5], [0.2, 0.8], [0.5, 1.0]]
const BOT_STEP := 0.5
const SENDS_PER_SECOND := 2.0
## Someone who says nothing for so long, in milliseconds, is played by the computer from then on.
const SILENT_AFTER := 15000
## An enemy from longer ago, in milliseconds, has nothing to do with going out.
const BLAME_TIME := 30000

const ACTIONS := {
	"battle_item": [KEY_TAB, JOY_BUTTON_BACK],
	"battle_previous": [KEY_Q, -JOY_AXIS_TRIGGER_LEFT],
	"battle_next": [KEY_E, -JOY_AXIS_TRIGGER_RIGHT],
	"battle_aim_0": [KEY_1, null],
	"battle_aim_1": [KEY_2, null],
	"battle_aim_2": [KEY_3, null],
	"battle_aim_3": [KEY_4, null],
}
## Where the right stick chooses each aim.
const STICK := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]

## What is seen of the others.
enum Previews { NONE, ONE, EVERYONE }
## The size of the whole picture with everyone around the level, in a wide window and in a tall one.
const WIDE_SCREEN := Vector2i(426, 240)
const TALL_SCREEN := Vector2i(256, 375)
const MIDDLE := Vector2(256, 240)
## Where someone is gets sent in steps of so many pixels.
const SPOT := 4
const SPOT_LIMIT := 9999

signal changed

## Whether a match is going on, which can also be one that only the others still play.
var active := false
## Whether I am in it, or looking at how it ended.
var playing := false
var i_am_alive := false
var online := false
## Whether this device keeps track of everyone.
var in_charge := true
## World, level and game.
var order: Array[Vector3i] = []
## Which of the Levels this match has.
var levels := 0
## The game that is said at the start of the next level.
var announced := ""
var level_index := 0
## Everyone: {id, name, alive, time, coins, aim, place, bot, ..}. An id is a player of the room, and 0 is the computer.
var slots: Array[Dictionary] = []
var me := 0
var match_time := 0.0
var time := START_TIME
var kos := 0
var defeated := 0
var place := 0
var winner := NOBODY
## Enemies on their way here: [kind, slot]
var incoming: Array[Array] = []
var here: Array[Node] = []
var spawn_wait := 0.0
var goal: Variant = null
var goal_of: Node = null
var combo := 0
var last_defeat := -100.0
var aim_mode := Aim.RANDOM
var chosen_one := NOBODY
var rolling := 0.0
var rolled := 0
var bot_wait := 0.0
var send_wait := 0.0
var stick_used := false
## For tests, which let the computers play on when nobody else is left.
var watching_computers := false
var hud: BattleHud
var menu: BattleMenu
var preview: BattlePreviews
var has_wide_screen := false

func _enter_tree() -> void:
	Global.battle = self

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_actions()
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud = BattleHud.new()
	preview = BattlePreviews.new()
	layer.add_child(preview)
	layer.add_child(hud)
	var above := CanvasLayer.new()
	above.layer = 5
	add_child(above)
	menu = BattleMenu.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	above.add_child(menu)
	menu.again_chosen.connect(begin)
	menu.leave_chosen.connect(quit)
	OnlinePlay.changed.connect(room_changed)

## The settings also call this, because loading the controls again forgets actions that were added later.
func add_actions() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key := InputEventKey.new()
		key.keycode = ACTIONS[action][0]
		InputMap.action_add_event(action, key)
		if ACTIONS[action][1] == null:
			continue
		var event: InputEvent
		if ACTIONS[action][1] < 0:
			event = InputEventJoypadMotion.new()
			event.axis = -ACTIONS[action][1]
			event.axis_value = 1.0
		else:
			event = InputEventJoypadButton.new()
			event.button_index = ACTIONS[action][1]
		event.device = -1
		InputMap.action_add_event(action, event)

# --- Starting and ending ---

## A new match for me, or for everyone in the room.
func begin() -> void:
	if OnlinePlay.in_room() and not OnlinePlay.hosting:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "b", "k": "ask"})
		return
	var everyone := [[OnlinePlay.my_id, OnlinePlay.my_name if OnlinePlay.in_room() else ""]]
	if OnlinePlay.in_room():
		for id: int in OnlinePlay.players:
			everyone.append([id, OnlinePlay.players[id].name])
	everyone.resize(mini(everyone.size(), PLACES))
	var message := {"t": "b", "k": "go", "seed": randi(), "g": drawn_levels(), "p": everyone}
	OnlinePlay.pass_on(message)
	start(message)

func chosen_levels() -> int:
	return clampi(int(Settings.file.game.get("battle_levels", Levels.SMB1)), 0, Levels.RANDOM)

## In a room it is a surprise every round.
func drawn_levels() -> int:
	return randi() % Levels.RANDOM if OnlinePlay.in_room() or chosen_levels() == Levels.RANDOM else chosen_levels()

func start(message: Dictionary) -> void:
	online = OnlinePlay.in_room()
	in_charge = not online or OnlinePlay.hosting
	set_up(int(message.seed), message.p, int(message.g))
	me = slots.find_custom(func(slot: Dictionary): return slot.id == OnlinePlay.my_id)
	if me == NOBODY:
		active = false
		return
	enter()

## Everything about a match that doesn't depend on being in it.
func set_up(new_seed: int, everyone: Array, new_levels := 0) -> void:
	levels = new_levels
	announced = ""
	order = level_order(new_seed, levels)
	slots.clear()
	var skills: Array = SKILLS[clampi(int(Settings.file.game.battle_level), 0, SKILLS.size() - 1)]
	for i in PLACES:
		var slot := {"id": 0, "name": "CPU %d" % (i + 1), "alive": true, "time": START_TIME, "coins": 0, "aim": NOBODY, "place": 0, "bot": true,
			"skill": randf_range(skills[0], skills[1]), "mode": randi_range(0, 3), "pressure": 0.0, "level": 0.0, "blame": NOBODY, "blamed": 0, "seen": Time.get_ticks_msec(),
			"stage": 0, "map": NOBODY, "x": 0, "y": 0, "look": i % 4}
		if i < everyone.size():
			slot.id = int(everyone[i][0])
			slot.name = str(everyone[i][1]).left(OnlinePlay.NAME_LENGTH)
			slot.bot = false
		slots.append(slot)
	active = true
	match_time = 0.0
	winner = NOBODY
	level_index = 0
	time = START_TIME
	kos = 0
	defeated = 0
	place = 0
	incoming.clear()
	here.clear()
	combo = 0
	last_defeat = -100.0
	aim_mode = Aim.RANDOM
	chosen_one = NOBODY
	rolling = 0.0
	spawn_wait = 3.0

func enter() -> void:
	playing = true
	i_am_alive = true
	menu.shut()
	Settings.file.visuals.resource_packs.erase(Global.custom_pack)
	Global.custom_pack = ""
	Global.current_custom_campaign = ""
	SaveManager.saves_progress = false
	LocalMultiplayer.stop()
	SpeedrunHandler.show_timer = false
	Global.current_game_mode = Global.GameMode.BATTLE
	Global.second_quest = false
	Global.clear_saved_values()
	Global.reset_values()
	Global.death_load = false
	Global.time = int(START_TIME)
	while Global.transitioning_scene:
		await get_tree().process_frame
	go_to_level()
	changed.emit()

## The levels in the same order for everyone. They get harder, and after that it's anything.
static func level_order(from_seed: int, from_levels := 0) -> Array[Vector3i]:
	var random := RandomNumberGenerator.new()
	random.seed = from_seed
	var pools: Array[Array] = [[], [], []]
	var games: Array = range(GAMES.size()) if from_levels == Levels.ALL else [from_levels]
	var result: Array[Vector3i] = []
	for level in [1, 2]:
		result.append(Vector3i(1, level, games[random.randi_range(0, games.size() - 1)]))
	for game: int in games:
		for world in range(1, WORLDS[game] + 1):
			for level in range(1, 5):
				var place := Vector3i(world, level, game)
				if "%d-%d" % [world, level] in LEFT_OUT[game] or place in result:
					continue
				var pool := 0 if world < 3 else 1 if world < 6 else 2
				# The Lost Levels are harder than the others.
				if games.size() > 1 and game == Levels.SMBLL:
					pool = mini(pool + 1, 2)
				pools[pool].append(place)
	for pool in pools:
		mix(pool, random)
		result.append_array(pool.slice(0, 4))
	for i in 3:
		var all: Array = pools[0] + pools[1] + pools[2]
		mix(all, random)
		result.append_array(all)
	return result

static func mix(list: Array, random: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var other := random.randi_range(0, i)
		var kept: Variant = list[i]
		list[i] = list[other]
		list[other] = kept

func choose_level() -> void:
	var level := order[level_index % order.size()]
	var game: String = GAMES[level.z]
	if Global.current_campaign != game or Global.portal_game:
		Global.set_game(game)
		ResourceSetter.cache.clear()
		ResourceSetterNew.clear_cache()
		ResourceGetter.cache.clear()
		announced = tr(LEVELS[level.z])
		if level_index == 0 and levels == Levels.ALL:
			announced = "%s: %s" % [tr(LEVELS[levels]), announced]
	Global.world_num = level.x
	Global.level_num = level.y
	Checkpoint.passed_checkpoints.clear()
	Level.first_load = true
	LevelPersistance.reset_states()
	LevelTransition.level_to_transition_to = OnlinePlay.level_path(game, level.x, level.y)

func go_to_level() -> void:
	choose_level()
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

func next_level() -> void:
	if not i_am_alive:
		return
	level_index += 1
	go_to_level()

## Through a warp pipe, which already leads to the screen between two levels.
func warped() -> void:
	level_finished()
	level_index += 1
	choose_level()

## Someone else's match goes on without me. Without anyone else, it's over.
func leave() -> void:
	if not playing:
		return
	var was_alive := i_am_alive
	playing = false
	i_am_alive = false
	menu.shut()
	incoming.clear()
	if not online:
		active = false
	elif in_charge:
		if was_alive:
			hand_over(me)
	else:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "b", "k": "gone"})
	changed.emit()

func quit() -> void:
	get_tree().paused = false
	Global.game_paused = false
	Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")

## The computer plays on in this place.
func hand_over(slot: int) -> void:
	slots[slot].bot = true
	slots[slot].id = 0
	look_for_winner()

func room_changed() -> void:
	if not active or not online:
		return
	if not OnlinePlay.in_room():
		# Whoever kept track of us is gone, so everyone goes on alone.
		online = false
		in_charge = true
		for i in slots.size():
			if i != me:
				hand_over(i)
		if not playing:
			active = false
	elif in_charge:
		for i in slots.size():
			if i != me and not slots[i].bot and not OnlinePlay.players.has(slots[i].id):
				hand_over(i)

# --- The clock ---

func alive_count() -> int:
	return slots.reduce(func(sum: int, slot: Dictionary): return sum + int(slot.alive), 0)

func left_text() -> String:
	return "%d/%d" % [alive_count(), PLACES]

static func clock_speed(seconds: float, left: int) -> float:
	var speed := 1.0
	for after: int in FASTER_AFTER:
		if seconds >= after:
			speed = FASTER_AFTER[after]
	for few: int in FASTER_LEFT:
		if left <= few:
			speed += FASTER_LEFT[few]
	return speed

func time_colour() -> Color:
	if time > HURRY_TIME:
		return Color.WHITE
	return Color("ff5038") if fmod(match_time, 0.5) < 0.3 else Color.WHITE

func add_time(seconds: float) -> void:
	if not i_am_alive:
		return
	time = minf(time + seconds, MAX_TIME)
	hud.show_bonus("+%d" % int(seconds))

func level_finished() -> void:
	add_time(LEVEL_BONUS)

func power_up_to_spare() -> void:
	add_time(SPARE_BONUS)

func extra_life() -> void:
	add_time(LIFE_BONUS)

func in_level() -> bool:
	return playing and is_instance_valid(Global.current_level) and Global.current_level.is_inside_tree() and not Global.transitioning_scene and not Global.in_title_screen

func my_player() -> Player:
	for node in get_tree().get_nodes_in_group("Players"):
		if node is Player:
			return node
	return null

# --- The picture ---

func previews() -> int:
	return clampi(int(Settings.file.game.get("battle_previews", Previews.ONE)), Previews.NONE, Previews.EVERYONE)

func shows_everyone() -> bool:
	return playing and previews() == Previews.EVERYONE and not Global.in_title_screen

## Where the level itself is on the screen.
func middle() -> Rect2:
	var whole := get_viewport().get_visible_rect().size
	if not has_wide_screen:
		return Rect2(Vector2.ZERO, whole)
	var free := whole - MIDDLE
	return Rect2(Vector2(free.x / 2, free.y / 2 if whole.x > whole.y else minf(free.y, TALL_SCREEN.y - MIDDLE.y)).round(), MIDDLE)

## Everyone around the level needs a larger picture than the settings give it. Levels also call this.
func fit_screen() -> bool:
	var wanted := shows_everyone()
	var root := get_tree().root
	if wanted:
		var size := WIDE_SCREEN if root.size.x >= root.size.y else TALL_SCREEN
		if root.content_scale_size != size or root.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND:
			root.content_scale_size = size
			root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	elif has_wide_screen:
		var chosen := int(Settings.file.video.size)
		root.content_scale_size = Global.RESOLUTIONS[chosen]
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if chosen == Global.RESOLUTIONS.size() - 1 else Window.CONTENT_SCALE_ASPECT_KEEP
	has_wide_screen = wanted
	return wanted

func _process(delta: float) -> void:
	fit_screen()
	var area := middle()
	hud.position = area.position
	hud.size = area.size
	hud.visible = playing and is_instance_valid(Global.current_level) and Global.current_level.is_inside_tree()
	if not active:
		return
	# Alone, everyone waits for me. The others in a room don't.
	if online or not Global.game_paused:
		run(delta)
	if playing and i_am_alive:
		Global.time = ceili(time)
		if in_level():
			run_mine(delta)

## Goes on for as long as anyone is left.
func run(delta: float) -> void:
	if winner != NOBODY:
		return
	match_time += delta
	if in_charge:
		bot_wait += delta
		while bot_wait >= BOT_STEP and winner == NOBODY:
			bot_wait -= BOT_STEP
			step_bots(BOT_STEP)
	if i_am_alive:
		slots[me].time = time
		slots[me].coins = Global.coins
		slots[me].aim = aim()
		look_where_i_am()
	send_wait -= delta
	if online and send_wait <= 0:
		send_wait = 1.0 / SENDS_PER_SECOND
		if in_charge:
			look_for_silent_ones()
			OnlinePlay.pass_on({"t": "b", "k": "d", "d": snapshot()})
		elif i_am_alive:
			OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "b", "k": "s", "d": [ceili(time), Global.coins, slots[me].aim, slots[me].map, slots[me].x, slots[me].y, slots[me].look]})

## A number for the level, and the place in it. Rooms without a map leave the last one.
func look_where_i_am() -> void:
	var player := my_player() if in_level() else null
	if player == null:
		return
	var number := LevelMaps.names().find(LevelMaps.name_of(Global.current_level.scene_file_path))
	if number >= 0:
		slots[me].map = number
		slots[me].x = clampi(int(player.global_position.x / SPOT), -SPOT_LIMIT, SPOT_LIMIT)
		slots[me].y = clampi(int(player.global_position.y / SPOT), -SPOT_LIMIT, SPOT_LIMIT)
	slots[me].look = clampi(int(Global.player_characters[0]), 0, 3)

func run_mine(delta: float) -> void:
	var paused := get_tree().paused
	if announced != "" and not paused:
		hud.show_note(announced)
		announced = ""
	if Global.can_time_tick and (not paused or (online and Global.game_paused)):
		time -= delta * clock_speed(match_time, alive_count())
	if time <= 0.0:
		time = 0.0
		run_out()
		return
	if paused:
		return
	if rolling > 0.0:
		rolling -= delta
		if rolling <= 0.0:
			use_item(ITEMS[rolled])
	spawn_wait -= delta
	if spawn_wait <= 0.0 and Global.can_time_tick:
		spawn_wait = lerpf(SPAWN_WAIT[0], SPAWN_WAIT[1], fullness())
		let_one_in()

func run_out() -> void:
	if Global.game_paused:
		get_tree().call_group("StoryPauses", "close")
	var player := my_player()
	if player != null and not player.is_dead:
		player.time_up()

# --- Going out ---

## The character just died.
func i_am_out() -> void:
	if not i_am_alive:
		return
	i_am_alive = false
	incoming.clear()
	slots[me].time = 0
	if in_charge:
		out(me)
	else:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "b", "k": "out"})

func death_shown() -> void:
	show_result()

func show_result() -> void:
	get_tree().paused = true
	remember()
	menu.show_result()

## Someone went out, which only the device in charge decides.
func out(slot: int) -> void:
	if winner != NOBODY or not slots[slot].alive:
		return
	var new_place := alive_count()
	var by: int = slots[slot].blame if Time.get_ticks_msec() - slots[slot].blamed < BLAME_TIME else NOBODY
	if by != NOBODY and not slots[by].alive:
		by = NOBODY
	OnlinePlay.pass_on({"t": "b", "k": "out", "s": slot, "p": new_place, "by": by})
	went_out(slot, new_place, by)
	look_for_winner()

func look_for_winner() -> void:
	if winner != NOBODY:
		return
	var left := range(PLACES).filter(func(i: int): return slots[i].alive)
	if left.size() > 1 and not watching_computers and left.all(func(i: int): return slots[i].bot):
		# Nobody is there to watch the computer play against itself.
		left.sort_custom(func(a: int, b: int): return slots[a].time > slots[b].time)
		left.resize(1)
	if left.size() == 1:
		OnlinePlay.pass_on({"t": "b", "k": "end", "s": left[0]})
		won(left[0])

func went_out(slot: int, new_place: int, by: int) -> void:
	slots[slot].alive = false
	slots[slot].place = new_place
	if slot == me:
		place = new_place
		if i_am_alive:
			i_am_alive = false
	if by != NOBODY:
		if by == me and i_am_alive:
			kos += 1
			Global.coins += int(slots[slot].coins)
			add_time(KO_BONUS)
			hud.show_note(tr("BATTLE_KO").replace("{NAME}", name_of(slot)))
			AudioManager.play_global_sfx("1_up")
		elif slots[by].bot:
			slots[by].coins += slots[slot].coins
			slots[by].time = minf(slots[by].time + KO_BONUS, MAX_TIME)
	if slot == chosen_one:
		chosen_one = NOBODY
		aim_mode = Aim.RANDOM
	changed.emit()

func won(slot: int) -> void:
	winner = slot
	slots[slot].place = 1
	if slot == me and playing and i_am_alive:
		place = 1
		i_am_alive = false
		celebrate()
	changed.emit()

func celebrate() -> void:
	while Global.transitioning_scene:
		await get_tree().process_frame
	if not playing:
		return
	AudioManager.set_music_override(AudioManager.MUSIC_OVERRIDES.LEVEL_COMPLETE, 9999, false)
	show_result()

func name_of(slot: int) -> String:
	if slot < 0 or slot >= slots.size():
		return "?"
	return tr("BATTLE_YOU") if slot == me and slots[slot].name == "" else slots[slot].name

# --- Defeating enemies ---

static func kind_of(enemy: Node) -> int:
	var scene := enemy.scene_file_path.get_file().get_basename()
	return KINDS.find(SENT_AS.get(scene, scene))

## Every enemy that appears in a level.
func watch(enemy: Node) -> void:
	if enemy.has_meta("battle_watched"):
		return
	enemy.set_meta("battle_watched", true)
	enemy.killed.connect(func(_way = null): enemy_defeated(enemy))

## Something that comes from this enemy, such as its shell.
func pass_marks(from: Node, to: Node) -> void:
	for mark in ["battle_done", "battle_sender"]:
		if from.has_meta(mark):
			to.set_meta(mark, from.get_meta(mark))
	if from.has_meta("battle_sender"):
		make_grey.call_deferred(to)

func enemy_defeated(enemy: Node) -> void:
	if enemy.has_meta("battle_done") or not i_am_alive or enemy is Projectile:
		return
	enemy.set_meta("battle_done", true)
	defeated += 1
	combo = mini(combo + 1, MAX_COMBO) if match_time - last_defeat < COMBO_TIME else 0
	last_defeat = match_time
	var scene := enemy.scene_file_path.get_file().get_basename()
	add_time(TIMES.get(SENT_AS.get(scene, scene), 1) + combo)
	# What someone sent here doesn't go any further.
	var kind := kind_of(enemy)
	if kind >= 0 and not enemy.has_meta("battle_sender"):
		attack(me, aim(), kind)

func attack(from: int, to: int, kind: int) -> void:
	if to == NOBODY or not slots[to].alive or to == from:
		return
	if from == me:
		hud.show_sent(kind)
	if not in_charge:
		OnlinePlay.send(OnlinePlay.HOST_ID, {"t": "b", "k": "hit", "to": to, "e": kind})
		return
	slots[to].blame = from
	slots[to].blamed = Time.get_ticks_msec()
	if to == me:
		arrive(from, kind)
	elif slots[to].bot:
		slots[to].pressure += TIMES.get(KINDS[kind], 1)
	else:
		OnlinePlay.send_to(slots[to].id, {"t": "b", "k": "hit", "from": from, "e": kind})

func arrive(from: int, kind: int) -> void:
	if not i_am_alive:
		return
	incoming.append([kind, from])
	if incoming.size() > MAX_WAITING:
		incoming.pop_front()

func fullness() -> float:
	return clampf(match_time / FULL_AFTER, 0.0, 1.0)

## The next enemy from someone else comes in at the right edge, if there is a place to stand.
func let_one_in() -> void:
	here = here.filter(func(enemy: Variant): return is_instance_valid(enemy) and not enemy.is_queued_for_deletion())
	if incoming.is_empty() or here.size() >= int(lerpf(MAX_HERE[0], MAX_HERE[1], fullness())):
		return
	var player := my_player()
	var camera := get_viewport().get_camera_2d()
	if player == null or camera == null or player.state_machine.state.name != "Normal" or not Global.current_level.room_type in [Level.RoomType.NORMAL, Level.RoomType.BONUS_ROOM]:
		return
	var edge := camera.get_screen_center_position().x + middle().size.x / 2
	var x := edge + 8.0
	if x > goal_line() - 24:
		return
	var kind: String = KINDS[incoming[0][0]]
	var y: float
	if kind in IN_THE_AIR:
		y = clampf(player.global_position.y - 8 + randf_range(-40, 8), -168, -24) if kind != "Lakitu" else -168.0
	else:
		y = ground_at(x, player)
		if is_nan(y):
			spawn_wait = 0.15
			return
	var entry: Array = incoming.pop_front()
	var enemy: Node2D = load(ENEMIES % kind).instantiate()
	enemy.set_meta("no_persist", true)
	enemy.set_meta("battle_sender", entry[1])
	# Never exactly where an enemy of the level was, because the level would take it for that one and remove it.
	enemy.global_position = Vector2(roundf(x) + 0.3, y)
	if kind == "Bowser":
		enemy.music_enabled = false
	player.add_sibling(enemy)
	enemy.reset_physics_interpolation()
	make_grey(enemy)
	here.append(enemy)

## Nothing comes in behind the flagpole or on the bridge.
func goal_line() -> float:
	if goal_of != Global.current_level:
		goal_of = Global.current_level
		goal = INF
		for node in goal_of.find_children("*", "Node2D", true, false):
			var scene := node.scene_file_path.get_file()
			if scene in ["EndFlagpole.tscn", "CastleBridge.tscn"]:
				goal = minf(goal, node.global_position.x - (0 if scene == "EndFlagpole.tscn" else 224))
	return minf(goal, Player.camera_right_limit)

## How high the ground closest to the player's height is there, or NAN over a pit.
func ground_at(x: float, player: Player) -> float:
	var space := player.get_world_2d().direct_space_state
	var shape := RectangleShape2D.new()
	shape.size = Vector2(12, 14)
	var look := PhysicsShapeQueryParameters2D.new()
	look.shape = shape
	look.collision_mask = 0b110
	var free := []
	for row in range(-13, 1):
		look.transform = Transform2D(0, Vector2(x, row * 16 - 8))
		free.append(space.intersect_shape(look, 1).is_empty())
	var best := NAN
	for i in free.size() - 1:
		var y := (i - 13) * 16.0
		if free[i] and not free[i + 1] and (is_nan(best) or absf(y - player.global_position.y) < absf(best - player.global_position.y)):
			best = y
	return best

## So that everyone can tell which ones came from someone else.
func make_grey(node: Node) -> void:
	if not is_instance_valid(node):
		return
	for sprite in [node] + node.find_children("*", "Node2D", true, false):
		if sprite is AnimatedSprite2D or sprite is Sprite2D:
			var paint := ShaderMaterial.new()
			paint.shader = GREY
			sprite.material = paint

# --- Whom the enemies go to ---

func others(slot: int) -> Array:
	return range(PLACES).filter(func(i: int): return i != slot and slots[i].alive)

func aim() -> int:
	if aim_mode == Aim.SOMEONE and chosen_one != NOBODY and slots[chosen_one].alive:
		return chosen_one
	return pick_for(me, aim_mode)

func pick_for(slot: int, mode: int) -> int:
	var choices := others(slot)
	if choices.is_empty():
		return NOBODY
	match mode:
		Aim.LEAST_TIME:
			return choices.reduce(func(a: int, b: int): return b if slots[b].time < slots[a].time else a)
		Aim.MOST_COINS:
			return choices.reduce(func(a: int, b: int): return b if slots[b].coins > slots[a].coins else a)
		Aim.ATTACKERS:
			var attackers := choices.filter(func(i: int): return slots[i].aim == slot)
			if not attackers.is_empty():
				choices = attackers
	# The same one for a few seconds, so that it can be seen.
	return choices[hash([slot, int(match_time / 3.0)]) % choices.size()]

func set_aim(mode: int) -> void:
	aim_mode = mode as Aim
	chosen_one = NOBODY
	AudioManager.play_global_sfx("menu_move")

func next_aim() -> void:
	set_aim(0 if aim_mode == Aim.SOMEONE else wrapi(aim_mode + 1, 0, AIMS.size()))

func choose_someone(slot: int) -> void:
	if slot == me or not slots[slot].alive:
		return
	aim_mode = Aim.SOMEONE
	chosen_one = slot
	AudioManager.play_global_sfx("menu_move")

func step_someone(direction: int) -> void:
	var slot := chosen_one if chosen_one != NOBODY else aim()
	if slot == NOBODY:
		return
	for i in PLACES:
		slot = wrapi(slot + direction, 0, PLACES)
		if slot != me and slots[slot].alive:
			choose_someone(slot)
			return

func can_control() -> bool:
	return in_level() and i_am_alive and not get_tree().paused and not OnlinePlay.chat.typing.visible

func _input(event: InputEvent) -> void:
	if not can_control():
		return
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		var stick := Vector2(Input.get_joy_axis(event.device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(event.device, JOY_AXIS_RIGHT_Y))
		if stick.length() < 0.4:
			stick_used = false
		elif stick.length() > 0.7 and not stick_used:
			stick_used = true
			set_aim(STICK.find_custom(func(way: Vector2): return way.dot(stick.normalized()) > 0.7))
		return
	# Clicks come from MousePlay, because otherwise they would also make the character jump.
	if event is InputEventScreenTouch and event.pressed and use_hud(event.position):
		get_viewport().set_input_as_handled()
		return
	if event.is_echo():
		return
	if event.is_action_pressed("battle_item"):
		buy_item()
	elif event.is_action_pressed("battle_previous"):
		step_someone(-1)
	elif event.is_action_pressed("battle_next"):
		step_someone(1)
	else:
		for mode in AIMS.size():
			if event.is_action_pressed("battle_aim_%d" % mode):
				set_aim(mode)

## A click or tap on the item, the aim or one of the others. Returns whether there was something.
func use_hud(point: Vector2) -> bool:
	if not can_control():
		return false
	var part: Variant = hud.part_at(point - hud.position)
	var previewed := preview.slot_at(point)
	if previewed != NOBODY and not part is String:
		part = previewed
	if part == null:
		return false
	if part is int:
		choose_someone(part)
	elif part == "item":
		buy_item()
	else:
		next_aim()
	return true

# --- Items ---

func buy_item() -> void:
	if rolling > 0.0 or Global.coins < ITEM_COST:
		return
	Global.coins -= ITEM_COST
	rolling = ROLL_TIME
	rolled = random_item()
	AudioManager.play_global_sfx("item_appear")

static func random_item() -> int:
	var number := randi_range(1, 100)
	for i in ITEMS.size():
		number -= ITEM_CHANCES[i]
		if number <= 0:
			return i
	return 0

func use_item(item: String) -> void:
	var player := my_player()
	if player == null or player.is_dead:
		return
	match item:
		"Mushroom": player.get_power_up("Big")
		"Flower": player.get_power_up("Fire")
		"Star": player.super_star()
		"Pow": shake()

## Defeats everything on the screen.
func shake() -> void:
	AudioManager.play_global_sfx("explode")
	Global.screen_shaker.shake_screen(4, 0.4)
	for enemy in get_tree().get_nodes_in_group("Enemies"):
		if enemy is Enemy and not enemy is Projectile and enemy.on_screen_enabler != null and enemy.on_screen_enabler.is_on_screen():
			enemy.die()

# --- The computer players ---

func step_bots(delta: float) -> void:
	var left := alive_count()
	var speed := clock_speed(match_time, left)
	for i in PLACES:
		var bot := slots[i]
		if not bot.bot or not bot.alive or winner != NOBODY:
			continue
		var skill: float = bot.skill
		bot.time -= delta * speed
		if randf() < delta * lerpf(0.38, 0.85, skill):
			bot.time += 1 + int(randf() * randf() * 3)
			bot.aim = pick_for(i, bot.mode)
			attack(i, bot.aim, random_kind())
		if bot.pressure > 0 and randf() < delta * lerpf(0.5, 1.2, skill):
			bot.pressure = maxf(0, bot.pressure - 1)
			bot.time += 1
		bot.level += delta
		if bot.level > lerpf(70, 40, skill):
			bot.level = 0.0
			bot.stage += 1
			bot.time += LEVEL_BONUS
		place_bot(bot)
		if randf() < delta * 0.5:
			bot.coins += 1
			if bot.coins > ITEM_COST + 10:
				bot.coins -= ITEM_COST
				bot.time += randi_range(0, SPARE_BONUS)
		if randf() < delta * 0.02:
			bot.mode = randi_range(0, 3)
		bot.time = minf(bot.time, MAX_TIME)
		var danger := lerpf(0.004, 0.0006, skill) * (1.0 + match_time / 240.0) + minf(bot.pressure, 25) * lerpf(0.0008, 0.0002, skill)
		if match_time < 20:
			danger *= 0.2
		if bot.time <= 0 or randf() < delta * danger:
			out(i)

## Nobody plays there, but this is where they would be.
func place_bot(bot: Dictionary) -> void:
	var level := order[int(bot.stage) % order.size()]
	var route := LevelMaps.route_of("%s/World%d/%d-%d" % [GAMES[level.z], level.x, level.x, level.y])
	if route.parts.is_empty():
		return
	var spot := LevelMaps.place_on(route, route.time * bot.level / lerpf(70, 40, bot.skill))
	bot.map = LevelMaps.names().find(spot.scene)
	bot.x = int(spot.at.x / SPOT)
	bot.y = int(spot.at.y / SPOT)

## What is met most often, and more of the dangerous ones later.
func random_kind() -> int:
	var hard := clampf(match_time / 480.0, 0, 1)
	if randf() < 0.02 + 0.05 * hard:
		return KINDS.find("Bowser")
	if randf() < 0.1 + 0.4 * hard:
		return randi_range(3, KINDS.size() - 2)
	return [0, 0, 0, 1, 1, 2].pick_random()

# --- With others ---

func snapshot() -> Array:
	var numbers := []
	for slot in slots:
		numbers.append_array([ceili(slot.time) if slot.alive else -1, slot.coins, slot.aim, slot.map, slot.x, slot.y, slot.look])
	return numbers

func look_for_silent_ones() -> void:
	for i in PLACES:
		if i != me and not slots[i].bot and slots[i].alive and Time.get_ticks_msec() - slots[i].seen > SILENT_AFTER:
			hand_over(i)

const NUMBERS := 7

## Where someone says that they are: the numbers of the map, the place and the character.
func read_spot(slot: Dictionary, numbers: Array) -> void:
	if is_number(numbers[0], 0, LevelMaps.names().size() - 1) and is_number(numbers[1], -SPOT_LIMIT, SPOT_LIMIT) and is_number(numbers[2], -SPOT_LIMIT, SPOT_LIMIT) and is_number(numbers[3], 0, 3):
		slot.map = int(numbers[0])
		slot.x = int(numbers[1])
		slot.y = int(numbers[2])
		slot.look = int(numbers[3])

static func is_number(value: Variant, least: int, most: int) -> bool:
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
	if message.get("k") == "ask":
		if OnlinePlay.others_pick and Global.in_title_screen and Global.current_campaign == CAMPAIGN and not playing:
			begin()
		return
	if not active or not in_charge or not online or winner != NOBODY:
		return
	var slot := slots.find_custom(func(one: Dictionary): return one.id == id and not one.bot)
	if slot == NOBODY or not slots[slot].alive:
		return
	slots[slot].seen = Time.get_ticks_msec()
	match message.get("k"):
		"s":
			var numbers: Variant = message.get("d")
			if numbers is Array and numbers.size() == NUMBERS and is_number(numbers[0], 0, int(MAX_TIME)) and is_number(numbers[1], 0, 999) and is_number(numbers[2], NOBODY, PLACES - 1):
				slots[slot].time = numbers[0]
				slots[slot].coins = int(numbers[1])
				slots[slot].aim = int(numbers[2])
				read_spot(slots[slot], numbers.slice(3))
		"hit":
			if is_number(message.get("to"), 0, PLACES - 1) and is_number(message.get("e"), 0, KINDS.size() - 1):
				attack(slot, int(message.to), int(message.e))
		"out": out(slot)
		"gone": hand_over(slot)

func hear_host(message: Dictionary) -> void:
	if message.get("k") == "go":
		var everyone: Variant = message.get("p")
		if is_number(message.get("seed"), 0, 1 << 32) and is_number(message.get("g"), 0, Levels.ALL) and everyone is Array and not everyone.is_empty() and everyone.size() <= PLACES \
				and everyone.all(func(one: Variant): return one is Array and one.size() == 2 and is_number(one[0], 1, PLACES)):
			called(message)
		return
	if not active or not online:
		return
	match message.get("k"):
		"d":
			var numbers: Variant = message.get("d")
			if not numbers is Array or numbers.size() != PLACES * NUMBERS or not numbers.all(is_number.bind(-SPOT_LIMIT, 100000)):
				return
			for i in PLACES:
				if i != me and slots[i].alive:
					var first := i * NUMBERS
					slots[i].time = maxi(0, int(numbers[first]))
					slots[i].coins = maxi(0, int(numbers[first + 1]))
					slots[i].aim = clampi(int(numbers[first + 2]), NOBODY, PLACES - 1)
					read_spot(slots[i], numbers.slice(first + 3, first + NUMBERS))
		"hit":
			if is_number(message.get("from"), 0, PLACES - 1) and is_number(message.get("e"), 0, KINDS.size() - 1):
				arrive(int(message.from), int(message.e))
		"out":
			if is_number(message.get("s"), 0, PLACES - 1) and is_number(message.get("p"), 1, PLACES) and is_number(message.get("by"), NOBODY, PLACES - 1):
				went_out(int(message.s), int(message.p), int(message.by))
		"end":
			if is_number(message.get("s"), 0, PLACES - 1):
				won(int(message.s))

## The host started a match. Whoever is in the middle of something else is left alone, and the computer plays for them.
func called(message: Dictionary) -> void:
	if playing and place == 0 and winner == NOBODY:
		return
	if playing or OnlinePlay.is_waiting_in_lobby():
		start(message)

# --- What is kept ---

func records() -> Dictionary:
	var kept: Dictionary = {"matches": 0, "wins": 0, "best": 0, "kos": 0, "defeated": 0}
	var saved: Variant = SaveManager.load_save(CAMPAIGN).get("Battle")
	return kept.merged(saved, true) if saved is Dictionary else kept

func remember() -> void:
	var now := records()
	now.matches += 1
	now.kos += kos
	now.defeated += defeated
	if place == 1:
		now.wins += 1
	if place > 0 and (now.best == 0 or place < now.best):
		now.best = place
	var save := SaveManager.load_save(CAMPAIGN)
	save["Battle"] = now
	SaveManager.write_save_to_file(save, SaveManager.save_path(CAMPAIGN))
