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

func run() -> void:
	var expected := "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b"
	check("key making matches the PBKDF2 standard", AccountManager.pbkdf2("password".to_utf8_buffer(), "salt".to_utf8_buffer(), 1).hex_encode() == expected)
	for path in ["../x.sav", "a/b.sav", "C:/x.sav", "/x.sav", "account.json", "x.gd", "marathon_recordings/../x.json"]:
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
	check("mods and achievements go up at once", int(AccountManager.session.revision) >= 3 and AccountManager.pack_slot().hash == AccountManager.session.synced)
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
	check("replaced progress is backed up", JSONParser.parse_to_dict("user://test_accounts/phone/saves/backup_slot_1/SMB1.sav").World == 8)

	SaveManager.select_slot(2)
	check("another slot has its own sign-in", not AccountManager.is_signed_in())
	SaveManager.select_slot(1)
	check("the first slot is still signed in", AccountManager.is_signed_in())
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
