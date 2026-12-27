extends Node

var level_theme := "Overworld":
	set(value):
		level_theme = value
		update_theme()
	get:
		if theme_override:
			return theme_override
		return level_theme
var theme_time := "Day":
	set(value):
		theme_time = value
		update_theme()
	get:
		if time_override:
			return time_override
		return theme_time

var theme_override := ""
var time_override := ""
var music_override := ""
var primary_bg_override := -1
var secondary_bg_override := -1
var liquid_override := -1
var particle_override := -1
var extra_music_override := ""
var level_metadata := {}
var overlay_clouds_override := -1
var second_order_override := -1

signal level_theme_changed

const BASE64_CHARSET := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

const VERSION_CHECK_URL := "https://cdn.jsdelivr.net/gh/JHDev2006/Super-Mario-Bros.-Remastered-Public@main/version.txt"
const SNAPSHOT_CHECK_URL := "https://cdn.jsdelivr.net/gh/JHDev2006/Super-Mario-Bros.-Remastered-Public@refs/heads/1.1/snapshot_version.txt"
## Version of Definitive Edition itself. version.txt stays on the Remastered version it is based on,
## because saved levels record it.
const EDITION_VERSION := "1.2.1"

## The file a personal build can carry, so the player is not asked for a ROM. Never commit it.
const BUNDLED_ROM_PATH := "res://BundledRom/baserom.nes"

@onready var screen_shaker: Node = $ScreenShaker

var entity_gravity := 10.0
var entity_max_fall_speed := 280

var level_editor: LevelEditor = null
var current_level: Level = null

var second_quest := false
var extra_worlds_win := false
const lang_codes := ["en", "fr", "es", "de", "it", "pt_br", "pl", "tr", "ru", "jp", "fil", "id", "gal"]

const Profiles := preload("res://Scripts/Classes/Profiles.gd")
## What every profile uses together: the import, screenshots, logs and updates.
var shared_path: String = get_config_path()
## The folder of the profile in use, with its saves, settings and mods.
var config_path: String = Profiles.active_folder(shared_path)

var rom_path := ""
var rom_assets_exist := false
var ROM_POINTER_PATH = shared_path.path_join("rom_pointer.smb")
var ROM_PATH = shared_path.path_join("baserom.nes")
var ROM_ASSETS_PATH = shared_path.path_join("resource_packs/BaseAssets")
const ROM_PACK_NAME := "BaseAssets"
const ROM_ASSETS_VERSION := 10

var server_version := -1
var current_version := -1
var current_snapshot := ""
var version_number := ""
var is_snapshot := false

const LEVEL_THEMES := {
	"SMB1": SMB1_LEVEL_THEMES,
	"SMBLL": SMB1_LEVEL_THEMES,
	"SMBANN": SMB1_LEVEL_THEMES,
	"SMBS": SMBS_LEVEL_THEMES,
	"SMB35": SMB1_LEVEL_THEMES
}

var custom_campaigns := []
var custom_pack := ""
var custom_level_idx := 0
var current_custom_campaign := ""

const SMB1_LEVEL_THEMES := ["Overworld", "Desert", "Snow", "Jungle", "Desert", "Snow", "Jungle", "Overworld", "Space", "Autumn", "Pipeland", "Skyland", "Volcano"]
const SMBS_LEVEL_THEMES := ["Overworld", "Garden", "Beach", "Mountain", "Garden", "Beach", "Mountain", "Overworld", "Autumn", "Pipeland", "Skyland", "Volcano", "Fuck"]

const FORCE_NIGHT_THEMES := ["Space"]
const FORCE_DAY_THEMES := []

signal text_shadow_changed

@onready var player_ghost: PlayerGhost = $PlayerGhost

var debugged_in := true

var score_tween = null
var time_tween = null

var total_deaths := 0

var portable_mode := false
var checked_portable := false

const RESOLUTIONS := [Vector2(256, 240), Vector2(320, 240), Vector2(426, 240), Vector2(256, 240)]

var score := 0:
	set(value):
		if disco_mode == true:
			if value > score:
				var diff = value - score
				score = score + (diff * 1)
			else:
				score = value
		else:
			score = value
var coins := 0:
	set(value):
		coins = value
		# There they buy items instead.
		if current_game_mode == GameMode.BATTLE:
			coins = clampi(coins, 0, 999)
			return
		if coins >= 100:#
			if not Modifiers.has_infinite_lives() and not current_game_mode in [GameMode.CHALLENGE, GameMode.DISCO]:
				lives += floor(coins / 100.0)
				AudioManager.play_sfx("1_up", get_viewport().get_camera_2d().get_screen_center_position())
			coins = coins % 100
var time := 300
## Super Mario Bros. 35 (see Battle.gd). The scripts of the player and the enemies use this, because naming it would load everything in a circle.
var battle: Node = null
var race: Node = null
var inf_time := false
var lives := 3:
	set(value):
		# Nobody has lives there, so an extra one is worth some time.
		if current_game_mode == GameMode.BATTLE and value > lives:
			Global.battle.extra_life()
			return
		lives = value
