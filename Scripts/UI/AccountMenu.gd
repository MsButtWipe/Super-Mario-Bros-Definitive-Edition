class_name AccountMenu
extends Control
## Everything behind the title screen's Account button: signing up, logging in, setting a new
## password, and choosing between two different saves. Works with keyboard, controller, mouse and touch.

signal closed

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")

const NORMAL_COLOUR := Color.WHITE
const DIM_COLOUR := Color("9c9c9c")
const WARNING_COLOUR := Color("ff8170")

const NAME_LENGTH := 16
const PASSWORD_MIN := 8
const PASSWORD_LENGTH := 64
const CODE_LENGTH := 40
const VISIBLE_CHARACTERS := 24

var page := ""
var selected_index := 0
var values := {}
var message := ""
var message_is_error := false
var recovery_code := ""
var confirming := false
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
	AccountManager.changed.connect(account_changed)
	AccountManager.busy_changed.connect(refresh)

func make_label(parent: Control) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func open() -> void:
	show()
	opened_on_frame = Engine.get_process_frames()
	TouchControls.hide_for_menu(true)
	go_to(home_page())
	if AccountManager.is_signed_in() and AccountManager.conflict.is_empty():
		AccountManager.sync()

func close() -> void:
	stop_editing()
	values.clear()
	recovery_code = ""
	hide()
	TouchControls.hide_for_menu(false)
	closed.emit()

func _exit_tree() -> void:
	TouchControls.hide_for_menu(false)

func home_page() -> String:
	if not AccountManager.is_available():
		return "offline"
	if not AccountManager.is_signed_in():
		return "start"
	return "account" if AccountManager.conflict.is_empty() else "conflict"

func account_changed() -> void:
	if visible and not waiting and page in ["start", "account", "conflict"]:
		if home_page() != page:
			go_to(home_page())
		else:
			refresh()

# --- Pages ---

func go_to(new_page: String) -> void:
	stop_editing()
	page = new_page
	selected_index = 0
	confirming = false
	message = ""
	message_is_error = false
	for secret in ["password", "repeat", "code"]:
		values.erase(secret)
	build()

func build() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	match page:
		"offline":
			title.text = tr("MENU_ACCOUNT_TITLE")
			message = tr("MENU_ACCOUNT_NO_SERVER")
			add_row("MENU_ACCOUNT_BACK", close)
		"start":
			title.text = tr("MENU_ACCOUNT_TITLE")
			add_row("slot", next_slot)
			add_row("MENU_ACCOUNT_LOG_IN", go_to.bind("login"))
			add_row("MENU_ACCOUNT_CREATE", go_to.bind("signup"))
			add_row("MENU_ACCOUNT_FORGOT", go_to.bind("recover"))
			add_row("MENU_ACCOUNT_BACK", close)
		"login":
			title.text = tr("MENU_ACCOUNT_LOG_IN")
			add_field("username", "MENU_ACCOUNT_USERNAME")
			add_field("password", "MENU_ACCOUNT_PASSWORD")
			add_row("MENU_ACCOUNT_LOG_IN", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("start"))
		"signup":
			title.text = tr("MENU_ACCOUNT_CREATE")
			add_field("username", "MENU_ACCOUNT_USERNAME")
			add_field("password", "MENU_ACCOUNT_PASSWORD")
			add_field("repeat", "MENU_ACCOUNT_REPEAT")
			add_row("MENU_ACCOUNT_CREATE", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("start"))
		"recover":
			title.text = tr("MENU_ACCOUNT_FORGOT")
			add_field("username", "MENU_ACCOUNT_USERNAME")
			add_field("code", "MENU_ACCOUNT_CODE")
			add_field("password", "MENU_ACCOUNT_NEW_PASSWORD")
			add_row("MENU_ACCOUNT_SET_PASSWORD", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("start"))
		"code":
			title.text = tr("MENU_ACCOUNT_CODE")
			message = recovery_code + "\n\n" + tr("MENU_ACCOUNT_CODE_NOTE")
			add_row("MENU_ACCOUNT_COPY", copy_code)
			add_row("MENU_ACCOUNT_CODE_SAVED", leave_code)
		"account":
			title.text = AccountManager.username().to_upper()
			add_row("slot", next_slot)
			add_row("MENU_ACCOUNT_SYNC", AccountManager.sync)
			add_row("MENU_ACCOUNT_LOG_OUT", log_out)
			add_row("MENU_ACCOUNT_DELETE", go_to.bind("delete"))
			add_row("MENU_ACCOUNT_BACK", close)
		"delete":
			title.text = tr("MENU_ACCOUNT_DELETE")
			message = tr("MENU_ACCOUNT_DELETE_NOTE")
			add_field("password", "MENU_ACCOUNT_PASSWORD")
			add_row("MENU_ACCOUNT_DELETE", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("account"))
		"conflict":
			title.text = tr("MENU_ACCOUNT_CONFLICT")
			message = tr("MENU_ACCOUNT_CONFLICT_NOTE")
			add_row("MENU_ACCOUNT_KEEP_DEVICE", resolve.bind(true))
			add_row("MENU_ACCOUNT_KEEP_ONLINE", resolve.bind(false))
			add_row("MENU_ACCOUNT_LATER", close)
	refresh()

