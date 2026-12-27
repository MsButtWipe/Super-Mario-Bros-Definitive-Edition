extends Node
## Checks the shared settings: resetting, backing up saves, and silence in the background.

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	# A folder of its own, so no real settings or saves are touched.
	var home := OS.get_user_data_dir().path_join("settings_test")
	SaveManager.delete_folder(home)
	DirAccess.make_dir_recursive_absolute(home.path_join("saves/slot_1/marathon_recordings/SMB1"))
	Global.config_path = home
	Settings.SETTINGS_DIR = home.path_join("settings.cfg")
	FileAccess.open(home.path_join("saves/slot_1/SMB1.sav"), FileAccess.WRITE).store_string("progress")
	FileAccess.open(home.path_join("saves/slot_1/marathon_recordings/SMB1/1.json"), FileAccess.WRITE).store_string("run")

	check("backing up says it worked", SaveManager.back_up())
	var made := DirAccess.get_directories_at(home.path_join("backups"))
	check("there is one backup", made.size() == 1)
	var copy := home.path_join("backups").path_join(made[0])
	check("the save is in it", FileAccess.get_file_as_string(copy.path_join("slot_1/SMB1.sav")) == "progress")
	check("so are files in folders", FileAccess.get_file_as_string(copy.path_join("slot_1/marathon_recordings/SMB1/1.json")) == "run")
	check("the save itself is still there", FileAccess.file_exists(home.path_join("saves/slot_1/SMB1.sav")))

	Settings.file.audio.music = 3
	Settings.file.video.show_fps = 1
	Settings.file.mouse.wheel = 2
	Settings.file.difficulty.inf_lives = 1
	Settings.file.controller.deadzone = 9
	Settings.file.keyboard.jump = ["Q", "W"]
	Settings.file.game.lang = "fr"
	Settings.file.visuals.resource_packs = ["Mine"]
	Settings.reset()
	check("volume is reset", Settings.file.audio.music == 10)
	check("the FPS counter is reset", Settings.file.video.show_fps == 0 and not Global.get_node("%FPSCount").visible)
	check("the mouse is reset", Settings.file.mouse.wheel == 1)
	check("lives are reset", Settings.file.difficulty.inf_lives == 0)
	check("the deadzone is reset and used", Settings.file.controller.deadzone == 5 and is_equal_approx(InputMap.action_get_deadzone("move_left_0"), 0.5))
	check("keys are reset", Settings.file.keyboard.jump == Settings.defaults.keyboard.jump)
	check("the chat still has its key and button", InputMap.has_action(OnlinePlay.CHAT_ACTION) and InputMap.action_get_events(OnlinePlay.CHAT_ACTION).size() == 2)
	check("the language stays", Settings.file.game.lang == "fr")
	check("resource packs stay on", Settings.file.visuals.resource_packs == ["Mine"])
	Settings.file.audio.music = 2
	check("the defaults themselves don't change", Settings.defaults.audio.music == 10)
	Settings.reset()
	var saved := ConfigFile.new()
	check("the reset is saved", saved.load(Settings.SETTINGS_DIR) == OK and saved.get_value("audio", "music") == 10)

	Settings.file.controller.deadzone = 0
	Settings.apply_deadzone()
	check("a resting stick never counts as held", InputMap.action_get_deadzone("move_left_0") > 0.0)

	Settings.file.audio.when_not_focused = 0
	Settings.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("silent in the background when off", AudioServer.is_bus_mute(0))
	Settings.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check("sound comes back", not AudioServer.is_bus_mute(0))
	Settings.file.audio.when_not_focused = 1
	Settings.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("not silent when on", not AudioServer.is_bus_mute(0))

	var f11 := InputEventKey.new()
	f11.physical_keycode = KEY_F11
	check("F11 is full screen", InputMap.event_is_action(f11, "fullscreen_toggle"))

	profiles()

	SaveManager.delete_folder(home)
	print("FAILURES: ", failures)
	get_tree().quit(failures)

