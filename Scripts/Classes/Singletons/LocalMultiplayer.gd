extends Node
## Two to eight players on one device: taking turns like the original game, playing together, or racing.
## The title screen starts it, and going back to the title screen's main menus ends it.

enum Mode { SINGLE, TURNS, COOP, VS }

const SPLIT_SCREEN := "res://Scripts/Parts/SplitScreen.gd"
const MARKERS := "res://Scripts/Parts/OffCameraMarkers.gd"
const PLAYER_SCENE := "res://Scenes/Prefabs/Entities/Player.tscn"
const MAX_PLAYERS := 8
const RESPAWN_TIME := 3.0
const LEFT_BEHIND_TIME := 0.75
const ACTIONS := ["jump", "run", "action", "move_left", "move_right", "move_up", "move_down", "spin_jump", "dive", "portal_blue", "portal_orange", "portal_reset", "portal_use"]
const COLOURS := [Color("5050FF"), Color("F73910"), Color("1A912E"), Color("FFB762"),
	Color("A83CE0"), Color("00A8A8"), Color("FF70B8"), Color("909090")]

## Two sets of keys that fit on one keyboard, for playing without controllers.
const KEY_SETS := [
	{"move_up": KEY_W, "move_left": KEY_A, "move_down": KEY_S, "move_right": KEY_D, "run": KEY_F, "action": KEY_F, "jump": KEY_G, "spin_jump": KEY_H, "dive": KEY_V, "portal_blue": KEY_Q, "portal_orange": KEY_E, "portal_reset": KEY_R, "portal_use": KEY_T},
	{"move_up": KEY_UP, "move_left": KEY_LEFT, "move_down": KEY_DOWN, "move_right": KEY_RIGHT, "run": KEY_COMMA, "action": KEY_COMMA, "jump": KEY_PERIOD, "spin_jump": KEY_SLASH, "dive": KEY_M, "portal_blue": KEY_K, "portal_orange": KEY_L, "portal_reset": KEY_J, "portal_use": KEY_I},
]

var mode := Mode.SINGLE
## What each player holds: "keys", "keys2" or "pad0", "pad1" and so on.
var devices: Array[String] = []
## Whose turn it is.
var turn := 0
## Everyone's own progress while taking turns.
var games: Array[Dictionary] = []
var wins := no_wins()
## The level is over, so nobody can be lost or come back any more.
var level_over := false
var time_is_up := false
## The last game that ended, to go on with the same players in the next custom level: {mode, devices, wins}.
var last_game := {}

## Everyone's own view of the level (see SplitScreen), or null.
var split: CanvasLayer = null

var original_controls := {}
## What someone who plays alone holds. Whoever presses Jump on anything else can join them.
var first_device := "keys"
var left_behind := {}
## Who should be playing once the game goes on: {device, id}, with the id they have now or -1. Empty without changes.
var wanted: Array[Dictionary] = []

## Points to everyone who is outside of the picture.
var markers: CanvasLayer = null

func _ready() -> void:
	markers = load(MARKERS).new()
	add_child(markers)

func no_wins() -> Array:
	var none := []
	none.resize(MAX_PLAYERS)
	none.fill(0)
	return none

func player_count() -> int:
	return 1 if mode == Mode.SINGLE else devices.size()

func together() -> bool:
	return mode in [Mode.COOP, Mode.VS]

## Whose character and score the one-player parts of the game should show.
func active_player() -> int:
	return turn if mode == Mode.TURNS else 0

func player_name(id: int) -> String:
	return tr(Player.CHARACTER_NAMES[int(Global.player_characters[id])])

func start(new_mode: Mode, new_devices: Array[String]) -> void:
	OnlinePlay.leave()
	OnlinePlay.chosen_level = {}
	wanted.clear()
	mode = new_mode
	devices = new_devices.duplicate()
	turn = 0
	games.clear()
	var same_players: bool = last_game.get("mode") == mode and last_game.devices == devices
	wins = last_game.wins if same_players else no_wins()
	last_game = {}
	Global.connected_players = devices.size() if together() else 1
	# Races and turns are games of their own, so they leave the story's save alone.
	SaveManager.saves_progress = mode == Mode.COOP
	apply_controls()

