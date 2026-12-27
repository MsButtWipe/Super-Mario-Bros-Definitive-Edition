class_name MultiplayerMenu
extends Control
## What Play leads to: Solo, Local or Online. Local goes on with how many players there are, how to
## play together, and who holds which keyboard side or controller.

signal closed
signal ready_to_play
signal race_chosen
signal solo_chosen
signal local_chosen
signal online_chosen

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")
const PlayerCountCard := preload("res://Scripts/UI/PlayerCountCard.gd")
const PlayerCountRow := preload("res://Scripts/UI/PlayerCountRow.gd")
const DIM_COLOUR := Color("9c9c9c")
const MODES := {
	"MENU_MULTIPLAYER_TURNS": LocalMultiplayer.Mode.TURNS,
	"MENU_MULTIPLAYER_COOP": LocalMultiplayer.Mode.COOP,
	"MENU_MULTIPLAYER_VS": LocalMultiplayer.Mode.VS,
}
## Everyone against each other as well, but through any single level.
const RACE := "MENU_RACE"

const PLACES := ["MENU_MULTIPLAYER_SOLO", "MENU_MULTIPLAYER_LOCAL", "MENU_MULTIPLAYER_ONLINE"]
const SPLIT := "DIFFI_SPLIT"
const SOLO := 0
const LOCAL := 1
const ONLINE := 2

## The numbers of players to choose from.
const COUNTS := [2, 3, 4, 5, 6, 7, 8]
## Three groups fit next to each other.
const ROW_WIDTH := 224.0

## What was chosen before is selected the next time.
static var last_place := SOLO
static var player_count := 2

## Whether something else has to be picked between the number of players and how to play together, which then goes on with open_modes.
var local_comes_later := false

var choosing_place := false
var choosing_count := false
var joining := false
var racing := false
var selected_index := 0
var mode := LocalMultiplayer.Mode.TURNS
var devices: Array[String] = []
var opened_on_frame := -1

var title: Label
var note: Label
var list: VBoxContainer
var rows: Array[Label] = []
var cards: Array[PlayerCountCard] = []
var card_row: PlayerCountRow = null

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
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	title = make_label(column)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	column.add_child(list)
	note = make_label(column)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.modulate = DIM_COLOUR
	hide()

func make_label(parent: Control) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.uppercase = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func open() -> void:
	show()
	show_place()

## The same players as last time only have to press Start.
func open_again() -> void:
	show()
	player_count = LocalMultiplayer.last_game.devices.size()
	selected_index = MODES.values().find(LocalMultiplayer.last_game.mode)
	show_joining()
	devices.assign(LocalMultiplayer.last_game.devices)
	refresh()

func open_modes() -> void:
	show()
	show_modes()

func close() -> void:
	hide()
	closed.emit()

func show_place() -> void:
	choosing_place = true
	choosing_count = false
	joining = false
	build(PLACES.size() + 1)
	selected_index = last_place
	refresh()

func show_counts() -> void:
	choosing_place = false
	choosing_count = true
	joining = false
	build(COUNTS.size() + 1)
	selected_index = maxi(0, COUNTS.find(player_count))
	card_row.choose(selected_index, true)
	refresh()

func show_modes() -> void:
	choosing_place = false
	choosing_count = false
	joining = false
	devices.clear()
	build(entries().size() + 1)

func show_joining() -> void:
	racing = entries()[selected_index] == RACE
	mode = LocalMultiplayer.Mode.VS if racing else MODES.values()[selected_index]
	choosing_count = false
	joining = true
	devices.clear()
	build(player_count + 2)

func build(row_count: int) -> void:
	opened_on_frame = Engine.get_process_frames()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	cards.clear()
	card_row = null
	# Eight players need the room.
	list.add_theme_constant_override("separation", 5 if row_count < 8 else -4)
	selected_index = player_count if joining else 0
	if choosing_count:
		build_cards()
	for i in range(rows.size(), row_count):
		var label := make_label(list)
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.custom_minimum_size.y = 10
		label.mouse_entered.connect(hover_row.bind(i))
		label.gui_input.connect(row_input.bind(i))
		rows.append(label)
	refresh()

