extends Node
## Start the local server first: node Server/test/local.mjs 8788. It brings a pretend Google at 8988.
## godot --headless --path . res://Tests/import.tscn -- --account-server=http://127.0.0.1:8788 --drive-server=http://127.0.0.1:8988
## Needs a real copy of the game in BundledRom. Uses its own folder, so real saves are never touched.

const FOLDER := "user://test_import/"

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func use_device(device: String, imported: bool) -> void:
	Global.config_path = FOLDER + device
	DirAccess.make_dir_recursive_absolute(Global.config_path)
	Global.rom_path = Global.BUNDLED_ROM_PATH if imported else ""
	SaveManager.current_slot = 1
	SaveManager.reload_slot()

func _ready() -> void:
	SaveManager.delete_folder(FOLDER)
	Settings.SETTINGS_DIR = FOLDER + "settings.cfg"
	Global.current_campaign = "SMB1"
	ImportTransfer.browser = PretendBrowser.agree
	var original := FileAccess.get_file_as_bytes(Global.BUNDLED_ROM_PATH)
	check("there is a copy to test with", ROMVerifier.is_valid_copy(original))
	test_messages()
	await test_nearby(original)
	await test_drive(original)
	SaveManager.delete_folder(FOLDER)
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func key(letter: String) -> PackedByteArray:
	return letter.sha256_buffer()

func test_messages() -> void:
	var packet := NearbyCopy.close_message(key("a"), {"t": "find", "game": "smb"})
	check("a message can be read with the same key", NearbyCopy.open_message(key("a"), packet).get("t") == "find")
	check("another account's key can't read it", NearbyCopy.open_message(key("b"), packet).is_empty())
	check("the text isn't readable in between", not packet.get_string_from_ascii().contains("find"))
	var refused := true
	for i in packet.size():
		var changed := packet.duplicate()
		changed[i] ^= 1
		refused = refused and NearbyCopy.open_message(key("a"), changed).is_empty()
	check("a changed message is ignored, whichever byte it is", refused)
	check("nonsense is ignored", NearbyCopy.open_message(key("a"), PackedByteArray()).is_empty() and NearbyCopy.open_message(key("a"), "x".repeat(64).to_utf8_buffer()).is_empty())
	check("a cable without a router and large networks are asked all at once", NearbyCopy.places_nearby(["127.0.0.1", "8.8.8.8", "169.254.7.7"]) == ["169.254.255.255", "255.255.255.255"]
		and NearbyCopy.places_nearby(["10.0.3.2", "192.168.1.7"]).slice(508) == ["10.0.3.255", "10.0.7.255", "10.0.15.255", "10.0.31.255", "10.0.63.255", "10.0.127.255", "10.0.255.255", "10.1.255.255", "10.3.255.255", "10.7.255.255", "10.15.255.255", "10.31.255.255", "10.63.255.255", "10.127.255.255", "10.255.255.255", "192.168.1.255", "192.168.3.255", "192.168.7.255", "192.168.15.255", "192.168.31.255", "192.168.63.255", "192.168.127.255", "192.168.255.255", "255.255.255.255"] and NearbyCopy.places_nearby(["127.0.0.1", "8.8.8.8"]).is_empty())
	var nearby := NearbyCopy.addresses_nearby(["127.0.0.1", "8.8.8.8", "fe80::1", "169.254.1.1", "192.168.1.7", "192.168.1.9", "10.0.0.2"])
	check("only private networks are searched, once each", nearby.size() == 508 and "192.168.1.1" in nearby and "10.0.0.254" in nearby and not "8.8.8.1" in nearby)

func only_here(copy: NearbyCopy, port: int) -> void:
	copy.look_wait = 1000.0
	copy.target_port = port
	copy.to_ask.assign(["127.0.0.1"])

func test_nearby(original: PackedByteArray) -> void:
	var giver := NearbyCopy.new()
	var stranger := NearbyCopy.new()
	var taker := NearbyCopy.new()
	var got: Array[PackedByteArray] = []
	for copy in [giver, stranger, taker]:
		add_child(copy)
	taker.arrived.connect(func(bytes): got.append(bytes))
	stranger.arrived.connect(func(_bytes): got.append("stolen".to_utf8_buffer()))
	check("nothing is sent without an account", not giver.give(original, []))
	giver.give(original, [key("other slot"), key("mine")] as Array[PackedByteArray])
	var port := giver.socket.get_local_port()
	only_here(giver, 1)
	giver.to_ask.clear()
	stranger.look_for(key("stranger"))
	only_here(stranger, port)
	await get_tree().create_timer(1.0).timeout
	check("another account gets nothing", got.is_empty() and stranger.size == 0 and not giver.delivered)
	taker.look_for(key("mine"))
	only_here(taker, port)
	var started := Time.get_ticks_msec()
	while got.is_empty() and Time.get_ticks_msec() - started < 8000:
		await get_tree().process_frame
	print("copying took %d ms" % (Time.get_ticks_msec() - started))
	check("the other device receives exactly the same file", got.size() == 1 and got[0] == original)
	await get_tree().create_timer(0.3).timeout
	check("the sender knows that it arrived", giver.delivered)

	# The device with the file finds the other one just as well, for when only that way is open.
	got.clear()
	giver.stop()
	taker.look_for(key("mine"))
	only_here(taker, 1)
	taker.to_ask.clear()
	giver.give(original, [key("mine")] as Array[PackedByteArray])
	only_here(giver, taker.socket.get_local_port())
	started = Time.get_ticks_msec()
	while got.is_empty() and Time.get_ticks_msec() - started < 8000:
		await get_tree().process_frame
	check("it also works when only the sender can find the other", got.size() == 1 and got[0] == original)

	# The sender disappears halfway.
	got.clear()
	taker.look_for(key("mine"))
	only_here(taker, 1)
	taker.size = original.size()
	taker.other = ["127.0.0.1", 9]
	taker.silence = NearbyCopy.GIVE_UP_AFTER
	await get_tree().process_frame
	await get_tree().process_frame
	check("a lost sender is looked for again", taker.other.is_empty() and taker.is_processing())
	for copy in [giver, stranger, taker]:
		copy.queue_free()

