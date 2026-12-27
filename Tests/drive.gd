extends Node
## Drives the real game for screenshots. Example:
## godot --path . res://Tests/drive.tscn -- out=C:/shots scene=res://Scenes/Levels/TitleScreen.tscn wait:2 press:ui_accept shot:menu

var real := false
var changer: Node = preload("res://Scripts/UI/WindowChanger.gd").new()

func picture(of_window: bool) -> Image:
	if of_window:
		return DisplayServer.screen_get_image_rect(Rect2i(get_window().position, get_window().size))
	if TouchControls.edges.active:
		return RenderingServer.texture_2d_get(RenderingServer.viewport_get_texture(TouchControls.edges.screen))
	return get_viewport().get_texture().get_image()

func _ready() -> void:
	add_child(changer)
	# Never take the keyboard away from whoever is using the computer.
	get_window().unfocusable = true
	print("pads: ", Input.get_connected_joypads())
	await get_tree().process_frame
	reparent(get_tree().root)
	# Otherwise the next scene change would free this node.
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	ImportTransfer.browser = PretendBrowser.agree
	run()

func run() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=")
		elif arg.begins_with("scene="):
			Global.transition_to_scene(arg.trim_prefix("scene="))
			await Global.transition_finished
		else:
			var parts := arg.split(":", true, 1)
			match parts[0]:
				"wait": await get_tree().create_timer(float(parts[1]), true, false, true).timeout
				"press":
					send(parts[1], true)
					await get_tree().create_timer(0.1).timeout
					send(parts[1], false)
					await get_tree().create_timer(0.25).timeout
				"type":
					for character in parts[1]:
						var key := InputEventKey.new()
						key.unicode = character.unicode_at(0)
						key.keycode = OS.find_keycode_from_string(character.to_upper())
						key.pressed = true
						Input.parse_input_event(key)
						await get_tree().process_frame
				"key":
					var key := InputEventKey.new()
					key.keycode = OS.find_keycode_from_string(parts[1])
					key.pressed = true
					Input.parse_input_event(key)
					await get_tree().create_timer(0.2).timeout
				"mdown", "mup":
					# mdown:1,200,100 holds a mouse button at a place
					var place := parts[1].split_floats(",")
					var hold := InputEventMouseButton.new()
					hold.button_index = int(place[0]) as MouseButton
					hold.position = Vector2(place[1], place[2])
					hold.pressed = parts[0] == "mdown"
					get_viewport().push_input(hold, true)
				"friend":
					# friend:room or friend:level waits until another online player is there
					while OnlinePlay.players.is_empty() or (parts[1] == "level" and not is_instance_valid(OnlinePlay.players.values()[0].stand_in)):
						await get_tree().process_frame
				"touch":
					# Shows the on-screen buttons even when a controller is connected
					TouchControls.enabled = true
					Settings.file.touch.show = 2
					TouchControls.refresh()
				"tap":
					# tap:chat touches one of the on-screen buttons, if it is there
					print("TAP %s: %s" % [parts[1], TouchControls.visible and parts[1] in TouchControls.shown_controls()])
					for down in [true, false]:
						var touch := InputEventScreenTouch.new()
						touch.position = TouchControls.centre_of(parts[1]) + TouchControls.origin
						touch.pressed = down
						get_viewport().push_input(touch, true)
						await get_tree().create_timer(0.15).timeout
				"finger":
					# A real touch, in the game's own pixels
					var at := parts[1].split_floats(",")
					for down in [true, false]:
						var touch := InputEventScreenTouch.new()
						touch.position = Vector2(at[0], at[1])
						touch.pressed = down
						get_viewport().push_input(touch, true)
						await get_tree().create_timer(0.15).timeout
				"swipe":
					# swipe:200,100,150 goes from 200 to 100, at a height of 150
					var way := parts[1].split_floats(",")
					for step in 7:
						var touch: InputEvent = InputEventScreenDrag.new() if step in range(1, 6) else InputEventScreenTouch.new()
						touch.position = get_viewport().get_final_transform() * Vector2(lerpf(way[0], way[1], minf(step / 5.0, 1.0)), way[2])
						if touch is InputEventScreenTouch:
							touch.pressed = step == 0
						Input.parse_input_event(touch)
						await get_tree().create_timer(0.03).timeout
				"tap", "fling":
					# tap:200,100 or fling:200,180,60 (from 180 up to 60), as real touches
					var spots := parts[1].split_floats(",")
					for step in ([0, 6] if parts[0] == "tap" else range(7)):
						var touch: InputEvent = InputEventScreenDrag.new() if step in range(1, 6) else InputEventScreenTouch.new()
						var height := spots[1] if parts[0] == "tap" else lerpf(spots[1], spots[2], minf(step / 5.0, 1.0))
						touch.position = get_viewport().get_final_transform() * Vector2(spots[0], height)
						if touch is InputEventScreenTouch:
							touch.pressed = step == 0
						Input.parse_input_event(touch)
						await get_tree().create_timer(0.03).timeout
				"real":
					# What the window really shows, instead of what the game drew.
					real = true
				"video":
					# video:size,0 or video:scaling,1, as in the Video settings
					changer.set_value(parts[1].get_slice(",", 0), int(parts[1].get_slice(",", 1)))
				"window":
					get_window().size = Vector2i(int(parts[1].get_slice(",", 0)), int(parts[1].get_slice(",", 1)))
				"iphone":
					# As on an iPhone: no Back gesture, and a notch on the left
					TouchControls.system_back = false
					TouchControls.insets = Vector2(24, 24)
					Settings.file.touch.show = int(parts[1])
					TouchControls.refresh()
				"music":
					var tune: AudioStreamPlayer = Global.current_level.get_node("BGM") if is_instance_valid(Global.current_level) else get_tree().current_scene.get_node("BGM")
					print("MUSIC %s: %.1f s, playing=%s" % [parts[1], tune.get_playback_position(), tune.playing])
				"without_import":
					# As on a new device. Only ever run this with its own save folder.
					DirAccess.remove_absolute(Global.ROM_PATH)
					Global.check_for_rom()
					DirAccess.remove_absolute(Global.ROM_PATH)
					Global.rom_path = ""
				"modify":
					# modify:flip=1 as in the pause menu, or modify: for turning everything off
					if parts[1] == "":
						Modifiers.turn_all_off()
					else:
						Modifiers.finished_games[Global.current_campaign] = true
						Global.current_game_mode = Global.GameMode.CAMPAIGN
						Modifiers.choose(parts[1].get_slice("=", 0), int(parts[1].get_slice("=", 1)))
				"lang":
					Settings.file.game.lang = parts[1]
					TranslationServer.set_locale(parts[1])
				"wifi":
					# wifi:host or wifi:join, from the title screen, like choosing it in the menus
					var menu: OnlineMenu = get_tree().current_scene.online_menu
					get_tree().current_scene.get_node("%Options1").close()
					get_tree().current_scene.choose_online(true)
					if parts[1] == "host":
						await menu.host_over_wifi()
					else:
						while menu.finder.games.is_empty():
							await get_tree().process_frame
						await menu.join_over_wifi(menu.finder.games.keys()[0])
				"freeze":
					# freeze:12 stops the whole game for that long, like slow loading or a phone with the game in the background
					get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
					OS.delay_msec(int(float(parts[1]) * 1000))
					get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
				"option":
					# option:touch,run=1 as in the settings
					var pair := parts[1].split("=")
					Settings.file[pair[0].get_slice(",", 0)][pair[0].get_slice(",", 1)] = str_to_var(pair[1])
					TouchControls.refresh()
				"join":
					# join:192.168.1.5 joins the game on another device
					get_tree().current_scene.get_node("%Options1").close()
					get_tree().current_scene.choose_online(true)
					await get_tree().current_scene.online_menu.enter(OnlinePlay.join.bind(parts[1], OnlinePlay.DEFAULT_PORT, "PC", true))
				"buttons":
					print("BUTTONS %s: visible=%s in_level=%s menu_open=%s show=%s shown=%s alpha=%.1f pads=%s | connected=%s hosting=%s rejoining=%s players=%d paused=%s" % [parts[1], TouchControls.visible, TouchControls.in_level(), TouchControls.menu_open, TouchControls.options.show, TouchControls.shown_controls(), TouchControls.pad.modulate.a, Input.get_connected_joypads(), OnlinePlay.connected, OnlinePlay.hosting, OnlinePlay.rejoining, OnlinePlay.players.size(), get_tree().paused])
				"split":
					# split:2 as in the settings
					Settings.file.gameplay.split_screen = int(parts[1])
				"together":
					# together:3 starts with that many players, who all hold something else
					var devices: Array[String] = ["keys", "keys2", "pad0", "pad1", "pad2", "pad3", "pad4", "pad5"]
					LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, devices.slice(0, int(parts[1])))
				"controls":
					# controls:1,0 opens the settings with mari0's controls, and the controller with controls:1,1
					var settings: Control = get_tree().current_scene.get_node("CanvasLayer/SettingsMenu")
					settings.open()
					while settings.current_container.name != ["KeyboardControls", "Controller"][int(parts[1].get_slice(",", 1))]:
						settings.change_category(1)
					settings.current_container.get_node("InputMapSaving").choose_profile(int(parts[1].get_slice(",", 0)))
				"battlemenu":
					# battlemenu:3 opens the menu of Super Mario Bros. 35 with that choice of levels
					Settings.file.game["battle_levels"] = int(parts[1])
					Global.current_campaign = "SMB35"
					get_tree().current_scene.open_battle()
				"coins": Global.coins = int(parts[1])
				"battle":
					# battle:2 starts Super Mario Bros. 35 with that kind of previews
					Settings.file.game.battle_previews = int(parts[1])
					Battle.begin()
				"race":
					# race:SMB1/World1/1-1,7 starts a race with seven computers, race:menu opens its menu, race:vote and race:all let everyone choose
					match parts[1]:
						"menu": get_tree().current_scene.open_race()
						"vote", "all":
							Race.set_option("choice", 1 if parts[1] == "vote" else 2)
							Race.begin()
						_:
							Race.set_option("choice", 0)
							Race.set_option("level", parts[1].get_slice(",", 0))
							Race.set_option("bots", int(parts[1].get_slice(",", 1)))
							Race.begin()
				"pause":
					# pause:players opens the pause menu, and that page of it. pause:join adds a controller there, pause:off goes on
					var pause: Control = get_tree().get_first_node_in_group("StoryPauses")
					if parts[1] == "off":
						pause.close()
					elif parts[1] == "join":
						pause.players_menu.players.append({"device": "pad%d" % (pause.players_menu.players.size() - 1), "id": -1})
						pause.players_menu.build()
					else:
						await pause.open()
						if parts[1] == "players":
							pause.open_players()
				"mari0":
					# mari0:menu opens the menu of mari0, mari0:select the choice of games there, mari0:3 a test chamber
					Settings.file.game.campaign = "MARI0"
					Global.set_game("MARI0")
					match parts[1]:
						"menu": get_tree().current_scene.open_portals()
						"extras":
							get_tree().current_scene.get_node("%Options1").close()
							get_tree().current_scene.get_node("%Extras").open()
						"ways": get_tree().current_scene.open_ways()
						"stories": get_tree().current_scene.ask_portal_story("Story")
						"select": get_tree().current_scene.get_node("%CampaignSelect").open()
						_: preload("res://Scripts/Parts/PortalChamber.gd").open_chamber(int(parts[1]))
				"portal":
					# portal:0,100,-20 opens the first portal towards that place in the level
					var spot := parts[1].split_floats(",")
					var portal_gun: Node2D = get_tree().get_first_node_in_group("Players").get_node("PortalGun")
					portal_gun.aim = (Vector2(spot[1], spot[2]) - portal_gun.middle()).normalized()
					portal_gun.shoot(int(spot[0]))
				"place":
					# place:100,-20 puts the player there
					var there := parts[1].split_floats(",")
					var guy: Player = get_tree().get_first_node_in_group("Players")
					guy.global_position = Vector2(there[0], there[1])
					guy.velocity = Vector2.ZERO
					guy.recenter_camera()
					guy.reset_physics_interpolation()
				"goal":
					for node in get_tree().root.find_children("EndFlagpole", "", true, false):
						Race.my_player().global_position = node.global_position + Vector2(-20, -40)
						Race.my_player().velocity.x = 100
				"say": print("STEP %s at %d" % [parts[1], Time.get_ticks_msec()])
				"cursor": print("CURSOR %s: mode=%d steering=%s" % [parts[1], Input.mouse_mode, MousePlay.steering])
				"savecursor":
					MousePlay.draw_cursor(MousePlay.ARROW if parts[1] == "arrow" else MousePlay.GLOVE, Color.WHITE, 8).get_image().save_png(out.path_join("9%s.png" % parts[1]))
				"kdown", "kup", "ktap":
					for name in parts[1].split("+"):
						physical_key(name, parts[0] != "kup")
					await get_tree().create_timer(0.1).timeout
					if parts[0] == "ktap":
						physical_key(parts[1], false)
						await get_tree().create_timer(0.25).timeout
				"set":
					# set:lives=1 changes one of the game's values
					var pair := parts[1].split("=")
					Global.set(pair[0], str_to_var(pair[1]))
				"do":
					# do:kill 1 or do:move 0 500 -100, for one of the players
					var words := parts[1].split(" ")
					for player in get_tree().get_nodes_in_group("Players"):
						if player.player_id == int(words[1]):
							if words[0] == "kill": player.die()
							else:
								player.global_position = Vector2(float(words[2]), float(words[3]))
								player.recenter_camera()
				"state":
					var found := []
					for player in LocalMultiplayer.players_of(Global.current_level) if is_instance_valid(Global.current_level) else []:
						if player is Player:
							found.append("P%d %s at %s" % [player.player_id + 1, player.state_machine.state.name, Vector2i(player.global_position)])
					var camera := get_viewport().get_camera_2d()
					print("FPS ", Engine.get_frames_per_second())
					print("STATE %s: %s lives=%d turn=%d wins=%s camera=%s paused=%s level=%d-%d" % [parts[1], found, Global.lives, LocalMultiplayer.turn, LocalMultiplayer.wins, Vector2i(camera.get_screen_center_position()) if camera else "none", get_tree().paused, Global.world_num, Global.level_num])
				"rclick", "wheel":
					var wheel := InputEventMouseButton.new()
					wheel.button_index = MOUSE_BUTTON_RIGHT if parts[0] == "rclick" else MOUSE_BUTTON_WHEEL_DOWN if parts[1] == "down" else MOUSE_BUTTON_WHEEL_UP
					wheel.pressed = true
					get_viewport().push_input(wheel, true)
					var let_go := wheel.duplicate()
					let_go.pressed = false
					get_viewport().push_input(let_go, true)
					await get_tree().create_timer(0.4).timeout
				"point":
					var target := parts[1].split_floats(",")
					var hover := InputEventMouseMotion.new()
					hover.position = Vector2(target[0], target[1])
					get_viewport().push_input(hover, true)
					await get_tree().create_timer(0.2).timeout
				"click":
					# In the game's own pixels, such as click:30,10
					var point := parts[1].split_floats(",")
					var move := InputEventMouseMotion.new()
					move.position = Vector2(point[0], point[1])
					move.global_position = move.position
					get_viewport().push_input(move, true)
					var under := get_viewport().gui_get_hovered_control()
					print("click on ", under.get_path() if under else "nothing")
					for pressed in [true, false]:
						var click := InputEventMouseButton.new()
						click.button_index = MOUSE_BUTTON_LEFT
						click.position = Vector2(point[0], point[1])
						click.global_position = click.position
						click.pressed = pressed
						get_viewport().push_input(click, true)
					await get_tree().create_timer(0.3).timeout
				"pad":
					# pad:0 presses a button of the first controller
					for pressed in [true, false]:
						var button := InputEventJoypadButton.new()
						button.button_index = int(parts[1]) as JoyButton
						button.set_meta("test", true)
						button.pressed = pressed
						Input.parse_input_event(button)
						await get_tree().create_timer(0.15).timeout
				"hold": send(parts[1], true)
				"release": send(parts[1], false)
				"shot":
					await RenderingServer.frame_post_draw
					picture(real).save_png(out.path_join(parts[1] + ".png"))
	get_tree().quit()

## Every frame that took long enough to be seen as a freeze.
var last_tick := 0
func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if last_tick > 0 and now - last_tick > 60:
		print("SLOW %d ms at %d in %s" % [now - last_tick, now, get_tree().current_scene.name if get_tree().current_scene else "nothing"])
	last_tick = now

func physical_key(key_name: String, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = OS.find_keycode_from_string(key_name)
	key.physical_keycode = key.keycode
	key.pressed = pressed
	Input.parse_input_event(key)

func send(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)

func _input(event: InputEvent) -> void:
	# A real controller that someone is playing with must not steer the test.
	# The on-screen buttons send the same events, so without a controller they all go through.
	if not Input.get_connected_joypads().is_empty() and not event.has_meta("test") and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		get_viewport().set_input_as_handled()
	elif event.is_pressed() and event.is_action_type():
		print("%d input: %s" % [Time.get_ticks_msec(), event.as_text()])