var world_num := 1:
	set(value):
		world_num = value

var level_num := 1
var disco_mode := false

signal transition_finished
var transitioning_scene := false
var awaiting_transition := false

var current_room_type := Level.RoomType.NORMAL

signal level_complete_begin
signal score_tally_finished

var achievements := "0000000000000000000000000000"

const LSS_GAME_ID := 5

enum AchievementID{
	SMB1_CLEAR, SMBLL_CLEAR, SMBS_CLEAR, SMBANN_CLEAR,
	SMB1_CHALLENGE, SMBLL_CHALLENGE, SMBS_CHALLENGE,
	SMB1_BOO, SMBLL_BOO, SMBS_BOO,
	SMB1_GOLD_BOO, SMBLL_GOLD_BOO, SMBS_GOLD_BOO,
	SMB1_BRONZE, SMBLL_BRONZE, SMBS_BRONZE,
	SMB1_SILVER, SMBLL_SILVER, SMBS_SILVER,
	SMB1_GOLD, SMBLL_GOLD, SMBS_GOLD,
	SMB1_RUN, SMBLL_RUN, SMBS_RUN,
	ANN_PRANK, SMBLL_WORLD9,
	COMPLETIONIST
}

const HIDDEN_ACHIEVEMENTS := [AchievementID.COMPLETIONIST]

var can_time_tick := true:
	set(value):
		can_time_tick = value
		if value == false:
			pass

## One for each player on this device. Saves from before there were eight only have four.
var player_power_states := "00000000":
	set(value):
		player_power_states = value.rpad(8, "0")

var connected_players := 1

const CAMPAIGNS := ["SMB1", "SMBLL", "SMBS", "SMBANN", "SMB35", "MARI0", "MARI0LL", "MARI0S"]

var player_characters := [0, 1, 2, 3, 0, 1, 2, 3]:
	set(value):
		player_characters = value
		player_characters_changed.emit()
signal player_characters_changed

signal disco_level_continued

signal frame_rule

var hard_mode := false

var current_campaign := "SMB1"

## The stories of mari0 are played in the levels of these campaigns, but each has a save of its own.
const PORTAL_GAMES := {"MARI0": "SMB1", "MARI0LL": "SMBLL", "MARI0S": "SMBS"}
const PORTAL_GAME := "MARI0"
var portal_game := false:
	set(value):
		if portal_game == value:
			return
		portal_game = value
		if Settings != null and Settings.is_inside_tree():
			Settings.change_profile()
## Which of its test chambers this is, or 0.
var portal_chamber := 0

## Which game was chosen, as the saves call it.
func game_id() -> String:
	var story: Variant = PORTAL_GAMES.find_key(current_campaign) if portal_game else null
	return story if story != null else current_campaign

func set_game(id: String) -> void:
	portal_game = PORTAL_GAMES.has(id)
	portal_chamber = 0
	current_campaign = PORTAL_GAMES.get(id, id)

var death_load := false

var tallying_score := false

var in_title_screen := false

var game_paused := false
var can_pause := true

var fade_transition := false

enum GameMode{NONE, CAMPAIGN, BOO_RACE, CHALLENGE, MARATHON, MARATHON_PRACTICE, LEVEL_EDITOR, CUSTOM_LEVEL, DISCO, BATTLE, RACE}

const game_mode_strings := ["Default", "Campaign", "BooRace", "Challenge", "Marathon", "MarathonPractice", "LevelEditor", "CustomLevel", "Disco", "Battle", "Race"]

var current_game_mode: GameMode = GameMode.NONE

var high_score := 0
var game_beaten := false

signal p_switch_toggle
var p_switch_active := false
var p_switch_timer := 0.0
var p_switch_timer_paused := false

var debug_mode := false

var custom_campaign_jsons := {}

var level_sequence_captured := false

var process_multibind_pressed_buttons: Dictionary[StringName, int] = {}
var physics_multibind_pressed_buttons: Dictionary[StringName, int] = {}

var unpressed_buttons: Dictionary[StringName, bool] = {}


func _ready() -> void:
	if is_snapshot: 
		get_build_time()
		current_snapshot = get_snapshot_version()
	current_version = get_version_number()
	if OS.is_debug_build(): debug_mode = false
	setup_config_dirs()
	check_for_rom()
	load_default_translations()
	level_theme_changed.connect(refresh_translations)

## While this is on, the theme can be put together from its parts without applying each one.
var theme_on_hold := false

func update_theme() -> void:
	if theme_on_hold:
		return
	theme_override = ""
	time_override = ""
	$ThemeGetter.update_resource()
	ResourceSetterNew.clear_cache()
	hold_interface()
	waiting_looks.clear()
	if hidden_ones_later:
		change_visible_looks()
	else:
		level_theme_changed.emit()
	release_interface()

