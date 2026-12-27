extends Node

const SLOT_COUNT := 3

## Emitted after the active save slot changed and its progress was loaded.
signal slot_changed

## Emitted after any progress was written to the active slot.
signal progress_saved

## Off while playing something that is separate from the story, such as a race between players.
var saves_progress := true

## The save slot in use, from 1 to SLOT_COUNT. Each slot holds the progress for every campaign and mode.
var current_slot := 1

var visited_levels := "1000000000000000000000000000000010000000000000000000"

var current_file := {}

const SAVE_TEMPLATE := {
	"World": 1,
	"Level": 1,
	"Lives": 3,
	"Coins": 0,
	"Score": 0,
	"GameWin": false,
	"PowerStates": "0000",
	"LevelsVisited": "1000000000000000000000000000000000000000000000000000",
	"BestAnyTime": 0.0,
	"BestWarplessTime": 0.0,
	"ClearedBooLevels": "00000000",
	"ChallengeScores": [
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0]
	],
	"RedCoins": [
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0],
		[0.0, 0.0, 0.0, 0.0]
	],
	"BooBestTimes": [
		-1.0, -1.0, -1.0, -1.0,
		-1.0, -1.0, -1.0, -1.0
	],
	"HighScore": 0,
	"ExtraWorldWin": false,
	"SecondQuest": false,
	"Modified": false
}


func _ready() -> void:
	current_slot = clampi(int(Settings.file.game.get("save_slot", 1)), 1, SLOT_COUNT)
	move_old_saves_to_slot()
	verify_saves()
	load_achievements()

## Path of something that belongs to a save slot. Uses the active slot unless one is given.
func slot_path(file := "", slot := current_slot) -> String:
	return Global.config_path.path_join("saves/slot_%d" % slot).path_join(file)

func save_path(campaign: String, slot := current_slot) -> String:
	return slot_path(campaign + ".sav", slot)

func recordings_path(campaign: String, slot := current_slot) -> String:
	return slot_path("marathon_recordings/" + campaign, slot)

## Remastered kept a single set of saves. If those files are here, they become slot 1.
func move_old_saves_to_slot() -> void:
	if DirAccess.dir_exists_absolute(slot_path("", 1)):
		return
	DirAccess.make_dir_recursive_absolute(slot_path("", 1))
	var old_dir: String = Global.config_path.path_join("saves")
	for file in DirAccess.get_files_at(old_dir):
		if file.ends_with(".sav"):
			DirAccess.rename_absolute(old_dir.path_join(file), slot_path(file, 1))
	var old_achievements: String = Global.config_path.path_join("achievements.sav")
	if FileAccess.file_exists(old_achievements):
		DirAccess.rename_absolute(old_achievements, slot_path("achievements.sav", 1))
	var old_recordings: String = Global.config_path.path_join("marathon_recordings")
	if DirAccess.dir_exists_absolute(old_recordings):
		DirAccess.rename_absolute(old_recordings, slot_path("marathon_recordings", 1))

func select_slot(slot: int) -> void:
	current_slot = clampi(slot, 1, SLOT_COUNT)
	Settings.file.game.save_slot = current_slot
	Settings.save_settings()
	reload_slot()

## Loads everything held in memory again from the active slot.
func reload_slot() -> void:
	DiscoLevel.level_ranks = "Z".repeat(DiscoLevel.level_ranks.length())
	SpeedrunHandler.best_time_campaign = ""
	verify_saves()
	load_achievements()
	apply_save(load_save(Global.current_campaign))
	slot_changed.emit()

func slot_is_empty(slot: int) -> bool:
	for campaign in Global.CAMPAIGNS:
		var path := save_path(campaign, slot)
		if FileAccess.file_exists(path):
			var save := JSONParser.parse_to_dict(path)
			for key in SAVE_TEMPLATE:
				# LevelsVisited is skipped, because a fresh save can start with either of two values.
				if not key in ["LevelsVisited", "Modified"] and save.get(key, SAVE_TEMPLATE[key]) != SAVE_TEMPLATE[key]:
					return false
			if save.has("Battle") or save.has("Chamber"):
				return false
			if str(save.get("Ranks", "")).replace("Z", "") != "":
				return false
	return slot_achievements(slot).count("1") == 0