func add_row(text: String, action: Callable, field := "") -> void:
	var label := make_label(list)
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
		var text: String = tr(row.text)
		if row.text == "slot":
			text = "%s %d" % [tr("MENU_SLOT_FILE"), SaveManager.current_slot]
			if SaveManager.slot_is_empty(SaveManager.current_slot):
				text += " - " + tr("MENU_SLOT_EMPTY")
			text += "  ◄►"
		text = text.to_upper()
		if row.field != "":
			text += ": " + shown_value(row.field)
		row.label.text = ("►" if i == selected_index else " ") + text
		row.label.visible = editing == "" or row.field == editing
		row.label.modulate = NORMAL_COLOUR if not waiting else DIM_COLOUR
	var text := message
	var is_error := message_is_error
	if waiting or AccountManager.busy:
		text = tr("MENU_ACCOUNT_WAIT")
		is_error = false
	elif text == "" and page == "start":
		text = tr("MENU_ACCOUNT_SLOT_NOTE")
	elif text == "" and page == "account":
		text = sync_status()
		is_error = AccountManager.last_error != ""
	note.text = text if page == "code" else text.to_upper()
	note.modulate = WARNING_COLOUR if is_error else (NORMAL_COLOUR if page == "code" else DIM_COLOUR)
	note.visible = text != "" and editing == ""
	keys.visible = editing != ""

func shown_value(field: String) -> String:
	var value: String = values.get(field, "")
	if field in ["password", "repeat"] and value != "":
		# The newest character stays readable while typing.
		var last := value.right(1).to_upper()
		if editing != field or AccountKeyboard.SYMBOLS.has(last):
			last = "*"
		value = "*".repeat(value.length() - 1) + last
	var room: int = VISIBLE_CHARACTERS - tr(rows[selected_index].text).length() if editing == field else VISIBLE_CHARACTERS
	# The game's font only has capitals.
	return value.to_upper().right(maxi(room, 8)) + ("_" if editing == field else "")

func sync_status() -> String:
	if AccountManager.last_error != "":
		return error_text(AccountManager.last_error)
	var synced_at := int(AccountManager.session.get("synced_at", 0))
	if synced_at == 0:
		return tr("MENU_ACCOUNT_NOT_SYNCED")
	var bias: int = Time.get_time_zone_from_system().bias * 60
	return tr("MENU_ACCOUNT_SYNCED") + " " + Time.get_datetime_string_from_unix_time(synced_at + bias, true).left(16)

func error_text(error: String) -> String:
	var key := "MENU_ACCOUNT_ERROR_" + error.to_upper()
	var text := tr(key)
	return text if text != key else tr("MENU_ACCOUNT_ERROR_SERVER_ERROR")

func show_error(error: String) -> void:
	message = error_text(error)
	message_is_error = true
	refresh()

# --- Actions ---

func next_slot() -> void:
	change_slot(1)

func change_slot(direction: int) -> void:
	if AccountManager.busy:
		return
	SaveManager.select_slot(wrapi(SaveManager.current_slot + direction, 1, SaveManager.SLOT_COUNT + 1))
	go_to(home_page())

