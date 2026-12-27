extends Node
## Looks for a newer version of Definitive Edition on its GitHub page, and downloads it.
## A download only counts when it matches the checksum GitHub lists for it.
## Most updates are a small patch with only the changed files, which works on every system and is used from the next start
## (see addons/game_patch). The whole game is only needed when the engine or the project's settings changed.

const REPOSITORY := "MsButtWipe/Super-Mario-Bros-Definitive-Edition"
const PAGE := "https://github.com/" + REPOSITORY + "/releases"
## How the file for each system ends, on the page with releases.
const FILES := {"Windows": "Windows-Setup.exe", "Linux": "Linux.run", "macOS": "macOS.dmg", "Android": "Android.apk", "iOS": "iOS-Xcode.zip"}
## The patch says which version it needs at least: "...-Update-from-1.1.2.zip".
const PATCH_NAME := "-Update-from-"

signal changed

## "", "checking", "latest", "available", "none" (no public releases), "limit" or "offline".
var state := ""
## The newest release: {version, page, file, size, url, checksum}. The last four are missing when it has nothing for this system.
## A patch has "from" too.
var release := {}
var download: HTTPRequest = null
var server := "https://api.github.com"
var platform := OS.get_name()
## A copy with the ROM built in. Releases never have one.
var has_rom := FileAccess.file_exists(Global.BUNDLED_ROM_PATH)

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--update-server="):
			server = argument.trim_prefix("--update-server=")
	# The installer of the last update isn't needed anymore.
	SaveManager.delete_folder(folder())
	GamePatch.tidy()

func folder() -> String:
	return Global.config_path.path_join("update")

# --- Checking ---