func stop() -> void:
	wanted.clear()
	if mode == Mode.SINGLE:
		return
	last_game = {"mode": mode, "devices": devices.duplicate(), "wins": wins.duplicate()}
	mode = Mode.SINGLE
	devices.clear()
	turn = 0
	games.clear()
	Global.connected_players = 1
	SaveManager.saves_progress = true
	restore_controls()

# --- Controls ---

func keys_of_first_player() -> Array:
	var used := []
	for action in ACTIONS:
		for event in own_events(action):
			if event is InputEventKey:
				used.append(event.keycode if event.keycode != 0 else event.physical_keycode)
	return used

## The first player's own controls, also while everyone has different ones.
func own_events(action: String) -> Array:
	return original_controls.get(action + "_0", InputMap.action_get_events(action + "_0"))

## The set that doesn't share keys with the first player's own controls.
func second_key_set() -> int:
	var used := keys_of_first_player()
	for i in KEY_SETS.size():
		if not KEY_SETS[i].values().any(func(key): return key in used):
			return i
	return 0

func key_event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	return event

func apply_controls() -> void:
	restore_controls()
	for id in MAX_PLAYERS:
		for action in ACTIONS:
			var full_name := "%s_%d" % [action, id]
			if not InputMap.has_action(full_name):
				InputMap.add_action(full_name)
			original_controls[full_name] = InputMap.action_get_events(full_name)
	var own_controls := original_controls.duplicate()
	var second_set := second_key_set()
	for full_name in original_controls:
		InputMap.action_erase_events(full_name)
	for id in devices.size():
		for action in ACTIONS:
			var full_name := "%s_%d" % [action, id]
			for event in controls_for(devices[id], action, own_controls[action + "_0"], second_set):
				InputMap.action_add_event(full_name, event)

func controls_for(device: String, action: String, own: Array, second_set: int) -> Array:
	var events := []
	if device == "keys2":
		return [key_event(KEY_SETS[second_set][action])]
	if device == "keys":
		events = own.filter(func(event): return event is InputEventKey)
		# With someone else on the same keyboard, both hands can move over to one side.
		if "keys2" in devices:
			events.append(key_event(KEY_SETS[1 - second_set][action]))
		return events
	for event in own:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			var copy: InputEvent = event.duplicate()
			copy.device = int(device.trim_prefix("pad"))
			events.append(copy)
	return events

func restore_controls() -> void:
	for full_name in original_controls:
		InputMap.action_erase_events(full_name)
		for event in original_controls[full_name]:
			InputMap.action_add_event(full_name, event)
	original_controls.clear()

# --- Playing together ---

func spawn_partners(level: Level) -> void:
	level_over = false
	time_is_up = false
	left_behind.clear()
	var present := players_of(level)
	var first: Player = null if present.is_empty() else present[0]
	if first == null or first.pipe_cutscene:
		return
	for id in range(1, player_count()):
		var partner: Player = load(PLAYER_SCENE).instantiate()
		partner.name = "Player%d" % (id + 1)
		partner.player_id = id
		# Levels start near their left edge, so many players stand closer together.
		partner.position = first.position - Vector2(minf(10.0, 30.0 / (player_count() - 1)) * id, 0)
		first.get_parent().add_child(partner)
	add_split(level)
	free_partners(level, first)

## Some levels have a wall right behind the start, so whoever stands in it goes to the first player.
func free_partners(level: Level, first: Player) -> void:
	# The blocks of the level only become solid in the first moments.
	for i in 6:
		await get_tree().physics_frame
		if not is_instance_valid(level) or not is_instance_valid(first) or first.is_dead:
			return
		for player in players_of(level):
			if player != first and not player.is_dead and player.state_machine.state.name in ["Normal", "Stunned"] and is_in_wall(player):
				player.global_position = first.global_position
				player.reset_physics_interpolation()

