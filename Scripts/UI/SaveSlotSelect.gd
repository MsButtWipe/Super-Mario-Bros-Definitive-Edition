class_name SaveSlotSelect
extends Control
## Title screen menu for choosing, and erasing, one of the save slots.

signal selected
signal cancelled

const CAMPAIGN_LABELS := {"SMB1": "1", "SMBLL": "LL", "SMBS": "SP"}
const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")

const NORMAL_COLOUR := Color.WHITE
const DIM_COLOUR := Color("9c9c9c")
const WARNING_COLOUR := Color("ff8170")

var active := false
var erasing := false
var confirming := false
var selected_index := 0

var title: Label
var rows: Array[Label] = []
var details: Array[Label] = []

func _ready() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PANEL)
	panel.custom_minimum_size.x = 232
	center.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	panel.add_child(list)
	title = add_label(list)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for slot in SaveManager.SLOT_COUNT:
		rows.append(add_label(list))
		var detail := add_label(list)
		detail.modulate = DIM_COLOUR
		details.append(detail)
	rows.append(add_label(list))

func add_label(parent: Control) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.uppercase = true
	parent.add_child(label)
	return label

func open() -> void:
	erasing = false
	confirming = false
	selected_index = SaveManager.current_slot - 1
	refresh()
	show()
	await get_tree().process_frame
	active = true

func close() -> void:
	active = false
	hide()

func _process(_delta: float) -> void:
	if active:
		handle_input()

func handle_input() -> void:
	var last_row := SaveManager.SLOT_COUNT - 1 if erasing else SaveManager.SLOT_COUNT
	var direction := int(Global.multibind_action_just_pressed("ui_down")) - int(Global.multibind_action_just_pressed("ui_up"))
	if direction != 0:
		selected_index = wrapi(selected_index + direction, 0, last_row + 1)
		confirming = false
		if Settings.file.audio.extra_sfx == 1:
			AudioManager.play_global_sfx("menu_move")
		refresh()
	elif Global.multibind_action_just_pressed("ui_accept"):
		accept()
	elif Global.multibind_action_just_pressed("ui_back"):
		if erasing:
			erasing = false
			confirming = false
			refresh()
		else:
			close()
			cancelled.emit()

func accept() -> void:
	if erasing:
		if confirming:
			SaveManager.erase_slot(selected_index + 1)
			AudioManager.play_global_sfx("switch")
			erasing = false
			confirming = false
		else:
			confirming = true
		refresh()
	elif selected_index == SaveManager.SLOT_COUNT:
		erasing = true
		selected_index = 0
		refresh()
	else:
		SaveManager.select_slot(selected_index + 1)
		close()
		selected.emit()

func refresh() -> void:
	if confirming:
		title.text = tr("MENU_SLOT_ERASE_CONFIRM")
	else:
		title.text = tr("MENU_SLOT_ERASE_WHICH" if erasing else "MENU_SLOT_SELECT")
	title.modulate = WARNING_COLOUR if erasing else NORMAL_COLOUR
	for i in SaveManager.SLOT_COUNT:
		var empty := SaveManager.slot_is_empty(i + 1)
		var stars := SaveManager.slot_achievements(i + 1).count("1")
		var status := tr("MENU_SLOT_EMPTY") if empty else "%d/%d" % [stars, Global.achievements.length()]
		rows[i].text = "%s %s %d - %s" % ["►" if i == selected_index else " ", tr("MENU_SLOT_FILE"), i + 1, status]
		details[i].text = "" if empty else "  " + campaign_summary(i + 1)
	var erase_row := rows[SaveManager.SLOT_COUNT]
	erase_row.visible = not erasing
	erase_row.text = "%s %s" % ["►" if selected_index == SaveManager.SLOT_COUNT else " ", tr("MENU_SLOT_ERASE")]

func campaign_summary(slot: int) -> String:
	var parts := PackedStringArray()
	for campaign in CAMPAIGN_LABELS:
		var path := SaveManager.save_path(campaign, slot)
		if FileAccess.file_exists(path):
			var save := JSONParser.parse_to_dict(path)
			parts.append("%s:%d-%d" % [CAMPAIGN_LABELS[campaign], save.get("World", 1), save.get("Level", 1)])
	# It has no level where it goes on, only the best place.
	var record_path := SaveManager.save_path("SMB35", slot)
	var battles: Variant = JSONParser.parse_to_dict(record_path).get("Battle") if FileAccess.file_exists(record_path) else null
	if battles is Dictionary and int(battles.get("best", 0)) > 0:
		parts.append("35:%d" % int(battles.best))
	# mari0 only shows up once it was played.
	var portal_path := SaveManager.save_path(Global.PORTAL_GAME, slot)
	var portals: Dictionary = JSONParser.parse_to_dict(portal_path) if FileAccess.file_exists(portal_path) else {}
	if portals.get("World", 1) * 4 + portals.get("Level", 1) > 5 or portals.has("Chamber"):
		parts.append("M:%d-%d" % [portals.get("World", 1), portals.get("Level", 1)])
	return " ".join(parts)
