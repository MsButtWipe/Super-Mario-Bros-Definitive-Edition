class_name FormMenu
extends Control
## A panel with a title, rows to choose or type in, and a note below. The account and online menus build their
## pages on it. Works with keyboard, controller, mouse and touch.

signal closed

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")

const NORMAL_COLOUR := Color.WHITE
const DIM_COLOUR := Color("9c9c9c")
const WARNING_COLOUR := Color("ff8170")

const VISIBLE_CHARACTERS := 24

var page := ""
var selected_index := 0
var values := {}
var message := ""
var message_is_error := false
var waiting := false
var opened_on_frame := -1
## The field being typed in, or "".
var editing := ""

var title: Label
var note: Label
var list: VBoxContainer
var keys: AccountKeyboard
## Each row: {label, text, action, field, hidden}
var rows: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PANEL)
	panel.custom_minimum_size.x = 240
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)
	title = make_label(column)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	column.add_child(list)
	note = make_label(column)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys = AccountKeyboard.new()
	keys.key_pressed.connect(key_pressed)
	column.add_child(keys)
	keys.hide()
	hide()

func make_label(parent: Control, label := Label.new()) -> Label:
	label.add_theme_font_override("font", FONT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func open() -> void:
	show()
	opened_on_frame = Engine.get_process_frames()
	TouchControls.hide_for_menu(true)
	go_to(home_page())

func close() -> void:
	stop_editing()
	hide()
	TouchControls.hide_for_menu(false)
	closed.emit()

func _exit_tree() -> void:
	if visible:
		TouchControls.hide_for_menu(false)

# --- What each menu decides for itself ---

## The page to open with, and to go back to.
func home_page() -> String:
	return ""

## Fills the current page with add_row and add_field.
func build_page() -> void:
	pass

func row_text(row: Dictionary) -> String:
	return tr(row.text)

## Shown below the rows when there is no message.
func page_note() -> String:
	return ""

func is_busy() -> bool:
	return waiting

func is_hidden_field(_field: String) -> bool:
	return false

func length_of(_field: String) -> int:
	return VISIBLE_CHARACTERS

## The back button was pressed on this page.
func step_back() -> void:
	if page == home_page():
		close()
	else:
		go_to(home_page())

## Left or right was pressed on the selected row.
func step_sideways(_direction: int) -> void:
	pass

# --- Pages ---

func go_to(new_page: String) -> void:
	stop_editing()
	page = new_page
	selected_index = 0
	message = ""
	message_is_error = false
	build()

func build() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	build_page()
	refresh()

func add_row(text: String, action: Callable, field := "") -> void:
	var label := make_label(list, LongLabel.new())
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.clip_text = true
	label.custom_minimum_size.y = 10
	var index := rows.size()
	label.mouse_entered.connect(hover_row.bind(index))
	label.gui_input.connect(row_input.bind(index))
	rows.append({"label": label, "text": text, "action": action, "field": field})

func add_field(field: String, text: String) -> void:
	add_row(text, start_editing.bind(field), field)

func refresh() -> void:
	if not visible:
		return
	for i in rows.size():
		var row := rows[i]
		var text := row_text(row).to_upper()
		if row.field != "":
			text += ": " + shown_value(row.field)
		row.label.text = ("►" if i == selected_index else " ") + text
		row.label.visible = editing == "" or row.field == editing
		row.label.modulate = NORMAL_COLOUR if not waiting else DIM_COLOUR
	var text := message if message != "" else page_note()
	if is_busy():
		text = tr("MENU_ACCOUNT_WAIT")
	note.text = text.to_upper()
	note.modulate = WARNING_COLOUR if message_is_error and not is_busy() else DIM_COLOUR
	note.visible = text != "" and editing == ""
	keys.visible = editing != ""

func shown_value(field: String) -> String:
	var value: String = values.get(field, "")
	if is_hidden_field(field) and value != "":
		# The newest character stays readable while typing.
		var last := value.right(1).to_upper()
		if editing != field or AccountKeyboard.SYMBOLS.has(last):
			last = "*"
		value = "*".repeat(value.length() - 1) + last
	var room: int = VISIBLE_CHARACTERS - tr(rows[selected_index].text).length() if editing == field else VISIBLE_CHARACTERS
	# The game's font only has capitals.
	return value.to_upper().right(maxi(room, 8)) + ("_" if editing == field else "")

func error_text(error: String) -> String:
	var key := "MENU_ACCOUNT_ERROR_" + error.to_upper()
	var text := tr(key)
	return text if text != key else tr("MENU_ACCOUNT_ERROR_SERVER_ERROR")

func show_error(error: String) -> void:
	message = error_text(error)
	message_is_error = true
	refresh()

# --- Input ---

func _process(_delta: float) -> void:
	# The press that opened the menu shouldn't also choose its first row.
	if not visible or waiting or Engine.get_process_frames() == opened_on_frame:
		return
	if editing != "":
		keys.handle_input()
		if Global.multibind_action_just_pressed("ui_back"):
			if values.get(editing, "") == "" or TouchControls.back_touched:
				leave_field()
			else:
				key_pressed("delete")
		return
	var direction := int(Global.multibind_action_just_pressed("ui_down")) - int(Global.multibind_action_just_pressed("ui_up"))
	var sideways := int(Global.multibind_action_just_pressed("ui_right")) - int(Global.multibind_action_just_pressed("ui_left"))
	if direction != 0:
		select_row(wrapi(selected_index + direction, 0, rows.size()))
	elif sideways != 0:
		step_sideways(sideways)
	elif Global.multibind_action_just_pressed("ui_accept"):
		rows[selected_index].action.call()
	elif Global.multibind_action_just_pressed("ui_back"):
		step_back()

func select_row(index: int) -> void:
	if index == selected_index:
		return
	selected_index = index
	if Settings.file.audio.extra_sfx == 1:
		AudioManager.play_global_sfx("menu_move")
	refresh()

func hover_row(index: int) -> void:
	if not waiting and editing == "":
		select_row(index)

func row_input(event: InputEvent, index: int) -> void:
	if waiting or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if editing != "":
		return
	select_row(index)
	rows[index].action.call()

# --- Typing ---

func start_editing(field: String) -> void:
	editing = field
	message = ""
	message_is_error = false
	keys.reset()
	refresh()

func stop_editing() -> void:
	editing = ""

## The back button was pressed in a field with nothing in it.
func leave_field() -> void:
	stop_editing()
	refresh()

func escape_field() -> void:
	finish_editing()

func finish_editing() -> void:
	stop_editing()
	selected_index = mini(selected_index + 1, rows.size() - 1)
	refresh()

func key_pressed(key: String) -> void:
	match key:
		"done": finish_editing()
		"delete":
			values[editing] = values.get(editing, "").left(-1)
			refresh()
		_: type_text(key)

func type_text(text: String) -> void:
	var limit := length_of(editing)
	var value: String = values.get(editing, "")
	for character in text:
		var code := character.unicode_at(0)
		if code >= 32 and code != 127 and value.length() < limit:
			value += character
	values[editing] = value
	refresh()

## A real keyboard types straight into the field. The event stops here, so that letters
## which are also menu buttons only type.
func _input(event: InputEvent) -> void:
	if not visible or editing == "" or event is not InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_V and event.is_command_or_control_pressed():
		type_text(DisplayServer.clipboard_get().strip_edges())
	elif event.keycode == KEY_BACKSPACE:
		key_pressed("delete")
	elif event.keycode == KEY_ESCAPE:
		if not event.echo:
			escape_field()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
		if not event.echo:
			finish_editing()
	elif event.unicode >= 32 and not event.ctrl_pressed or event.unicode >= 32 and event.alt_pressed:
		type_text(char(event.unicode))
	elif event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return
	get_viewport().set_input_as_handled()
