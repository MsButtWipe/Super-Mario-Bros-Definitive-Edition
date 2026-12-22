class_name AccountButton
extends Label
## Sits in the title screen's top-left corner. Shows "Account", or the account's name.

signal pressed

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")

func _ready() -> void:
	position = Vector2(12, 0)
	add_theme_font_override("font", FONT)
	add_theme_color_override("font_shadow_color", Color.BLACK)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(set_highlighted.bind(true))
	mouse_exited.connect(set_highlighted.bind(false))
	AccountManager.changed.connect(refresh)
	refresh()

func refresh() -> void:
	text = AccountManager.username().to_upper() if AccountManager.is_signed_in() else tr("MENU_ACCOUNT").to_upper()
	if not AccountManager.conflict.is_empty():
		text += " !"
	reset_size()

func set_highlighted(on: bool) -> void:
	modulate = Color("ffd94a") if on else Color.WHITE

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()
