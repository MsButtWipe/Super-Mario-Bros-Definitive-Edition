extends RefCounted
## A small picture of every level, and a way through it. The previews of Super Mario Bros. 35 and the computer
## racers use them. They are in Resources/LevelMaps.txt: {maps: {scene: {k: tiles, c: first column, r: first row,
## m: rows of letters, t: theme, n: night, a: theme of the world}}, routes: {level: [[scene, [x, y, seconds, arc, ..]], ..]}}.
## A scene is written as "SMB1/World1/1-1".

const FILE := "res://Resources/LevelMaps.txt"
const FOLDER := "res://Scenes/Levels/"
const CELL := 16
## How many pixels of the picture each block of the level gets.
const SMALL := 4
const PARTS := {
	"T": "res://Assets/Sprites/Tilesets/Terrain/TerrainTiles.json",
	"L": "res://Assets/Sprites/Tilesets/Liquid.json",
	"B": "res://Assets/Sprites/Tilesets/Terrain/BrickBlock.json",
	"Q": "res://Assets/Sprites/Blocks/QuestionBlock.json",
	"C": "res://Assets/Sprites/Items/Coin.json",
	"F": "res://Assets/Sprites/Tilesets/FlagPole.json",
}
const SKY := "res://Assets/Sprites/Backgrounds/Skies/Sky.json"
## Lifts and bridges.
const BOARD := Color("f8a048")

## How someone moves to a point of a route: walking, swimming or a curve, up or down a shaft, or out of nowhere.
const WALK := 0
const SWIM := -1
const RISE := -2
const FALL := -3
const APPEAR := -4

static var all := {}
static var pictures := {}
static var made_with := 0