## While this is on, what belongs to a closed menu only changes with the theme bit by bit, or once it opens.
## There are thousands of such pictures, and changing them all at once stopped the game for a while.
var hidden_ones_later := false
## For the id of each closed menu, what it still has to change.
var waiting_looks := {}
const LOOKS_TIME := 4000

func change_visible_looks() -> void:
	var known := {}
	for connection in level_theme_changed.get_connections():
		var change: Callable = connection.callable
		var menu: Node = closed_menu_of(change.get_object() as Node, known)
		if menu == null:
			change.call()
		else:
			if not waiting_looks.has(menu.get_instance_id()):
				waiting_looks[menu.get_instance_id()] = []
			waiting_looks[menu.get_instance_id()].append(change)

## The hidden thing around this one, or null when it can be seen.
func closed_menu_of(node: Node, known: Dictionary) -> Node:
	if node == null:
		return null
	if not known.has(node):
		var above := node.get_parent()
		var found: Node = null
		# Something drawn only follows what it is drawn in.
		if not node is CanvasItem or above is CanvasItem or above is CanvasLayer:
			found = closed_menu_of(above, known)
		if found == null and (node is CanvasItem or node is CanvasLayer) and not node.visible:
			found = node
		known[node] = found
	return known[node]

func change_waiting_looks() -> void:
	var stop := Time.get_ticks_usec() + LOOKS_TIME
	hold_interface()
	for id: int in waiting_looks.keys():
		var is_there := is_instance_id_valid(id)
		var is_open: bool = is_there and instance_from_id(id).visible
		var changes: Array = waiting_looks[id]
		while is_there and not changes.is_empty() and (is_open or Time.get_ticks_usec() < stop):
			var change: Callable = changes.pop_back()
			if change.is_valid():
				change.call()
		if not is_there or changes.is_empty():
			waiting_looks.erase(id)
	release_interface()

## Each picture or font of the interface that changes makes every menu be laid out again.
## Holding it back while they change does that only once, at the end.
var interface: Theme = null
var interface_changed := false
var interface_changes := {}
## The size of each part when it was last laid out. With the same sizes, drawing again is enough.
var interface_sizes := {}

func size_of_part(part: Resource) -> Variant:
	if part is Texture2D:
		return part.get_size()
	if part is StyleBox:
		return [part.get_minimum_size(), part.get_offset()]
	return null

## Letters can always be of another size, so a changed font never counts as the same.
func interface_kept_sizes() -> bool:
	for part: Resource in interface_changes:
		var size: Variant = size_of_part(part)
		if size == null or interface_sizes[part] != size:
			return false
	return true

func draw_again(node: Node) -> void:
	if node is CanvasItem and not node.visible:
		return # Things are drawn anyway when they appear.
	if node is Control:
		node.queue_redraw()
	for child in node.get_children(true):
		draw_again(child)

func hold_interface() -> void:
	if interface == null:
		interface = ThemeDB.get_project_theme()
		var parts: Array[Resource] = [interface.default_font]
		for type in interface.get_type_list():
			for icon in interface.get_icon_list(type):
				parts.append(interface.get_icon(icon, type))
			for box in interface.get_stylebox_list(type):
				parts.append(interface.get_stylebox(box, type))
			for font in interface.get_font_list(type):
				parts.append(interface.get_font(font, type))
		for part in parts:
			if part != null and not interface_sizes.has(part):
				part.changed.connect(interface_part_changed.bind(part))
				interface_sizes[part] = size_of_part(part)
	interface_changed = false
	interface_changes.clear()
	interface.set_block_signals(true)

func interface_part_changed(part: Resource) -> void:
	interface_changed = true
	interface_changes[part] = true

func release_interface() -> void:
	interface.set_block_signals(false)
	if not interface_changed:
		return
	if interface_kept_sizes():
		draw_again(get_tree().root)
		return
	for part: Resource in interface_sizes:
		interface_sizes[part] = size_of_part(part)
	interface.emit_changed()

func setup_config_dirs() -> void:
	var dirs = [
		"custom_characters",
		"custom_levels",
		"custom_levels/autosaves",
		"resource_packs",
		"saves",
		"level_packs",
		"blueprints",
		"mods"
	]

	var places := dirs.map(func(d): return config_path.path_join(d))
	places.append_array(["logs", "screenshots", "resource_packs"].map(func(d): return shared_path.path_join(d)))
	for full_path: String in places:
		if not DirAccess.dir_exists_absolute(full_path):
			DirAccess.make_dir_recursive_absolute(full_path)
			
	ModsTransfer.move_mods_to_new_path(ModsTransfer.find_mods_in_old_path())

## The game's own graphics are there only once, for every profile.
func pack_path(pack: String) -> String:
	return (shared_path if pack == ROM_PACK_NAME else config_path).path_join("resource_packs/" + pack)

