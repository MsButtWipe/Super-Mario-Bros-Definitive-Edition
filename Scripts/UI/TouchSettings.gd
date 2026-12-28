class_name TouchSettings
extends RefCounted
## Builds the Touch section of the settings, for phones and tablets.

const CATEGORY := preload("res://Scripts/UI/SettingsCategory.gd")
const OPTION := preload("res://Scenes/Parts/SelectableOptionNode.tscn")
const SWITCH := ["SETTING_OFF", "SETTING_ON"]
const SIZES := ["TOUCH_TINY", "TOUCH_SMALL", "TOUCH_NORMAL", "TOUCH_LARGE", "TOUCH_HUGE"]
const OPTIONS := {
	"show": ["TOUCH_SHOW", ["SETTING_OFF", "TOUCH_NO_CONTROLLER", "MOUSE_ALWAYS"]],
	"menus": ["TOUCH_IN_MENUS", SWITCH],
	"settings": ["TOUCH_IN_SETTINGS", ["TOUCH_ONLY_DPAD", "TOUCH_TAPPING"]],
	"menu_side": ["TOUCH_MENU_SIDE", ["TOUCH_CENTRE", "TOUCH_BUTTONS_RIGHT", "TOUCH_BUTTONS_LEFT"]],
	"movement": ["TOUCH_MOVEMENT", ["TOUCH_DPAD", "TOUCH_STICK", "TOUCH_FLOATING"]],
	"move_size": ["TOUCH_MOVE_SIZE", SIZES],
	"button_size": ["TOUCH_BUTTON_SIZE", SIZES],
	"side": ["TOUCH_SIDE", ["TOUCH_RIGHT_HANDED", "TOUCH_LEFT_HANDED"]],
	"swap": ["TOUCH_SWAP", SWITCH],
	"run": ["TOUCH_RUN", ["TOUCH_HOLD", "TOUCH_SWITCH", "MOUSE_ALWAYS"]],
	"run_button": ["TOUCH_RUN_BUTTON", SWITCH],
	"pound_button": ["TOUCH_POUND_BUTTON", SWITCH],
	"jump_area": ["TOUCH_JUMP_AREA", ["TOUCH_ONLY_BUTTON", "TOUCH_HALF"]],
	"slide": ["TOUCH_SLIDE", SWITCH],
	"diagonals": ["TOUCH_DIAGONALS", ["SETTING_OFF", "TOUCH_NORMAL", "TOUCH_EASY"]],
	"dead_zone": ["TOUCH_DEAD_ZONE", ["TOUCH_SMALL", "TOUCH_NORMAL", "TOUCH_LARGE"]],
	"reach": ["TOUCH_REACH", ["TOUCH_SMALL", "TOUCH_NORMAL", "TOUCH_LARGE"]],
	"visibility": ["TOUCH_VISIBILITY", ["20%", "40%", "60%", "80%", "100%"]],
	"colour": ["TOUCH_COLOUR", ["MOUSE_WHITE", "MOUSE_RED", "MOUSE_GREEN", "MOUSE_YELLOW", "MOUSE_BLUE"]],
	"look": ["TOUCH_LOOK", ["TOUCH_GLASS", "TOUCH_SOLID", "TOUCH_OUTLINE"]],
	"labels": ["TOUCH_LABELS", ["TOUCH_LETTERS", "TOUCH_WORDS", "TOUCH_NONE"]],
	"fade": ["TOUCH_FADE", ["MOUSE_NEVER", "MOUSE_2_SECONDS", "MOUSE_5_SECONDS"]],
	"vibration": ["TOUCH_VIBRATION", ["SETTING_OFF", "TOUCH_LIGHT", "TOUCH_STRONG"]],
	"pause_button": ["TOUCH_PAUSE", SWITCH],
	"back_button": ["TOUCH_BACK", ["MOUSE_NOTHING", "TOUCH_PAUSES"]],
}
## Only Android has a back button or gesture, so elsewhere the pause button has to stay.
const ANDROID_ONLY := ["pause_button", "back_button"]

static func create(menu: Control) -> Control:
	var section := VBoxContainer.new()
	section.name = "Touch"
	section.visible = false
	section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.add_theme_constant_override("separation", -4)
	section.set_script(CATEGORY)
	section.category_name = "SETTINGS_TOUCH"
	section.active = false
	# So that changes show right away, even with the buttons hidden in menus.
	section.visibility_changed.connect(func(): TouchControls.preview = section.is_visible_in_tree())
	section.tree_exiting.connect(func(): TouchControls.preview = false)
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
		if key in ANDROID_ONLY and OS.get_name() == "iOS":
			continue
		var option := OPTION.instantiate()
		option.option_key = key
		option.title = OPTIONS[key][0]
		option.values = OPTIONS[key][1]
		option.settings_category = "touch"
		option.add_to_group("Options")
		option.value_changed.connect(TouchControls.set_option.bind(key))
		list.add_child(option)
		section.options.append(option)
	SharedSettings.add_button(section, "TOUCH_MOVE", move_buttons.bind(menu))
	return section

static func move_buttons(menu: Control) -> void:
	menu.can_move = false
	TouchControls.start_editing()
	await TouchControls.editing_done
	menu.can_move = true
