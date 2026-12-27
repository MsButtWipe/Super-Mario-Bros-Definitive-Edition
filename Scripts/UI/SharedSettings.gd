class_name SharedSettings
extends RefCounted
## Adds the options that every Definitive Edition game has and Remastered didn't.
## Their names, order and values are written down in Docs/SETTINGS_STANDARD.md.

const WebFiles := preload("res://Scripts/Parts/WebFiles.gd")
const OPTION := preload("res://Scenes/Parts/SelectableOptionNode.tscn")
const BUTTON := preload("res://Scenes/Parts/SelectableOptionButton.tscn")

static func add_to(menu: Control) -> void:
	var sections := menu.get_node("PanelContainer/MarginContainer/VBoxContainer")
	var video := sections.get_node("Video/WindowChanger")
	add_switch(sections.get_node("Video"), "video", "show_fps", "VIDEO_SHOW_FPS", video.show_fps_changed)
	if OS.has_feature("mobile"):
		var mode: Control = sections.get_node("Video/WindowMode")
		if OS.get_name() == "Android":
			add_switch(sections.get_node("Video"), "video", "hide_bars", "VIDEO_HIDE_BARS", video.hide_bars_changed, mode)
		sections.get_node("Video").options.erase(mode)
		mode.queue_free()
	else:
		var audio := sections.get_node("Audio/AudioAdjuster")
		add_switch(sections.get_node("Audio"), "audio", "when_not_focused", "AUDIO_WHEN_NOT_FOCUSED", audio.when_not_focused_changed)
	for page in ["KeyboardControls", "Controller"]:
		var section := sections.get_node(page)
		section.get_node("Label").hide()
		add_profiles(section)
		add_button(section, "SETTINGS_RESET_BINDINGS", section.get_node("InputMapSaving").reset_inputs)
	var data := sections.get_node("Data")
	var backup := add_button(data, "DATA_BACK_UP", Callable())
	backup.button_pressed.connect(back_up.bind(backup))
	var reset := add_button(data, "DATA_RESET_SETTINGS", Callable())
	reset.button_pressed.connect(reset_settings.bind(reset))
	if not OS.has_feature("mobile") and not WebFiles.is_web():
		add_button(data, "DATA_OPEN_FOLDER", open_folder)
	# A half-finished question or an old answer shouldn't be there the next time.
	menu.closed.connect(func():
		backup.title = "DATA_BACK_UP"
		reset.title = "DATA_RESET_SETTINGS"
		# Both sections are saved by now, so the game goes back to its own controls.
		Settings.shown_profile = -1
		Settings.use_controls())

## Which game's controls the section shows. It starts with the ones of the current game.
static func add_profiles(section: Control) -> void:
	var option := OPTION.instantiate()
	option.name = "Profile"
	option.title = "CONTROLS_PROFILE"
	option.values = Settings.PROFILE_NAMES
	option.settings_category = ""
	option.selected_index = Settings.profile()
	option.value_changed.connect(section.get_node("InputMapSaving").choose_profile)
	section.options.front().add_sibling(option)
	option.get_parent().move_child(option, 0)
	section.options.push_front(option)

static func add_switch(section: Control, category: String, key: String, title: String, action: Callable, after: Control = null) -> void:
	if after == null:
		after = section.options.back()
	var option := OPTION.instantiate()
	option.option_key = key
	option.title = title
	option.values = ["SETTING_OFF", "SETTING_ON"]
	option.settings_category = category
	option.add_to_group("Options")
	option.value_changed.connect(action)
	after.add_sibling(option)
	section.options.insert(section.options.find(after) + 1, option)

static func add_button(section: Control, title: String, action: Callable) -> Control:
	var button := BUTTON.instantiate()
	button.title = title
	if action.is_valid():
		button.button_pressed.connect(action)
	section.options.back().add_sibling(button)
	section.options.append(button)
	return button

static func back_up(button: Control) -> void:
	# A browser can forget its copy, so there the player gets a file.
	var worked: bool = WebFiles.save_folder(Global.config_path.path_join("saves"), "smbde-saves.zip") if WebFiles.is_web() else SaveManager.back_up()
	button.title = "DATA_BACKED_UP" if worked else "DATA_BACK_UP_FAILED"

## Asks once more before doing it.
static func reset_settings(button: Control) -> void:
	if button.title == "DATA_RESET_SURE":
		Settings.reset()
		button.title = "DATA_RESET_DONE"
	else:
		button.title = "DATA_RESET_SURE"

static func open_folder() -> void:
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(Global.config_path), true)