## Everything that was read from resource packs, for when others are in use.
func forget_packs() -> void:
	ResourceSetter.cache.clear()
	ResourceSetterNew.clear_cache()
	ResourceGetter.cache.clear()
	PackFiles.forget()
	AudioManager.current_level_theme = ""
	load_default_translations()
	update_theme()

func get_config_path() -> String:
	var exe_path := OS.get_executable_path()
	var exe_dir  := exe_path.get_base_dir()
	# On a Mac the program is inside the app, which can't hold saves: they go next to it.
	if exe_dir.ends_with(".app/Contents/MacOS"):
		exe_dir = exe_dir.trim_suffix("/Contents/MacOS").get_base_dir()
	var portable_flag := exe_dir.path_join("portable.txt")
	
	# Test that exe dir is writeable, if not fallback to user://
	if FileAccess.file_exists(portable_flag):
		var test_file = exe_dir.path_join("test.txt")
		var f = FileAccess.open(test_file, FileAccess.WRITE)
		if f:
			f.close()
			var dir = DirAccess.open(exe_dir)
			if dir:
				dir.remove(test_file.get_file())
			var local_dir = exe_dir.path_join("config")
			if not DirAccess.dir_exists_absolute(local_dir):
				DirAccess.make_dir_recursive_absolute(local_dir)
			return local_dir
		else:
			push_warning("Portable flag found but exe directory is not writeable. Falling back to user://")
	return "user://"

func check_for_rom() -> void:
	rom_path = ""
	rom_assets_exist = false
	if FileAccess.file_exists(ROM_PATH) == false and ROMVerifier.is_valid_rom(BUNDLED_ROM_PATH):
		var bundled_rom := FileAccess.open(ROM_PATH, FileAccess.WRITE)
		if bundled_rom:
			bundled_rom.store_buffer(FileAccess.get_file_as_bytes(BUNDLED_ROM_PATH))
			bundled_rom.close()
	if FileAccess.file_exists(ROM_PATH) == false:
		return
	var path = ROM_PATH 
	if FileAccess.file_exists(path):
		if ROMVerifier.is_valid_rom(path):
			rom_path = path
	if DirAccess.dir_exists_absolute(ROM_ASSETS_PATH):
		var pack_dict := {}
		if FileAccess.file_exists(ROM_ASSETS_PATH + "/pack_info.json"):
			pack_dict = JSONParser.parse_to_dict(ROM_ASSETS_PATH + "/pack_info.json")
		# The first browser version could make wrong pictures from a dropped ROM. Those are made again.
		var wrong := OS.has_feature("web") and not pack_dict.has("rom_checked")
		if pack_dict.get("version", -1) >= ROM_ASSETS_VERSION and not wrong:
			rom_assets_exist = true 
		else:
			ResourceGenerator.updating = true
			OS.move_to_trash(ROM_ASSETS_PATH)

func _process(delta: float) -> void:
	if not waiting_looks.is_empty():
		change_waiting_looks()
	if multibind_action_just_pressed("debug_reload"):
		ResourceSetter.cache.clear()
		ResourceSetterNew.clear_cache()
		ResourceGetter.cache.clear()
		PackFiles.forget()
		AudioManager.current_level_theme = ""
		update_theme()
		TranslationServer.reload_pseudolocalization()
		log_comment("Reloaded resource packs!")
	
	## Imagine being such a shit game engine, that you somehow BROKE ALT-F4, SERIOUSLY.
	if Input.is_key_pressed(KEY_ALT) and Input.is_key_pressed(KEY_4) and not OS.has_feature("web"):
		get_tree().quit()
	
	if multibind_action_just_pressed("toggle_fps_count"):
		%FPSCount.visible = !%FPSCount.visible
		Settings.file.video.show_fps = int(%FPSCount.visible)
		get_tree().call_group("Options", "update_starting_values")
	if (%FPSCount.visible):
		%FPSCount.text = str(int(Engine.get_frames_per_second())) + " FPS" + get_memory_usage()
	
	handle_p_switch(delta)
	
	handle_input()
	
	# DawnLR: Pluh! It just a quick way to get to the title screen, you can delete it if you want. 👍️👍️👍️
	if OS.is_debug_build():
		if Input.is_key_label_pressed(KEY_F11) and debug_mode == false:
			AudioManager.play_global_sfx("switch")
			debug_mode = true
			log_comment("Debug Mode enabled! some bugs may occur!")
		if Input.is_key_label_pressed(KEY_F10) && debug_mode && get_tree().current_scene is not TitleScreen:
			transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")
	
	# DawnLR: WE ARE ALT+ENTER TO FULLSCREEN!
	if multibind_action_just_pressed("fullscreen_toggle"):
		Settings.toggle_fullscreen()
	if multibind_action_just_pressed("ui_screenshot"):
		take_screenshot()