## Standing right at a wall doesn't count.
func is_in_wall(player: Player) -> bool:
	var hit := KinematicCollision2D.new()
	return player.test_move(player.global_transform, Vector2.ZERO, hit) and hit.get_depth() > 1.0

func add_split(level: Level) -> void:
	split = load(SPLIT_SCREEN).new() if not Global.battle.shows_everyone() else Global.battle.BattleView.new()
	level.add_child(split)

# --- Joining in the middle of a level ---

func can_join_in_level() -> bool:
	if Settings.file.gameplay.get("join_in_level", 0) == 0 or player_count() >= MAX_PLAYERS or get_tree().paused or Global.transitioning_scene or not can_change_players():
		return false
	var partner := leader()
	return partner != null and partner.state_machine.state.name == "Normal" and not partner.pipe_cutscene and not (together() and level_over)

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if can_join_in_level():
		var device := device_that_jumped(event)
		if device != "" and not device in (devices if together() else [first_device]):
			get_viewport().set_input_as_handled()
			let_in.call_deferred(device)
	elif mode == Mode.SINGLE:
		if event is InputEventJoypadButton:
			first_device = "pad%d" % event.device
		elif event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
			first_device = "keys"

func device_that_jumped(event: InputEvent) -> String:
	if event is InputEventKey:
		if event.physical_keycode == KEY_SETS[second_key_set()]["jump"]:
			return "keys2"
		return "keys" if own_events("jump").any(func(own): return own is InputEventKey and own.is_match(event, false)) else ""
	if event is InputEventJoypadButton:
		return "pad%d" % event.device if own_events("jump").any(func(own): return own is InputEventJoypadButton and own.button_index == event.button_index) else ""
	return ""

## Someone who wasn't playing yet appears next to the others.
func let_in(device: String) -> void:
	if not can_join_in_level() or device in devices:
		return
	want_players(players_now() + ([{"device": device, "id": -1}] as Array[Dictionary]))
	change_players()

# --- Adding and removing players from the pause menu ---

func can_change_players() -> bool:
	return mode != Mode.TURNS and not OnlinePlay.in_room() and not Global.in_title_screen and is_instance_valid(Global.current_level) \
		and Global.current_game_mode in [Global.GameMode.NONE, Global.GameMode.CAMPAIGN, Global.GameMode.CUSTOM_LEVEL, Global.GameMode.DISCO]

func players_now() -> Array[Dictionary]:
	var now: Array[Dictionary] = []
	for device in (devices if together() else [first_device]):
		now.append({"device": device, "id": now.size()})
	return now

## With the changes that are still to come.
func players_wanted() -> Array[Dictionary]:
	return (players_now() if wanted.is_empty() else wanted).duplicate(true)

func want_players(new_players: Array[Dictionary]) -> void:
	wanted.assign([] if new_players == players_now() else new_players)

## Whoever everyone new appears next to. Changes wait until there is someone who stays.
func one_who_stays() -> Player:
	var ids := wanted.map(func(player): return player.id)
	var staying := living_players().filter(func(player): return player.player_id in ids and player.state_machine.state.name == "Normal" and not player.pipe_cutscene)
	if staying.is_empty():
		return null
	return leader() if leader() in staying else staying[0]

