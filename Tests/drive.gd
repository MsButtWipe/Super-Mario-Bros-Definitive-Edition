extends Node
## Drives the real game for screenshots. Example:
## godot --path . res://Tests/drive.tscn -- out=C:/shots scene=res://Scenes/Levels/TitleScreen.tscn wait:2 press:ui_accept shot:menu

func _ready() -> void:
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