func get_memory_usage() -> String:
	var string := ""
	
	if (!OS.is_debug_build()):
		return string
		
	var bytes := OS.get_static_memory_peak_usage()
	var kb := bytes / 1024.0
	var mb := kb / 1024.0
	
	string += "\n"
	if (mb >= 1.0):
		string += "%s MB" % str(snappedf(mb, 0.01))
	elif (kb >= 1.0):
		string += "%s KB" % str(snappedf(kb, 0.01))
	else: # If that could ever happen
		string += "%s BYTES" % str(snappedf(bytes, 0.01))
		
	return string + " - MEM USED"

func take_screenshot() -> void:
	var img: Image = get_viewport().get_texture().get_image()
	var filename = shared_path.path_join("screenshots/screenshot_" + str(int(Time.get_unix_time_from_system())) + ".png")
	var err = img.save_png(filename)
	if !err:
		log_comment("Screenshot Saved!")
	else:
		log_error(error_string(err))

func handle_p_switch(delta: float) -> void:
	if p_switch_active and get_tree().paused == false:
		if p_switch_timer_paused == false:
			p_switch_timer -= delta
		if p_switch_timer <= 0:
			p_switch_active = false
			p_switch_toggle.emit()
			AudioManager.stop_music_override(AudioManager.MUSIC_OVERRIDES.PSWITCH)

func get_build_time() -> String:
	# SkyanUltra: Slightly expanded function to make it easier to get snapshot build numbers.
	var date = Time.get_date_dict_from_system()
	var year_last_two = date.year % 100
	var now = Time.get_unix_time_from_system()
	print("[b][color=cyan]Current unix time:[/color][/b] ", int(now))
	var start_of_year = Time.get_unix_time_from_datetime_dict({
		"year": date.year,
		"month": 1,
		"day": 1,
		"hour": 0,
		"minute": 0,
		"second": 0
	})

	var days_since_year_start = int((now - start_of_year) / 86400)
	@warning_ignore("integer_division")
	var week = int(days_since_year_start / 7) + 1
	var build_date = "%02dw%02d" % [year_last_two, week]
	print_rich("[b][color=cyan]Partial snapshot build ID:[/color][/b] ", build_date)
	return build_date

func get_version_number() -> int:
	var number = (FileAccess.open("res://version.txt", FileAccess.READ).get_as_text())
	version_number = str(number).replace("\n", "")
	return int(number)

func get_snapshot_version() -> String:
	var number = (FileAccess.open("res://snapshot_version.txt", FileAccess.READ).get_as_text())
	number = number.replace("\n", "")
	return number

func get_int_version_num(version_num := "") -> int:
	return int(version_num.replace(".", "").pad_zeros(3))

func player_action_pressed(action := "", player_id = 0) -> bool:
	if SpeedrunHandler.simulating_inputs:
		player_id = "s"
	return Input.is_action_pressed(Modifiers.action_for(action) + "_" + str(player_id))

func player_action_just_pressed(action := "", player_id = 0) -> bool:
	if SpeedrunHandler.simulating_inputs:
		player_id = "s"
	return multibind_action_just_pressed(Modifiers.action_for(action) + "_" + str(player_id))

func player_action_just_released(action := "", player_id = 0) -> bool:
	if SpeedrunHandler.simulating_inputs:
		player_id = "s"
	return Input.is_action_just_released(Modifiers.action_for(action) + "_" + str(player_id))

func tally_time() -> void:
	if tallying_score:
		return
	# The time is what everyone fights for there. It stays, and there is some more for the level.
	if current_game_mode == GameMode.BATTLE:
		Global.battle.level_finished()
		await get_tree().process_frame
		score_tally_finished.emit()
		return
	if current_game_mode == GameMode.RACE:
		return
	$ScoreTally.play()
	tallying_score = true
	var target_score = score + (time * 50)
	score_tween = create_tween()
	time_tween = create_tween()
	var duration = float(time) / 120
	duration = min(duration, 5)
	
	score_tween.tween_property(self, "score", target_score, duration)
	time_tween.tween_property(self, "time", 0, duration)
	await score_tween.finished
	tallying_score = false
	$ScoreTally.stop()
	$ScoreTallyEnd.play()
	score_tally_finished.emit()

func cancel_score_tally() -> void:
	if score_tween != null:
		score_tween.kill()
	if time_tween != null:
		time_tween.kill()
	tallying_score = false
	$ScoreTally.stop()

## Whether the music should go faster.
func is_hurrying() -> bool:
	return current_game_mode != GameMode.RACE and time <= (Global.battle.HURRY_TIME if current_game_mode == GameMode.BATTLE else 100)

func activate_p_switch() -> void:
	if p_switch_active == false:
		p_switch_toggle.emit()
	AudioManager.set_music_override(AudioManager.MUSIC_OVERRIDES.PSWITCH, 99, false)
	p_switch_timer = 10
	p_switch_active = true