func slot_achievements(slot: int) -> String:
	var path := slot_path("achievements.sav", slot)
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path)
	return ""

func erase_slot(slot: int) -> void:
	delete_folder(slot_path("", slot))
	DirAccess.make_dir_recursive_absolute(slot_path("", slot))
	if slot == current_slot:
		Global.clear_saved_values()
		reload_slot()

func delete_folder(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	for folder in directory.get_directories():
		# A link is only removed itself, never what it points to.
		if directory.is_link(folder):
			directory.remove(folder)
		else:
			delete_folder(path.path_join(folder))
	for file in directory.get_files():
		directory.remove(file)
	DirAccess.remove_absolute(path)

## Copies every slot into the backups folder. Returns whether it worked.
func back_up() -> bool:
	var time := Time.get_datetime_string_from_system().replace("T", "-").replace(":", "")
	return copy_folder(Global.config_path.path_join("saves"), Global.config_path.path_join("backups/saves-" + time))

func copy_folder(from: String, to: String) -> bool:
	var directory := DirAccess.open(from)
	if directory == null or DirAccess.make_dir_recursive_absolute(to) != OK:
		return false
	for file in directory.get_files():
		if directory.copy(from.path_join(file), to.path_join(file)) != OK:
			return false
	for folder in directory.get_directories():
		if not copy_folder(from.path_join(folder), to.path_join(folder)):
			return false
	return true

func write_save_to_file(json: Dictionary, path: String) -> void:
	JSONParser.save_to_file(json, path)
	progress_saved.emit()

## mari0 goes through the levels of Super Mario Bros. with a save of its own.
func save_of(campaign: String) -> String:
	return Global.game_id() if campaign == Global.current_campaign else campaign

func load_save(campaign := "SMB1") -> Dictionary:
	var path := save_path(save_of(campaign))
	if FileAccess.file_exists(path) == false:
		JSONParser.save_to_file(SAVE_TEMPLATE, path)
	current_file = JSONParser.parse_to_dict(path)
	return current_file

func verify_saves() -> void:
	DirAccess.make_dir_recursive_absolute(slot_path())
	for campaign in Global.CAMPAIGNS:
		if FileAccess.file_exists(save_path(campaign)) == false:
			JSONParser.save_to_file(SAVE_TEMPLATE, save_path(campaign))

func write_save(campaign: String = Global.current_campaign, force := false) -> void:
	if (Global.debugged_in and not force) or not saves_progress:
		return
	var save = null
	var save_json = {}
	if Global.in_custom_campaign():
		campaign = Global.current_custom_campaign
	var path = save_path(save_of(campaign))
	if FileAccess.file_exists(path):
		save_json = JSONParser.parse_to_dict(path)
	else:
		save_json = SAVE_TEMPLATE.duplicate(true)
	match Global.current_game_mode:
		Global.GameMode.CAMPAIGN:
			if Global.high_score < Global.score and not Modifiers.used:
				Global.high_score = Global.score
			save_json["World"] = Global.world_num
			save_json["Level"] = Global.level_num
			save_json["Lives"] = Global.lives
			save_json["Coins"] = Global.coins
			save_json["Score"] = Global.score
			save_json["GameWin"] = Global.game_beaten
			save_json["PowerStates"] = Global.player_power_states.left(4) if Global.player_power_states.ends_with("0000") else Global.player_power_states
			save_json["LevelsVisited"] = visited_levels
			save_json["HighScore"] = Global.high_score
			save_json["ExtraWorldWin"] = Global.extra_worlds_win
			save_json["SecondQuest"] = Global.second_quest
			save_json["Modified"] = Modifiers.used
			if Global.in_custom_campaign():
				save_json["LevelIdx"] = Global.custom_level_idx
		Global.GameMode.CHALLENGE:
			save_json["ChallengeScores"] = ChallengeModeHandler.top_challenge_scores
			save_json["RedCoins"] = ChallengeModeHandler.red_coins_collected
		Global.GameMode.BOO_RACE:
			save_json["ClearedBooLevels"] = BooRaceHandler.cleared_boo_levels
			save_json["BooBestTimes"] = BooRaceHandler.best_times
		Global.GameMode.MARATHON:
			save_json["BestAnyTime"] = SpeedrunHandler.marathon_best_any_time
			save_json["BestWarplessTime"] = SpeedrunHandler.marathon_best_warpless_time
		_:
			pass
	if Global.current_game_mode == Global.GameMode.DISCO:
		save_json["Ranks"] = DiscoLevel.level_ranks
		save_json["LevelsVisited"] = visited_levels
	
	JSONParser.save_to_file(save_json, path)
	progress_saved.emit()

func apply_save(json := {}) -> void:
	# Saves from another version can lack some entries.
	json = SAVE_TEMPLATE.duplicate(true).merged(json, true)
	
	Global.world_num = json.get_or_add("World", 1)
	if Global.world_num < 1:
		Global.world_num = 1
	Global.level_num = json.get_or_add("Level", 1)
	print([Global.world_num, Global.level_num])
	Global.lives = json["Lives"]
	Global.coins = json["Coins"]
	Global.score = json["Score"]
	
	ChallengeModeHandler.red_coins_collected = json["RedCoins"].duplicate(true)
	ChallengeModeHandler.top_challenge_scores = json["ChallengeScores"].duplicate(true)
	BooRaceHandler.cleared_boo_levels = json["ClearedBooLevels"]
	Global.player_power_states = json["PowerStates"]
	Global.game_beaten = json["GameWin"]
	for i in json["LevelsVisited"].length():
		visited_levels[i] = json["LevelsVisited"][i]
	Global.extra_worlds_win = json.get("ExtraWorldWin", false)
	SpeedrunHandler.marathon_best_any_time = json.get("BestAnyTime", -1)
	SpeedrunHandler.marathon_best_warpless_time = json.get("BestWarplessTime", -1.0)
	Global.high_score = json["HighScore"]
	# Without this, ranks from a game that isn't saved would end up in this one.
	DiscoLevel.level_ranks = json.get("Ranks", "Z".repeat(DiscoLevel.level_ranks.length()))
	if json.has("BooBestTimes"):
		BooRaceHandler.best_times = json.get("BooBestTimes").duplicate()
	Global.custom_level_idx = json.get("LevelIdx", 0)
	Global.second_quest = json.get("SecondQuest", false)
	Modifiers.used = json.get("Modified", false)

func clear_save() -> void:
	for i in [BooRaceHandler.cleared_boo_levels, ChallengeModeHandler.top_challenge_scores, ChallengeModeHandler.red_coins_collected, visited_levels]:
		if i is Array:
			clear_array(i)
		else:
			i = clear_text(i)
	visited_levels[0][0] = "1"
	var save = SAVE_TEMPLATE.duplicate(true)
	apply_save(save)
	DirAccess.remove_absolute(save_path(Global.game_id()))
	write_save(Global.current_campaign)

func clear_array(arr := []) -> void:
	for i in arr.size():
		if arr[i] is Array:
			clear_array(arr[i])
		elif arr[i] is bool:
			arr[i] = false
		else:
			arr[i] = 0

func clear_text(text := "") -> String:
	for i in text.length():
		if text[i].is_valid_int():
			text[i] = "0"
	return text

func get_level_idx(world_num := 1, level_num := 1) -> int:
	if Global.in_custom_campaign() == false:
		return ((world_num - 1) * 4) + (level_num - 1)
	else:
		var idx := 0
		var campaign_json = Global.custom_campaign_jsons[Global.current_custom_campaign]
		var lvls_per_world = campaign_json.levels_per_world[0]
		var world := 1
		var level := 1
		print("-------")
		for i in campaign_json.levels:
			if level > lvls_per_world:
				world += 1
				level = 1
				lvls_per_world = campaign_json.levels_per_world[world - 1]
			print([world, level])
			if world_num == world && level_num == level:
				return idx
			level += 1
			idx += 1
		return -1

func load_achievements() -> void:
	var path = slot_path("achievements.sav")
	if FileAccess.file_exists(path) == false:
		Global.achievements = "0".repeat(Global.achievements.length())
		write_achievements()
	var file = FileAccess.open(path, FileAccess.READ)
	var idx := 0
	for i in file.get_as_text():
		Global.achievements[idx] = i
		idx += 1
	AchievementMenu.unlocked_achievements = Global.achievements
	file.close()

func write_achievements() -> void:
	var path = slot_path("achievements.sav")
	JSONParser.save_to_file(Global.achievements, path)
	progress_saved.emit()
