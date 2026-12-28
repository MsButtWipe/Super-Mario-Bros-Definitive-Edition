extends Control

@onready var current_container: Control = $PanelContainer/MarginContainer/VBoxContainer/Video

@export var containers: Array[Control]
@export var disabled_containers: Array[Control]

var category_select_active := false
var category_index := 0

signal closed

var can_move := true

var active = false

static var physics_warning_shown := false

signal opened

const ICON_SIZE := 24
const ICONS := preload("res://Assets/Sprites/UI/SettingsIcon.png")
const GAMEPLAY_ICON := 4
const MOUSE_ICON := 8
const DATA_ICON := 9
const TOUCH_ICON := 10
const MOVESET_ICON := 11
## Resource packs made before a tab existed have no picture for it, by how many pictures they have.
const MISSING_ICONS := {11: [MOVESET_ICON], 10: [TOUCH_ICON, MOVESET_ICON], 9: [MOUSE_ICON, TOUCH_ICON, MOVESET_ICON],
	8: [GAMEPLAY_ICON, MOUSE_ICON, TOUCH_ICON, MOVESET_ICON]}

## The game's own picture, for tabs that the resource pack has none for.
var own_icon := TextureRect.new()
## Which picture each tab has. Mouse and Touch are only there on devices that use them.
var tab_icons := [0, 1, 2, 3, GAMEPLAY_ICON, MOVESET_ICON, 5, 6, 7]
## Whether the mouse is on the tab's name.
var pointed_at_header := false

@onready var pound_option: Node = $PanelContainer/MarginContainer/VBoxContainer/Moveset/ScrollContainer/VBoxContainer/GroundPound

func _ready() -> void:
	var own_picture := AtlasTexture.new()
	own_picture.atlas = ICONS
	own_icon.texture = own_picture
	own_icon.stretch_mode = TextureRect.STRETCH_KEEP
	own_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Icon.add_sibling(own_icon)
	SharedSettings.add_to(self)
	var before: Control = $PanelContainer/MarginContainer/VBoxContainer/Controller
	if not OS.has_feature("mobile"):
		before = add_section(MouseSettings.create(), before, MOUSE_ICON)
	if TouchControls.enabled:
		add_section(TouchSettings.create(self), before, TOUCH_ICON)
	tab_icons.append(DATA_ICON)

func add_section(section: Control, before: Control, icon: int) -> Control:
	before.add_sibling(section)
	containers.insert(containers.find(before) + 1, section)
	tab_icons.append(icon)
	return section

func _process(_delta: float) -> void:
	if TouchControls.enabled:
		pound_option.value_descs[1] = "DESC_POUND_2" if TouchControls.options.pound_button == 1 else "DESC_POUND_1"
	category_select_active = current_container.selected_index == -1 and active
	%Category.text = tr(current_container.category_name)
	show_icon(tab_icons[category_index])
	
	for i in [%LeftArrow, %RightArrow]:
		i.modulate.a = int(current_container.selected_index == -1 or pointed_at_header)
	if Global.multibind_action_just_pressed("ui_accept"):
		$CanvasLayer.hide()
	for i in containers.size():
		containers[i].active = category_index == i and active
		if SelectableInputOption.rebinding_input == false:
			containers[i].can_input = can_move
			for x in containers[i].options:
				x.focus_mode = 2 if can_move else 0
	for i in disabled_containers:
		i.active = false
	if category_select_active and active and can_move:
		handle_inputs()
	if Global.multibind_action_just_pressed("ui_back") and active and current_container.can_input and can_move:
		close()

func show_icon(index: int) -> void:
	var in_sheet := index
	var missing: Array = []
	if %Icon.texture != null:
		missing = MISSING_ICONS.get(int(%Icon.texture.get_width()) / ICON_SIZE, [])
	for icon: int in missing:
		if icon < index:
			in_sheet -= 1
	own_icon.visible = index in missing
	%Icon.visible = not own_icon.visible
	%Icon.region_rect.position.x = in_sheet * ICON_SIZE
	own_icon.texture.region = Rect2(index * ICON_SIZE, 0, ICON_SIZE, ICON_SIZE)
	own_icon.position = %Icon.position

## The shoulder buttons change the tab from anywhere in the menu.
func _input(event: InputEvent) -> void:
	if not active or not can_move or not current_container.can_input or SelectableInputOption.rebinding_input or $CanvasLayer.visible:
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			change_category(-1)
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			change_category(1)

func change_category(direction: int) -> void:
	category_index = wrap(category_index + direction, 0, containers.size())
	if disabled_containers.has(containers[category_index]):
		category_index = wrap(category_index + direction, 0, containers.size())
	current_container.active = false
	current_container = containers[category_index]
	get_viewport().gui_release_focus()
	if Settings.file.audio.extra_sfx == 1:
		AudioManager.play_global_sfx("menu_move")

func show_physics_warning(value := 0) -> void:
	if physics_warning_shown:
		return
	$CanvasLayer.visible = not value
	if value == 0:
		physics_warning_shown = true
		AudioManager.play_global_sfx("bump")
		can_move = false
		await $CanvasLayer.visibility_changed
		can_move = true

func handle_inputs() -> void:
	if Global.multibind_action_just_pressed("ui_left"):
		change_category(-1)
	if Global.multibind_action_just_pressed("ui_right"):
		change_category(1)

func open_pack_config_menu(pack: ResourcePackContainer) -> void:
	$ResourcePackConfigMenu.config_json = pack.config
	$ResourcePackConfigMenu.json_path = pack.config_path
	$ResourcePackConfigMenu.open()
	can_move = false
	await $ResourcePackConfigMenu.closed
	can_move = true

func open() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	opened.emit()
	update_all_starting()
	$PanelContainer/MarginContainer/VBoxContainer/KeyboardControls.selected_index = -1
	$PanelContainer/MarginContainer/VBoxContainer/Controller.selected_index = -1
	show()
	update_minimum_size()
	current_container.show()
	current_container.active = true
	await get_tree().process_frame
	active = true

func update_all_starting() -> void:
	get_tree().call_group("Options", "update_starting_values")
	%Flag.region_rect.position.x = Global.lang_codes.find(TranslationServer.get_locale()) * 16
	$PanelContainer/MarginContainer/VBoxContainer/Video/Language.selected_index = Global.lang_codes.find(Settings.file.game.lang)

func close() -> void:
	$CanvasLayer.hide()
	hide()
	active = false
	closed.emit()
	await get_tree().process_frame
	Settings.save_settings()
	process_mode = Node.PROCESS_MODE_DISABLED