func problem_with_form() -> String:
	var player: String = values.get("username", "")
	if page != "delete":
		var allowed := RegEx.create_from_string("^[A-Za-z0-9_-]{3,16}$")
		if allowed.search(player) == null:
			return "bad_username"
	if values.get("password", "") == "":
		return "no_password"
	if page in ["signup", "recover"] and values.password.length() < PASSWORD_MIN:
		return "short_password"
	if page == "signup" and values.password != values.get("repeat", ""):
		return "repeat"
	if page == "recover" and values.get("code", "") == "":
		return "wrong_recovery"
	return ""

func submit() -> void:
	var problem := problem_with_form()
	if problem != "":
		show_error(problem)
		return
	if page == "delete" and not confirming:
		confirming = true
		message = tr("MENU_ACCOUNT_DELETE_CONFIRM")
		message_is_error = true
		refresh()
		return
	confirming = false
	waiting = true
	refresh()
	var answer := {}
	match page:
		"login": answer = await AccountManager.log_in(values.username, values.password)
		"signup": answer = await AccountManager.sign_up(values.username, values.password)
		"recover": answer = await AccountManager.recover(values.username, values.code.strip_edges(), values.password)
		"delete": answer = await AccountManager.delete_account(values.password)
	waiting = false
	if not visible:
		return
	if answer.has("error"):
		show_error(answer.error)
		return
	AudioManager.play_global_sfx("switch")
	if answer.has("recovery_code"):
		recovery_code = answer.recovery_code
		go_to("code")
	else:
		go_to(home_page())
	if AccountManager.is_signed_in():
		AccountManager.sync()

func copy_code() -> void:
	DisplayServer.clipboard_set(recovery_code)
	message = recovery_code + "\n\n" + tr("MENU_ACCOUNT_COPIED")
	refresh()

func leave_code() -> void:
	recovery_code = ""
	go_to(home_page())

func log_out() -> void:
	if AccountManager.busy:
		return
	waiting = true
	refresh()
	await AccountManager.log_out()
	waiting = false
	if visible:
		go_to(home_page())

func resolve(keep_this_device: bool) -> void:
	await AccountManager.resolve_conflict(keep_this_device)
	if visible:
		go_to(home_page())

# --- Input ---

func _process(_delta: float) -> void:
	# The press that opened the menu shouldn't also choose its first row.
	if not visible or waiting or Engine.get_process_frames() == opened_on_frame:
		return
	if editing != "":
		keys.handle_input()
		if Global.multibind_action_just_pressed("ui_back"):
			if values.get(editing, "") == "":
				stop_editing()
				refresh()
			else:
				key_pressed("delete")
		return
	var direction := int(Global.multibind_action_just_pressed("ui_down")) - int(Global.multibind_action_just_pressed("ui_up"))
	var sideways := int(Global.multibind_action_just_pressed("ui_right")) - int(Global.multibind_action_just_pressed("ui_left"))
	if direction != 0:
		select_row(wrapi(selected_index + direction, 0, rows.size()))
	elif sideways != 0 and rows[selected_index].text == "slot":
		change_slot(sideways)
	elif Global.multibind_action_just_pressed("ui_accept"):
		rows[selected_index].action.call()
	elif Global.multibind_action_just_pressed("ui_back") and page != "code":
		if page in ["login", "signup", "recover", "delete"]:
			go_to(home_page())
		else:
			close()

func select_row(index: int) -> void:
	if index == selected_index:
		return
	selected_index = index
	if confirming:
		confirming = false
		message = tr("MENU_ACCOUNT_DELETE_NOTE")
		message_is_error = false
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
	var limit: int = {"username": NAME_LENGTH, "code": CODE_LENGTH}.get(editing, PASSWORD_LENGTH)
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
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_ESCAPE]:
		if not event.echo:
			finish_editing()
	elif event.unicode >= 32 and not event.ctrl_pressed or event.unicode >= 32 and event.alt_pressed:
		type_text(char(event.unicode))
	elif event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return
	get_viewport().set_input_as_handled()
