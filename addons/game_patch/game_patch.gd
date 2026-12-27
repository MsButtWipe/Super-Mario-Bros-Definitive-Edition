extends Node
## Puts a downloaded update over the game's own files. This is the first autoload, so everything after it comes from the update.
## It must not name any other script of the game: whatever it loads can't be updated anymore.
## It lives in addons because the mod loader leaves the scripts there alone.

## A patch that didn't get as far as the title screen this many times isn't used again.
const TRIES := 2
## Made by the export plugin of the mod loader.
const HOOKED := "res://hooked_scripts.zip"

## The version that was installed, which stays the same underneath a patch.
var installed: String = ProjectSettings.get_setting("application/config/version", "")
## The version of the patch in use, or "".
var version := ""
var folder := find_folder()

func _init() -> void:
	# The editor would forget the project's own files.
	if OS.has_feature("editor"):
		return
	use_patch()
	# Mods can change every script, so then the ones that are made for that take the place of the faster ones.
	if has_mods() and FileAccess.file_exists(HOOKED):
		ProjectSettings.load_resource_pack(HOOKED)

func has_mods() -> bool:
	var mods := profile_folder().path_join("mods")
	return DirAccess.dir_exists_absolute(mods) and Array(DirAccess.get_files_at(mods)).any(func(file: String): return file.get_extension() == "zip")

## Each player profile has its own mods. The same as Profiles.active_folder, which can't be named here.
func profile_folder() -> String:
	var home := folder.get_base_dir()
	var list := home.path_join("profiles.json")
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(list)) if FileAccess.file_exists(list) else null
	var active := str(found.get("active", "1")) if found is Dictionary else "1"
	var its_own := home.path_join("profiles").path_join(active)
	return its_own if active.is_valid_int() and int(active) > 1 and DirAccess.dir_exists_absolute(its_own) else home

func use_patch() -> void:
	if not FileAccess.file_exists(info_path()):
		return
	var info := read_info()
	if not fits(info) or int(info.get("tries", 0)) >= TRIES:
		return
	if FileAccess.get_sha256(pack_path(info)) != str(info.get("checksum", "")):
		return
	info.tries = int(info.get("tries", 0)) + 1
	if write_info(info) and ProjectSettings.load_resource_pack(pack_path(info)):
		version = str(info.version)

## The game runs, so the patch is fine.
func works() -> void:
	if version == "":
		return
	var info := read_info()
	if str(info.get("version", "")) == version and int(info.get("tries", 0)) != 0:
		info.tries = 0
		write_info(info)

## Whether this patch was given up on.
func failed(of: String) -> bool:
	var info := read_info()
	return str(info.get("version", "")) == of and version != of and int(info.get("tries", 0)) >= TRIES

## Keeps a downloaded and checked file for the next start. The one in use can be open, so each version has its own name.
func keep(file: String, new_version: String, from: String, checksum: String) -> bool:
	var info := {"version": new_version, "from": from, "checksum": checksum, "tries": 0}
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not fits(info):
		return false
	DirAccess.remove_absolute(pack_path(info))
	return DirAccess.rename_absolute(file, pack_path(info)) == OK and write_info(info)

## Removes patches that aren't used anymore.
func tidy() -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	var info := read_info()
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".zip") and file != pack_path(info).get_file():
			DirAccess.remove_absolute(folder.path_join(file))

## Only for copies that aren't older than the patch expects, or as new as the patch itself.
func fits(info: Dictionary) -> bool:
	var from := numbers(str(info.get("from", "")))
	var to := numbers(str(info.get("version", "")))
	var here := numbers(installed)
	return from.size() == 3 and to.size() == 3 and here.size() == 3 and from <= here and here < to

func numbers(text: String) -> Array[int]:
	var result: Array[int] = []
	for part in text.split("."):
		if not part.is_valid_int() or part.length() > 6:
			return []
		result.append(int(part))
	return result

func info_path() -> String:
	return folder.path_join("patch.json")

func pack_path(info: Dictionary) -> String:
	return folder.path_join("%s.zip" % str(info.get("version", "")).validate_filename())

func read_info() -> Dictionary:
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(info_path())) if FileAccess.file_exists(info_path()) else null
	return info if info is Dictionary else {}

func write_info(info: Dictionary) -> bool:
	var file := FileAccess.open(info_path(), FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(info))

## Next to a portable copy, like its saves (see Global.get_config_path).
func find_folder() -> String:
	var here := OS.get_executable_path().get_base_dir()
	if here.ends_with(".app/Contents/MacOS"):
		here = here.trim_suffix("/Contents/MacOS").get_base_dir()
	if FileAccess.file_exists(here.path_join("portable.txt")) and DirAccess.dir_exists_absolute(here.path_join("config")):
		return here.path_join("config/patch")
	return "user://patch"
