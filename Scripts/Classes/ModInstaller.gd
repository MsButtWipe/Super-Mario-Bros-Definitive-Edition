class_name ModInstaller
extends RefCounted
## Opens a downloaded mod, works out what is inside, and puts each part in the game's folder for it.

const FOLDERS := ["custom_characters", "resource_packs", "level_packs", "custom_levels", "mods"]
## Everything else in a download is left out.
const FILE_TYPES := ["png", "jpg", "jpeg", "webp", "gif", "json", "mp3", "ogg", "wav", "bgm", "fnt", "ttf", "otf", "lvl", "txt", "md", "ini", "pal"]
const SIZE_LIMIT := 4 * 1024 * 1024 * 1024

var fallback_name := ""
var allow_code := false
## "" or what went wrong.
var error := ""
var total_size := 0
## Prepared folders and files, each as [from, folder, name].
var parts: Array[Array] = []

static func unpacker() -> String:
	match OS.get_name():
		"Windows": return OS.get_environment("SystemRoot").path_join("System32/tar.exe")
		"macOS": return "/usr/bin/tar"
		"Linux": return "/usr/bin/bsdtar"
	return ""

## Phones can only open .zip files.
static func can_open(file: String) -> bool:
	match file.get_extension().to_lower():
		"zip", "lvl", "json": return true
		"7z", "rar": return unpacker() != "" and FileAccess.file_exists(unpacker())
	return false

## A name that is safe to use for a file or folder on every system.
static func safe_name(text: String, fallback := "Mod") -> String:
	var result := ""
	for character in text:
		result += "_" if character.unicode_at(0) < 32 or character in "\\/:*?\"<>|" else character
	result = result.left(80).strip_edges()
	while result.ends_with(".") or result.ends_with(" "):
		result = result.left(-1)
	if result.get_basename().to_upper() in ["CON", "PRN", "AUX", "NUL", "COM1", "LPT1"]:
		result = "_" + result
	return result if result != "" else fallback

static func is_inside(path: String, folder: String) -> bool:
	return folder == "" or path.begins_with(folder + "/")

## Runs beside the game: unpacks everything into a folder of its own.
func prepare(archive: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	if archive.get_extension() in ["lvl", "json"]:
		# A level that isn't packed at all.
		if is_level(archive):
			DirAccess.copy_absolute(archive, target.path_join(safe_name(fallback_name) + ".lvl"))
	elif archive.get_extension() == "zip":
		unpack_zip(archive, target)
	else:
		var output := []
		if OS.execute(unpacker(), ["-xf", ProjectSettings.globalize_path(archive), "-C", ProjectSettings.globalize_path(target)], output, true) != 0:
			error = "archive"
	if error == "":
		sort_out(target)

func unpack_zip(archive: String, target: String) -> void:
	var zip := ZIPReader.new()
	if zip.open(archive) != OK:
		error = "archive"
		return
	var files := zip.get_files()
	# A code mod stays packed, because that is how the game loads it.
	if holds_code(files):
		zip.close()
		if allow_code:
			DirAccess.copy_absolute(archive, target.path_join(safe_name(fallback_name) + ".zip"))
		else:
			error = "code"
		return
	var places := find_places(archive)
	var source := FileAccess.open(archive, FileAccess.READ)
	for i in files.size():
		var path := files[i].replace("\\", "/")
		if path.ends_with("/") or not is_wanted(path):
			continue
		var data := read_place(source, places[i]) if places.size() == files.size() else PackedByteArray()
		if data.is_empty():
			data = zip.read_file(files[i])
		total_size += data.size()
		if total_size > SIZE_LIMIT:
			error = "archive"
			break
		DirAccess.make_dir_recursive_absolute(target.path_join(path).get_base_dir())
		var output := FileAccess.open(target.path_join(path), FileAccess.WRITE)
		if output == null or not output.store_buffer(data):
			error = "space"
			break
	zip.close()

## Where each file starts in a .zip, in order, as [way of packing, packed size, size, checksum, place].
## Godot's own reader searches from the beginning for every file, which takes minutes for a large pack.
static func find_places(archive: String) -> Array[Array]:
	var places: Array[Array] = []
	var source := FileAccess.open(archive, FileAccess.READ)
	if source == null:
		return places
	var ending_size := mini(source.get_length(), 65557)
	source.seek(source.get_length() - ending_size)
	var ending := source.get_buffer(ending_size)
	var end := ending_size - 22
	while end >= 0 and ending.decode_u32(end) != 0x06054b50:
		end -= 1
	if end < 0:
		return places
	source.seek(ending.decode_u32(end + 16))
	var list := source.get_buffer(ending.decode_u32(end + 12))
	var at := 0
	while at + 46 <= list.size() and list.decode_u32(at) == 0x02014b50:
		places.append([list.decode_u16(at + 10), list.decode_u32(at + 20), list.decode_u32(at + 24), list.decode_u32(at + 16), list.decode_u32(at + 42)])
		at += 46 + list.decode_u16(at + 28) + list.decode_u16(at + 30) + list.decode_u16(at + 32)
	return places

## Reads one file, or nothing when it is packed in an unusual way.
static func read_place(source: FileAccess, place: Array) -> PackedByteArray:
	var nothing := PackedByteArray()
	var size: int = place[2]
	if size == 0 or size > 1024 * 1024 * 1024 or place[4] + 30 > source.get_length():
		return nothing
	source.seek(place[4])
	var start := source.get_buffer(30)
	if start.decode_u32(0) != 0x04034b50 or start.decode_u16(6) & 1:
		return nothing
	source.seek(place[4] + 30 + start.decode_u16(26) + start.decode_u16(28))
	if place[1] > source.get_length() - source.get_position():
		return nothing
	var packed := source.get_buffer(place[1])
	if place[0] == 0:
		return packed if packed.size() == size else nothing
	if place[0] != 8:
		return nothing
	# Godot opens .gz data, which is the same thing with a different beginning and end.
	var wrapped := PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255])
	wrapped.append_array(packed)
	var ending := PackedByteArray()
	ending.resize(8)
	ending.encode_u32(0, place[3])
	ending.encode_u32(4, size)
	wrapped.append_array(ending)
	var data := wrapped.decompress(size, FileAccess.COMPRESSION_GZIP)
	return data if data.size() == size else nothing