func build_cards() -> void:
	card_row = PlayerCountRow.new(ROW_WIDTH)
	list.add_child(card_row)
	for direction in [-1, 1]:
		var arrow := make_label(self)
		remove_child(arrow)
		card_row.add_arrow(arrow, "◄" if direction < 0 else "►", direction)
	card_row.hovered.connect(hover_row)
	card_row.stepped.connect(step_cards)
	for i in COUNTS.size():
		var label := make_label(self)
		remove_child(label)
		var card := PlayerCountCard.new(COUNTS[i], label)
		card.gui_input.connect(row_input.bind(i))
		card_row.add_card(card)
		cards.append(card)
		rows.append(label)

## The entries above Back, except while joining.
func entries() -> Array:
	return PLACES if choosing_place else MODES.keys() + [RACE, SPLIT]

func is_split_row(index: int) -> bool:
	return not choosing_place and not choosing_count and not joining and index == MODES.size() + 1

func change_split(direction: int) -> void:
	Settings.file.gameplay.split_screen = wrapi(Settings.file.gameplay.split_screen + direction, 0, 3)
	Settings.save_settings()
	AudioManager.play_global_sfx("switch")
	refresh()

func can_select(index: int) -> bool:
	if not joining:
		return true
	return index > player_count or (index == player_count and devices.size() == player_count)

func refresh() -> void:
	title.text = tr(RACE if racing else MODES.keys()[MODES.values().find(mode)]) if joining else tr("MENU_PLAY_GAME" if choosing_place else "MENU_MULTIPLAYER_COUNT" if choosing_count else PLACES[LOCAL])
	for i in rows.size():
		var text := ""
		if i == rows.size() - 1:
			text = tr("MENU_ACCOUNT_BACK")
		elif choosing_count:
			text = str(COUNTS[i])
			cards[i].choose(i == selected_index)
		elif not joining:
			text = tr(entries()[i])
			if is_split_row(i):
				text += ": " + tr("DIFFI_SPLIT_%d" % Settings.file.gameplay.split_screen)
		elif i == player_count:
			text = tr("MENU_MULTIPLAYER_START")
		else:
			text = "%s %d: %s" % [tr("MENU_MULTIPLAYER_PLAYER"), i + 1, device_name(devices[i]) if i < devices.size() else tr("MENU_MULTIPLAYER_JOIN")]
		rows[i].text = ("►" if i == selected_index and can_select(i) else " ") + text
		rows[i].modulate = Color.WHITE
		if choosing_count and i < COUNTS.size():
			rows[i].text = text
			rows[i].modulate = Color.WHITE if i == selected_index else DIM_COLOUR
		elif joining and i < player_count:
			rows[i].modulate = LocalMultiplayer.COLOURS[i].lightened(0.4) if i < devices.size() else DIM_COLOUR
		elif not can_select(i):
			rows[i].modulate = DIM_COLOUR
	if joining:
		note.text = tr("MENU_MULTIPLAYER_JOIN_NOTE").replace("{KEY}", second_jump_key())
		if mode == LocalMultiplayer.Mode.TURNS:
			note.text += " " + tr("MENU_MULTIPLAYER_SHARE_NOTE")
	elif choosing_count:
		note.text = ""
	else:
		note.text = tr(entries()[selected_index] + "_NOTE") if selected_index < entries().size() else ""
		if is_split_row(selected_index):
			note.text = tr("DESC_SPLIT_%d" % Settings.file.gameplay.split_screen)
	note.visible = note.text != ""

func second_jump_key() -> String:
	return OS.get_keycode_string(LocalMultiplayer.KEY_SETS[LocalMultiplayer.second_key_set()]["jump"])

func device_name(device: String) -> String:
	match device:
		"keys": return tr("MENU_MULTIPLAYER_KEYS")
		"keys2": return tr("MENU_MULTIPLAYER_KEYS") + " 2"
	return "%s %d" % [tr("MENU_MULTIPLAYER_PAD"), int(device.trim_prefix("pad")) + 1]

# --- Input ---

