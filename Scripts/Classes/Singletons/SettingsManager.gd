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
		"dive": "D",
		"portal_blue": "V",
		"portal_orange": "B",
		"portal_reset": "R",
		"portal_use": "E",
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
		"spin_jump": [10],
		"dive": [9],
		"portal_blue": "4,1",
		"portal_orange": "5,1",
		"portal_reset": 7,
		"portal_use": [],
		"move_left": "0,-1",
		"move_right": "0,1",
		"move_up": "1,-1",
		"move_down": "1,1",
		"ui_accept": 0,
		"ui_back": 1,
		"pause": 6
	},
	# The defaults of mari0. Its mouse buttons are always there, so the portals need no keys. The menus also keep Z.
	"keyboard_mari0":
	{
		"jump": ["Space"],
		"run": ["Shift"],
		"action": ["Shift"],
		"spin_jump": ["C"],
		"dive": ["F"],
		"portal_blue": [],
		"portal_orange": [],
		"portal_reset": ["R"],
		"portal_use": ["E"],
		"move_left": ["A"],
		"move_right": ["D"],
		"move_up": ["W"],
		"move_down": ["S"],
		"ui_accept": ["Space", "Z"],
		"ui_back": ["X"],
		"pause": ["Escape"]
	},
	# With the stick next to the directional pad, which is all that mari0 uses.
	"controller_mari0":
	{
		"jump": [0],
		"run": [2],
		"action": [2],
		"spin_jump": ["5,1"],
		"dive": ["4,1"],
		"portal_blue": [9],
		"portal_orange": [10],
		"portal_reset": [3],
		"portal_use": [1],
		"move_left": [13, "0,-1"],
		"move_right": [14, "0,1"],
		"move_up": [11, "1,-1"],
		"move_down": [12, "1,1"],
		"ui_accept": [0],
		"ui_back": [1],
		"pause": [6]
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
		"pound_button": 1,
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
		"subtitle": 1,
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
		"air_twirl": 0,
		"ground_pound": 0,
		"wall_jump": 0,
		"dive": 0,
		"jump_buffer": 1,
		"coyote_time": 0,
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

const DEVICES := ["keyboard", "controller"]
## What each set of controls adds to the names above: the one for most games, and the one for mari0.
const PROFILES := ["", "_mari0"]
## In the font of the game, mari0 looks like Mario, so it is called Portal Mario.
const PROFILE_NAMES := ["Super Mario", "Portal Mario"]
const MENU_DIRECTIONS := ["ui_left", "ui_right", "ui_up", "ui_down"]

## The set that the settings menu shows, or -1 for the one of the current game.
var shown_profile := -1
## What the project itself has for each action.
var first_events := {}

## What a new player starts with, for resetting.
var defaults := {}

signal saved

## Known once this is in the tree. The script itself can be read before there is a Global.
static var SETTINGS_DIR := ""

func _enter_tree() -> void:
	SETTINGS_DIR = Global.config_path.path_join("settings.cfg")
	ExtraControls.add_controls()
	if OS.has_feature("mobile") or OS.has_feature("web"):
		# Phones and browsers are wider than any fixed size, so fill the screen unless the player chose otherwise.
		file.video.size = Global.RESOLUTIONS.size() - 1
		file.video.scaling = 1
	defaults = file.duplicate_deep()
	for action: String in file.keyboard.keys().map(action_of) + MENU_DIRECTIONS:
		first_events[action] = InputMap.action_get_events(action)
	DirAccess.make_dir_absolute(Global.config_path.path_join("resource_packs"))
	load_settings()
	# Known before anything is shown, so that the menus are made with the right font. Changing it later measures all their text again.
	Global.set_game(file.game.campaign)
	use_controls()
	await get_tree().physics_frame
	apply_settings()
	Global.use_language(Settings.file.game.lang)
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
	for section: String in FREE_FOR_DIVE:
		if not cfg_file.has_section_key(section, "dive"):
			add_dive(section)
	# The Air Twirl used to be a part of the Spin Jump.
	if not cfg_file.has_section_key("gameplay", "air_twirl") and file.gameplay.spin_jump == 1:
		file.gameplay.air_twirl = 1
	fix_broken_settings()

## What the dive can start with in settings from before there was one, as the player may already use a button for something else.
const FREE_FOR_DIVE := {"keyboard": ["D", "F", "S", "A", "Q"], "controller": [9, 7, 8], "keyboard_mari0": ["F", "Q", "V", "G"], "controller_mari0": ["4,1", 7, 8]}

func add_dive(section: String) -> void:
	# The Air Twirl used to have two buttons, and gives one of them away.
	var both: Array = {"controller": [10, 9], "controller_mari0": ["4,1", "5,1"]}.get(section, [])
	if not both.is_empty() and file[section].spin_jump is Array and file[section].spin_jump == both:
		file[section].spin_jump = defaults[section].spin_jump.duplicate()
	var used := []
	for control: String in file[section]:
		if control != "dive" and control != "deadzone" and not control.begins_with("ui_"):
			used.append_array(file[section][control] if file[section][control] is Array else [file[section][control]])
	file[section].dive = FREE_FOR_DIVE[section].filter(func(button: Variant) -> bool: return not button in used).slice(0, 1)

## Another profile was chosen, with its own settings.
func use_folder() -> void:
	SETTINGS_DIR = Global.config_path.path_join("settings.cfg")
	shown_profile = -1
	file = defaults.duplicate_deep()
	load_settings()
	Global.set_game(file.game.campaign)
	Global.player_characters = [0, 1, 2, 3, 0, 1, 2, 3]
	use_new_values()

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

# --- Controls ---

func action_of(control: String) -> String:
	return control if control.begins_with("ui_") or control == "pause" else control + "_0"

func profile() -> int:
	return shown_profile if shown_profile >= 0 else int(Global.portal_game)

func section_of(device: String) -> String:
	return device + PROFILES[profile()]

## Makes the chosen buttons work. With several players on one device, they are shared out again.
func use_controls() -> void:
	var together := get_node_or_null("/root/LocalMultiplayer")
	var is_shared: bool = together != null and not together.original_controls.is_empty()
	if is_shared:
		together.restore_controls()
	for action: String in MENU_DIRECTIONS:
		set_events(action, first_events[action])
	for control: String in file.keyboard:
		var action := action_of(control)
		if not first_events.has(action):
			continue
		var events := []
		for device: String in DEVICES:
			events.append_array(chosen_events(device, control, first_events[action].filter(is_from.bind(device))))
		set_events(action, events)
	if is_shared:
		together.apply_controls()

func set_events(action: String, events: Array) -> void:
	InputMap.action_erase_events(action)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)