func reset_values() -> void:
	PlayerGhost.idx = 0
	Checkpoint.passed_checkpoints.clear()
	Checkpoint.sublevel_id = 0
	total_deaths = 0
	OnOffSwitcher.active = false
	Door.unlocked_doors = []
	Door.exiting_door_id = -1
	Checkpoint.unlocked_doors = []
	KeyItem.total_collected = 0
	Checkpoint.keys_collected = 0
	Broadcaster.active_channels = []
	Warper.target_channel = -1
	Warper.can_warp = true
	ConditionalClear.valid = true
	ConditionalClear.checked = false
	GlobalCounter.amounts = {}
	Level.start_level_path = Level.get_scene_string(world_num, level_num)
	LevelPersistance.reset_states()
	OffScreenDespawner.editor_testing_safety = false
	Level.first_load = true
	Level.can_set_time = true
	Level.in_vine_level = false
	Level.vine_return_level = ""
	Level.vine_warp_level = ""
	p_switch_active = false
	p_switch_timer = -1.0

func stop_all_timers() -> void:
	p_switch_active = false
	p_switch_timer = -1

func clear_saved_values() -> void:
	coins = 0
	score = 0
	lives = 3
	Modifiers.used = false
	player_power_states = "0000"

## Reads a scene in the background, so that the game keeps moving meanwhile.
func load_ahead(scene_path: String) -> void:
	if ResourceLoader.exists(scene_path) and ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(scene_path)

func loaded_scene(scene_path: String) -> PackedScene:
	while ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	if ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(scene_path)
	return null

func transition_to_scene(scene_path = "") -> void:
	fade_transition = bool(Settings.file.visuals.transition_animation)
	if transitioning_scene:
		return
	var time_stamp_1 = Time.get_ticks_msec()
	transitioning_scene = true
	if scene_path is String:
		load_ahead(scene_path)
	if fade_transition:
		freeze_screen()
		$Transition/AnimationPlayer.play("FadeIn")
		await $Transition/AnimationPlayer.animation_finished
		await get_tree().create_timer(0.1, true).timeout
	else:
		%TransitionBlock.modulate.a = 1
		$Transition.show()
		await get_tree().create_timer(0.1, true).timeout
	if scene_path == null:
		scene_path = "res://Scenes/Levels/CustomLevelBase.tscn"
	if scene_path is String:
		var scene := await loaded_scene(scene_path)
		if scene != null:
			get_tree().change_scene_to_packed(scene)
		else:
			get_tree().change_scene_to_file(scene_path)
	elif scene_path is PackedScene:
		get_tree().change_scene_to_packed(scene_path)
	go_on()
	await get_tree().scene_changed
	await get_tree().create_timer(0.15, true).timeout
	if fade_transition:
		close_freeze()
		$Transition/AnimationPlayer.play_backwards("FadeIn")
	else:
		$Transition/AnimationPlayer.play("RESET")
		$Transition.hide()
	var time_stamp_2 = Time.get_ticks_msec()
	var dif = (abs(time_stamp_2 - time_stamp_1) / 1000.0) / get_physics_process_delta_time()
	if SpeedrunHandler.timer_active:
		if (SpeedrunHandler.timer * 1000) > 96:
			SpeedrunHandler.paused_time += dif * get_physics_process_delta_time()
			SpeedrunHandler.paused_time = max(SpeedrunHandler.paused_time, 0)
	transitioning_scene = false
	transition_finished.emit()

## Whatever paused the old scene (someone growing, or the screen scrolling) is gone, and can't end the pause itself.
func go_on() -> void:
	get_tree().paused = false
	game_paused = false

func do_fake_transition(duration := 0.2) -> void:
	if fade_transition:
		$Transition/AnimationPlayer.play("FadeIn")
		await $Transition/AnimationPlayer.animation_finished
		await get_tree().create_timer(duration, false).timeout
		$Transition/AnimationPlayer.play_backwards("FadeIn")
	else:
		%TransitionBlock.modulate.a = 1
		$Transition.show()
		await get_tree().create_timer(duration + 0.05, false).timeout
		$Transition.hide()

func freeze_screen() -> void:
	if Settings.file.video.visuals == 1:
		return
	$Transition.show()
	$Transition/Freeze.show()
	$Transition/Freeze.texture = ImageTexture.create_from_image(get_viewport().get_texture().get_image())

func close_freeze() -> void:
	$Transition/Freeze.hide()

var recording_dir = config_path.path_join("marathon_recordings")

func update_game_status() -> void:
	var lives_str := str(lives)
	if Modifiers.has_infinite_lives():
		lives_str = "∞"
	var string := "Coins = " + str(coins) + " Lives = " + lives_str

func open_marathon_results() -> void:
	get_node("GameHUD/MarathonResults").open()

func open_disco_results() -> void:
	get_node("GameHUD/DiscoResults").open()

func on_score_sfx_finished() -> void:
	if tallying_score:
		$ScoreTally.play()

