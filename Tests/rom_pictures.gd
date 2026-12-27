extends Node
## The quick way of making the pictures from a ROM against the plain way, dot by dot, with made-up tiles instead of a ROM.
## godot --headless --path . res://Tests/rom_pictures.tscn -- --part=1 (to 4, each with a quarter of the pictures)

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

class Plain extends ResourceGenerator:
	func fill_tile(image: Image, index: int, pos: Vector2i, palette: PackedColorArray, flip_h: bool, flip_v: bool) -> void:
		for y in 8:
			for x in 8:
				var at := pos + Vector2i(x, y)
				if at.x >= image.get_width() or at.y >= image.get_height():
					continue
				var from_x := 7 - x if flip_h else x
				var from_y := 7 - y if flip_v else y
				var low := (chr_rom[16 * index + from_y] >> (7 - from_x)) & 1
				var high := (chr_rom[16 * index + from_y + 8] >> (7 - from_x)) & 1
				if image.get_pixelv(at) == Color.GREEN:
					image.set_pixelv(at, palette[low + 2 * high])

func _ready() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1985
	var tiles := PackedByteArray()
	for i in 8192:
		tiles.append(random.randi() & 255)
	var quick := ResourceGenerator.new()
	var plain := Plain.new()
	quick.chr_rom = tiles
	plain.chr_rom = tiles
	var sprites: Array = JSON.parse_string(FileAccess.get_file_as_string(AssetRipper.SPRITE_LIST_PATH)).sprites
	var part := 1
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = int(argument.trim_prefix("--part="))
	sprites = range(part - 1, sprites.size(), 4).map(func(i): return sprites[i])
	var took := [0, 0]
	var wrong := []
	for path: String in sprites:
		var said: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(quick.png_path_to_json(path)))
		var results := []
		for i in 2:
			var image: Image = load(path).get_image()
			image.convert(Image.FORMAT_RGBA8)
			var start := Time.get_ticks_usec()
			[quick, plain][i].paste_sprite(image, said)
			took[i] += Time.get_ticks_usec() - start
			results.append(image.get_data())
		if results[0] != results[1]:
			wrong.append(path)
	check("all %d pictures are the same" % sprites.size(), wrong.is_empty() and sprites.size() > 30)
	if not wrong.is_empty():
		print(wrong)
	print("TOOK quick %d ms, dot by dot %d ms" % [took[0] / 1000, took[1] / 1000])
	quick.free()
	plain.free()
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)
