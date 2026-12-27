extends RefCounted
## The player profiles on this device. Each has a folder with its own saves, settings, mods and sign-in.
## The first one lies where everything was before there were profiles, so nothing had to be moved.
## The mod loader needs this before the game itself starts, so nothing here may use the rest of the game.

const LIST := "profiles.json"
const FOLDER := "profiles"
const FIRST := "1"
const LIMIT := 6

## {active, names}. A folder that isn't on the list still counts, so that a damaged list never hides a profile.
static func read(home: String) -> Dictionary:
	var path := home.path_join(LIST)
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var known: Dictionary = found if found is Dictionary else {}
	var given: Dictionary = known.names if known.get("names") is Dictionary else {}
	var numbers: Array[int] = [1]
	for folder_name in DirAccess.get_directories_at(home.path_join(FOLDER)) if DirAccess.dir_exists_absolute(home.path_join(FOLDER)) else PackedStringArray():
		if folder_name.is_valid_int() and str(int(folder_name)) == folder_name and int(folder_name) > 1:
			numbers.append(int(folder_name))
	numbers.sort()
	var names := {}
	for number in numbers:
		names[str(number)] = str(given.get(str(number), ""))
	var active := str(known.get("active", FIRST))
	return {"active": active if names.has(active) else FIRST, "names": names}

static func write(home: String, list: Dictionary) -> bool:
	var file := FileAccess.open(home.path_join(LIST), FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(list, "\t"))

static func active(home: String) -> String:
	return str(read(home).active)

static func folder(home: String, id: String) -> String:
	return home if id == FIRST else home.path_join(FOLDER).path_join(id)

static func active_folder(home: String) -> String:
	return folder(home, active(home))

static func choose(home: String, id: String) -> bool:
	var list := read(home)
	if not list.names.has(id):
		return false
	list.active = id
	return write(home, list)

## Makes an empty profile and returns which one it is, or "".
static func add(home: String, title: String) -> String:
	var list := read(home)
	var id := str(int(list.names.keys().back()) + 1)
	if DirAccess.make_dir_recursive_absolute(folder(home, id)) != OK:
		return ""
	list.names[id] = title
	return id if write(home, list) else ""

static func rename(home: String, id: String, title: String) -> void:
	var list := read(home)
	list.names[id] = title
	write(home, list)