func get_server_version() -> void:
	var http = HTTPRequest.new()
	add_child(http)
	var url = VERSION_CHECK_URL
	if is_snapshot:
		url = SNAPSHOT_CHECK_URL
	http.request_completed.connect(version_got)
	http.request(url, [], HTTPClient.METHOD_GET)

func version_got(_result, response_code, _headers, body) -> void:
	current_version = get_version_num_int(version_number)
	if response_code == 200:
		if is_snapshot:
			server_version = int(get_snapshot_num_int(body.get_string_from_utf8()))
		else:
			server_version = int(get_version_num_int(body.get_string_from_utf8()))
	else:
		server_version = -2

# DawnLR: Just some rewrite, the functionality is still the same

var error_log_cooldown := false
func log_error(msg := "", can_spam := true, timer := 10) -> void:
	msg = tr(msg)
	push_error(msg)
	
	if error_log_cooldown and not can_spam:
		return
	var error_message = %ErrorMessage.duplicate()
	error_message.text = tr("ERROR_LABEL") + " - " + msg
	
	create_log(error_message, timer, can_spam)

func log_warning(msg := "", timer := 10) -> void:
	msg = tr(msg)
	push_warning(msg)
	
	var error_message: Label = %WarningMessage.duplicate()
	error_message.text = tr("WARNING_LABEL") + " - " + str(msg)
	
	create_log(error_message, timer)

func log_comment(msg := "", timer := 2) -> void:
	msg = tr(msg)
	print(msg)
	
	var error_message = %CommentMessage.duplicate()
	error_message.text = str(msg)
	
	create_log(error_message, timer)

func do_cooldown() -> void:
	error_log_cooldown = true
	await get_tree().create_timer(1, false).timeout
	error_log_cooldown = false

func create_log(error_message: Label, timer: int, can_spam := false) -> void:
	error_message.visible = true
	if can_spam == false:
		do_cooldown()
	$Logs/VBoxContainer.add_child(error_message)
	await get_tree().create_timer(timer, false).timeout
	error_message.queue_free()

func level_editor_is_playtesting() -> bool:
	if level_editor == null:
		return false
	if current_game_mode == GameMode.LEVEL_EDITOR:
		if level_editor.current_state == LevelEditor.EditorState.PLAYTESTING:
			return true
	return false

func level_editor_is_editing() -> bool:
	if level_editor == null:
		return false
	return level_editor.current_state != LevelEditor.EditorState.PLAYTESTING

func unlock_achievement(achievement_id := AchievementID.SMB1_CLEAR) -> void:
	if portal_game or Modifiers.is_cheating() or load("res://Scripts/Parts/MoreMoves.gd").has_portals():
		return
	achievements[achievement_id] = "1"
	if achievement_id != AchievementID.COMPLETIONIST:
		check_completionist_achievement()
	SaveManager.write_achievements()

func check_completionist_achievement() -> void:
	if achievements.count("0") == 1:
		unlock_achievement(AchievementID.COMPLETIONIST)

const FONT = preload("res://Assets/Sprites/UI/Font.fnt")

func sanitize_string(string := "") -> String:
	string = string.to_upper()
	for i in string.length():
		if FONT.has_char(string.unicode_at(i)) == false and string[i] != "\n":
			string = string.replace(string[i], " ")
	return string

func get_base_asset_version() -> int:
	var json = JSONParser.parse_to_dict(config_path.path_join("BaseAssets/pack_info.json"))
	var version = json.version
	return get_version_num_int(version)

func get_version_num_int(ver_num := "0.0.0") -> int:
	return int(ver_num.replace(".", ""))

func get_snapshot_num_int(ver_num := "26w00a") -> int:
	var year = ver_num.substr(0, 2)
	var week = ver_num.substr(3, 2)
	var num = ver_num[5]
	
	return (int(year) * int(week)) + int(num.unicode_at(0))

func get_rc_num_int(rc_num := "rc1") -> int:
	return int(rc_num.right(1)) * 1000

var translated_packs := []
var translations_vary := false

## Reading a language takes a moment, so it only happens when its text can have changed.
func refresh_translations() -> void:
	if translations_vary or translated_packs != Settings.file.visuals.resource_packs:
		load_default_translations()

func load_default_translations() -> void:
	translated_packs = Settings.file.visuals.resource_packs.duplicate()
	translations_vary = false
	for language in translations:
		TranslationServer.remove_translation(translations[language])
	translations.clear()
	read_language("en")
	read_language(Settings.file.game.lang)

## The languages that were read so far.
var translations: Dictionary[String, Translation] = {}

func read_language(language: String) -> void:
	if translations.has(language) or not language in lang_codes:
		return
	if language == "gal":
		create_gal_translation("res://Assets/Locale/en.json")
	else:
		create_translation_from_json(language)

func use_language(language: String) -> void:
	read_language(language)
	TranslationServer.set_locale(language)

