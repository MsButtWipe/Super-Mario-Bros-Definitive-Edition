extends Node

const SLOT_COUNT := 3
const Profiles := preload("res://Scripts/Classes/Profiles.gd")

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
	# Tests start with the player's own folder, and mustn't change anything there.
	if not Array(OS.get_cmdline_args()).any(func(argument: String): return argument.begins_with("res://Tests/")):
		move_sign_ins()
	code_at_start = code_mods()
	verify_saves()
	load_achievements()

## Path of something that all the save slots of the profile share.
func saves_path(file := "") -> String:
	return Global.config_path.path_join("saves").path_join(file)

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

## Up to 1.1.3, each slot had its own sign-in. Now the profile has one: the one of the slot in use, or else the first.
## A slot that was signed in to another account becomes a profile of its own, so that nothing gets mixed or lost.
func move_sign_ins() -> void:
	var signed_in: Array = range(1, SLOT_COUNT + 1).filter(func(slot: int): return FileAccess.file_exists(slot_path("account.json", slot)))
	if signed_in.is_empty() or not back_up():
		return
	var here: String = Global.config_path
	if not FileAccess.file_exists(saves_path("account.json")):
		var chosen: int = current_slot if current_slot in signed_in else signed_in[0]
		move_sign_in(slot_path("", chosen), saves_path(), chosen)
		signed_in.erase(chosen)
	var player := name_in(saves_path("account.json"))
	for slot: int in signed_in:
		if name_in(slot_path("account.json", slot)).to_lower() == player.to_lower():
			DirAccess.remove_absolute(slot_path("account.json", slot))
			continue
		var id := add_profile("")
		if id == "":
			continue
		var place := Profiles.folder(Global.shared_path, id).path_join("saves")
		DirAccess.make_dir_recursive_absolute(place)
		if DirAccess.rename_absolute(here.path_join("saves/slot_%d" % slot), place.path_join("slot_1")) == OK:
			move_sign_in(place.path_join("slot_1"), place, 1)

func name_in(path: String) -> String:
	return str(JSONParser.parse_to_dict(path).get("username", "")) if FileAccess.file_exists(path) else ""

func move_sign_in(from: String, to: String, slot: int) -> void:
	for file in CloudSaves.OF_PROFILE:
		if FileAccess.file_exists(from.path_join(file)):
			DirAccess.rename_absolute(from.path_join(file), to.path_join(file))
	var session := JSONParser.parse_to_dict(from.path_join("account.json"))
	# What is in the account came from this slot.
	session.slot = slot
	if session.get("files") is Dictionary:
		var files := {}
		for file: String in session.files:
			files[file if file in CloudSaves.OF_PROFILE else "slot_%d/%s" % [slot, file]] = session.files[file]
		session.files = files
	if JSONParser.save_to_file(session, to.path_join("account.json")) == OK:
		DirAccess.remove_absolute(from.path_join("account.json"))

# --- Profiles ---

## The mods with code that were there when the game started. Others only load when it starts again.
var code_at_start: Array = []

func code_mods() -> Array:
	var folder: String = Global.config_path.path_join("mods")
	if not DirAccess.dir_exists_absolute(folder):
		return []
	return Array(DirAccess.get_files_at(folder)).filter(func(file: String): return file.ends_with(".zip")).map(func(file: String): return folder.path_join(file))

func needs_restart() -> bool:
	return code_mods() != code_at_start

func profile() -> String:
	return Profiles.active(Global.shared_path)

func profiles() -> Array:
	return Profiles.read(Global.shared_path).names.keys()

func given_name(id: String) -> String:
	return str(Profiles.read(Global.shared_path).names.get(id, ""))

## The name of the account it is signed in to, or "".
func profile_account(id: String) -> String:
	return name_in(Profiles.folder(Global.shared_path, id).path_join("saves/account.json"))

## Without a name of its own, a profile is called like its account.
func profile_name(id := profile()) -> String:
	var title := given_name(id)
	if title == "":
		title = profile_account(id)
	return title if title != "" else tr("PROFILE_DEFAULT").replace("{NUMBER}", id)

func can_change_profile() -> bool:
	# By their places, because naming them here would make the game load half of itself before it is ready for that.
	var mods := get_node("/root/GameBanana")
	return mods.busy_mod == 0 and not mods.fetching and not get_node("/root/AccountManager").busy and not get_node("/root/OnlinePlay").in_room()

func choose_profile(id: String) -> bool:
	Settings.save_settings()
	if not Profiles.choose(Global.shared_path, id):
		return false
	Global.config_path = Profiles.folder(Global.shared_path, id)
	Global.setup_config_dirs()
	get_node("/root/GameBanana").use_folder()
	Settings.use_folder()
	current_slot = clampi(int(Settings.file.game.get("save_slot", 1)), 1, SLOT_COUNT)
	move_old_saves_to_slot()
	move_sign_ins()
	ResourceSetterNew.pack_configs.clear()
	PackFiles.forget()
	# Only loaded now, like the others above.
	load("res://Scripts/UI/CharacterSelect.gd").get_custom_characters()
	Global.player_characters = Global.player_characters.map(func(index): return index if index < Player.CHARACTERS.size() else 0)
	Global.forget_packs()
	reload_slot()
	return true

## A new profile has no saves, mods or account. It starts with the settings of this one, so that the language, the
## screen and the buttons are right from the start.
func add_profile(title: String) -> String:
	Settings.save_settings()
	var id := Profiles.add(Global.shared_path, title)
	if id == "":
		return ""
	var settings := ConfigFile.new()
	settings.load(Settings.SETTINGS_DIR)
	settings.set_value("game", "save_slot", 1)
	settings.set_value("game", "campaign", "SMB1")
	settings.set_value("visuals", "resource_packs", [Global.ROM_PACK_NAME])
	if settings.has_section_key("game", "characters"):
		settings.erase_section_key("game", "characters")
	if settings.has_section("modifiers"):
		settings.erase_section("modifiers")
	settings.save(Profiles.folder(Global.shared_path, id).path_join("settings.cfg"))
	return id

## Into the recycle bin, where there is one.
func delete_profile(id: String) -> bool:
	if id == Profiles.FIRST or id == profile() or not id in profiles():
		return false
	var folder := Profiles.folder(Global.shared_path, id)
	if OS.has_feature("mobile") or OS.has_feature("web") or OS.move_to_trash(ProjectSettings.globalize_path(folder)) != OK:
		delete_folder(folder)
	if DirAccess.dir_exists_absolute(folder):
		return false
	return Profiles.write(Global.shared_path, Profiles.read(Global.shared_path))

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

## Whether no slot of the profile was played yet.
func is_empty() -> bool:
	return range(1, SLOT_COUNT + 1).all(slot_is_empty)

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

## Without a place, or with one that isn't complete, this would be the folder of the game itself.
static func can_delete_folder(path: String) -> bool:
	return path.is_absolute_path() and not path.begins_with("res://") and path.simplify_path().get_base_dir() != path.simplify_path()

func delete_folder(path: String) -> void:
	if not can_delete_folder(path):
		push_error("Not a folder to delete: '%s'" % path)
		return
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
	if file == null:
		return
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
