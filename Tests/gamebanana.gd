extends Node
## Installs made-up mods from Tests/gamebanana_server.py. Run through Tools/test.sh.
## Uses its own folder, so real mods and saves are never touched.

const HOME := "user://test_gamebanana/home"
var failures := 0
var files := {}

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func has(path: String) -> bool:
	return FileAccess.file_exists(HOME.path_join(path)) or DirAccess.dir_exists_absolute(HOME.path_join(path))

func put(id: int, file: int, allow_code := false) -> String:
	return await GameBanana.install({"_idRow": id, "_sName": "Mod %d" % id}, files[file], allow_code)

func _ready() -> void:
	SaveManager.delete_folder("user://test_gamebanana")
	Settings.SETTINGS_DIR = "user://test_gamebanana/settings.cfg"
	Settings.file.visuals.resource_packs = []
	Global.config_path = HOME
	DirAccess.make_dir_recursive_absolute(HOME.path_join("custom_characters/Hero"))
	GameBanana.installed = {}
	await run()
	SaveManager.delete_folder("user://test_gamebanana")
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func wait_for(condition: Callable) -> bool:
	var until := Time.get_ticks_msec() + 8000
	while not condition.call() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return condition.call()

func test_background() -> void:
	var slow := {"_idRow": 20, "_sName": "Slow", "_aFiles": [files[20]]}
	var answers := []
	GameBanana.finished.connect(func(key: String, problem: String): answers.append([key, problem]))
	Notice.waiting.clear()
	GameBanana.start(slow, files[20])
	check("starts without waiting", GameBanana.busy_mod == 20 and answers.is_empty())
	check("one at a time", await put(1, 1) == "busy")
	await wait_for(func(): return GameBanana.progress() > 0.2)
	GameBanana.cancel()
	check("cancelling stops at once", await wait_for(func(): return GameBanana.busy_mod == 0) and answers == [["20", "cancelled"]] and not GameBanana.is_installed(20) and not has("custom_characters/Slow"))
	check("without a notice", Notice.waiting.is_empty() and not is_instance_valid(Notice.current))
	check("the next download works", await put(1, 1) == "" and GameBanana.is_installed(1))

	var menu := GameBananaMenu.new()
	add_child(menu)
	menu.show()
	menu.mod = slow
	menu.build()
	menu.install(files[20], false)
	check("the page offers to cancel or go on in the background", menu.rows.size() == 2 and menu.rows[0].text.call() == tr("GAMEBANANA_CANCEL"))
	menu.close_mod()
	menu.close()
	get_tree().paused = true
	check("it goes on when the menu is closed, also while paused", await wait_for(func(): return GameBanana.is_installed(20)) and has("custom_characters/Slow"))
	get_tree().paused = false
	await get_tree().process_frame
	check("and says which one: " + (Notice.current.label.text if is_instance_valid(Notice.current) else "-"), is_instance_valid(Notice.current) and "slow" in Notice.current.label.text.to_lower())
	menu.free()
	GameBanana.needs_reload = false
	GameBanana.remove(4)
	await GameBanana.start({"_idRow": 4, "_sName": "Code"}, files[4])
	check("code still needs a yes afterwards", not GameBanana.is_installed(4) and GameBanana.needs_yes == {"4": 4})

	# --- The account's list ---
	check("no list without an account", not FileAccess.file_exists(GameBanana.list_path()) and GameBanana.missing_mods().is_empty())
	AccountManager.session = {"username": "tester", "token": "x"}
	DirAccess.make_dir_recursive_absolute(SaveManager.slot_path())
	GameBanana.share_list()
	check("mods that were there go on the list", GameBanana.account_mods().keys() == GameBanana.installed.keys() and GameBanana.account_mods().has("20"))
	check("the list can go in the account", AccountManager.is_safe_path("mods.sav") and AccountManager.pack_saves().data != "" and "mods.sav" in AccountManager.saved_files())
	check("achievements too", AccountManager.is_safe_path("slot_1/achievements.sav"))
	GameBanana.remove(20)
	GameBanana.share_list()
	check("a removed mod leaves the list", not GameBanana.account_mods().has("20"))
	var list := GameBanana.account_mods()
	list.erase("1")
	list["101"] = {"name": "char.zip", "file": 1}
	list["../x"] = {"name": "bad", "file": 1}
	GameBanana.save_account_mods(list)
	GameBanana.share_list()
	check("a mod removed elsewhere stays off the list", not GameBanana.account_mods().has("1") and GameBanana.is_installed(1))
	check("knows what is missing here", GameBanana.missing_mods() == {"101": 1})
	await GameBanana.install_missing()
	check("and gets it from GameBanana", GameBanana.is_installed(101) and GameBanana.missing_mods().is_empty())
	check("no text has a leftover placeholder: %s" % [Notice.waiting], Notice.waiting.size() > 0 and not Notice.waiting.any(func(text: String): return "%" in text or "{" in text))
	AccountManager.session = {}

	# --- The player's own ---
	DirAccess.make_dir_recursive_absolute(HOME.path_join("custom_levels/autosaves"))
	DirAccess.make_dir_recursive_absolute(HOME.path_join("resource_packs/BaseAssets"))
	for file in ["custom_levels/mine.lvl", "custom_levels/autosaves/old.lvl", "resource_packs/BaseAssets/from_the_game.png", "custom_characters/Hero/CharacterInfo.json"]:
		FileAccess.open(HOME.path_join(file), FileAccess.WRITE).store_string("mine")
	var own := OwnMods.own_paths()
	check("finds only what the player added %s" % [own], own.has("custom_levels/mine.lvl") and own.has("custom_characters/Hero") and not own.any(func(path: String): return "BaseAssets" in path or "autosaves" in path or path.begins_with("mods/") or path in GameBanana.paths_of(101)))
	var packed := OwnMods.pack(own, HOME.path_join("own.zip"))
	check("packs them", OwnMods.is_good(packed))
	DirAccess.remove_absolute(HOME.path_join("custom_levels/mine.lvl"))
	FileAccess.open(HOME.path_join("custom_characters/Hero/CharacterInfo.json"), FileAccess.WRITE).store_string("newer")
	check("brings back what is gone, and leaves the rest alone", OwnMods.unpack(packed, HOME.path_join("own.zip")) == 1 and FileAccess.get_file_as_string(HOME.path_join("custom_levels/mine.lvl")) == "mine" and FileAccess.get_file_as_string(HOME.path_join("custom_characters/Hero/CharacterInfo.json")) == "newer")
	check("leaves no temporary file", not has("own.zip"))

