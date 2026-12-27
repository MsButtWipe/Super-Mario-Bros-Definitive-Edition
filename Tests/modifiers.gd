extends Node
## Plays the first level with each modifier, and changes the character in the pause menu.
## Uses its own folder, so real saves and settings are never touched.

const HOME := "user://test_modifiers"
var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	SaveManager.delete_folder(HOME)
	DirAccess.make_dir_recursive_absolute(HOME)
	Global.config_path = HOME
	Settings.SETTINGS_DIR = HOME.path_join("settings.cfg")
	Settings.file.modifiers = {}
	SaveManager.reload_slot()
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	await run()
	Engine.time_scale = 1.0
	SaveManager.delete_folder(HOME)
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func save_as(campaign: String, visited: String, won: bool) -> void:
	var save: Dictionary = SaveManager.SAVE_TEMPLATE.duplicate(true)
	save.LevelsVisited = visited
	save.GameWin = won
	SaveManager.write_save_to_file(save, SaveManager.save_path(campaign))
	Modifiers.finished_games.erase(campaign)

func steps(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func player() -> Player:
	return get_tree().get_first_node_in_group("Players")

func hold(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)

func only(key: String, choice := 1) -> void:
	Modifiers.turn_all_off()
	if key != "":
		Modifiers.choose(key, choice)
	await steps(3)

func enter_level() -> void:
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.current_campaign = "SMB1"
	Level.first_load = true
	Global.transition_to_scene("res://Scenes/Levels/SMB1/World1/1-1.tscn")
	await Global.transition_finished
	await steps(20)
	player().can_hurt = true

func run() -> void:
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.current_campaign = "SMB1"
	Modifiers.choose("lives", 1)
	check("locked at first", not Modifiers.can_use() and not Modifiers.has_infinite_lives())
	save_as("SMB1", "1".repeat(31) + "0" + "1" + "0".repeat(19), true)
	check("one level left keeps it locked", not Modifiers.can_use())
	save_as("SMB1", "1".repeat(32) + "0".repeat(20), false)
	check("not beating it keeps it locked", not Modifiers.can_use())
	save_as("SMB1", "1".repeat(32) + "0".repeat(20), true)
	check("all levels done unlocks it", Modifiers.can_use() and Modifiers.has_infinite_lives())
	Global.current_campaign = "SMBLL"
	check("only for that game", not Modifiers.can_use())
	save_as("SMBLL", "1".repeat(32) + "0".repeat(20), true)
	check("The Lost Levels need all 13 worlds", not Modifiers.can_use())
	Global.current_game_mode = Global.GameMode.CUSTOM_LEVEL
	check("custom levels need any finished game", Modifiers.can_use())
	for mode in [Global.GameMode.MARATHON, Global.GameMode.BOO_RACE, Global.GameMode.CHALLENGE, Global.GameMode.DISCO, Global.GameMode.LEVEL_EDITOR]:
		Global.current_game_mode = mode
		check("not in " + Global.game_mode_strings[mode], not Modifiers.can_use())

	Modifiers.turn_all_off()
	Global.clear_saved_values()
	await enter_level()
	var p := player()
	check("nothing on is the normal game", Modifiers.count_on() == 0 and Engine.time_scale == 1.0 and not Modifiers.used and not Modifiers.overlay.visible)

	var start := p.global_position
	# The first enemies would walk into the player meanwhile.
	for enemy in get_tree().get_nodes_in_group("Enemies"):
		if enemy.global_position.x < start.x + 1000:
			enemy.queue_free()
	hold("move_right_0", true)
	await steps(30)
	var normal := p.global_position.x - start.x
	check("walks right", normal > 10)
	for test in [["run", 2, 1.2, 9.0], ["run", 1, 0.2, 0.9], ["reversed", 1, -9.0, -0.0], ["flip", 1, -9.0, -0.0], ["flip", 2, 0.9, 1.1]]:
		p.global_position = start + Vector2(48, 0)
		p.velocity = Vector2.ZERO
		await only(test[0], test[1])
		p.global_position = start + Vector2(48, 0)
		p.velocity = Vector2.ZERO
		await steps(30)
		var way := (p.global_position.x - start.x - 48) / normal
		check("%s %d walks %.2f times as far" % [test[0], test[1], way], way > test[2] and way < test[3])
	hold("move_right_0", false)
	check("remembers that something was used", Modifiers.used)
	await only("auto_run")
	await steps(5)
	check("never stops", p.input_direction == 1)
	await only("")
	p.global_position = start
	p.velocity = Vector2.ZERO
	await steps(10)

	var heights := []
	for choice in 4:
		await only("jump", choice)
		heights.append(await jump_height(p))
	check("jumps %s" % [heights], heights[1] < heights[0] and heights[0] < heights[2] and heights[2] < heights[3])
	await only("gravity", 1)
	var moon := await jump_height(p)
	await only("gravity", 2)
	var heavy := await jump_height(p)
	check("gravity %d %d" % [moon, heavy], moon > heights[0] and heavy < heights[0])
	await only("air_jumps", 1)
	hold("jump_0", true)
	await steps(12)
	hold("jump_0", false)
	await steps(12)
	var before := p.velocity.y
	hold("jump_0", true)
	await steps(3)
	check("jumps again in the air", before > p.velocity.y and p.velocity.y < -100 and p.air_jumps == 1)
	hold("jump_0", false)
	await steps(60)
	check("the air jump comes back on the ground", p.air_jumps == 0)

	await only("invincible")
	p.damage()
	p.die()
	check("invincible", not p.is_dead)
	await only("pits")
	p.global_position = start + Vector2(0, 90)
	await steps(4)
	check("bounces out of a pit", not p.is_dead and p.velocity.y < -200)
	p.global_position = start
	await only("")
	p.velocity = Vector2.ZERO
	await steps(10)

	for test in [["star", "has_star"], ["wings", "has_wings"], ["hammer", "has_hammer"]]:
		await only(test[0])
		await steps(5)
		check(test[0] + " is on", p.get(test[1]))
		await only("")
		await get_tree().create_timer(2.5).timeout
		check(test[0] + " ends when turned off", not p.get(test[1]))
	check("can be hurt again", not p.is_invincible)
	for choice in range(1, 5):
		await only("power", choice)
		check("power is always " + Modifiers.POWERS[choice], p.power_state.state_name == Modifiers.POWERS[choice])
	await only("rapid")
	var thrown := [0]
	p.attacked.connect(func(): thrown[0] += 1)
	hold("action_0", true)
	await steps(60)
	hold("action_0", false)
	check("rapid fire: %d" % thrown[0], thrown[0] >= 9)

	await only("speed", 5)
	var clock := Time.get_ticks_msec()
	var delta := 0.0
	for i in 120:
		await get_tree().physics_frame
		delta = p.get_physics_process_delta_time()
	check("twice as fast, with equal steps: %d ms, %.5f" % [Time.get_ticks_msec() - clock, delta], absf(delta - 1.0 / 60) < 0.0001 and Time.get_ticks_msec() - clock < 1600)
	get_tree().paused = true
	await steps(3)
	check("menus stay at normal speed", Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 60)
	get_tree().paused = false

	await only("time", 1)
	Global.can_time_tick = true
	var time := Global.time
	Global.get_node("GameHUD").on_timeout()
	check("the clock stops", Global.time == time)
	await only("time", 2)
	time = Global.time
	Global.get_node("GameHUD").on_timeout()
	check("the clock runs faster", Global.time == time - 2)
	await only("coins", 3)
	check("coins count more", Modifiers.coin_value() == 10)
	await only("frozen")
	var enemies := get_tree().get_nodes_in_group("Enemies").filter(func(enemy): return enemy is Enemy and enemy is not Projectile)
	check("%d enemies stand still" % enemies.size(), not enemies.is_empty() and not enemies.any(func(enemy): return enemy.is_physics_processing()))
	await only("invisible", 3)
	check("nobody is seen", p.sprite.self_modulate.a == 0.0 and enemies[0].modulate.a == 0.0)
	check("and enemies move again", enemies[0].is_physics_processing())
	await only("ice")
	check("ice everywhere", p.on_ice)
	await only("walls")
	check("flies through walls", p.state_machine.state.name == "NoClip")
	await only("")
	check("everything is back", p.sprite.self_modulate.a == 1.0 and enemies[0].modulate.a == 1.0 and p.state_machine.state.name == "Normal" and p.can_hurt)
	Modifiers.choose("dark", 1)
	await get_tree().process_frame
	await get_tree().process_frame
	check("the picture changes", Modifiers.overlay.visible)
	Modifiers.turn_all_off()

	Global.high_score = 0
	Global.debugged_in = false
	Global.score = 5000
	Global.world_num = 1
	Global.game_beaten = true
	SaveManager.visited_levels = "1".repeat(52)
	SaveManager.write_save("SMB1")
	check("a score made with modifiers is no high score", Global.high_score == 0 and SaveManager.load_save("SMB1").Modified)
	Global.achievements = "0".repeat(Global.achievements.length())
	Modifiers.choose("lives", 1)
	Global.unlock_achievement(Global.AchievementID.SMB1_CLEAR)
	check("no achievements either", not Global.achievements.contains("1"))
	Modifiers.turn_all_off()
	Global.unlock_achievement(Global.AchievementID.SMB1_CLEAR)
	check("achievements work without them", Global.achievements.contains("1"))

	# --- The pause menu ---
	var hud: GameHUD = Global.get_node("GameHUD")
	var pause: Control = hud.pause_menu("StoryPause")
	pause.open()
	await get_tree().create_timer(0.3).timeout
	var texts: Array = pause.options.map(func(row: Label): return row.text)
	check("the pause menu has both rows %s" % [texts], texts.size() == 7 and texts[3] == "PAUSE_CHARACTER" and texts[4] == "PAUSE_PLAYERS" and texts[5] == tr("PAUSE_MODIFIERS"))
	var quits := [false]
	for connection in pause.option_4_selected.get_connections():
		pause.option_4_selected.disconnect(connection.callable)
	pause.option_4_selected.connect(func(): quits[0] = true)
	pause.selected_index = 6
	pause.option_selected()
	check("the last row still leaves the level", quits[0])
	pause.selected_index = 3
	pause.option_selected()
	await get_tree().create_timer(0.3).timeout
	var select: Control = pause.character_select
	check("choosing a character opens", select.visible and select.active and not pause.active)
	var mario: Dictionary = p.CLASSIC_PARAMETERS.duplicate(true)
	select.selected_index = 1
	tap("ui_accept")
	await get_tree().create_timer(0.4).timeout
	check("the player is Luigi now", p.character == "Luigi" and not select.visible and pause.active)
	var fresh: Player = load("res://Scenes/Prefabs/Entities/Player.tscn").instantiate()
	fresh.character = "Luigi"
	fresh.apply_character_physics()
	check("with Luigi's own physics", fresh.CLASSIC_PARAMETERS == p.CLASSIC_PARAMETERS and p.CLASSIC_PARAMETERS != mario)
	fresh.free()
	Global.player_characters[0] = 0
	p.change_character()
	check("and back to Mario", p.character == "Mario" and p.CLASSIC_PARAMETERS == mario)
	pause.selected_index = 5
	pause.option_selected()
	await get_tree().create_timer(0.3).timeout
	var menu: ModifiersMenu = pause.modifiers_menu
	check("the modifiers open", menu.visible and menu.rows.size() == 6)
	var lost := []
	for group: String in Modifiers.GROUPS:
		var tallest := 0.0
		menu.go_to(group)
		for i in menu.rows.size():
			menu.select_row(i)
			await get_tree().process_frame
			await get_tree().process_frame
			tallest = maxf(tallest, menu.get_child(0).get_child(0).size.y)
			for turn in 7:
				if menu.is_modifier(menu.rows[i]):
					menu.change(1)
				for text: String in [menu.rows[i].label.text, menu.note.text]:
					if text.contains("MODIFIER_"):
						lost.append(text)
		check("%s fits: %d" % [group, tallest], tallest <= 236)
	check("every choice has a text %s" % [lost], lost.is_empty())
	menu.turn_all_off()
	check("everything can be turned off", Modifiers.count_on() == 0)
	menu.close()
	await get_tree().create_timer(0.1).timeout
	check("back in the pause menu", pause.active)
	save_as("SMB1", "1" + "0".repeat(51), false)
	pause.update_extras()
	check("no modifiers row while locked", pause.options.size() == 6 and not pause.modifiers_row.visible)
	pause.close()

func tap(action: String) -> void:
	hold(action, true)
	await get_tree().create_timer(0.1).timeout
	hold(action, false)

func jump_height(p: Player) -> int:
	while not p.is_on_floor():
		await get_tree().physics_frame
	await steps(3)
	var floor_y := p.global_position.y
	var top := floor_y
	hold("jump_0", true)
	for i in 40:
		await get_tree().physics_frame
		top = minf(top, p.global_position.y)
	hold("jump_0", false)
	while not p.is_on_floor():
		await get_tree().physics_frame
	return int(floor_y - top)