func change_players() -> void:
	var partner := one_who_stays()
	if partner == null:
		return
	var level: Level = Global.current_level
	if mode == Mode.SINGLE:
		mode = Mode.COOP
		wins = no_wins()
		last_game = {}
		level_over = false
		time_is_up = false
	left_behind.clear()
	if is_split():
		split.stop()
	if is_instance_valid(split):
		split.free()
	var before: Array[Player] = players_of(level)
	var ids: Array = wanted.map(func(player): return player.id).filter(func(id): return id >= 0)
	for player in before:
		if not player.player_id in ids:
			player.do_smoke_effect()
			player.remove_from_group("Players")
			player.hide()
			player.process_mode = Node.PROCESS_MODE_DISABLED
			player.queue_free()
	# Everyone keeps what is theirs, and whoever left makes room behind them.
	var order: Array = ids + range(MAX_PLAYERS).filter(func(id): return not id in ids)
	Global.player_characters = order.map(func(id): return Global.player_characters[id])
	Global.player_power_states = "".join(order.map(func(id): return Global.player_power_states[id]))
	wins = order.map(func(id): return wins[id])
	for player in before:
		if player.player_id in ids:
			player.player_id = ids.find(player.player_id)
			player.name = "Player" if player.player_id == 0 else "Player%d" % (player.player_id + 1)
	devices.assign(wanted.map(func(player): return player.device))
	wanted.clear()
	Global.connected_players = devices.size()
	if devices.size() == 1:
		first_device = devices[0]
		restore_controls()
		keep_holding()
		mode = Mode.SINGLE
		devices.clear()
		focus_camera(partner)
	else:
		apply_controls()
		keep_holding()
		for id in range(ids.size(), devices.size()):
			add_player(id, partner)
		# Nobody may be watching someone who just left.
		focus_camera(partner)
		# It has a view for everyone, so it starts again.
		add_split(level)
	AudioManager.play_global_sfx("switch")

func add_player(id: int, partner: Player) -> void:
	Global.player_power_states[id] = "0"
	wins[id] = 0
	var player: Player = load(PLAYER_SCENE).instantiate()
	player.name = "Player%d" % (id + 1)
	player.player_id = id
	player.position = partner.position
	partner.get_parent().add_child(player)
	player.gravity_vector = partner.gravity_vector
	player.global_rotation = partner.global_rotation
	move_to_partner(player, partner)

## How the menus call what someone holds.
func device_name(device: String) -> String:
	match device:
		"keys": return tr("MENU_MULTIPLAYER_KEYS")
		"keys2": return tr("MENU_MULTIPLAYER_KEYS") + " 2"
	return "%s %d" % [tr("MENU_MULTIPLAYER_PAD"), int(device.trim_prefix("pad")) + 1]

## New controls forget what is being held, but whoever was walking should go on.
func keep_holding() -> void:
	for id in devices.size():
		for action in ACTIONS:
			var full_name := "%s_%d" % [action, id]
			Input.action_release(full_name)
			if not action in ["move_left", "move_right", "move_up", "move_down", "run"]:
				continue
			for event in InputMap.action_get_events(full_name):
				var again: InputEvent = event.duplicate()
				if event is InputEventKey and (Input.is_physical_key_pressed(event.physical_keycode) if event.physical_keycode != 0 else Input.is_key_pressed(event.keycode)):
					again.pressed = true
				elif event is InputEventJoypadButton and Input.is_joy_button_pressed(event.device, event.button_index):
					again.pressed = true
				elif event is InputEventJoypadMotion and Input.get_joy_axis(event.device, event.axis) * event.axis_value > 0.25:
					again.axis_value = Input.get_joy_axis(event.device, event.axis)
				else:
					continue
				Input.parse_input_event(again)

func is_split() -> bool:
	return is_instance_valid(split) and split.active

## Where a player is on the screen.
func seen_at(player: Node2D) -> Vector2:
	return split.seen_at(player.player_id, player.global_position) if is_split() else player.get_global_transform_with_canvas().origin

## Custom levels keep them one step further down.
func players_of(level: Node) -> Array[Player]:
	var found: Array[Player] = []
	var places := [level]
	if level is CustomLevel:
		places.append(level.get_node("EntityLayer1"))
	for place in places:
		for child in place.get_children():
			if child is Player:
				found.append(child)
	return found

## Custom levels and All Night Nippon don't count lives.
func has_endless_lives() -> bool:
	return Global.portal_chamber > 0 or Modifiers.has_infinite_lives() or Global.current_game_mode in [Global.GameMode.CUSTOM_LEVEL, Global.GameMode.DISCO, Global.GameMode.RACE]

