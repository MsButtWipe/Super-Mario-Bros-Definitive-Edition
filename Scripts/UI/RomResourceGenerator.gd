class_name ResourceGenerator
extends AssetRipper

@onready var progress_bar: ProgressBar = %ProgressBar
@onready var error: Label = %Error

static var updating := false

const TILE := Vector2i(8, 8)
const RGBA := Image.FORMAT_RGBA8
## How long to go on before the bar on the screen moves again.
const STEP_TIME := 80_000

## What was already read or put together, because the same tiles and colours come back in many pictures.
var palette_files := {}
var tile_pictures := {}
var green_tile := PackedByteArray()

func _ready() -> void:
	Global.get_node("GameHUD").hide()
	if updating: $MarginContainer/ProgressBar/Label.text = "UPDATING ASSETS..."
	rom = FileAccess.get_file_as_bytes(Global.rom_path)
	# Without the whole ROM every picture would be wrong, and it would stay that way.
	if not ROMVerifier.is_valid_copy(rom):
		error.show()
		return
	prg_rom_size = rom[4] * 16384
	chr_rom = rom.slice(16 + prg_rom_size)
	await get_tree().create_timer(0.1, false).timeout
	generate_resource_pack()

func _exit_tree() -> void:
	Global.get_node("GameHUD").show()



func done() -> void:
	PackFiles.forget()
	ResourceGetter.cache.clear()
	if not Settings.file.visuals.resource_packs.has(Global.ROM_PACK_NAME):
		Settings.file.visuals.resource_packs.insert(0, Global.ROM_PACK_NAME)
		
	# This screen can be done before it has fully appeared.
	while Global.transitioning_scene:
		await get_tree().process_frame
	Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")

func generate_resource_pack() -> void:
	DirAccess.make_dir_recursive_absolute(Global.ROM_ASSETS_PATH)
	
	var pack_json: String = FileAccess.get_file_as_string("res://Resources/AssetRipper/ResourcePack/pack_info.json")
	var pack_dict: Dictionary = JSON.parse_string(pack_json)
	pack_dict.set("version", Global.ROM_ASSETS_VERSION)
	pack_dict.set("rom_checked", true)
	
	var list_json: String = FileAccess.get_file_as_string(SPRITE_LIST_PATH)
	var list_dict: Dictionary = JSON.parse_string(list_json)
	
	var sprite_list: Array = list_dict.get("sprites", [])
	progress_bar.max_value = sprite_list.size()
	
	var sprites_handled: int = 0
	var next_frame := Time.get_ticks_usec() + STEP_TIME
	for sprite_path in sprite_list:
		var json_path: String = png_path_to_json(sprite_path)
		var sprite_image: Image
		if sprite_path.begins_with("res://"):
			sprite_image = load(sprite_path).get_image()
		else:
			sprite_image = Image.load_from_file(sprite_path)
		sprite_image.convert(Image.FORMAT_RGBA8)
		if FileAccess.file_exists(json_path):
			var json_string: String = FileAccess.get_file_as_string(json_path)
			var json_dict: Dictionary = JSON.parse_string(json_string)
			
			paste_sprite(sprite_image, json_dict)
			
			var destination_path: String = get_destination_path(sprite_path)
			if not DirAccess.dir_exists_absolute(destination_path.get_base_dir()):
				DirAccess.make_dir_recursive_absolute(destination_path.get_base_dir())
			sprite_image.save_png(destination_path)
		
			sprites_handled += 1 
			progress_bar.value = sprites_handled
			if Time.get_ticks_usec() > next_frame:
				await get_tree().process_frame
				next_frame = Time.get_ticks_usec() + STEP_TIME
	
	if sprites_handled < sprite_list.size():
		error.show()
		## uncomment this once the initial jsons are fully setup so that the game won't
		## boot if the resource pack loading is borked
		OS.move_to_trash(Global.ROM_ASSETS_PATH)
	else:
		# Written last, so an interrupted extraction is started again on the next launch.
		var pack_file := FileAccess.open(Global.ROM_ASSETS_PATH + "/pack_info.json", FileAccess.WRITE)
		pack_file.store_line(JSON.stringify(pack_dict))
		pack_file.close()
		done()