func test_drive(original: PackedByteArray) -> void:
	var player := "i%d" % (Time.get_ticks_usec() % 1000000)
	use_device("pc", true)
	await AccountManager.sign_up(player, "correct horse")
	while ImportTransfer.working:
		await get_tree().process_frame
	check("signing in notes that the player has imported", ImportTransfer.has_imported() and ImportTransfer.can_link() and not ImportTransfer.is_linked())
	check("the device gets the key for the same Wi-Fi", ImportTransfer.all_keys() == [ImportTransfer.pair_key()] and ImportTransfer.pair_key().size() == 32)
	check("an unlinked drive isn't used", await ImportTransfer.save_to_drive() == "drive_not_linked")
	check("linking works", await ImportTransfer.link_drive() == "" and ImportTransfer.is_linked())
	check("a linked drive without a copy says so", (await ImportTransfer.find_in_drive()).error == "not_in_drive")
	await ImportTransfer.keep_up()
	check("the copy is saved to the drive", AccountManager.session.get("in_drive") == true)
	check("saving again doesn't fail", await ImportTransfer.save_to_drive() == "")
	var pc_key := ImportTransfer.pair_key()

	use_device("phone", false)
	check("a new device knows nothing yet", ImportTransfer.note().is_empty())
	await AccountManager.log_in(player, "correct horse")
	check("after signing in it knows about the import and the drive", await ImportTransfer.refresh() == "" and ImportTransfer.has_imported() and ImportTransfer.is_linked())
	check("both devices share the key", ImportTransfer.pair_key() == pc_key)
	var found := await ImportTransfer.find_in_drive()
	check("it downloads exactly the same file", found.error == "" and found.bytes == original)

	# A damaged newer file in the drive must not hide the good one.
	var answer := await ImportTransfer.ask_server(HTTPClient.METHOD_POST, "/drive/token")
	await ImportTransfer.upload(answer.access_token, "damaged".to_utf8_buffer())
	found = await ImportTransfer.find_in_drive()
	check("a damaged file in the drive is passed over", found.error == "" and found.bytes == original)
	var real := ImportTransfer.drive_server
	ImportTransfer.drive_server = "http://127.0.0.1:1"
	check("an unreachable drive is reported", (await ImportTransfer.find_in_drive()).error == "drive_offline")
	ImportTransfer.drive_server = real

	DirAccess.make_dir_recursive_absolute(Global.config_path.path_join("custom_levels"))
	FileAccess.open(Global.config_path.path_join("custom_levels/drive.lvl"), FileAccess.WRITE).store_string("mine")
	check("own mods are saved to the drive", (await OwnMods.sync()).error == "")
	DirAccess.remove_absolute(Global.config_path.path_join("custom_levels/drive.lvl"))
	FileAccess.open(Global.config_path.path_join("custom_levels/second.lvl"), FileAccess.WRITE).store_string("mine too")
	var mods := await OwnMods.sync()
	check("and come back from it", mods.error == "" and mods.got == 1 and mods.saved == 2 and FileAccess.get_file_as_string(Global.config_path.path_join("custom_levels/drive.lvl")) == "mine")
	found = await ImportTransfer.find_in_drive()
	check("they are never taken for the import", found.error == "" and found.bytes == original)
	check("unlinking works from any device", await ImportTransfer.unlink_drive() == "" and not ImportTransfer.is_linked())
	use_device("pc", true)
	check("the other device can't use the drive anymore", (await ImportTransfer.find_in_drive()).error == "drive_not_linked")
	get_tree().create_timer(0.2).timeout.connect(ImportTransfer.stop_linking)
	check("linking can be cancelled", await ImportTransfer.link_drive() == "cancelled")
	await AccountManager.delete_account("correct horse")
	check("deleting the account forgets the key", ImportTransfer.all_keys().is_empty())