static func is_level(path: String) -> bool:
	return looks_like_level(JSON.parse_string(FileAccess.get_file_as_string(path)))

static func looks_like_level(level: Variant) -> bool:
	if not level is Dictionary or not level.get("Info") is Dictionary or not level.get("Levels") is Array or level.Levels.is_empty():
		return false
	return level.Levels[0] is Dictionary and str(level.Levels[0].get("Data", "")).split("=").size() > 3

## Whether everything is there that building the level needs.
static func is_whole_level(level: Variant) -> bool:
	if not looks_like_level(level) or level.Levels.size() != 5:
		return false
	for area in level.Levels:
		if not area is Dictionary:
			return false
		if area.is_empty():
			continue
		if not (area.get("Layers") is Array and area.get("Data") is String and area.get("BG") is String) or area.Layers.size() > 5:
			return false
		for layer in area.Layers:
			if not layer is Dictionary:
				return false
			for chunk in layer.values():
				if not (chunk is Dictionary and chunk.get("Tiles") is String and chunk.get("Entities") is String):
					return false
	return true

static func holds_code(files: PackedStringArray) -> bool:
	for file in files:
		if file.begins_with("mods-unpacked/"):
			return true
	return false

## Refuses anything that would end up outside its folder.
static func is_wanted(path: String) -> bool:
	if path.begins_with("/") or path.contains(":"):
		return false
	for part in path.split("/"):
		if part in ["", ".", "..", "__MACOSX"] or part.begins_with(".git") or part != safe_name(part, ""):
			return false
	return path.get_extension().to_lower() in FILE_TYPES + ["zip"]

func list_files(folder: String, inside := "") -> PackedStringArray:
	var found := PackedStringArray()
	var directory := DirAccess.open(folder.path_join(inside))
	if directory == null:
		return found
	directory.include_hidden = true
	for file in directory.get_files():
		if not directory.is_link(file):
			found.append(inside.path_join(file))
	for child in directory.get_directories():
		if not directory.is_link(child):
			found.append_array(list_files(folder, inside.path_join(child)))
	return found

func sort_out(target: String) -> void:
	var files := list_files(target)
	for file in files:
		if not is_wanted(file):
			DirAccess.remove_absolute(target.path_join(file))
			# Take the folders that are empty now along.
			var folder := file.get_base_dir()
			while folder != "" and DirAccess.remove_absolute(target.path_join(folder)) == OK:
				folder = folder.get_base_dir()
	var taken: Array[String] = []
	# Packs come first, because they can have characters and levels of their own.
	for file in files:
		if is_wanted(file) and file.get_file().to_lower() == "pack_info.json" and not is_taken(file, taken):
			var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(target.path_join(file)))
			var is_levels: bool = info.has("levels") or info.has("number_of_worlds") if info is Dictionary \
				else Array(files).any(func(other: String): return other.get_base_dir() == file.get_base_dir() and other.get_extension().to_lower() == "lvl")
			take(target, file.get_base_dir(), "level_packs" if is_levels else "resource_packs", taken)
	for file in files:
		if is_wanted(file) and file.get_file().to_lower() == "characterinfo.json" and not is_taken(file, taken) and not ("/" + file).contains("/Sprites/Players/"):
			take(target, file.get_base_dir(), "custom_characters", taken)
	for file in files:
		if not is_wanted(file) or is_taken(file, taken):
			continue
		match file.get_extension().to_lower():
			"lvl": parts.append([target.path_join(file), "custom_levels", file.get_file()])
			"zip":
				var zip := ZIPReader.new()
				if zip.open(target.path_join(file)) == OK:
					if holds_code(zip.get_files()):
						if not allow_code:
							error = "code"
							return
						parts.append([target.path_join(file), "mods", file.get_file()])
					zip.close()
	if parts.is_empty():
		error = "nothing"

func is_taken(file: String, taken: Array[String]) -> bool:
	return taken.any(func(folder: String): return is_inside(file, folder))

func take(target: String, folder: String, kind: String, taken: Array[String]) -> void:
	taken.append(folder)
	parts.append([target.path_join(folder), kind, safe_name(folder.get_file(), safe_name(fallback_name))])

## Moves everything into place and returns where it went. Never replaces what is already there.
func finish() -> Array[String]:
	var paths: Array[String] = []
	for part in parts:
		var home: String = Global.config_path.path_join(part[1])
		DirAccess.make_dir_recursive_absolute(home)
		var ending := "." + str(part[2]).get_extension() if part[1] in ["custom_levels", "mods"] else ""
		var plain := str(part[2]).trim_suffix(ending)
		var place := plain + ending
		var number := 2
		while DirAccess.dir_exists_absolute(home.path_join(place)) or FileAccess.file_exists(home.path_join(place)):
			place = "%s (%d)%s" % [plain, number, ending]
			number += 1
		if DirAccess.rename_absolute(part[0], home.path_join(place)) == OK:
			paths.append(str(part[1]).path_join(place))
		else:
			error = "space"
	return paths