func paste_sprite(sprite_image: Image, json_dict: Dictionary):
	var columns: int = str_to_var(json_dict.get("columns", "4"))
	var sheet_size: Vector2i = str_to_var(json_dict.get("sheet_size", "Vector2i(16, 16)"))
	var palette_base: String = json_dict.get("palette_base", "Tile")
	
	var palette_var: Variant = str_to_var(json_dict.get("palettes", "{}"))
	var palette_lists: Dictionary
	if typeof(palette_var) == TYPE_ARRAY:
		palette_lists[palette_base] = palette_var
	elif typeof(palette_var) == TYPE_DICTIONARY:
		palette_lists = palette_var
	
	var tile_list: Dictionary = str_to_var(json_dict.get("tiles", "{}"))
	var img_size: Vector2i = sprite_image.get_size()
	
	for palette_name in palette_lists.keys():
		var cur_column: int = 0
		var offset := Vector2.ZERO
		
		if not palette_files.has(palette_name):
			var pal_json: String = FileAccess.get_file_as_string(
				PALETTES_FOLDER % [DEFAULT_PALETTE_GROUP, palette_name])
			palette_files[palette_name] = JSON.parse_string(pal_json).palettes
		var pal_dict: Dictionary = palette_files[palette_name]
		
		for palette_id: String in palette_lists[palette_name]:
			var palette: Array = pal_dict.get(palette_id, PREVIEW_PALETTE)
			
			for tile_pos: Vector2 in tile_list:
				var tile_dict: Dictionary = tile_list[tile_pos]
				var tile_palette: String = tile_dict.get("palette", palette_base)
				if tile_palette == palette_name:
					var destination: Vector2 = tile_pos + offset
					if destination.x < img_size.x and destination.y < img_size.y:
						fill_tile(
							sprite_image,
							tile_dict.get("index", 0), 
							destination,
							palette,
							tile_dict.get("flip_h", false),
							tile_dict.get("flip_v", false)
						)
			
			cur_column += 1
			if cur_column >= columns:
				cur_column = 0
				offset.x = 0
				offset.y += sheet_size.y
			else:
				offset.x += sheet_size.x

func get_destination_path(sprite_path: String) -> String:
	return sprite_path.replace("res://Assets/", Global.ROM_ASSETS_PATH + "/")

## Draws a tile where the picture is still green. Whole tiles at a time, as drawing each dot took most of a minute in browsers.
func fill_tile(image: Image, index: int, pos: Vector2i, palette: PackedColorArray, flip_h: bool, flip_v: bool) -> void:
	var tile := tile_picture(index, palette, flip_h, flip_v)
	var place := Rect2i(pos, TILE).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if not place.has_area():
		return
	if green_tile.is_empty():
		var green := Image.create_empty(TILE.x, TILE.y, false, RGBA)
		green.fill(Color.GREEN)
		green_tile = green.get_data()
	var before := image.get_region(place).get_data()
	if before == green_tile:
		image.blit_rect(tile, Rect2i(Vector2i.ZERO, TILE), pos)
		return
	var dots := tile.get_region(Rect2i(place.position - pos, place.size)).get_data()
	var green_dot := green_tile.decode_u32(0)
	for at in range(0, before.size(), 4):
		if before.decode_u32(at) == green_dot:
			before.encode_u32(at, dots.decode_u32(at))
	image.blit_rect(Image.create_from_data(place.size.x, place.size.y, false, RGBA, before), Rect2i(Vector2i.ZERO, place.size), place.position)

func tile_picture(index: int, palette: PackedColorArray, flip_h: bool, flip_v: bool) -> Image:
	var key := [index, palette, flip_h, flip_v]
	if not tile_pictures.has(key):
		var colours := Image.create_empty(4, 1, false, RGBA)
		for i in 4:
			colours.set_pixel(i, 0, palette[i])
		var colour_data := colours.get_data()
		var dots := PackedByteArray()
		dots.resize(TILE.x * TILE.y * 4)
		for y in TILE.y:
			var low: int = chr_rom[16 * index + y]
			var high: int = chr_rom[16 * index + y + 8]
			for x in TILE.x:
				var colour := (low >> (7 - x)) & 1 | ((high >> (7 - x)) & 1) << 1
				dots.encode_u32((y * TILE.x + x) * 4, colour_data.decode_u32(colour * 4))
		var tile := Image.create_from_data(TILE.x, TILE.y, false, RGBA, dots)
		if flip_h:
			tile.flip_x()
		if flip_v:
			tile.flip_y()
		tile_pictures[key] = tile
	return tile_pictures[key]
