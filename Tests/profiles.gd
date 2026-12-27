extends Node
## Checks the player profiles: their own saves, settings and mods, the sign-ins of version 1.1.3, and the menu.
## Uses its own folder, so real saves are never touched.

const Profiles := preload("res://Scripts/Classes/Profiles.gd")
const HOME := "user://test_profiles"

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)

func save_at(world: int) -> String:
	var save: Dictionary = SaveManager.SAVE_TEMPLATE.duplicate(true)
	save.World = world
	return JSON.stringify(save)

func start_over() -> void:
	SaveManager.delete_folder(HOME)
	DirAccess.make_dir_recursive_absolute(HOME)
	Global.shared_path = HOME
	Global.config_path = HOME
	Settings.SETTINGS_DIR = HOME.path_join("settings.cfg")
	SaveManager.current_slot = 1
	Settings.file.game.save_slot = 1
	GameBanana.installed = {}

func _ready() -> void:
	Global.debugged_in = false
	Global.current_campaign = "SMB1"
	AccountManager.server_url = ""
	# The game still applies the settings it started with.
	for i in 3:
		await get_tree().physics_frame
	start_over()
	test_first()
	test_older_sign_ins()
	test_damaged_list()
	start_over()
	await test_menu()
	SaveManager.delete_folder(HOME)
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func test_first() -> void:
	write(HOME.path_join("saves/slot_1/SMB1.sav"), save_at(5))
	write(HOME.path_join("custom_levels/mine.lvl"), "level")
	Settings.file.audio.music = 3
	Settings.file.game.lang = "de"
	Settings.file.game.characters = [5, 1, 2, 3]
	Settings.file.modifiers = {"lives": 1}
	Settings.save_settings()
	SaveManager.reload_slot()
	check("what is there is the first profile", SaveManager.profiles() == ["1"] and SaveManager.profile() == "1" and Global.world_num == 5)
	check("without a name it is called player 1: " + SaveManager.profile_name(), "1" in SaveManager.profile_name())
	var id := SaveManager.add_profile("Second")
	check("another one can be added", id == "2" and SaveManager.profiles() == ["1", "2"] and SaveManager.profile() == "1")
	check("and chosen", SaveManager.choose_profile("2") and SaveManager.profile() == "2" and SaveManager.profile_name() == "Second")
	check("it has its own folder", Global.config_path == HOME.path_join("profiles/2") and DirAccess.dir_exists_absolute(Global.config_path.path_join("custom_levels")))
	check("it starts without saves or mods", SaveManager.is_empty() and Global.world_num == 1 and DirAccess.get_files_at(Global.config_path.path_join("custom_levels")).is_empty())
	check("with the settings of the one before", Settings.file.audio.music == 3 and Settings.file.game.lang == "de")
	check("but not its characters and modifiers", not Settings.file.game.has("characters") and Settings.file.get("modifiers", {}).is_empty())
	check("the import is there for everyone", Global.pack_path(Global.ROM_PACK_NAME) == HOME.path_join("resource_packs/BaseAssets") and Global.pack_path("Other") == HOME.path_join("profiles/2/resource_packs/Other"))
	check("mods with code come from it too", _ModLoaderPath.Profiles.active_folder(HOME).path_join("mods") == Global.config_path.path_join("mods"))
	Settings.file.audio.music = 8
	Settings.save_settings()
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.world_num = 7
	SaveManager.write_save("SMB1")
	Global.current_game_mode = Global.GameMode.NONE
	SaveManager.select_slot(2)
	GameBanana.installed = {"9": {"name": "Nine", "file": 90, "date": 1, "paths": []}}
	GameBanana.save_record()
	write(Global.config_path.path_join("mods/code.zip"), "x")
	check("other mods with code need a new start", SaveManager.needs_restart())
	SaveManager.choose_profile("1")
	check("the first one is as it was", Global.world_num == 5 and SaveManager.current_slot == 1 and Settings.file.audio.music == 3 and Settings.file.modifiers == {"lives": 1} and GameBanana.installed.is_empty())
	SaveManager.choose_profile("2")
	check("so is the second", SaveManager.current_slot == 2 and Settings.file.audio.music == 8 and GameBanana.is_installed(9))
	SaveManager.select_slot(1)
	check("with its progress", Global.world_num == 7)
	check("the one in use can't be deleted", not SaveManager.delete_profile("2"))
	SaveManager.choose_profile("1")
	check("the first one neither", not SaveManager.delete_profile("1") and FileAccess.file_exists(HOME.path_join("custom_levels/mine.lvl")))
	var third := SaveManager.add_profile("")
	check("deleting takes only that one", SaveManager.delete_profile("2") and SaveManager.profiles() == ["1", third] and not DirAccess.dir_exists_absolute(HOME.path_join("profiles/2")) and FileAccess.file_exists(HOME.path_join("saves/slot_1/SMB1.sav")))

