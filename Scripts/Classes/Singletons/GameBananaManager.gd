extends Node
## Finds this game's mods on GameBanana, downloads them and puts them where the game looks for them.
## Everything it installs is written down in gamebanana.json, so that it can be removed again.

const GAME_ID := 22798
## Each has a section of the website and a category in it, or 0 for the whole section.
const CATEGORIES := {
	"ALL": ["Mod", 0], "CHARACTERS": ["Mod", 39525], "RESOURCES": ["Mod", 37941], "LEVELS": ["Mod", 37942],
	"LEVEL_PACKS": ["Mod", 44703], "MUSIC": ["Sound", 0], "WIPS": ["Wip", 0], "OTHER": ["Mod", 37912],
}
const SORTS := {"DOWNLOADS": "Generic_MostDownloaded", "LIKES": "Generic_MostLiked", "NEWEST": "Generic_Newest", "UPDATED": "Generic_LatestUpdated"}
const PAGE_SIZE := 5
const PICTURE_LIMIT := 60

signal changed

## The mod being downloaded or installed, or 0.
var busy_mod := 0
var installing := false
## Set when something was installed or removed that the menus haven't loaded yet.
var needs_reload := false
var server := "https://gamebanana.com"
var pictures: Dictionary[String, Texture2D] = {}
var download: HTTPRequest = null
var installed := {}

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--gamebanana="):
			server = argument.trim_prefix("--gamebanana=")
	installed = JSONParser.parse_to_dict(record_path()) if FileAccess.file_exists(record_path()) else {}

# --- Looking around ---

## Returns {mods, pages} or {error}.
func get_mods(category: String, sort: String, search: String, page: int) -> Dictionary:
	var url := server + "/apiv11/%s/Index?_nPerpage=%d&_nPage=%d&_aFilters%%5BGeneric_Game%%5D=%d&_sSort=%s" % [CATEGORIES[category][0], PAGE_SIZE, page, GAME_ID, SORTS[sort]]
	if CATEGORIES[category][1] != 0:
		url += "&_aFilters%%5BGeneric_Category%%5D=%d" % CATEGORIES[category][1]
	if search != "":
		url += "&_aFilters%5BGeneric_Name%5D=contains%2C" + search.uri_encode()
	var answer := await get_json(url)
	if not answer.get("_aRecords") is Array or not answer.get("_aMetadata") is Dictionary:
		return {"error": true}
	return {"mods": answer._aRecords, "pages": maxi(1, ceili(float(answer._aMetadata.get("_nRecordCount", 0)) / PAGE_SIZE))}

## Everything about one mod, including its files, or an empty dictionary.
func get_mod(id: int, section := "Mod") -> Dictionary:
	var mod := await get_json("%s/apiv11/%s/%d/ProfilePage" % [server, section, id])
	mod._sModelName = section
	return mod

## What a mod is written down as. The sections of the website number their mods separately.
func key_of(mod: Dictionary) -> String:
	var section := str(mod.get("_sModelName", "Mod"))
	return ("" if section == "Mod" else section) + str(int(mod._idRow))

func get_json(url: String) -> Dictionary:
	var body := await fetch(url)
	var answer: Variant = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	return answer if answer is Dictionary else {}

