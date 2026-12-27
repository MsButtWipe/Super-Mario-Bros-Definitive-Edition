class_name CloudSaves
extends RefCounted
## What a profile keeps in its account. The choice travels with the account, so every device follows the same one,
## and what isn't chosen stays on each device as it is.

const CHOICES := {"progress": true, "achievements": true, "recordings": true, "mods": true, "settings": false}
const CHOICES_FILE := "cloud.sav"
const SETTINGS_FILE := "settings.sav"
## These say nothing about how far someone got, so two different ones never need a decision.
const MINOR := [CHOICES_FILE, SETTINGS_FILE]
## These lie beside the save slots. Everything else is inside of one.
const OF_PROFILE := [CHOICES_FILE, SETTINGS_FILE, "mods.sav"]
## Settings that belong to one device: its screen, where it left off, and the resource packs that are on it.
const OF_DEVICE := {
	"video": ["mode", "size", "multiplier", "vsync", "scaling", "window_size", "frame_limit", "hide_bars"],
	"game": ["save_slot", "campaign"],
	"visuals": ["resource_packs"],
}

static func kind_of(path: String) -> String:
	if path.begins_with("slot_"):
		path = path.get_slice("/", 1) if path.count("/") == 1 else path.substr(path.find("/") + 1)
	if path.begins_with("marathon_recordings/"):
		return "recordings"
	return {"achievements.sav": "achievements", "mods.sav": "mods", SETTINGS_FILE: "settings", CHOICES_FILE: ""}.get(path, "progress")

static func is_kept(path: String, choices: Dictionary) -> bool:
	return choices.get(kind_of(path), true)

static func read_choices(text: String) -> Dictionary:
	var choices := CHOICES.duplicate()
	var read: Variant = JSON.parse_string(text) if text != "" else null
	if read is Dictionary:
		for kind in choices:
			if read.get(kind) is bool:
				choices[kind] = read[kind]
	return choices

static func choices() -> Dictionary:
	return read_choices(read_file(CHOICES_FILE))

static func choose(kind: String, on: bool) -> void:
	var chosen := choices()
	chosen[kind] = on
	JSONParser.save_to_file(JSON.stringify(chosen), SaveManager.saves_path(CHOICES_FILE))
	write_settings()
	SaveManager.progress_saved.emit()

static func read_file(path: String) -> String:
	path = SaveManager.saves_path(path)
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

## Which files differ from what was synced last, leaving out what isn't kept.
static func changed_files(files: Dictionary, synced: Dictionary, kept: Callable) -> Array:
	var changed := []
	for path: String in files:
		if kept.call(path) and files[path].sha256_text() != synced.get(path, ""):
			changed.append(path)
	for path: String in synced:
		if kept.call(path) and not files.has(path):
			changed.append(path)
	return changed

static func only_minor(paths: Array) -> bool:
	return paths.all(func(path): return path in MINOR)

# --- Settings ---

static func is_shared(section: String, key: String) -> bool:
	if key in OF_DEVICE.get(section, []):
		return false
	return section == "modifiers" or Settings.defaults.get(section, {}).has(key) or (section == "game" and key == "characters")

static func shared_settings() -> Dictionary:
	var shared := {}
	for section: String in Settings.defaults:
		shared[section] = {}
		for key: String in Settings.file[section]:
			if is_shared(section, key):
				shared[section][key] = Settings.file[section][key]
	return shared

static func parse_settings(text: String) -> Dictionary:
	var parsed: Variant = JSON.to_native(JSON.parse_string(text)) if text != "" else null
	return parsed if parsed is Dictionary else {}

## Puts the settings beside the profile's saves. Returns whether they are different from before.
static func write_settings() -> bool:
	if not choices().settings:
		return false
	var before := parse_settings(read_file(SETTINGS_FILE))
	# Another version of the game can have more settings than this one, so those stay in.
	var now := before.duplicate_deep()
	var shared := shared_settings()
	for section in shared:
		if not now.get(section) is Dictionary:
			now[section] = {}
		now[section].merge(shared[section], true)
	if now == before:
		return false
	JSONParser.save_to_file(JSON.stringify(JSON.from_native(now)), SaveManager.saves_path(SETTINGS_FILE))
	return true

## Uses the settings that came from the account.
static func use_settings() -> void:
	var from := parse_settings(read_file(SETTINGS_FILE)) if choices().settings else {}
	if from.is_empty():
		return
	var before: Dictionary = Settings.file.duplicate_deep()
	for section in from:
		if not section is String or not from[section] is Dictionary or not Settings.defaults.has(section):
			continue
		for key in from[section]:
			if not key is String or not is_shared(section, key):
				continue
			var value: Variant = from[section][key]
			var normal: Variant = Settings.defaults[section].get(key)
			# A key can be one button or a list of them. Anything else keeps its kind.
			if normal == null or typeof(value) == typeof(normal) or ((section.begins_with("keyboard") or section.begins_with("controller")) and key != "deadzone"):
				Settings.file[section][key] = value
	if Settings.file != before:
		Settings.use_new_values()
