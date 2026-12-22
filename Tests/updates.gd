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
	Updater.platform = "Windows"
	Updater.has_rom = false
	await run()
	SaveManager.delete_folder("user://test_updates")
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func run() -> void:
	check("1.10 is newer than 1.9", Updater.is_newer("v1.10.0", "1.9.9") and not Updater.is_newer("1.9.9", "1.10"))
	check("the same version isn't newer", not Updater.is_newer("v1.0", "1.0.0") and not Updater.is_newer("nonsense", "1.0.0"))
	check("finds a newer version", await look("new") == "available" and Updater.release.version == "99.0.0")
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
	base = "http://127.0.0.1:1"
	check("says when GitHub can't be reached", await look("new") == "offline")

func stays_quiet() -> bool:
	Updater.server = base + "/private"
	await Updater.check()
	return Updater.state == "available"
