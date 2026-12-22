extends Node
## Drives the real game for screenshots. Example:
## godot --path . res://Tests/drive.tscn -- out=C:/shots scene=res://Scenes/Levels/TitleScreen.tscn wait:2 press:ui_accept shot:menu

func _ready() -> void:
	# Never take the keyboard away from whoever is using the computer.
	get_window().unfocusable = true
	print("pads: ", Input.get_connected_joypads())
	await get_tree().process_frame
	reparent(get_tree().root)
	# Otherwise the next scene change would free this node.
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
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
				"rclick", "wheel":
					var wheel := InputEventMouseButton.new()
					wheel.button_index = MOUSE_BUTTON_RIGHT if parts[0] == "rclick" else MOUSE_BUTTON_WHEEL_DOWN if parts[1] == "down" else MOUSE_BUTTON_WHEEL_UP
					wheel.pressed = true
					get_viewport().push_input(wheel, true)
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
				"hold": send(parts[1], true)
				"release": send(parts[1], false)
				"shot":
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png(out.path_join(parts[1] + ".png"))
	get_tree().quit()

func send(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)

func _input(event: InputEvent) -> void:
	# A real controller that someone is playing with must not steer the test.
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
	elif event.is_pressed() and event.is_action_type():
		print("%d input: %s" % [Time.get_ticks_msec(), event.as_text()])
