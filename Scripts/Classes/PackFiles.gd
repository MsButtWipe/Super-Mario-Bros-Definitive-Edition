class_name PackFiles
extends Object
## Remembers what was read from the resource packs. Every screen asks for the same few
## hundred files each time its theme changes, and reading them again froze the game for seconds.

static var packs := []
static var there := {}
static var places := {}
static var pictures := {}
static var descriptions := {}
static var contents := {}

## Call this when files inside the packs may have changed.
static func forget() -> void:
	there.clear()
	places.clear()
	pictures.clear()
	contents.clear()

## Another choice or order of packs also makes everything be looked up again.
static func check_packs() -> void:
	if packs != Settings.file.visuals.resource_packs:
		packs = Settings.file.visuals.resource_packs.duplicate()
		forget()

static func exists(path: String) -> bool:
	if not there.has(path):
		there[path] = FileAccess.file_exists(path)
	return there[path]

## A picture from the game or from a pack, or null when it can't be read.
static func picture(path: String) -> Texture2D:
	if pictures.has(path):
		return pictures[path]
	var texture: Texture2D = null
	if path.begins_with("res://"):
		texture = load(path)
	else:
		var image := Image.new()
		if image.load(path) == OK:
			texture = ImageTexture.create_from_image(image)
	if texture != null:
		pictures[path] = texture
	return texture

## What a JSON file says. Each caller gets its own copy, because they change it.
static func content(path: String) -> Dictionary:
	if not contents.has(path):
		contents[path] = JSONParser.parse_to_dict(path)
	return contents[path].duplicate(true)

static func same_picture(one: Texture2D, other: Texture2D) -> bool:
	if one is AtlasTexture and other is AtlasTexture:
		return one.atlas == other.atlas and one.region == other.region
	return one == other

## The game's own description of a picture or sound. Characters can be updated while playing,
## so only the ones inside the game are kept.
static func description(path: String) -> JSON:
	if descriptions.has(path):
		return descriptions[path]
	var json: JSON = load(path)
	if json != null and path.begins_with("res://"):
		descriptions[path] = json
	return json
