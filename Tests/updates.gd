extends Node
## Checks the updater against made-up releases from Tests/update_server.py. Run through Tools/test.sh.

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func look(kind: String) -> String:
	Updater.server = base + "/" + kind
	await Updater.check(true)
	return Updater.state

var base := ""

func _ready() -> void:
	base = Updater.server
	Global.config_path = "user://test_updates"
	Global.shared_path = "user://test_updates"
	# A run that was stopped halfway leaves things behind.
	SaveManager.delete_folder("user://test_updates")
	Updater.platform = "Windows"
	Updater.has_rom = false
	# The first frame counts the whole start as its time, which can be longer than a request may take.
	for i in 3:
		await get_tree().process_frame
	await run()
	SaveManager.delete_folder("user://test_updates")
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func run() -> void:
	check("1.10 is newer than 1.9", Updater.is_newer("v1.10.0", "1.9.9") and not Updater.is_newer("1.9.9", "1.10"))
	check("the same version isn't newer", not Updater.is_newer("v1.0", "1.0.0") and not Updater.is_newer("nonsense", "1.0.0"))
	var began := Time.get_ticks_msec()
	var found := await look("new")
	check("finds a newer version: %s %s after %d ms" % [found, Updater.release, Time.get_ticks_msec() - began], found == "available" and Updater.release.version == "99.0.0")
	check("takes the file for this system", Updater.release.file == "SMB-Windows-Setup.exe" and not Updater.uses_browser())
	check("downloads and checks it", await Updater.fetch() == "" and FileAccess.get_file_as_string(Updater.file_path()) == "windows")
	check("doesn't ask again by itself", await stays_quiet())
	var start := Updater.installer()
	check("installs over this copy", start[0] == Updater.file_path() and start[1].any(func(part): return part.begins_with("/DIR=")) and "/SILENT" in start[1])
	Updater.has_rom = true
	check("never installs over a copy with the ROM", Updater.installer()[1].is_empty())
	Updater.platform = "Linux"
	check("nor on Linux", await look("new") == "available" and Updater.release.file == "SMB-Linux.run" and "--dir" not in Updater.installer()[1])
	Updater.has_rom = false
	check("Linux installs over this copy", "--dir" in Updater.installer()[1])
	Updater.platform = "macOS"
	check("a system without a file gets the page", await look("new") == "available" and Updater.uses_browser() and not Updater.release.has("url"))
	Updater.platform = "Windows"
	check("an old release is no update", await look("old") == "latest")
	check("a damaged download is thrown away", await look("damaged") == "available" and await Updater.fetch() == "checksum" and not DirAccess.dir_exists_absolute(Updater.folder()))
	check("a missing download is noticed", await look("missing") == "available" and await Updater.fetch() == "download")
	check("a file from elsewhere is refused", await look("elsewhere") == "available" and not Updater.release.has("url"))
	check("a file without a checksum is refused", await look("unchecked") == "available" and not Updater.release.has("url"))
	check("says when there are no public releases", await look("private") == "none")
	check("says when GitHub wants a break", await look("limit") == "limit")
	check("a nonsense answer counts as offline", await look("nonsense") == "offline")
	await patches()
	base = "http://127.0.0.1:1"
	check("says when GitHub can't be reached", await look("new") == "offline")

func patches() -> void:
	GamePatch.folder = "user://test_updates/patch"
	check("the installed version is the one in Global", GamePatch.installed == Global.EDITION_VERSION)
	for system in ["Windows", "Linux", "macOS", "Android", "iOS"]:
		Updater.platform = system
		check("a patch is enough on " + system, await look("patch") == "available" and Updater.is_patch() and not Updater.uses_browser() and not Updater.closes_game())
	Updater.has_rom = true
	check("downloads the patch", await Updater.fetch() == "" and Updater.install() and GamePatch.read_info().version == "99.0.0")
	Updater.has_rom = false
	check("and keeps it for the next start", FileAccess.get_file_as_string("user://test_updates/patch/99.0.0.zip") == "patch" and not FileAccess.file_exists(Updater.file_path()))
	Updater.platform = "Windows"
	check("a patch for a newer version isn't used", await look("latepatch") == "available" and not Updater.is_patch() and Updater.release.file == "SMB-Windows-Setup.exe")
	var info := GamePatch.read_info()
	info.tries = 2
	GamePatch.write_info(info)
	check("a patch that never started isn't offered again", await look("patch") == "available" and not Updater.is_patch() and Updater.release.has("url"))
	Updater.platform = "Android"
	Updater.release = {"file": "a.apk", "url": "x", "version": "99.0.0"}
	check("Android installs from the game", not Updater.uses_browser() and not Updater.closes_game())
	check("versions compare as numbers", GamePatch.fits({"from": "0.9.0", "version": "1.10.0"}) and not GamePatch.fits({"from": "1.0.0", "version": Global.EDITION_VERSION}) and not GamePatch.fits({"from": "", "version": "2.0.0"}) and not GamePatch.fits({}))
	Updater.platform = "Windows"

func stays_quiet() -> bool:
	Updater.server = base + "/private"
	await Updater.check()
	return Updater.state == "available"
