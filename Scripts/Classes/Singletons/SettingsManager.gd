extends Node

var file := {
	"video": {
		"mode": 0,
		"size": 0,
		"multiplier": 3,
		"vsync": 1,
		"drop_shadows": 1,
		"scaling": 0,
		"visuals": 0,
		"hud_size": 0, 
		"frame_limit" : 0,
		"show_fps": 0,
		"hide_bars": 1,
		"window_size": [1024, 960]
	},
	"audio": {
		"master": 10,
		"music": 10,
		"sfx": 10,
		"athletic_bgm": 1,
		"extra_bgm": 1,
		"skid_sfx": 1,
		"extra_sfx": 0,
		"pause_bgm": 1,
		"menu_bgm": 0,
		"when_not_focused": 1
	},
	"game": {
		"campaign": "SMB1",
		"battle_level": 1,
		"battle_levels": 0,
		"battle_previews": 1,
		"race_choice": 0,
		"race_level": "SMB1/World1/1-1",
		"race_bots": 7,
		"race_strength": 1,
		"save_slot": 1,
		"lang": "en",
	},
	"editor": {
		"seen_guide": false,
		
		"show_trail": false,
		"show_grid": true,
		"show_gizmos": true,
		
		"autosave_enabled": true,
		"autosave_min_timer": 5,
		"autosave_before_test": false
	},
	"keyboard":
	{
		"jump": "Z",
		"run": "X",
		"action": "X",
		"spin_jump": "C",
		"portal_blue": "V",
		"portal_orange": "B",
		"portal_reset": "R",
		"move_left": "Left",
		"move_right": "Right",
		"move_up": "Up",
		"move_down": "Down",
		"ui_accept": "Z",
		"ui_back": "X",
		"pause": "Escape"
	},
	"controller":
	{
		"deadzone": 5,
		"jump": [0, 1],
		"run": [2, 3],
		"action": [2, 3],
		"spin_jump": [10, 9],
		"portal_blue": "4,1",
		"portal_orange": "5,1",
		"portal_reset": 7,
		"move_left": "0,-1",
		"move_right": "0,1",
		"move_up": "1,-1",
		"move_down": "1,1",
		"ui_accept": 0,
		"ui_back": 1,
		"pause": 6
	},
	"mouse":
	{
		"menus": 1,
		"hover": 1,
		"right_click": 1,
		"wheel": 1,
		"play": 1,
		"play_buttons": 0,
		"play_run": 0,
		"play_distance": 1,
		"cursor_style": 0,
		"cursor_size": 1,
		"cursor_colour": 0,
		"hide_idle": 0,
		"hide_play": 1,
		"confine": 0
	},
	"touch":
	{
		"show": 1,
		"menus": 1,
		"settings": 0,
		"menu_side": 1,
		"movement": 0,
		"move_size": 2,
		"dead_zone": 1,
		"diagonals": 1,
		"button_size": 2,
		"swap": 0,
		"run": 0,
		"run_button": 0,
		"slide": 1,
		"jump_area": 0,
		"side": 0,
		"reach": 1,
		"visibility": 2,
		"colour": 0,
		"look": 0,
		"labels": 0,
		"fade": 0,
		"vibration": 0,
		"pause_button": 1,
		"back_button": 1,
		"moved": {}
	},
	"visuals":
	{
		"parallax_style": 2,
		"resource_packs": [Global.ROM_PACK_NAME],
		"modern_hud": 0,
		"rainbow_style": 0,
		"extra_bgs": 1,
		"bg_particles": 1,
		"transform_style": 0,
		"athletic_bgm": 1,
		"skid_sfx": 1,
		"text_shadows": 1,
		"bridge_animation": 0,
		"visible_timers": 0,
		"transition_animation": 0,
		"smbs_scroll": 0,
		"colour_pipes": 1,
		"firebar_style": 0,
		"extra_particles": 0
	},
	"gameplay":
	{
		"physics_style": 1,
		"checkpoint_style": 0,
		"back_scroll": 0,
		"spiny_style": 1,
		"lakitu_style": 0,
		"hammer_bro_style": 1,
		"bowser_style": 1,
		"split_screen": 0,
		"join_in_level": 0,
		"skip_cutscenes": 0,
		"spin_jump": 0,
		"ground_pound": 0,
		"portal_gun": 0,
	},
	"difficulty":
	{
		"damage_style": 1,
		"level_design": 0,
		"time_limit": 1,
		"inf_lives": 0,
		"flagpole_lives": 0,
		"game_over_behaviour": 0,
		"extra_checkpoints": 0,
	},
	"modifiers": {}
}

const ExtraControls := preload("res://Scripts/Parts/ExtraControls.gd")

## What a new player starts with, for resetting.
var defaults := {}

signal saved

static var SETTINGS_DIR: String = Global.config_path.path_join("settings.cfg")

func _enter_tree() -> void:
	ExtraControls.add_controls()
	if OS.has_feature("mobile") or OS.has_feature("web"):
		# Phones and browsers are wider than any fixed size, so fill the screen unless the player chose otherwise.
		file.video.size = Global.RESOLUTIONS.size() - 1
		file.video.scaling = 1
	defaults = file.duplicate_deep()
	DirAccess.make_dir_absolute(Global.config_path.path_join("resource_packs"))
	load_settings()
	await get_tree().physics_frame
	apply_settings()
	TranslationServer.set_locale(Settings.file.game.lang)
	get_last_exclusive_window().size_changed.connect(on_window_resized)

