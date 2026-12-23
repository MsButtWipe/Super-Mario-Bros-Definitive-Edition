class_name AccountButton
extends Label
## The Extras menu's last entry. Gets a "!" when the account needs a decision.

signal pressed

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_color_override("font_shadow_color", Color.BLACK)
	uppercase = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	AccountManager.changed.connect(refresh)
	refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

func refresh() -> void:
	text = tr("MENU_ACCOUNT")
	if not AccountManager.conflict.is_empty():
		text += " !"

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()