func living_players() -> Array[Player]:
	var found: Array[Player] = []
	for node in get_tree().get_nodes_in_group("Players"):
		if node is Player and not node.is_dead and not node.is_queued_for_deletion():
			found.append(node)
	return found

func has_partner(player: Player) -> bool:
	return together() and living_players().any(func(other): return other != player)

## The first player's node carries the camera, whoever it is following.
func camera_handler() -> CameraHandler:
	if Global.current_level == null:
		return null
	for child in players_of(Global.current_level):
		if child.player_id == 0:
			return child.get_node("%CameraHandler")
	return null

func focus_camera(player: Player) -> void:
	if is_split():
		split.snap(player.player_id)
	var handler := camera_handler()
	if handler == null or not handler.is_node_ready():
		return
	handler.player = player
	handler.recenter_camera()
	handler.update_camera_barriers()

func leader() -> Player:
	var handler := camera_handler()
	if handler != null and is_instance_valid(handler.player) and handler.player in living_players():
		return handler.player
	var players := living_players()
	return null if players.is_empty() else players[0]

## Someone was lost while a partner is still going, so the level continues without them for now.
func lose_player(player: Player, pit: bool) -> void:
	player.remove_from_group("Players")
	player.stop_all_timers()
	Global.player_power_states[player.player_id] = "0"
	if mode == Mode.COOP and not time_is_up and not has_endless_lives():
		Global.lives -= 1
	var mask := player.collision_mask
	player.state_machine.transition_to("Dead", {"Pit": pit})
	if time_is_up:
		return
	await get_tree().create_timer(RESPAWN_TIME, false).timeout
	while is_instance_valid(player) and player.is_inside_tree() and not level_over:
		var partner := leader()
		var has_life: bool = mode == Mode.VS or Global.lives > 0 or has_endless_lives()
		if has_life and partner != null and is_safe(partner):
			player.collision_mask = mask
			bring_back(player, partner)
			return
		await get_tree().physics_frame

func is_safe(player: Player) -> bool:
	return player.state_machine.state.name == "Normal" and player.is_actually_on_floor() and not player.crouching

func bring_back(player: Player, partner: Player) -> void:
	player.is_dead = false
	player.last_damage_source = ""
	player.z_index = partner.z_index
	player.velocity = Vector2.ZERO
	player.gravity_vector = partner.gravity_vector
	player.global_rotation = partner.global_rotation
	player.power_state = player.get_node("PowerStates/Small")
	player.handle_power_up_states(0)
	player.set_power_state_frame()
	player.get_node("Hitbox/Shape").set_deferred("disabled", false)
	player.add_to_group("Players")
	move_to_partner(player, partner)

func move_to_partner(player: Player, partner: Player) -> void:
	player.global_position = partner.global_position
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	player.state_machine.transition_to("Normal")
	player.show()
	player.do_smoke_effect()
	player.do_i_frames()

## The level is ending because of this player, so the others leave with them.
func end_level(player: Player, is_win := false) -> void:
	if not together() or level_over:
		return
	level_over = true
	if is_win and mode == Mode.VS:
		wins[player.player_id] += 1
	for other in living_players():
		if other != player:
			other.do_smoke_effect()
			other.remove_from_group("Players")
			other.state_machine.transition_to("Freeze")
			other.velocity = Vector2.ZERO
			other.can_hurt = false
			other.get_node("Hitbox/Shape").set_deferred("disabled", true)
			other.hide()
	var handler := camera_handler()
	if handler != null:
		var was_split := is_split()
		handler.follow(player)
		if was_split:
			# The shared camera can be anywhere, so it starts again from here.
			split.stop()
			focus_camera(player)