func is_from(event: InputEvent, device: String) -> bool:
	return event is InputEventKey if device == "keyboard" else event is InputEventJoypadButton or event is InputEventJoypadMotion

## A list is everything there is. A single one only takes the place of the first.
func chosen_events(device: String, control: String, first: Array) -> Array:
	var value: Variant = file[section_of(device)].get(control)
	if value is Array:
		return value.map(event_from.bind(device)).filter(func(event: Variant): return event != null)
	var event: InputEvent = event_from(value, device)
	if event != null:
		return [event] + first.slice(1)
	return first.slice(1) if value is String else first

func event_from(value: Variant, device: String) -> InputEvent:
	if device == "keyboard":
		if value is String and value != "":
			var key := InputEventKey.new()
			key.keycode = OS.find_keycode_from_string(value)
			return key
	elif value is String and value.contains(","):
		var stick := InputEventJoypadMotion.new()
		stick.axis = int(value.get_slice(",", 0)) as JoyAxis
		stick.axis_value = int(value.get_slice(",", 1))
		return stick
	elif value is int:
		var button := InputEventJoypadButton.new()
		button.button_index = value as JoyButton
		return button
	return null

## Remembers what the player chose in the settings menu.
func keep_controls(device: String) -> void:
	# In a multiplayer game the controls are shared out, which is not what the player chose.
	if Global.connected_players > 1:
		return
	for control: String in defaults.keyboard:
		file[section_of(device)][control] = InputMap.action_get_events(action_of(control)).filter(is_from.bind(device)).map(name_of)

func name_of(event: InputEvent) -> Variant:
	if event is InputEventKey:
		return OS.get_keycode_string(event.keycode)
	return event.button_index if event is InputEventJoypadButton else "%d,%d" % [event.axis, signf(event.axis_value)]

func reset_controls(device: String) -> void:
	var section := section_of(device)
	for control: String in defaults[section]:
		if control != "deadzone":
			file[section][control] = defaults[section][control].duplicate() if defaults[section][control] is Array else defaults[section][control]
	use_controls()
	save_settings()

## Another game was chosen, and it may have its own controls.
func change_profile() -> void:
	use_controls()
	# The button that chose it would count as held until it is pressed again.
	for action: String in first_events:
		Input.action_release(action)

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
	Global.use_language(file.game.lang)
	get_node("/root/MousePlay").update_cursor()
	get_node("/root/TouchControls").refresh()
	use_controls()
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
