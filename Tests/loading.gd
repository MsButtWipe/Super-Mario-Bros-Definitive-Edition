extends Node
## Times each part of opening a scene. godot --path . res://Tests/loading.tscn -- <scene> <scene> ...

func _ready() -> void:
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	for path in OS.get_cmdline_user_args():
		if not path.begins_with("res://"):
			continue
		for round in int(OS.get_environment("ROUNDS") if OS.has_environment("ROUNDS") else "2"):
			var start := Time.get_ticks_usec()
			var packed: PackedScene = ResourceLoader.load(path)
			var loaded := Time.get_ticks_usec()
			var node := packed.instantiate()
			var made := Time.get_ticks_usec()
			get_tree().root.add_child(node)
			get_tree().current_scene = node
			var entered := Time.get_ticks_usec()
			await get_tree().process_frame
			await get_tree().process_frame
			print("LOADING %s round %d: load %d ms, make %d ms, enter %d ms, first frames %d ms" % [path.get_file(), round + 1, (loaded - start) / 1000, (made - loaded) / 1000, (entered - made) / 1000, (Time.get_ticks_usec() - entered) / 1000])
			node.queue_free()
			packed = null
			await get_tree().process_frame
			await get_tree().process_frame
	get_tree().quit()