func key_event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	return event

func button_event(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event

func keys(what: Dictionary) -> bool:
	return what.keys().all(func(action: String): return InputMap.event_is_action(key_event(what[action]), action))

## mari0 has controls of its own.
func profiles() -> void:
	Settings.reset()
	var normal := {"jump_0": KEY_Z, "run_0": KEY_X, "move_left_0": KEY_LEFT, "ui_left": KEY_LEFT, "ui_accept": KEY_Z, "portal_blue_0": KEY_V}
	var original := {"jump_0": KEY_SPACE, "run_0": KEY_SHIFT, "action_0": KEY_SHIFT, "move_left_0": KEY_A, "move_right_0": KEY_D, "move_up_0": KEY_W, "move_down_0": KEY_S,
		"portal_use_0": KEY_E, "portal_reset_0": KEY_R, "ui_left": KEY_LEFT, "ui_accept": KEY_SPACE, "pause": KEY_ESCAPE}
	check("the usual controls", keys(normal))
	Global.set_game("MARI0")
	check("mari0 has those of the original", keys(original) and not InputMap.event_is_action(key_event(KEY_Z), "jump_0") and not InputMap.event_is_action(key_event(KEY_LEFT), "move_left_0"))
	var pad := {"jump_0": JOY_BUTTON_A, "run_0": JOY_BUTTON_X, "portal_blue_0": JOY_BUTTON_LEFT_SHOULDER, "portal_orange_0": JOY_BUTTON_RIGHT_SHOULDER, "portal_reset_0": JOY_BUTTON_Y, "portal_use_0": JOY_BUTTON_B, "move_left_0": JOY_BUTTON_DPAD_LEFT}
	check("also on a controller", pad.keys().all(func(action): return InputMap.event_is_action(button_event(pad[action]), action)) and InputMap.action_get_events("move_left_0").any(func(event): return event is InputEventJoypadMotion))
	Settings.file.keyboard_mari0.jump = ["J"]
	Settings.use_controls()
	check("changing them works", keys({"jump_0": KEY_J}) and not InputMap.event_is_action(key_event(KEY_SPACE), "jump_0"))
	LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, ["keys", "pad0"] as Array[String])
	check("so does sharing them", keys({"jump_0": KEY_J}) and InputMap.event_is_action(button_event(JOY_BUTTON_Y), "portal_reset_1") and not InputMap.event_is_action(button_event(JOY_BUTTON_Y), "portal_reset_0"))
	Global.set_game("SMB1")
	check("another game changes them for everyone", keys({"jump_0": KEY_Z}) and not InputMap.event_is_action(button_event(JOY_BUTTON_Y), "portal_reset_1") and InputMap.event_is_action(button_event(JOY_BUTTON_LEFT_STICK), "portal_reset_1"))
	LocalMultiplayer.stop()
	check("the others stay as they were", keys(normal))
	Settings.keep_controls("keyboard")
	Settings.keep_controls("controller")
	var kept: Dictionary = Settings.file.duplicate_deep()
	Settings.save_settings()
	Settings.load_settings()
	Settings.use_controls()
	check("and after saving", keys(normal) and Settings.file.keyboard_mari0.jump == ["J"] and Settings.file == kept)
	Settings.keep_controls("controller")
	check("nothing changes by itself: %s" % [Settings.file.controller], Settings.file.controller == kept.controller)
	Settings.shown_profile = 1
	Settings.reset_controls("keyboard")
	check("resetting only the shown ones", Settings.file.keyboard_mari0 == Settings.defaults.keyboard_mari0 and Settings.file.keyboard == kept.keyboard and keys(original))
	Settings.shown_profile = -1
	Settings.use_controls()
	check("the account takes them along", CloudSaves.shared_settings().has("keyboard_mari0") and CloudSaves.shared_settings().keyboard_mari0.jump == ["Space"])