func create_translation_from_json(locale := "") -> void:
	var locale_json := {}
	var read := []
	for resource_pack in Settings.file.visuals.resource_packs:
		var path = $ResourceSetterNew.get_resource_pack_path("res://Assets/Locale/" + locale + ".json", resource_pack)
		if read.has(path):
			continue
		read.append(path)
		var file_json = JSONParser.parse_to_dict(path)
		for i in file_json.keys():
			var value = file_json[i]
			if value is Dictionary:
				translations_vary = true
				value = $ResourceSetterNew.get_variation_json(value).source
			value = remove_cryllic_characters(value)
			if locale_json.has(i) == false:
				locale_json[i] = value.to_upper()
	var trans = Translation.new()
	trans.locale = locale
	for i in locale_json.keys():
		trans.add_message(i, locale_json[i])
	translations[locale] = trans
	TranslationServer.add_translation(trans)

func remove_cryllic_characters(message := "") -> String:
	const cryllic := "авекмнорстух’"
	const latin := "abekmhopctyx'"
	var idx := 0
	for i in cryllic:
		message = message.replace(i, latin[idx])
		idx += 1
	return message

func create_gal_translation(en_json_path := "") -> void:
	var en_json = JSONParser.parse_to_dict(en_json_path)
	var translation = Translation.new()
	for i in en_json.keys():
		translation.add_message(i, convert_en_to_gal(en_json[i]))
	translation.locale = "gal"
	translations["gal"] = translation
	TranslationServer.add_translation(translation)

func convert_en_to_gal(en_string := "") -> String:
	var gal_string = en_string.to_upper()
	var idx := 0
	for i in gal_string:
		if gal_string[idx] in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
			gal_string[idx] = String.chr(i.unicode_at(0) + 65248)
		idx += 1
	return gal_string

func in_custom_campaign(campaign := current_custom_campaign) -> bool:
	return campaign not in CAMPAIGNS and campaign != ""

func merge_dict(target: Dictionary, source: Dictionary) -> void:
	# SkyanUltra: Used to properly merge dictionaries JSONs rather than out right overwriting entries.
	for key in source.keys():
		if target.has(key) and target[key] is Dictionary and source[key] is Dictionary:
			merge_dict(target[key], source[key])
		else:
			target[key] = source[key]

func nice_json_format(json_string := "") -> String:
	var inside_array := 0
	var inside_obj := 0
	var indents := 0
	var end_reached := false
	for i in json_string.length():
		if json_string[i] == "{":
			inside_obj += 1
			if json_string[i + 1] != "}":
				indents += 1
				json_string = json_string.insert(i + 1, "\n")
				i += 1
				for x in indents:
					json_string = json_string.insert(i + 2, "\t")
					i += 1
		if json_string[i] == "[":
			inside_array += 1
			if inside_array > 1:
				indents += 1
		if json_string[i] == "]":
			inside_array -= 1
			if inside_array > 1:
				indents -= 1
		if json_string[i] == "}":
			if inside_obj > 0:
				indents -= 1
				json_string = json_string.insert(i + 1, "\n")
				i += 1
				for x in indents:
					json_string = json_string.insert(i - 1, "\t")
					i += 1
		if json_string[i] == ",":
			if inside_array <= 0:
				json_string = json_string.insert(i + 1, "\n")
				i += 1
				for x in indents:
					json_string = json_string.insert(i + 2, "\t")
					i += 1
	return json_string

# Like Input.is_action_just_pressed, but it allows pressing
# a button while another bind for it is already pressed.
func multibind_action_just_pressed(action: StringName) -> bool:
	# While a chat message is typed, no other menu listens.
	if OnlinePlay.chat.typing.busy and not OnlinePlay.chat.typing.listening:
		return false
	if Engine.is_in_physics_frame():
		return physics_multibind_pressed_buttons.get(action, -1) \
			== Engine.get_physics_frames()
	return process_multibind_pressed_buttons.get(action, -1) \
		== Engine.get_process_frames()

func _input(event: InputEvent) -> void:
	if not event.is_action_type() or not event.is_pressed():
		return
	for action in InputMap.get_actions():
		if event.is_action_pressed(action):
			if event is InputEventJoypadMotion:
				if unpressed_buttons.get(action, true) == false:
					return
			unpressed_buttons[action] = false
			process_multibind_pressed_buttons[action] = Engine.get_process_frames()
			# Add 1 physics frame, like Godot also does,
			# because "input may come in part way through a physics tick"
			# https://github.com/godotengine/godot/blob/2327a823578a30f09068f97272598521896d5633/core/input/input.cpp#L1025
			physics_multibind_pressed_buttons[action] = Engine.get_physics_frames() + 1

func handle_input() -> void:
	# Only those that were pressed before can have been let go.
	for action in unpressed_buttons:
		if not unpressed_buttons[action] and not Input.is_action_pressed(action):
			unpressed_buttons[action] = true

func warper_cooldown() -> void:
	await get_tree().create_timer(1, false).timeout
	Warper.can_warp = true
