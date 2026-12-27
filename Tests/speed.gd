extends "res://Tests/custom_levels.gd"
## How long the game thinks about a frame, and what happens in it. The second part shows whether a change that
## should only be faster also changed something: the same frames have to give the same places.
## --part=<name of a scenario> [--frames=900] [--trace=<file>]

const FAST := ["move_right_0", "run_0"]

var frames := 900
var trace := PackedStringArray()

func run(part: String) -> void:
	var file := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="): frames = int(arg.trim_prefix("--frames="))
		if arg.begins_with("--trace="): file = arg.trim_prefix("--trace=")
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var root := get_tree().root.get_viewport_rid()
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	RenderingServer.viewport_set_measure_render_time(root, true)
	seed(1)
	var words := part.split(":")
	match words[0]:
		"title": await go("res://Scenes/Levels/TitleScreen.tscn")
		"chamber":
			Global.set_game("MARI0")
			load("res://Scripts/Parts/PortalChamber.gd").open_chamber(int(words[1]))
		"race":
			Global.race.set_option("choice", 0)
			Global.race.set_option("level", words[1])
			Global.race.set_option("bots", 7)
			await go("res://Scenes/Levels/TitleScreen.tscn")
			Global.race.begin()
		"35":
			await go("res://Scenes/Levels/TitleScreen.tscn")
			Global.set_game("SMB35")
			Settings.file.game["battle_previews"] = int(words[1])
			Global.battle.begin()
		_:
			Global.set_game(words[0])
			Global.current_game_mode = Global.GameMode.CAMPAIGN
			Global.world_num = int(words[1])
			Global.level_num = int(words[2])
			Global.reset_values()
			var count := int(words[3]) if words.size() > 3 else 1
			if count > 1:
				var held: Array[String] = ["keys", "keys2", "pad0", "pad1", "pad2", "pad3", "pad4", "pad5"]
				Settings.file.gameplay.split_screen = int(words[4]) if words.size() > 4 else 0
				LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, held.slice(0, count))
			await go(OnlinePlay.level_path(words[0], Global.world_num, Global.level_num))
	await get_tree().process_frame
	var began := Time.get_ticks_msec()
	while (Global.transitioning_scene or (words[0] != "title" and get_tree().get_nodes_in_group("Players").is_empty())) and Time.get_ticks_msec() - began < 20000:
		await get_tree().process_frame
	for i in 30:
		await get_tree().physics_frame
	seed(1)
	Settings.file.video.vsync = 0
	var subs := {}
	for sub in get_tree().root.find_children("*", "SubViewport", true, false):
		RenderingServer.viewport_set_measure_render_time(sub.get_viewport_rid(), true)
		subs[sub] = [0.0, 0.0]
	# The settings may have turned it on again.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var takes := []
	var drawn := [0.0, 0.0, 0]
	var last := Time.get_ticks_usec()
	for i in frames:
		steer(i)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		takes.append(now - last)
		drawn[0] += RenderingServer.get_frame_setup_time_cpu() + RenderingServer.viewport_get_measured_render_time_cpu(root)
		drawn[1] += RenderingServer.viewport_get_measured_render_time_gpu(root)
		for sub in subs:
			if is_instance_valid(sub):
				subs[sub][0] += RenderingServer.viewport_get_measured_render_time_cpu(sub.get_viewport_rid())
				subs[sub][1] += RenderingServer.viewport_get_measured_render_time_gpu(sub.get_viewport_rid())
		drawn[2] = maxi(drawn[2], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if i % 10 == 0:
			remember(i)
		last = Time.get_ticks_usec()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			await RenderingServer.frame_post_draw
			get_tree().root.get_texture().get_image().save_png(arg.trim_prefix("--shot="))
			print("SHOT ", arg)
	for action in FAST + ["jump_0"]:
		Input.action_release(action)
	var order := takes.duplicate()
	order.sort()
	var sum := 0
	for take in takes:
		sum += take
	print("SPEED %-14s average %.2f ms, usual %.2f, slow ones %.2f, slowest %.2f | nodes %d, in %s" % [part, sum / 1000.0 / frames, order[frames / 2] / 1000.0, order[frames * 99 / 100] / 1000.0, order[-1] / 1000.0, get_tree().get_node_count(), scene().scene_file_path.get_file() if scene() else "?"])
	if DisplayServer.get_name() != "headless":
		print("PICTURE %-14s processor %.2f ms, graphics card %.2f ms, at most %d draw calls" % [part, drawn[0] / frames, drawn[1] / frames, drawn[2]])
		for sub in subs:
			if is_instance_valid(sub) and subs[sub][0] + subs[sub][1] > 0.02 * frames:
				print("PART %s %s processor %.2f ms, graphics card %.2f ms" % [str(sub.get_path()).right(70), sub.size, subs[sub][0] / frames, subs[sub][1] / frames])
	if file != "":
		var out := FileAccess.open(file, FileAccess.WRITE)
		out.store_string("\n".join(trace))
		out.close()

## Runs, and jumps again and again. Nothing hurts, so that everyone gets far.
func steer(i: int) -> void:
	for guy in get_tree().get_nodes_in_group("Players"):
		if guy is Player and not guy.is_dead:
			guy.is_invincible = true
	if Global.in_title_screen:
		return
	for action in FAST:
		Input.action_press(action)
	if i % 45 == 0: Input.action_press("jump_0")
	if i % 45 == 25: Input.action_release("jump_0")

func remember(i: int) -> void:
	var line := "%d %s score %d coins %d " % [i, scene().scene_file_path.get_file() if scene() else "?", Global.score, Global.coins]
	for group in ["Players", "Enemies", "Items"]:
		for body in get_tree().get_nodes_in_group(group):
			if body is Node2D:
				line += " %s(%.2f,%.2f)" % [group[0], body.global_position.x, body.global_position.y]
	trace.append(line)