## Looks once each time the game runs, unless the player asks again.
func check(again := false) -> void:
	if state == "checking" or download != null or (state != "" and not again):
		return
	# The page always has the newest version.
	if OS.has_feature("web"):
		state = "latest"
		changed.emit()
		return
	state = "checking"
	changed.emit()
	var http := HTTPRequest.new()
	http.timeout = 15
	http.body_size_limit = 4 * 1024 * 1024
	add_child(http)
	var answer := [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
	if http.request("%s/repos/%s/releases/latest" % [server, REPOSITORY], ["Accept: application/vnd.github+json"]) == OK:
		answer = await http.request_completed
	http.queue_free()
	state = read_answer(answer[0], answer[1], answer[3])
	changed.emit()

func read_answer(result: int, code: int, body: PackedByteArray) -> String:
	release = {}
	if result != HTTPRequest.RESULT_SUCCESS:
		return "offline"
	# GitHub gives the same answer for a private page and for one without releases.
	if code == 404:
		return "none"
	if code in [403, 429]:
		return "limit"
	var found: Variant = JSON.parse_string(body.get_string_from_utf8()) if code == 200 else null
	if not found is Dictionary or numbers_of(str(found.get("tag_name", ""))).is_empty():
		return "offline"
	release = {"version": str(found.tag_name).trim_prefix("v"), "page": PAGE + "/tag/" + str(found.tag_name).uri_encode()}
	for file: Variant in found.get("assets", []) if found.get("assets") is Array else []:
		if not file is Dictionary:
			continue
		var from := patch_from(str(file.get("name", "")))
		if from == "" and (release.has("url") or not str(file.get("name", "")).ends_with(FILES.get(platform, "?"))):
			continue
		var url := str(file.get("browser_download_url", ""))
		var checksum := str(file.get("digest", ""))
		if checksum.begins_with("sha256:") and is_own_url(url):
			release.merge({"file": str(file.name).validate_filename(), "size": int(file.get("size", 0)), "url": url, "checksum": checksum.trim_prefix("sha256:").to_lower()}, true)
			if from != "":
				release.from = from
				break
	return "available" if is_newer(release.version, Global.EDITION_VERSION) else "latest"

## The oldest version this patch works on, or "" when it isn't a patch this copy can use.
func patch_from(file: String) -> String:
	if not file.ends_with(".zip") or not PATCH_NAME in file:
		return ""
	var from := file.get_slice(PATCH_NAME, 1).trim_suffix(".zip")
	var usable: bool = GamePatch.fits({"from": from, "version": release.version}) and not GamePatch.failed(release.version)
	return from if usable else ""

func is_patch() -> bool:
	return release.has("from")

## Only this game's own releases may be downloaded.
func is_own_url(url: String) -> bool:
	return url.begins_with(PAGE + "/download/") or (server != "https://api.github.com" and url.begins_with(server + "/"))

## [1, 2, 0] for "v1.2", or nothing when it isn't a version.
func numbers_of(version: String) -> Array[int]:
	var numbers: Array[int] = []
	for part in version.trim_prefix("v").split("."):
		if not part.is_valid_int() or part.length() > 6:
			return []
		numbers.append(int(part))
	while numbers.size() < 3:
		numbers.append(0)
	return numbers

func is_newer(version: String, than: String) -> bool:
	return numbers_of(version) > numbers_of(than)

func is_available() -> bool:
	return state == "available"

# --- Downloading ---

## Without a file the game can install itself, the page opens in the browser.
func uses_browser() -> bool:
	return not is_patch() and (platform == "iOS" or not release.has("url"))

func open_in_browser() -> void:
	OS.shell_open(release.url if platform == "Android" and release.has("url") else release.get("page", PAGE))

## Returns "" when the checked file is ready, or what went wrong.
func fetch() -> String:
	if download != null or not release.has("url"):
		return "download"
	SaveManager.delete_folder(folder())
	DirAccess.make_dir_recursive_absolute(folder())
	download = HTTPRequest.new()
	download.download_file = file_path()
	download.use_threads = not OS.has_feature("web")
	add_child(download)
	var answer := [HTTPRequest.RESULT_CANT_CONNECT, 0]
	if download.request(release.url) == OK:
		answer = await download.request_completed
	download.queue_free()
	download = null
	var result := ""
	if answer[0] == HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR or answer[0] == HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN:
		result = "space"
	elif answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200:
		result = "download"
	elif FileAccess.get_sha256(file_path()) != release.checksum:
		result = "checksum"
	if result != "":
		SaveManager.delete_folder(folder())
	return result

func file_path() -> String:
	return ProjectSettings.globalize_path(folder().path_join(release.file))

func progress() -> float:
	return float(download.get_downloaded_bytes()) / maxi(release.size, 1) if download != null else 1.0

# --- Installing ---

## What to start for the update, as [program, arguments]. Empty when the player finishes it by hand.
## A copy with the ROM is never written over: its update is installed next to it.
func installer() -> Array:
	var here := OS.get_executable_path().get_base_dir()
	match platform:
		"Windows":
			if has_rom:
				return [file_path(), []]
			var arguments := ["/SILENT", "/SP-", "/RELAUNCH=1", "/DIR=" + here.replace("/", "\\")]
			# A copy that was only unpacked stays that way: no shortcuts and no uninstaller.
			if not FileAccess.file_exists(here.path_join("unins000.exe")):
				arguments.append("/PORTABLE=1")
			return [file_path(), arguments]
		"Linux":
			var arguments := [file_path(), "--relaunch", str(OS.get_process_id())]
			if not has_rom:
				arguments.append_array(["--dir", here])
				if not FileAccess.file_exists(here.path_join("uninstall.sh")):
					arguments.append("--portable")
			return ["/bin/sh", arguments]
	return []

## Starts the downloaded installer. Returns whether that worked; the game should close when closes_game() says so.
func install() -> bool:
	if is_patch():
		return GamePatch.keep(file_path(), release.version, release.from, release.checksum)
	# Finder shows the app to drag, and Android asks whether to install it.
	if platform in ["macOS", "Android"]:
		return OS.shell_open(file_path()) == OK
	var start := installer()
	return not start.is_empty() and OS.create_process(start[0], start[1]) > 0

func closes_game() -> bool:
	return not is_patch() and platform not in ["macOS", "Android"]

## Starts the game again, now with the patch. Returns false where only the player can do that.
func restart() -> bool:
	if platform == "iOS":
		return false
	if platform == "Android":
		var runtime := Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
		var phoenix: Object = JavaClassWrapper.wrap("org.godotengine.godot.utils.ProcessPhoenix") if runtime != null else null
		if phoenix == null:
			return false
		phoenix.triggerRebirth(runtime.getActivity())
		return JavaClassWrapper.get_exception() == null
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()
	return true