func _process(_delta: float) -> void:
	# The press that opened this page shouldn't also choose something.
	if not visible or Engine.get_process_frames() <= opened_on_frame + 1:
		return
	var direction := int(Global.multibind_action_just_pressed("ui_down")) - int(Global.multibind_action_just_pressed("ui_up"))
	if choosing_count and move_between_cards(direction):
		return
	if direction != 0:
		var index := selected_index
		for step in rows.size():
			index = wrapi(index + direction, 0, rows.size())
			if can_select(index):
				select_row(index)
				break
	elif is_split_row(selected_index) and (Global.multibind_action_just_pressed("ui_left") or Global.multibind_action_just_pressed("ui_right")):
		change_split(1 if Global.multibind_action_just_pressed("ui_right") else -1)
	elif Global.multibind_action_just_pressed("ui_back"):
		go_back()
	elif Global.multibind_action_just_pressed("ui_accept") and not joining:
		activate_row(selected_index)

## The cards are next to each other, with Back below them.
func move_between_cards(down: int) -> bool:
	var sideways := int(Global.multibind_action_just_pressed("ui_right")) - int(Global.multibind_action_just_pressed("ui_left"))
	var on_card := selected_index < COUNTS.size()
	if sideways != 0:
		step_cards(sideways)
	elif down != 0:
		select_row(COUNTS.size() if on_card else COUNTS.find(player_count))
	return sideways != 0 or down != 0

## After the most players come the fewest again.
func step_cards(direction: int) -> void:
	select_row(wrapi(selected_index + direction, 0, COUNTS.size()) if selected_index < COUNTS.size() else COUNTS.find(player_count))

func go_back() -> void:
	if choosing_place:
		close()
	elif choosing_count:
		show_place()
	elif not joining:
		show_counts()
	elif devices.is_empty():
		show_modes()
	else:
		devices.pop_back()
		refresh()

## While joining, the jump buttons add players instead of pressing the selected entry.
func _input(event: InputEvent) -> void:
	if not visible or not joining or not event.is_pressed() or event.is_echo() or Engine.get_process_frames() <= opened_on_frame + 1:
		return
	if event.is_action("ui_back"):
		return
	if (event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER]) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		start()
		return
	var device := device_that_jumped(event)
	if device != "":
		get_viewport().set_input_as_handled()
		join(device)

func device_that_jumped(event: InputEvent) -> String:
	if event is InputEventKey:
		if event.physical_keycode == LocalMultiplayer.KEY_SETS[LocalMultiplayer.second_key_set()]["jump"]:
			return "keys2"
		return "keys" if event.is_action("jump_0") or event.is_action("ui_accept") else ""
	if event is InputEventJoypadButton:
		return "pad%d" % event.device if event.is_action("jump_0") or event.is_action("ui_accept") else ""
	# The buttons on a touch screen.
	return "keys" if event is InputEventAction and event.is_action("jump_0") else ""

func join(device: String) -> void:
	if device in devices:
		if selected_index == rows.size() - 1:
			activate_row(selected_index)
		elif devices.size() == player_count:
			start()
		elif mode == LocalMultiplayer.Mode.TURNS:
			add_device(device)
	elif devices.size() < player_count:
		add_device(device)

func add_device(device: String) -> void:
	devices.append(device)
	AudioManager.play_global_sfx("switch")
	refresh()

func start() -> void:
	if devices.size() != player_count:
		return
	LocalMultiplayer.start(mode, devices)
	hide()
	(race_chosen if racing else ready_to_play).emit()

func activate_row(index: int) -> void:
	if index == rows.size() - 1:
		if joining:
			show_modes()
		else:
			go_back()
	elif choosing_place:
		last_place = index
		if index == LOCAL:
			show_counts()
		else:
			hide()
			(solo_chosen if index == SOLO else online_chosen).emit()
	elif choosing_count:
		player_count = COUNTS[index]
		if local_comes_later:
			hide()
			local_chosen.emit()
		else:
			show_modes()
	elif is_split_row(index):
		change_split(1)
	elif not joining:
		show_joining()
	elif can_select(index):
		start()

func select_row(index: int) -> void:
	if index == selected_index or not can_select(index):
		return
	selected_index = index
	if choosing_count and index < COUNTS.size():
		player_count = COUNTS[index]
		card_row.choose(index)
	if Settings.file.audio.extra_sfx == 1:
		AudioManager.play_global_sfx("menu_move")
	refresh()

func hover_row(index: int) -> void:
	select_row(index)

func row_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and can_select(index):
		accept_event()
		select_row(index)
		activate_row(index)