func save_settings() -> void:
	var cfg_file = ConfigFile.new()
	var file_to_save = file.duplicate_deep()
	var idx := 0
	for i in file_to_save.visuals.resource_packs:
		if i == Global.custom_pack:
			file_to_save.visuals.resource_packs.remove_at(idx)
		idx += 1
	for section in file_to_save.keys():
		for key in file_to_save[section].keys():
			cfg_file.set_value(section, key, file_to_save[section][key])
	cfg_file.set_value("game", "seen_disclaimer", true)
	cfg_file.set_value("game", "campaign", "SMB35" if Global.current_game_mode == Global.GameMode.BATTLE else file.game.campaign if Global.current_game_mode == Global.GameMode.RACE else Global.game_id())
	cfg_file.save(SETTINGS_DIR)
	saved.emit()

## Nothing was ever saved here before.
var is_first_start := false

func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_DIR) == false:
		is_first_start = true
		save_settings()
	var cfg_file = ConfigFile.new()
	cfg_file.load(SETTINGS_DIR)
	for section in cfg_file.get_sections():
		if not file.has(section):
			file[section] = {}
		for key in cfg_file.get_section_keys(section):
			file[section][key] = cfg_file.get_value(section, key)
			print([section, key, cfg_file.get_value(section, key)])
			print(file[section][key])
	fix_broken_settings()

func fix_broken_settings() -> void:
	# This used to start as a part of 1, while the menu counts from 0 to 10.
	if file.controller.deadzone is float:
		file.controller.deadzone = roundi(file.controller.deadzone * 10)
	# Fix any "permanently-enabled" resource packs from 1.0.2 snapshots after portable mode was added, but before this bug was fixed
	for i in range(file.visuals.resource_packs.size()):
		file.visuals.resource_packs[i] = str(file.visuals.resource_packs[i]).trim_prefix("/")

func apply_deadzone() -> void:
	# Never quite nothing, or a resting stick would count as held.
	var deadzone := clampf(file.controller.deadzone / 10.0, 0.05, 0.95)
	for action in InputMap.get_actions():
		InputMap.action_set_deadzone(action, deadzone)

## The controls that the game starts with. Loading them forgets every control that was added later.
func load_first_controls() -> void:
	InputMap.load_from_project_settings()
	ExtraControls.add_controls()
	get_node("/root/OnlinePlay").add_chat_action()
	get_node("/root/Battle").add_actions()
	apply_deadzone()

func apply_settings() -> void:
	for i in file.video.keys():
		$Apply/Video.set_value(i, file.video[i])
	for i in file.audio.keys():
		$Apply/Audio.set_value(i, file.audio[i])
	apply_deadzone()
	if Settings.file.game.has("characters"):
		var idx := 0
		for i in Settings.file.game.characters.slice(0, Global.player_characters.size()):
			Global.player_characters[idx] = int(i)
			idx += 1
	if Global.CAMPAIGNS.has(Global.current_campaign) == false:
		Global.current_campaign = "SMB1"

## Puts every option back, but keeps the language, save slot, resource packs and level editor as they are.
func reset() -> void:
	var packs: Array = file.visuals.resource_packs
	for section in defaults:
		if not section in ["game", "editor"]:
			file[section] = defaults[section].duplicate_deep()
	file.visuals.resource_packs = packs
	use_new_values()

## For when many options changed at once.
func use_new_values() -> void:
	apply_settings()
	TranslationServer.set_locale(file.game.lang)
	get_node("/root/MousePlay").update_cursor()
	get_node("/root/TouchControls").refresh()
	# In a multiplayer game the controls are shared out, so they come back afterwards.
	if Global.connected_players == 1:
		load_first_controls()
	get_tree().call_group("Options", "update_starting_values")
	save_settings()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		AudioServer.set_bus_mute(0, file.audio.when_not_focused == 0)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, false)

## Used for the settings menu to update when pressing the fullscreen shortcut.
signal fullscreen_toggled

## The last window mode before toggle to Fullscreen.
var old_mode_value := 0

## Toggle Fullscreen with the press of a shortcut.
func toggle_fullscreen() -> void:
	if (Settings.file.video.mode != 3):
		old_mode_value = Settings.file.video.mode
		$Apply/Video.window_mode_changed(3)
	else:
		$Apply/Video.window_mode_changed(old_mode_value)
	fullscreen_toggled.emit()

func on_window_resized() -> void:
	var window_size = get_viewport().get_window().size
	if get_viewport().get_window().mode == Window.Mode.MODE_MAXIMIZED:
		Settings.file.video.mode = 1
	elif get_viewport().get_window().mode == Window.Mode.MODE_WINDOWED and Settings.file.video.mode < 2:
		Settings.file.video.mode = 0
	Settings.file.video.window_size[0] = window_size.x
	Settings.file.video.window_size[1] = window_size.y
	Settings.save_settings()