func test_older_sign_ins() -> void:
	start_over()
	for slot in [1, 2, 3]:
		write(HOME.path_join("saves/slot_%d/SMB1.sav" % slot), save_at(slot + 1))
		write(HOME.path_join("saves/slot_%d/mods.sav" % slot), '{"mods":{"%d":{}}}' % slot)
		write(HOME.path_join("saves/slot_%d/account.json" % slot), JSON.stringify({"username": ["Ann", "Bob", "ann"][slot - 1], "token": "t%d" % slot, "revision": 4, "synced": "x", "files": {"SMB1.sav": "a", "mods.sav": "b"}}))
	SaveManager.current_slot = 1
	SaveManager.move_sign_ins()
	SaveManager.reload_slot()
	check("the slot in use gives its account to the profile", AccountManager.session.username == "Ann" and AccountManager.session.token == "t1" and SaveManager.profile_name("1") == "Ann")
	check("with what was synced", AccountManager.session.files.keys() == ["slot_1/SMB1.sav", "mods.sav"] and int(AccountManager.session.slot) == 1)
	check("its list of mods comes along", GameBanana.account_mods().has("1"))
	check("a slot with the same account stays", int(SaveManager.load_save("SMB1").World) == 2 and FileAccess.get_file_as_string(HOME.path_join("saves/slot_3/SMB1.sav")) == save_at(4) and not FileAccess.file_exists(HOME.path_join("saves/slot_3/account.json")))
	check("another account becomes a profile", SaveManager.profiles() == ["1", "2"] and SaveManager.profile_name("2") == "Bob" and SaveManager.slot_is_empty(2))
	check("a copy of everything was made first", DirAccess.get_directories_at(HOME.path_join("backups")).size() == 1)
	SaveManager.choose_profile("2")
	check("with its progress, account and mods", Global.world_num == 3 and AccountManager.session.token == "t2" and GameBanana.account_mods().has("2") and AccountManager.session.files.has("slot_1/SMB1.sav"))
	var before := DirAccess.get_directories_at(HOME.path_join("backups")).size()
	SaveManager.choose_profile("1")
	check("it only happens once", SaveManager.profiles().size() == 2 and AccountManager.session.token == "t1" and DirAccess.get_directories_at(HOME.path_join("backups")).size() == before)

func test_damaged_list() -> void:
	write(HOME.path_join("profiles.json"), "{oops")
	check("a damaged list hides no profile", SaveManager.profiles() == ["1", "2"] and SaveManager.profile() == "1")
	write(HOME.path_join("profiles.json"), '{"active":"../..","names":{"../..":"x","77":"y"}}')
	check("only real profiles count", SaveManager.profiles() == ["1", "2"] and SaveManager.profile() == "1")

func texts(menu: Control) -> Array:
	return menu.rows.map(func(row): return row.label.text)

func test_menu() -> void:
	var menu: Control = preload("res://Scripts/UI/ProfileMenu.gd").new()
	add_child(menu)
	menu.open()
	check("the menu shows the profile in use first", menu.selected_index == 0 and menu.rows.size() == 4)
	menu.go_to("new")
	menu.start_editing("name")
	menu.type_text("A name that is too long")
	check("names stay short", menu.values.name.length() == menu.NAME_LENGTH)
	menu.values.name = ""
	AccountManager.busy = true
	menu.create()
	check("it waits for the account", menu.message_is_error and SaveManager.profiles().size() == 1)
	AccountManager.busy = false
	for i in 5:
		SaveManager.add_profile("P%d" % i)
	menu.go_to("profiles")
	check("there can be six", SaveManager.profiles().size() == 6 and not menu.rows.any(func(row): return row.text == "PROFILE_NEW"))
	for i in 3:
		await get_tree().process_frame
	check("all of them fit on the screen: %d" % menu.get_child(0).get_child(0).get_combined_minimum_size().y, menu.get_child(0).get_child(0).get_combined_minimum_size().y <= 232)
	start_finds_mods()
	menu.go_to("rename")
	menu.values.name = " Rosie "
	menu.give_name()
	check("a new name is shown", "ROSIE" in texts(menu)[0])
	menu.go_to("delete")
	check("the first and the one in use aren't offered", menu.rows.size() == 6)
	menu.rows[0].action.call()
	check("deleting asks first", SaveManager.profiles().size() == 6 and menu.message_is_error)
	menu.select_row(1)
	menu.rows[0].action.call()
	check("moving away takes the question back", SaveManager.profiles().size() == 6)
	menu.rows[0].action.call()
	check("then it is gone", SaveManager.profiles().size() == 5 and not "2" in SaveManager.profiles())
	await get_tree().process_frame
	menu.free()

## The very first script decides whether mods can change the others, so it has to look in the same folder.
func start_finds_mods() -> void:
	var patch: Node = load("res://addons/game_patch/game_patch.gd").new()
	patch.folder = Global.shared_path.path_join("patch")
	var before: Dictionary = Global.Profiles.read(Global.shared_path)
	var agrees := true
	var found := []
	var mod: String = Global.Profiles.folder(Global.shared_path, "3").path_join("mods/Test-Start.zip")
	DirAccess.make_dir_recursive_absolute(mod.get_base_dir())
	FileAccess.open(mod, FileAccess.WRITE).store_string("mod")
	for id: String in ["1", "2", "3"]:
		Global.Profiles.choose(Global.shared_path, id)
		agrees = agrees and patch.profile_folder() == Global.Profiles.active_folder(Global.shared_path)
		if patch.has_mods():
			found.append(id)
	check("the start looks at the mods of the profile in use: %s" % [found], agrees and found == ["3"])
	for text in ["broken", "[]", '{"active": "9"}', '{"active": "../2"}', '{"active": null}']:
		FileAccess.open(Global.shared_path.path_join("profiles.json"), FileAccess.WRITE).store_string(text)
		agrees = agrees and patch.profile_folder() == Global.Profiles.active_folder(Global.shared_path)
	check("also with a damaged list", agrees and patch.profile_folder() == Global.shared_path)
	DirAccess.remove_absolute(mod)
	Global.Profiles.write(Global.shared_path, before)
	patch.free()
