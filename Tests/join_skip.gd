extends "res://Tests/custom_levels.gd"
## Joining in the middle of a level (part 9), and leaving out the cutscenes (part 10).
## godot --headless --path . res://Tests/join_skip.tscn -- --online-here --part=9

const FIRST_LEVEL := "res://Scenes/Levels/SMB1/World1/1-1.tscn"

func run(part: String) -> void:
	await go("res://Scenes/Levels/TitleScreen.tscn")
	if part in ["", "9"]:
		await joining_in()
	if part in ["", "10"]:
		await skipping()

func start(path := FIRST_LEVEL) -> void:
	await until(settled)
	LocalMultiplayer.stop()
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.lives = 5
	Level.first_load = true
	await go(path)

func pad(device: int, button: JoyButton, pressed := true) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)

func key(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func tap_pad(device: int) -> void:
	pad(device, JOY_BUTTON_A)
	await wait(0.1)
	pad(device, JOY_BUTTON_A, false)
	await wait(0.15)

func players() -> Array[Player]:
	return LocalMultiplayer.players_of(Global.current_level)

func joining_in() -> void:
	Settings.file.gameplay.join_in_level = 0
	key(KEY_CTRL)
	key(KEY_CTRL, false)
	await start()
	await tap_pad(1)
	check("nobody joins while it's off", players().size() == 1 and LocalMultiplayer.mode == LocalMultiplayer.Mode.SINGLE)
	Settings.file.gameplay.join_in_level = 1
	Settings.file.gameplay.split_screen = 1
	LocalMultiplayer.first_device = "keys"
	key(KEY_RIGHT)
	await wait(0.5)
	check("the arrow key walks", Input.is_action_pressed("move_right_0"))
	await tap_pad(1)
	check("Jump on a controller joins", players().size() == 2 and LocalMultiplayer.mode == LocalMultiplayer.Mode.COOP and LocalMultiplayer.devices == (["keys", "pad1"] as Array[String]))
	check("whoever was walking still does", Input.is_action_pressed("move_right_0"))
	key(KEY_RIGHT, false)
	await wait(0.1)
	check("until they let go", not Input.is_action_pressed("move_right_0"))
	check("the new player is next to them", players()[1].global_position.distance_to(players()[0].global_position) < 48)
	check("and nobody's jump is stuck", not Input.is_action_pressed("jump_0") and not Input.is_action_pressed("jump_1"))
	pad(1, JOY_BUTTON_A)
	await wait(0.05)
	check("the controller moves the new player", Input.is_action_pressed("jump_1") and not Input.is_action_pressed("jump_0"))
	pad(1, JOY_BUTTON_A, false)
	await wait(0.6)
	check("both have a view", LocalMultiplayer.split.views.size() == 2)
	await tap_pad(1)
	check("the same controller joins only once", players().size() == 2)
	await tap_pad(0)
	check("a third joins", players().size() == 3 and LocalMultiplayer.split != null)
	key(LocalMultiplayer.KEY_SETS[LocalMultiplayer.second_key_set()]["jump"])
	await wait(0.1)
	key(LocalMultiplayer.KEY_SETS[LocalMultiplayer.second_key_set()]["jump"], false)
	await wait(0.2)
	check("the other side of the keyboard is the fourth", players().size() == 4 and LocalMultiplayer.devices[3] == "keys2")
	await wait(0.3)
	check("with four views", LocalMultiplayer.split.views.size() == 4)
	await tap_pad(2)
	check("nobody else fits", players().size() == 4)
	Level.first_load = true
	await go(FIRST_LEVEL)
	check("they are all in the next level too", players().size() == 4)
	LocalMultiplayer.stop()
	check("and alone again afterwards", LocalMultiplayer.player_count() == 1 and InputMap.action_get_events("jump_0").size() > 1)

func skipping() -> void:
	Settings.file.gameplay.skip_cutscenes = 1
	check("cutscenes are left out", PipeCutscene.skips_cutscenes())
	Global.current_game_mode = Global.GameMode.MARATHON
	check("but not in marathons", not PipeCutscene.skips_cutscenes())
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	for skip in [0, 1]:
		Settings.file.gameplay.skip_cutscenes = skip
		Global.world_num = 1
		Global.level_num = 2
		PipeCutscene.seen_cutscene = false
		LevelTransition.level_to_transition_to = "res://Scenes/Levels/SMB1/World1/1-2.tscn"
		await go("res://Scenes/Levels/LevelTransition.tscn")
		await until(func(): return scene() != null and not Global.transitioning_scene and not scene().scene_file_path.ends_with("LevelTransition.tscn"), 8.0)
		check("1-2 starts with %s" % ("the level" if skip else "the pipe"), scene().scene_file_path.ends_with("1-2.tscn" if skip else "PipeCutscene.tscn"))
	await start("res://Scenes/Levels/SMB1/World1/1-4.tscn")
	var score := Global.score
	var began := Time.get_ticks_msec()
	var bridge: Node = scene().find_children("*", "", true, false).filter(func(node): return node.has_method("destroy_bridge"))[0]
	players()[0].global_position = bridge.global_position + Vector2(-16, -40)
	bridge.victory_sequence(players()[0])
	Global.time = 100
	await until(func(): return scene() != null and scene().scene_file_path.ends_with("LevelTransition.tscn"), 9.0)
	var took := (Time.get_ticks_msec() - began) / 1000.0
	check("Toad is left out after %.1f seconds" % took, took < 5.0 and Global.world_num == 2 and Global.level_num == 1)
	check("the time still counts: %d" % (Global.score - score), Global.score - score >= 4500)
	await start("res://Scenes/Levels/SMB1/World8/8-4d.tscn")
	Global.world_num = 8
	bridge = scene().find_children("*", "", true, false).filter(func(node): return node.has_method("destroy_bridge"))[0]
	bridge.victory_sequence(players()[0])
	began = Time.get_ticks_msec()
	await until(func(): return scene() != null and scene().scene_file_path.ends_with("Credits.tscn"), 9.0)
	check("the Princess leads right to the credits", scene().scene_file_path.ends_with("Credits.tscn") and Time.get_ticks_msec() - began < 9000 and Global.game_beaten)
	await start()
	Global.game_beaten = false
	Global.current_campaign = "SMBLL"
	Global.world_num = 8
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	score = Global.score
	Global.lives = 3
	await until(settled)
	Global.transition_to_scene("res://Scenes/Levels/SMBLL/LostLevelsEnding.tscn")
	var most := [0]
	await until(func():
		most[0] = maxi(most[0], Global.score - score)
		return scene() != null and scene().scene_file_path.ends_with("Credits.tscn"), 8.0)
	check("the end of The Lost Levels goes on to the credits", scene().scene_file_path.ends_with("Credits.tscn"))
	check("with the points for lives: %d" % most[0], most[0] == 300000)

