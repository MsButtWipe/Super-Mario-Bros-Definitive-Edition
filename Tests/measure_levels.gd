extends "res://Tests/custom_levels.gd"
## Not a test: writes down what every level looks like, cell by cell, for Tools/level_maps.py. That one makes
## Resources/LevelMaps.json from it, which the small previews and the computer racers use.
## godot --headless --path . res://Tests/measure_levels.tscn -- --online-here --part=1 --of=4 --out=folder [--only=SMB1/World1]

const CELL := 16.0

func option(name: String, otherwise: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.get_slice("=", 1)
	return otherwise

func all_scenes(folder: String) -> Array[String]:
	var found: Array[String] = []
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(all_scenes(folder.path_join(sub)))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".tscn"):
			found.append(folder.path_join(file))
	return found

func run(part: String) -> void:
	var out := option("out", "")
	var scenes: Array[String] = []
	for campaign in ["SMB1", "SMBLL", "SMBS", "SMBANN"]:
		scenes.append_array(all_scenes("res://Scenes/Levels/" + campaign))
	scenes = scenes.filter(func(path): return path.contains("/World") or path.contains("/YouV") or path.contains("/CoinHeavens") or path.ends_with("Exit.tscn"))
	scenes.append_array(["res://Scenes/Levels/UndergroundExit.tscn", "res://Scenes/Levels/UnderwaterExit.tscn"])
	scenes = scenes.filter(func(path): return path.contains(option("only", "/")))
	Settings.file.video.size = 0
	for i in scenes.size():
		if i % int(option("of", "1")) == int(part) - 1:
			await measure(scenes[i], out)

func measure(path: String, out: String) -> void:
	Global.current_campaign = path.trim_prefix("res://Scenes/Levels/").get_slice("/", 0)
	Global.current_game_mode = Global.GameMode.NONE
	Global.player_power_states = "0"
	Global.world_num = maxi(1, int(path.get_base_dir().get_file()))
	LevelPersistance.reset_states()
	Level.first_load = true
	Level.can_set_time = true
	PipeArea.exiting_pipe_id = -1
	Checkpoint.passed_checkpoints.clear()
	await go(path)
	var level := scene()
	if not level is Level:
		print("SKIPPED ", path)
		return
	await get_tree().physics_frame
	var player: Node2D = get_tree().get_first_node_in_group("Players")
	var data := {"path": path, "theme": level.theme, "time": level.theme_time, "auto": level.auto_set_theme, "top": level.vertical_height, "right": Player.camera_right_limit,
		"start": spot(player) if player != null else null, "cells": {}, "nodes": [], "pipes": [], "water": []}
	var left := -256.0
	var right := float(Player.camera_right_limit)
	for node in level.find_children("*", "", true, false):
		if node is TileMapLayer:
			var used: Rect2i = node.get_used_rect()
			if right > 90000 and used.size.x > 0:
				right = maxf(right if right < 90000 else 0.0, node.to_global(node.map_to_local(used.end)).x)
			for cell in node.get_used_cells():
				var source: TileSetSource = node.tile_set.get_source(node.get_cell_source_id(cell))
				if source is TileSetAtlasSource and source.texture != null:
					var at: Vector2 = node.to_global(node.map_to_local(cell))
					var tile: TileData = node.get_cell_tile_data(cell)
					var solid := false
					for layer in node.tile_set.get_physics_layers_count():
						solid = solid or tile.get_collision_polygons_count(layer) > 0
					# The texture is swapped with the look, but its name stays in the source.
					note(data, at, ["s" if solid and node.collision_enabled else "d", source.resource_name if source.resource_name != "" else source.texture.resource_path.get_file(), node.get_cell_atlas_coords(cell).x, node.get_cell_atlas_coords(cell).y, int(node.is_visible_in_tree())])
		elif node is PipeArea:
			var target := ""
			if node.target_level != "":
				target = node.target_level if node.target_level.begins_with("res") else ResourceUID.get_id_path(ResourceUID.text_to_id(node.target_level))
			data.pipes.append({"at": spot(node), "way": node.enter_direction, "id": node.pipe_id, "out": node.exit_only, "to": target})
		elif node is WaterArea:
			var shape: CollisionShape2D = node.get_node("CollisionShape2D")
			data.water.append([spot(node), str(shape.shape.get_rect() if shape.shape else ""), not shape.disabled])
		elif node is Path2D and path.contains("Boo"):
			data["path_points"] = Array(node.curve.get_baked_points()).map(func(point): return [node.to_global(point).x, node.to_global(point).y])
		elif node is Node2D and node.scene_file_path != "" and not node.scene_file_path.contains("LevelBG"):
			data.nodes.append([node.scene_file_path.get_file().get_basename(), spot(node), str(node.scale), int(node.is_visible_in_tree())])
	# What really can be stood on, whatever it is made of.
	var space: PhysicsDirectSpaceState2D = get_viewport().world_2d.direct_space_state
	var look := PhysicsPointQueryParameters2D.new()
	look.collision_mask = 0b110
	data["solid"] = {}
	for column in range(floori(left / CELL), ceili(right / CELL) + 14):
		var rows := ""
		for row in range(floori(level.vertical_height / CELL), 2):
			look.position = Vector2(column * CELL + 8, row * CELL + 8)
			rows += "#" if not space.intersect_point(look, 1).is_empty() else "."
		data.solid[str(column)] = rows
	var file := FileAccess.open(out.path_join(path.trim_prefix("res://Scenes/Levels/").replace("/", "_").get_basename() + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	print("MEASURED ", path)

func spot(node: Node2D) -> Array:
	return [node.global_position.x, node.global_position.y]

func note(data: Dictionary, at: Vector2, what: Array) -> void:
	var key := "%d,%d" % [floori(at.x / CELL), floori(at.y / CELL)]
	if not data.cells.has(key):
		data.cells[key] = []
	data.cells[key].append(what)