func _physics_process(delta: float) -> void:
	if not wanted.is_empty() and not get_tree().paused and not Global.transitioning_scene and can_change_players() and not (together() and level_over):
		change_players()
	if not together() or level_over or get_tree().paused or Global.current_level == null or Global.transitioning_scene:
		return
	if is_split():
		left_behind.clear()
		return
	var ahead := leader()
	var camera := get_viewport().get_camera_2d()
	if ahead == null or camera == null or not is_safe(ahead):
		return
	var size := get_viewport().get_visible_rect().size
	var screen := Rect2(camera.get_screen_center_position() - size / 2, size).grow(16)
	for player in living_players():
		var is_outside := not screen.has_point(Vector2(player.global_position.x, maxf(player.global_position.y, screen.position.y)))
		if player == ahead or not is_outside or player.state_machine.state.name != "Normal":
			left_behind.erase(player.player_id)
			continue
		left_behind[player.player_id] = left_behind.get(player.player_id, 0.0) + delta
		if left_behind[player.player_id] > LEFT_BEHIND_TIME:
			left_behind.erase(player.player_id)
			move_to_partner(player, ahead)

# --- Taking turns ---

func new_game() -> Dictionary:
	return {"world": Global.world_num, "level": Global.level_num, "custom_level": Global.custom_level_idx,
		"lives": 3, "score": 0, "coins": 0, "out": false, "start_level": LevelTransition.level_to_transition_to,
		"checkpoints": [], "sublevel": 0, "seen_cutscene": false}

## Called when a level is about to be shown, once the choices on the title screen are final.
func prepare_turns() -> void:
	if mode != Mode.TURNS or not games.is_empty():
		return
	for id in player_count():
		games.append(new_game())
	Level.start_level_path = LevelTransition.level_to_transition_to
	remember_turn()

func remember_turn() -> void:
	games[turn].merge({"world": Global.world_num, "level": Global.level_num, "custom_level": Global.custom_level_idx,
		"lives": Global.lives, "score": Global.score, "coins": Global.coins,
		"start_level": LevelTransition.level_to_transition_to if Level.start_level_path == "" else Level.start_level_path,
		"checkpoints": Checkpoint.passed_checkpoints.duplicate(), "sublevel": Checkpoint.sublevel_id,
		"checkpoint_state": [Checkpoint.old_state.duplicate(true), Checkpoint.unlocked_doors.duplicate(),
			Checkpoint.keys_collected, Checkpoint.global_counters.duplicate(), Checkpoint.broadcasters.duplicate()],
		"seen_cutscene": PipeCutscene.seen_cutscene}, true)

## Someone just lost a life. Hands over to the next player who still has lives, if there is one.
func pass_turn() -> bool:
	if mode != Mode.TURNS:
		return false
	remember_turn()
	games[turn].out = Global.lives <= 0 and not has_endless_lives()
	return next_turn()

## Someone finished a custom level. Everyone else who hasn't yet gets to go on, if there is anyone.
func finish_turn() -> bool:
	if mode != Mode.TURNS or games.is_empty():
		return false
	games[turn].out = true
	return next_turn()

func next_turn() -> bool:
	for step in range(1, player_count()):
		var next := (turn + step) % player_count()
		if not games[next].out:
			take_turn(next)
			return true
	return false

func take_turn(id: int) -> void:
	turn = id
	var game := games[id]
	Global.world_num = game.world
	Global.level_num = game.level
	Global.custom_level_idx = game.custom_level
	Global.lives = game.lives
	Global.score = game.score
	Global.coins = game.coins
	Checkpoint.passed_checkpoints = game.checkpoints.duplicate()
	Checkpoint.sublevel_id = game.sublevel
	if game.has("checkpoint_state"):
		var state: Array = game.checkpoint_state
		Checkpoint.old_state = state[0].duplicate(true)
		Checkpoint.unlocked_doors = state[1].duplicate()
		Checkpoint.keys_collected = state[2]
		Checkpoint.global_counters = state[3].duplicate()
		Checkpoint.broadcasters = state[4].duplicate()
	PipeCutscene.seen_cutscene = game.seen_cutscene
	Level.start_level_path = game.start_level
	Level.first_load = true
	Level.can_set_time = true
	LevelPersistance.reset_states()
	LevelTransition.level_to_transition_to = game.start_level
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

## Everyone is out. Continuing starts over with new lives for all.
func restart_turns() -> void:
	games.clear()
	turn = 0
	wins = no_wins()
