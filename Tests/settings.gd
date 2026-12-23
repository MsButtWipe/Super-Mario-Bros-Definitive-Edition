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

	SaveManager.delete_folder(home)
	print("FAILURES: ", failures)
	get_tree().quit(failures)