func fetch(url: String) -> PackedByteArray:
	var http := HTTPRequest.new()
	http.timeout = 20
	http.body_size_limit = 8 * 1024 * 1024
	add_child(http)
	var answer := [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
	if http.request(url) == OK:
		answer = await http.request_completed
	http.queue_free()
	return answer[3] if answer[0] == HTTPRequest.RESULT_SUCCESS and answer[1] == 200 else PackedByteArray()

## Mods with a content rating are listed without their picture.
func has_picture(mod: Dictionary) -> bool:
	var media: Variant = mod.get("_aPreviewMedia")
	return media is Dictionary and media.get("_aImages") is Array and not media._aImages.is_empty() and not mod.get("_bHasContentRatings", false) and not mod.has("_aContentRatings")

## A mod's first picture, or null.
func get_picture(mod: Dictionary, large := false) -> Texture2D:
	if not has_picture(mod):
		return null
	var image: Dictionary = mod._aPreviewMedia._aImages[0]
	var file: String = image.get("_sFile220" if large else "_sFile100", image.get("_sFile", ""))
	var url := "%s/%s" % [image.get("_sBaseUrl", ""), file]
	if pictures.has(url):
		return pictures[url]
	var picture := make_picture(await fetch(url))
	if pictures.size() >= PICTURE_LIMIT:
		pictures.erase(pictures.keys()[0])
	pictures[url] = picture
	return picture

func make_picture(data: PackedByteArray) -> Texture2D:
	if data.size() < 12:
		return null
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if data[0] == 0xff and data[1] == 0xd8:
		error = image.load_jpg_from_buffer(data)
	elif data[0] == 0x89 and data[1] == 0x50:
		error = image.load_png_from_buffer(data)
	elif data.slice(8, 12).get_string_from_ascii() == "WEBP":
		error = image.load_webp_from_buffer(data)
	return ImageTexture.create_from_image(image) if error == OK else null

# --- Installing ---

## Downloads and installs one of a mod's files. Returns "" or what went wrong.
func install(mod: Dictionary, file: Dictionary, allow_code := false) -> String:
	if busy_mod != 0:
		return "busy"
	if str(file.get("_sAvResult", "clean")) not in ["clean", ""] or str(file.get("_sAnalysisResult", "ok")) not in ["ok", ""]:
		return "unsafe"
	if not ModInstaller.can_open(str(file._sFile)):
		return "archive"
	busy_mod = int(mod._idRow)
	var key := key_of(mod)
	installing = false
	var folder: String = Global.config_path.path_join("gamebanana_temp")
	SaveManager.delete_folder(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	var archive: String = folder.path_join("download." + str(file._sFile).get_extension().to_lower())
	var result := await download_file("%s/dl/%d" % [server, int(file._idRow)], archive, str(file.get("_sMd5Checksum", "")))
	if result == "":
		installing = true
		var installer := ModInstaller.new()
		installer.fallback_name = str(mod._sName)
		installer.allow_code = allow_code
		# Large packs take a while to unpack, so that happens beside the game.
		var task := WorkerThreadPool.add_task(installer.prepare.bind(archive, folder.path_join("files")))
		while not WorkerThreadPool.is_task_completed(task):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(task)
		result = installer.error
		if result == "":
			# The new version is ready, so the old one can go.
			var was_on := remove_files(key)
			var paths := installer.finish()
			installed[key] = {"name": str(mod._sName), "file": int(file._idRow), "date": int(file.get("_tsDateAdded", 0)), "paths": paths}
			save_record()
			for path in paths:
				if was_on and path.begins_with("resource_packs/"):
					set_pack(path.get_file(), true)
			needs_reload = true
			result = installer.error
	SaveManager.delete_folder(folder)
	busy_mod = 0
	changed.emit()
	return result

func download_file(url: String, path: String, checksum: String) -> String:
	download = HTTPRequest.new()
	download.download_file = path
	download.use_threads = true
	add_child(download)
	var answer := [HTTPRequest.RESULT_CANT_CONNECT, 0]
	if download.request(url) == OK:
		answer = await download.request_completed
	download.queue_free()
	download = null
	if answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200:
		return "download"
	if checksum != "" and FileAccess.get_md5(path) != checksum:
		return "download"
	return ""

## How much is downloaded, from 0 to 1.
func progress() -> float:
	if download == null:
		return 1.0
	return float(download.get_downloaded_bytes()) / maxi(download.get_body_size(), 1)

# --- What is installed ---

func record_path() -> String:
	return Global.config_path.path_join("gamebanana.json")

func save_record() -> void:
	JSONParser.save_to_file(installed, record_path())

func is_installed(id: Variant) -> bool:
	return installed.has(str(id))

func paths_of(id: Variant) -> Array:
	return installed.get(str(id), {}).get("paths", []).filter(is_own_path)

## Only things inside the folders for mods may ever be removed.
func is_own_path(path: String) -> bool:
	var parts := path.split("/")
	return parts.size() == 2 and parts[0] in ModInstaller.FOLDERS and parts[1] != "" and parts[1] == ModInstaller.safe_name(parts[1], "")

func remove(id: Variant) -> void:
	if busy_mod != 0:
		return
	remove_files(id)
	installed.erase(str(id))
	save_record()
	needs_reload = true
	changed.emit()

## Returns whether one of its resource packs was in use.
func remove_files(id: Variant) -> bool:
	var was_on := false
	for path: String in paths_of(id):
		var full: String = Global.config_path.path_join(path)
		if path.begins_with("resource_packs/") and Settings.file.visuals.resource_packs.has(path.get_file()):
			was_on = true
			set_pack(path.get_file(), false)
		if DirAccess.dir_exists_absolute(full):
			SaveManager.delete_folder(full)
		elif FileAccess.file_exists(full):
			DirAccess.remove_absolute(full)
	return was_on

func packs_of(id: Variant) -> Array:
	return paths_of(id).filter(func(path: String): return path.begins_with("resource_packs/")).map(func(path: String): return path.get_file())

func pack_is_on(id: Variant) -> bool:
	return packs_of(id).any(func(pack: String): return Settings.file.visuals.resource_packs.has(pack))

func set_pack(pack: String, on: bool) -> void:
	Settings.file.visuals.resource_packs.erase(pack)
	ResourceSetterNew.pack_configs.erase(pack)
	if on:
		Settings.file.visuals.resource_packs.push_front(pack)
		var config: String = Global.config_path.path_join("resource_packs/%s/config.json" % pack)
		if FileAccess.file_exists(config):
			ResourceSetterNew.pack_configs[pack] = JSONParser.parse_to_dict(config)
	Settings.save_settings()

## Uses the packs of a mod, or stops using them.
func use_packs(id: Variant, on: bool) -> void:
	var packs := packs_of(id)
	packs.reverse()
	for pack: String in packs:
		set_pack(pack, on)
	ResourceSetter.cache.clear()
	ResourceSetterNew.clear_cache()
	ResourceGetter.cache.clear()
	PackFiles.forget()
	AudioManager.current_level_theme = ""
	Global.load_default_translations()
	Global.update_theme()
	changed.emit()