func run() -> void:
	for file: Dictionary in (await GameBanana.get_mod(5)).get("_aFiles", []):
		files[int(file._idRow)] = file
	check("reads a mod's files", files.size() == 15)
	check("installs a character", await put(1, 1) == "" and has("custom_characters/Hero (2)/CharacterInfo.json"))
	check("leaves a character that was already there alone", DirAccess.get_files_at(HOME.path_join("custom_characters/Hero")).is_empty())
	check("leaves out programs and code", not has("custom_characters/Hero (2)/run.exe") and not has("custom_characters/Hero (2)/tool.gd"))
	check("updating replaces the old version", await put(1, 11) == "" and has("custom_characters/Hero 2") and not has("custom_characters/Hero (2)"))
	GameBanana.remove(1)
	check("removing takes only its own files", not has("custom_characters/Hero 2") and has("custom_characters/Hero") and not GameBanana.is_installed(1))
	check("installs a pack with its character", await put(2, 2) == "" and has("resource_packs/Cool Pack/pack_info.json") and has("custom_characters/A"))
	GameBanana.set_pack("Cool Pack", true)
	check("a pack in use stays in use after an update", await put(2, 2) == "" and Settings.file.visuals.resource_packs == ["Cool Pack"] and has("resource_packs/Cool Pack"))
	GameBanana.remove(2)
	check("a removed pack is no longer in use", Settings.file.visuals.resource_packs.is_empty() and not has("resource_packs/Cool Pack"))
	check("installs level packs and levels", await put(3, 3) == "" and has("level_packs/World Pack/a.lvl") and has("custom_levels/b.lvl") and not has("custom_levels/a.lvl"))
	check("asks before installing code", await put(4, 4) == "code" and not has("mods/Mod 4.zip"))
	check("installs code when allowed", await put(4, 4, true) == "" and has("mods/Mod 4.zip"))
	check("asks before installing packed code", await put(5, 5) == "code")
	check("installs packed code when allowed", await put(5, 5, true) == "" and has("mods/Me-Mod.zip"))
	check("a harmful archive only installs its safe part", await put(6, 6) == "" and has("custom_characters/Evil/CharacterInfo.json"))
	var escaped := false
	for folder in ["user://", "user://test_gamebanana", HOME, HOME.path_join("custom_characters"), "C:/"]:
		for ending in ["png", "json", "txt"]:
			escaped = escaped or FileAccess.file_exists(folder.path_join("escaped." + ending))
	check("nothing gets out of its folder", not escaped)
	check("says when there is nothing to use", await put(7, 7) == "nothing" and not GameBanana.is_installed(7))
	check("a broken file changes nothing", await put(2, 8) == "archive" and not GameBanana.is_installed(2))
	var seven := await put(9, 9)
	print("7z: %s %s" % [seven, GameBanana.paths_of(9)])
	check("opens .7z files", seven == "" and has("custom_characters/Seven/Big.png") and not has("custom_characters/Seven/bad.exe") and not has("custom_characters/Seven/.git"))
	check("names a loose character after its mod", await put(10, 10) == "" and has("custom_characters/Mod 10/Big.png"))
	var wrong: Dictionary = files[1].duplicate()
	wrong._sMd5Checksum = "0".repeat(32)
	check("refuses a damaged download", await GameBanana.install({"_idRow": 1, "_sName": "x"}, wrong) == "download")
	wrong._sAvResult = "infected"
	check("refuses a file marked unsafe", await GameBanana.install({"_idRow": 1, "_sName": "x"}, wrong) == "unsafe")
	for path in ["custom_characters/..", "saves/slot1", "custom_characters/a/b", "../x", "custom_characters/", "mods/a:b"]:
		check("never removes " + path, not GameBanana.is_own_path(path))
	check("installs a level that isn't packed", await put(12, 12) == "" and ModInstaller.is_level(HOME.path_join("custom_levels/Mod 12.lvl")))
	check("doesn't take other data for a level", await put(13, 13) == "nothing" and not has("custom_levels/Mod 13.lvl"))
	check("knows a level pack by its levels when its description is damaged", await put(14, 14) == "" and has("level_packs/Sloppy/1.lvl"))
	var sound := {"_idRow": 12, "_sName": "Song", "_sModelName": "Sound"}
	check("a sound with the same number as a mod is something else", await GameBanana.install(sound, files[2]) == "" and GameBanana.key_of(sound) == "Sound12" and has("custom_levels/Mod 12.lvl"))
	GameBanana.remove("Sound12")
	check("removing the sound leaves the mod", GameBanana.is_installed(12) and not GameBanana.is_installed("Sound12") and not has("resource_packs/Cool Pack"))
	for category: String in GameBanana.CATEGORIES:
		check("lists " + category, (await GameBanana.get_mods(category, "NEWEST", "", 1)).get("mods", []).size() == 5)
	await test_background()
	check("cleans up after itself", not has("gamebanana_temp"))
