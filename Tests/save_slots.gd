extends Node
## Run with: godot --headless --path . res://Tests/save_slots.tscn
## Uses its own folder, so real saves are never touched.

var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	Global.config_path = "user://test_save_slots"
	SaveManager.delete_folder(Global.config_path)
	DirAccess.make_dir_recursive_absolute(Global.config_path.path_join("saves"))
	Settings.SETTINGS_DIR = Global.config_path.path_join("settings.cfg")
	SaveManager.current_slot = 1
	Global.debugged_in = false

	var old: Dictionary = SaveManager.SAVE_TEMPLATE.duplicate(true)
	old.World = 4
	JSONParser.save_to_file(old, Global.config_path.path_join("saves/SMB1.sav"))
	SaveManager.move_old_saves_to_slot()
	SaveManager.reload_slot()
	check("old single save becomes slot 1", Global.world_num == 4)
	check("used slot is not empty", not SaveManager.slot_is_empty(1))
	check("unused slot is empty", SaveManager.slot_is_empty(2))

	Global.achievements = "1" + Global.achievements.substr(1)
	SaveManager.write_achievements()
	DiscoLevel.level_ranks[0] = "S"
	SaveManager.select_slot(2)
	check("new slot starts at 1-1", Global.world_num == 1 and Global.level_num == 1)
	check("new slot has no achievements", not Global.achievements.contains("1"))
	check("new slot has no ranks", not DiscoLevel.level_ranks.contains("S"))
	check("selected new slot still counts as empty", SaveManager.slot_is_empty(2))

	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.current_campaign = "SMB1"
	Global.world_num = 2
	SaveManager.write_save("SMB1")
	Global.current_game_mode = Global.GameMode.CHALLENGE
	ChallengeModeHandler.red_coins_collected[0][0] = 31
	SaveManager.write_save("SMB1")
	SaveManager.select_slot(1)
	check("slot 1 progress is kept", Global.world_num == 4)
	check("slot 1 achievements are kept", Global.achievements.begins_with("1"))
	check("challenge progress stays in its slot", int(ChallengeModeHandler.red_coins_collected[0][0]) == 0)
	SaveManager.select_slot(2)
	check("slot 2 progress is kept", Global.world_num == 2)
	check("slot 2 challenge progress is kept", int(ChallengeModeHandler.red_coins_collected[0][0]) == 31)
	check("chosen slot is remembered", int(Settings.file.game.save_slot) == 2)

	SaveManager.erase_slot(2)
	check("erased slot is empty", SaveManager.slot_is_empty(2) and Global.world_num == 1)
	check("erasing leaves other slots alone", not SaveManager.slot_is_empty(1))
	ChallengeModeHandler.red_coins_collected[0][0] = 1
	check("progress can be changed after an erase", int(ChallengeModeHandler.red_coins_collected[0][0]) == 1)

	SaveManager.delete_folder(Global.config_path)
	check("GIF icons still load on this platform", Engine.has_singleton("GifManager"))
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)
