class_name MouseSettings
extends RefCounted
## Builds the Mouse section of the settings.

const CATEGORY := preload("res://Scripts/UI/SettingsCategory.gd")
const OPTION := preload("res://Scenes/Parts/SelectableOptionNode.tscn")
const SWITCH := ["SETTING_OFF", "SETTING_ON"]
const OPTIONS := {
	"menus": ["MOUSE_MENUS", SWITCH],
	"hover": ["MOUSE_HOVER", SWITCH],
	"right_click": ["MOUSE_RIGHT_CLICK", ["MOUSE_NOTHING", "MOUSE_BACK"]],
	"wheel": ["MOUSE_WHEEL", ["SETTING_OFF", "MOUSE_NORMAL", "MOUSE_REVERSED"]],
	"play": ["MOUSE_PLAY", SWITCH],
	"play_buttons": ["MOUSE_PLAY_JUMP", ["MOUSE_LEFT", "MOUSE_RIGHT"]],
	"play_run": ["MOUSE_PLAY_RUN", ["MOUSE_OTHER_BUTTON", "MOUSE_DISTANCE"]],
	"play_distance": ["MOUSE_PLAY_DISTANCE", ["MOUSE_NEAR", "MOUSE_NORMAL", "MOUSE_FAR"]],
	"cursor_style": ["MOUSE_CURSOR", ["MOUSE_SYSTEM", "MOUSE_ARROW", "MOUSE_GLOVE"]],
	"cursor_size": ["MOUSE_SIZE", ["1", "2", "3", "4"]],
	"cursor_colour": ["MOUSE_COLOUR", ["MOUSE_WHITE", "MOUSE_RED", "MOUSE_GREEN", "MOUSE_YELLOW", "MOUSE_BLUE"]],
	"hide_idle": ["MOUSE_HIDE_IDLE", ["MOUSE_NEVER", "MOUSE_2_SECONDS", "MOUSE_5_SECONDS"]],
	"hide_play": ["MOUSE_HIDE_PLAY", SWITCH],
	"confine": ["MOUSE_CONFINE", ["MOUSE_NEVER", "MOUSE_FULL_SCREEN", "MOUSE_ALWAYS"]],
}

static func create() -> Control:
	var section := VBoxContainer.new()
	section.name = "Mouse"
	section.visible = false
	section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.add_theme_constant_override("separation", -4)
	section.set_script(CATEGORY)
	section.category_name = "SETTINGS_MOUSE"
	section.active = false
	var space := Control.new()
	space.custom_minimum_size.y = 4
	section.add_child(space)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	section.add_child(scroll)
	section.scroll_container = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", -4)
	scroll.add_child(list)
	for key: String in OPTIONS:
		var option := OPTION.instantiate()
		option.option_key = key
		option.title = OPTIONS[key][0]
		option.values = OPTIONS[key][1]
		option.settings_category = "mouse"
		option.add_to_group("Options")
		option.value_changed.connect(MousePlay.set_option.bind(key))
		list.add_child(option)
		section.options.append(option)
	return section
