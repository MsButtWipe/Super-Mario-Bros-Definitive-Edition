extends Node
## Start the local server first: node Server/test/local.mjs 8788
## Then: godot --headless --path . res://Tests/accounts.tscn -- --account-server=http://127.0.0.1:8788
## Uses its own folder, so real saves are never touched.

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func use_device(device: String) -> void:
	Global.config_path = "user://test_accounts/" + device
	GameBanana.installed = {}
	DirAccess.make_dir_recursive_absolute(Global.config_path)
	SaveManager.current_slot = 1
	SaveManager.reload_slot()

func play_to(world: int) -> void:
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.world_num = world
	SaveManager.write_save("SMB1")
	AccountManager.sync_timer.stop()

func _ready() -> void:
	SaveManager.delete_folder("user://test_accounts")
	Settings.SETTINGS_DIR = "user://test_accounts/settings.cfg"
	Global.current_campaign = "SMB1"
	Global.debugged_in = false
	AccountManager.can_replace_progress = true
	await run()
	SaveManager.delete_folder("user://test_accounts")
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

## A version up to 1.1.3 on another device saves only one slot, in its own way.
func test_older_version() -> void:
	var older := {}
	for file: String in AccountManager.pack_saves().files:
		if not file.begins_with("slot_") or file.begins_with("slot_1/"):
			older[file.trim_prefix("slot_1/")] = AccountManager.pack_saves().files[file]
	var save: Dictionary = JSON.parse_string(older["SMB1.sav"])
	save.World = 2
	older["SMB1.sav"] = JSON.stringify(save)
	var text := JSON.stringify({"format": 1, "files": older})
	var data := Marshalls.raw_to_base64(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	var answer := await AccountManager.request(HTTPClient.METHOD_PUT, AccountManager.SAVE_PATH, {"base_revision": int(AccountManager.session.revision), "data": data})
	check("an older version can still save", answer.has("revision"))
	await AccountManager.sync()
	check("its progress arrives in the first slot", AccountManager.conflict.is_empty() and Global.world_num == 2)
	check("and the other slots stay", int(JSONParser.parse_to_dict(SaveManager.save_path("SMB1", 2)).World) == 4)
	await AccountManager.sync()
	check("then every slot is in the account again", AccountManager.pack_saves().hash == AccountManager.session.synced and "slot_2/SMB1.sav" in AccountManager.pack_saves().files)

## Both devices are signed in to the same account here, and the phone is in use.
func test_choices() -> void:
	# This program is both devices, so the settings are put back by hand when changing over.
	check("settings aren't saved until they are chosen", not "settings.sav" in AccountManager.pack_saves().files and CloudSaves.choices().settings == false)
	Settings.file.audio.music = 4
	Settings.file.video.multiplier = 5
	Settings.file.touch.moved = {"A": Vector2(3, -2)}
	Settings.file.keyboard.jump = ["Q", "W"]
	Settings.file.controller.jump = [1, 0]
	Settings.file.modifiers = {"lives": 1}
	CloudSaves.choose("settings", true)
	await AccountManager.sync()
	check("then they go up", "settings.sav" in AccountManager.pack_saves().files and AccountManager.pack_saves().hash == AccountManager.session.synced)
	check("without this device's screen", not "multiplier" in FileAccess.get_file_as_string(SaveManager.saves_path("settings.sav")))
	AccountManager.sync_timer.stop()
	Settings.save_settings()
	check("saving the same settings again changes nothing", AccountManager.sync_timer.is_stopped())

	use_device("pc")
	Settings.file = Settings.defaults.duplicate_deep()
	await AccountManager.sync()
	check("another device gets them", Settings.file.audio.music == 4 and Settings.file.touch.moved == {"A": Vector2(3, -2)} and Settings.file.modifiers == {"lives": 1})
	check("with the buttons as they were", Settings.file.keyboard.jump == ["Q", "W"] and Settings.file.controller.jump == [1, 0] and Settings.file.controller.jump[0] is int)
	check("but keeps its own screen", Settings.file.video.multiplier == Settings.defaults.video.multiplier)
	var revision := int(AccountManager.session.revision)
	await AccountManager.sync()
	check("and has nothing to send back", int(AccountManager.session.revision) == revision)

	# New settings on one device and new progress on the other don't need a decision.
	Settings.file.audio.music = 7
	Settings.save_settings()
	AccountManager.sync_timer.stop()
	await AccountManager.sync()
	use_device("phone")
	Settings.file.audio.music = 4
	play_to(2)
	await AccountManager.sync()
	check("settings and progress come together", AccountManager.conflict.is_empty() and Settings.file.audio.music == 7 and SaveManager.load_save("SMB1").World == 2 and AccountManager.pack_saves().hash == AccountManager.session.synced)
	use_device("pc")
	Settings.file.audio.music = 2
	Settings.save_settings()
	AccountManager.sync_timer.stop()
	await AccountManager.sync()
	check("the other way round too", AccountManager.conflict.is_empty() and Settings.file.audio.music == 2 and SaveManager.load_save("SMB1").World == 2 and AccountManager.pack_saves().hash == AccountManager.session.synced)
	use_device("phone")
	await AccountManager.sync()

	# Leaving something out.
	CloudSaves.choose("achievements", false)
	AccountManager.sync_timer.stop()
	var pack := AccountManager.pack_saves()
	check("what isn't chosen stays out", not "slot_1/achievements.sav" in pack.files and "slot_1/SMB1.sav" in pack.files)
	check("older versions leave a save with every slot alone", '"format":3' in AccountManager.unpack_text(pack.data))
	await AccountManager.sync()
	var stars := Global.achievements
	use_device("pc")
	await AccountManager.sync()
	check("the choice comes along, and nothing is lost", not CloudSaves.choices().achievements and Global.achievements == stars and stars.contains("1") and AccountManager.conflict.is_empty())
	Global.unlock_achievement(Global.AchievementID.SMBLL_CLEAR)
	AccountManager.sync_timer.stop()
	revision = int(AccountManager.session.revision)
	await AccountManager.sync()
	check("new ones stay on the device", int(AccountManager.session.revision) == revision)
	use_device("phone")
	CloudSaves.choose("achievements", true)
	await AccountManager.sync()
	use_device("pc")
	await AccountManager.sync()
	check("choosing it again never replaces other progress without asking", not AccountManager.conflict.is_empty() and Global.achievements != stars)
	await AccountManager.resolve_conflict(true)
	check("and keeps the choice", CloudSaves.choices().achievements and "slot_1/achievements.sav" in AccountManager.pack_saves().files and AccountManager.conflict.is_empty())
	CloudSaves.choose("settings", false)
	await AccountManager.sync()
	check("settings can be taken out again", not "settings.sav" in AccountManager.pack_saves().files and AccountManager.pack_saves().hash == AccountManager.session.synced)
	SaveManager.write_save_to_file(SaveManager.load_save("SMB1").merged({"World": 6}, true), SaveManager.save_path("SMB1"))
	await AccountManager.sync()
	AccountManager.sync_timer.stop()
	use_device("phone")
	await AccountManager.sync()
	Settings.file = Settings.defaults.duplicate_deep()

func run() -> void:
	var expected := "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b"
	check("key making matches the PBKDF2 standard", AccountManager.pbkdf2("password".to_utf8_buffer(), "salt".to_utf8_buffer(), 1).hex_encode() == expected)
	for path in ["../x.sav", "a/b.sav", "C:/x.sav", "/x.sav", "account.json", "slot_1/account.json", "x.gd", "SMB1.sav", "slot_4/SMB1.sav", "slot_01/SMB1.sav", "slot_1/mods.sav", "slot_1/marathon_recordings/../x.json"]:
		check("refuses to unpack " + path, not AccountManager.is_safe_path(path))

	var player := "t%d" % (Time.get_ticks_usec() % 1000000)
	use_device("pc")
	play_to(3)
	var started := Time.get_ticks_msec()
	var made := await AccountManager.sign_up(player, "correct horse")
	print("sign-up took %d ms" % (Time.get_ticks_msec() - started))
	check("sign up gives a recovery code", made.has("recovery_code") and AccountManager.is_signed_in())
	await AccountManager.sync()
	check("progress is uploaded", int(AccountManager.session.revision) == 1)

	use_device("phone")
	check("another device starts signed out", not AccountManager.is_signed_in())
	check("wrong password is refused", (await AccountManager.log_in(player, "wrong")).get("error") == "wrong_login")
	await AccountManager.log_in(player.to_upper(), "correct horse")
	await AccountManager.sync()
	check("an empty slot receives the progress", Global.world_num == 3 and AccountManager.is_signed_in())
	play_to(5)
	await AccountManager.sync()
	check("new progress is uploaded", int(AccountManager.session.revision) == 2)

	use_device("pc")
	await AccountManager.sync()
	check("the first device catches up", Global.world_num == 5)
	GameBanana.installed = {"7": {"name": "Seven", "file": 70, "date": 1, "paths": []}}
	Global.unlock_achievement(Global.AchievementID.SMB1_CLEAR)
	AccountManager.sync_timer.stop()
	await AccountManager.sync()
	check("mods and achievements go up at once", int(AccountManager.session.revision) >= 3 and AccountManager.pack_saves().hash == AccountManager.session.synced)
	var revision := int(AccountManager.session.revision)
	use_device("phone")
	check("the other device has neither yet", not Global.achievements.contains("1") and GameBanana.missing_mods().is_empty())
	await AccountManager.sync()
	check("then it has the achievement, and knows about the mod", Global.achievements.contains("1") and GameBanana.missing_mods() == {"7": 70})
	use_device("pc")
	play_to(6)

	use_device("phone")
	play_to(7)
	await AccountManager.sync()
	use_device("pc")
	await AccountManager.sync()
	check("two different saves are a conflict", not AccountManager.conflict.is_empty())
	check("a conflict changes nothing by itself", SaveManager.load_save("SMB1").World == 6)
	await AccountManager.resolve_conflict(true)
	check("keeping this device uploads it", AccountManager.conflict.is_empty() and int(AccountManager.session.revision) == revision + 2)

	use_device("phone")
	play_to(8)
	await AccountManager.sync()
	await AccountManager.resolve_conflict(false)
	check("using the account replaces this device", Global.world_num == 6)
	check("replaced progress is backed up", JSONParser.parse_to_dict("user://test_accounts/phone/saves/backup/slot_1/SMB1.sav").World == 8)

	await test_choices()
	SaveManager.select_slot(2)
	check("another slot has the same sign-in", AccountManager.is_signed_in())
	play_to(4)
	await AccountManager.sync()
	check("and goes into the account too", "slot_2/SMB1.sav" in AccountManager.pack_saves().files and AccountManager.pack_saves().hash == AccountManager.session.synced)
	SaveManager.select_slot(1)
	await test_older_version()
	AccountManager.can_replace_progress = false
	var fixed := await AccountManager.recover(player, made.recovery_code, "new password")
	check("recovery code sets a new password", fixed.has("recovery_code") and fixed.recovery_code != made.recovery_code)
	use_device("pc")
	await AccountManager.sync()
	check("recovery signs out other devices", not AccountManager.is_signed_in() and SaveManager.load_save("SMB1").World == 6)
	await AccountManager.log_in(player, "new password")
	check("deleting needs the password", (await AccountManager.delete_account("nope")).has("error") and AccountManager.is_signed_in())
	check("account can be deleted", not (await AccountManager.delete_account("new password")).has("error") and not AccountManager.is_signed_in())
	check("deleting the account keeps local progress", SaveManager.load_save("SMB1").World == 6)
	AccountManager.server_url = "http://127.0.0.1:1"
	check("no connection is reported", (await AccountManager.log_in(player, "x")).get("error") == "offline")