static func data() -> Dictionary:
	if all.is_empty():
		var packed := Marshalls.base64_to_raw(FileAccess.get_file_as_string(FILE).strip_edges())
		all = JSON.parse_string(packed.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	return all

static func name_of(path: String) -> String:
	return path.trim_prefix(FOLDER).trim_suffix(".tscn")

static var all_names := []
static var checked_in := -1

## All of them in the same order everywhere, so that a number is enough to say which one.
static func names() -> Array:
	if all_names.is_empty():
		all_names = data().maps.keys()
		all_names.sort()
	return all_names

static func has_map(scene: String) -> bool:
	return data().maps.has(scene)

## The picture of a whole level, with SMALL pixels for each block. The place in the level of its upper left corner is at corner_of.
static func picture_of(scene: String) -> ImageTexture:
	# Asked for everyone in every frame, but once in each is enough.
	if checked_in != Engine.get_process_frames():
		checked_in = Engine.get_process_frames()
		var looks := hash([Settings.file.visuals.resource_packs, ResourceSetterNew.pack_configs])
		if looks != made_with:
			made_with = looks
			pictures.clear()
	if not pictures.has(scene):
		pictures[scene] = make_picture(scene) if has_map(scene) else null
	return pictures[scene]

static func corner_of(scene: String) -> Vector2:
	var map: Dictionary = data().maps[scene]
	return Vector2(map.c, map.r) * CELL

static func make_picture(scene: String) -> ImageTexture:
	var map: Dictionary = data().maps[scene]
	var campaign := scene.get_slice("/", 0) if scene.contains("/") else "SMB1"
	var look := {"Theme": map.t, "Time": "Night" if map.n else "Day", "Campaign": campaign, "World": 1, "RaceBoo": 0}
	if map.a and scene.contains("/World"):
		var world := int(scene.get_slice("/World", 1))
		look.World = world
		look.Theme = Level.WORLD_THEMES[campaign].get(world, map.t)
		look.Time = "Night" if world > 4 and world < 9 or campaign == "SMBANN" else "Day"
	var rows: Array = map.m
	var image := Image.create_empty(rows[0].length() * SMALL, rows.size() * SMALL, false, Image.FORMAT_RGBA8)
	var sky := part_of(SKY, look)
	image.fill(sky.get_pixel(0, 0) if sky != null else Color("7888ff"))
	var parts := {}
	var tiles: Array[Image] = []
	for tile: String in map.k:
		var kind := tile.left(1)
		var small := Image.create_empty(SMALL, SMALL, false, Image.FORMAT_RGBA8)
		if kind == "D":
			small.fill_rect(Rect2i(0, 0, SMALL, SMALL / 2), BOARD)
		elif PARTS.has(kind):
			if not parts.has(kind):
				parts[kind] = part_of(PARTS[kind], look)
			var at := Vector2i(int(tile.substr(1).get_slice(",", 0)), int(tile.get_slice(",", 1))) if tile.length() > 1 else Vector2i(0, 3 if kind == "F" else 0)
			var from := Rect2i(at * CELL, Vector2i(CELL, CELL))
			if parts[kind] != null and Rect2i(Vector2i.ZERO, parts[kind].get_size()).encloses(from):
				small = parts[kind].get_region(from)
				small.resize(SMALL, SMALL, Image.INTERPOLATE_LANCZOS if kind != "F" else Image.INTERPOLATE_NEAREST)
		tiles.append(small)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var index := row.unicode_at(x) - 48
			if index >= 0 and index < tiles.size():
				image.blend_rect(tiles[index], Rect2i(0, 0, SMALL, SMALL), Vector2i(x, y) * SMALL)
	return ImageTexture.create_from_image(image)

## One of the pictures that levels are made of, as the chosen resource packs show it with this theme.
static func part_of(path: String, look: Dictionary) -> Image:
	var kept := [Global.theme_override, Global.time_override]
	Global.theme_override = ""
	Global.time_override = ""
	var setter := ResourceSetterNew.new()
	setter.use_cache = false
	setter.mode = ResourceSetterNew.ResourceMode.TEXTURE
	setter.force_properties = look
	var texture: Texture2D = setter.get_resource(load(path))
	setter.free()
	Global.theme_override = kept[0]
	Global.time_override = kept[1]
	if texture == null:
		return null
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image

# --- The way through a level ---

static func has_route(level: String) -> bool:
	return data().routes.has(level)

static var routes := {}

## {time, parts: [{scene, begins, points: [{at, begins, takes, how}]}]}
static func route_of(level: String) -> Dictionary:
	if routes.has(level):
		return routes[level]
	var route := {"time": 0.0, "parts": []}
	for part: Array in data().routes.get(level, []):
		var numbers: Array = part[1]
		var points: Array[Dictionary] = []
		var begins: float = route.time
		for i in range(0, numbers.size(), 4):
			points.append({"at": Vector2(numbers[i], numbers[i + 1]), "begins": route.time, "takes": float(numbers[i + 2]), "how": int(numbers[i + 3])})
			route.time += float(numbers[i + 2])
		route.parts.append({"scene": part[0], "begins": begins, "points": points})
	routes[level] = route
	return route

## Where someone is after so many seconds: {part, scene, at, way, how, shown}.
static func place_on(route: Dictionary, seconds: float) -> Dictionary:
	var number := 0
	while number < route.parts.size() - 1 and route.parts[number + 1].begins <= seconds:
		number += 1
	var part: Dictionary = route.parts[number]
	var points: Array[Dictionary] = part.points
	var low := 0
	var high := points.size() - 1
	while low < high:
		var middle := (low + high + 1) / 2
		if points[middle].begins <= seconds:
			low = middle
		else:
			high = middle - 1
	var to := points[low]
	var from := points[maxi(low - 1, 0)]
	var share := clampf((seconds - to.begins) / maxf(to.takes, 0.01), 0.0, 1.0)
	var at: Vector2 = from.at.lerp(to.at, share)
	match to.how:
		RISE: at.y = lerpf(from.at.y, to.at.y, 1.0 - (1.0 - share) * (1.0 - share))
		FALL: at.y = lerpf(from.at.y, to.at.y, share * share)
		APPEAR: at = from.at if share < 0.5 else to.at
		_:
			if to.how > 0:
				at.y = curve(from.at.y, to.at.y, to.how, share)
	return {"part": number, "scene": part.scene, "at": at, "way": signf(to.at.x - from.at.x), "how": to.how, "share": share, "shown": to.how != APPEAR or share < 0.1 or share > 0.9}

## A jump that goes so many pixels higher than where it starts.
static func curve(from: float, to: float, height: float, share: float) -> float:
	var rise := from - to
	height = maxf(height, rise + 1.0)
	var up := sqrt(height)
	var down := sqrt(maxf(height - rise, 0.0))
	var t := share * (up + down) - up
	return from - (height - t * t)
