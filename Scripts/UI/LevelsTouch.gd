class_name LevelsTouch
extends Node
## Makes the lists of levels work with a finger: it scrolls them, a tap chooses,
## and searching brings up a keyboard. Added by the menu itself.

const TAP_DISTANCE := 6.0
## How far beside an entry a tap still counts.
const REACH := 6.0
const HOLD_DELAY := 0.45
const HOLD_RATE := 0.1
## How quickly a list comes to a stop after letting go.
const FRICTION := 4.0
const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")

static var finger_down := false
static var finger_frame := -10

var menu: Node
var start := Vector2.ZERO
var moved := false
var list: ScrollContainer = null
var list_position := 0.0
var speed := 0.0
var last_move := 0
## The option whose arrow is being held.
var held: Control = null
var held_step := 0
var held_time := 0.0
var held_long := false
## Descriptions that scroll by themselves, until a finger does it.
var stopped: Array[Node] = []

var typing: CustomLineEdit = null
var layer := CanvasLayer.new()
var panel := PanelContainer.new()
var typed := Label.new()
var keys := AccountKeyboard.new()

func _init(for_menu: Node) -> void:
	menu = for_menu

func _ready() -> void:
	layer.layer = 100
	add_child(layer)
	panel.add_theme_stylebox_override("panel", PANEL)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	typed.add_theme_font_override("font", FONT)
	column.add_child(typed)
	keys.key_pressed.connect(key_pressed)
	column.add_child(keys)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.hide()

func _exit_tree() -> void:
	finger_down = false
	if typing != null:
		TouchControls.hide_for_menu(false)

## Whether a finger is on the screen or just left it. Then a tap is handled here, not by the entries themselves.
static func has_finger() -> bool:
	return finger_down or Engine.get_process_frames() - finger_frame < 2

## A click with a real mouse, for entries that wait for one.
static func clicked() -> bool:
	return Input.is_action_just_pressed("mb_left") and not has_finger()

## These have their own way of using a finger.
func is_covered() -> bool:
	return menu.get_node("CharacterSelect").visible or menu.get_node("LSSCharacterSelect").visible or menu.get_node("AutosaveSettings").visible \
		or menu.multiplayer_menu.visible

func _input(event: InputEvent) -> void:
	if not event is InputEventMouse or event.device != InputEvent.DEVICE_ID_EMULATION or Global.transitioning_scene:
		return
	if typing != null:
		if not panel.get_global_rect().has_point(event.position):
			if event is InputEventMouseButton and event.pressed and not is_on_button(event.position):
				stop_typing()
			get_viewport().set_input_as_handled()
		return
	if is_covered():
		finger_down = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			finger_down = true
			if not is_on_button(event.position):
				press(event.position)
			else:
				start = Vector2.INF
		elif finger_down:
			# A press that closed the keyboard isn't a tap on what is below it.
			finger_down = false
			finger_frame = Engine.get_process_frames()
			release()
	elif event is InputEventMouseMotion and finger_down and start != Vector2.INF:
		move(event.position)
	get_viewport().set_input_as_handled()

func is_on_button(point: Vector2) -> bool:
	return TouchControls.visible and TouchControls.control_under(point) != ""

func press(point: Vector2) -> void:
	start = point
	moved = false
	speed = 0.0
	held = null
	held_long = false
	held_time = 0.0
	list = list_at(point)
	if list != null:
		list_position = list.scroll_vertical
	var entry := entry_at(point)
	if entry != null and entry.has_signal("value_changed"):
		held = entry
		held_step = step_at(entry, point)

func move(point: Vector2) -> void:
	if not moved and point.distance_to(start) <= TAP_DISTANCE:
		return
	if not moved:
		moved = true
		held = null
		start = point
		last_move = Time.get_ticks_msec()
		return
	if not is_instance_valid(list):
		return
	var distance := start.y - point.y
	start = point
	var now := Time.get_ticks_msec()
	speed = lerpf(speed, distance / maxf((now - last_move) / 1000.0, 0.004), 0.5)
	last_move = now
	scroll_by(distance)

func release() -> void:
	var was_long := held_long
	held = null
	if start == Vector2.INF:
		return
	if moved:
		# Stopping first and then letting go shouldn't throw the list.
		if Time.get_ticks_msec() - last_move > 80:
			speed = 0.0
		return
	if not was_long:
		var entry := entry_at(start)
		if entry != null:
			tap(entry, start)

func scroll_by(distance: float) -> void:
	list_position = clampf(list_position + distance, 0.0, maxf(0.0, list.get_child(0).size.y - list.size.y))
	if list is AutoScrollContainer:
		if not stopped.has(list):
			stopped.append(list)
			list.set_physics_process(false)
	list.scroll_vertical = roundi(list_position)

func _process(delta: float) -> void:
	for text in stopped.duplicate():
		if not is_instance_valid(text):
			stopped.erase(text)
		elif not text.is_visible_in_tree():
			text.set_physics_process(true)
			stopped.erase(text)
	if typing != null:
		typed.text = typing.text
		if Global.multibind_action_just_pressed("ui_back"):
			stop_typing()
	if not is_instance_valid(held):
		held = null
	if held != null:
		held_time += delta
		if held_time > HOLD_DELAY:
			held_time -= HOLD_RATE
			held_long = true
			change(held, held_step)
	if not finger_down and absf(speed) > 8.0:
		if is_instance_valid(list) and list.is_visible_in_tree():
			scroll_by(speed * delta)
			speed *= exp(-FRICTION * delta)
		else:
			speed = 0.0

# --- Finding what is under the finger ---

func shown_controls() -> Array:
	return menu.get_node("BG").find_children("*", "Control", true, false).filter(func(node: Control): return node.is_visible_in_tree())

func list_at(point: Vector2) -> ScrollContainer:
	var found: ScrollContainer = null
	for node in shown_controls():
		if node is ScrollContainer and node.get_global_rect().has_point(point) and not (node is AutoScrollContainer and node.direction == 0):
			if node.get_child(0).size.y > node.size.y:
				found = node
	return found

func is_entry(node: Control) -> bool:
	if node is OnlineLevelContainer or node is CustomLevelContainer:
		return node.focus_mode != Control.FOCUS_NONE
	return node is CustomLineEdit or node.has_signal("pressed") or (node.has_signal("value_changed") and "values" in node)

## The nearest one, as they are close together.
func entry_at(point: Vector2) -> Control:
	var found: Control = null
	var nearest := REACH
	for node in shown_controls():
		if not is_entry(node):
			continue
		var area: Rect2 = node.get_global_rect()
		# Entries scrolled out of view can't be tapped.
		var parent: Node = node.get_parent()
		while parent is Control:
			if parent is ScrollContainer:
				area = area.intersection(parent.get_global_rect())
			parent = parent.get_parent()
		if not area.has_area():
			continue
		var distance := point.distance_to(point.clamp(area.position, area.end))
		if distance < nearest:
			nearest = distance
			found = node
	return found

## Whether a tap on an option goes to the choice before or after.
func step_at(option: Control, point: Vector2) -> int:
	var middle := INF
	if option.has_node("%LeftArrow"):
		middle = (option.get_node("%LeftArrow").get_global_rect().position.x + option.get_node("%RightArrow").get_global_rect().end.x) / 2
	elif option.has_node("Value"):
		middle = option.get_node("Value").get_global_rect().get_center().x
	var title: Control = option.get_node("Title") if option.has_node("Title") else option.get_node("%Title")
	return -1 if point.x < middle and point.x > title.get_global_rect().end.x else 1

# --- Tapping ---

func tap(entry: Control, point: Vector2) -> void:
	if entry is OnlineLevelContainer:
		entry.level_selected.emit(entry)
	elif entry is CustomLevelContainer:
		entry.selected.emit(entry)
	elif entry is CustomLineEdit:
		start_typing(entry)
	elif entry.has_signal("value_changed"):
		change(entry, step_at(entry, point))
	elif not (entry is BaseButton and entry.disabled):
		if entry.focus_mode != Control.FOCUS_NONE:
			entry.grab_focus()
		entry.pressed.emit()

func change(option: Control, step: int) -> void:
	if not option.has_focus():
		option.grab_focus()
	var index := clampi(option.selected_index + step, 0, option.values.size() - 1)
	if index != option.selected_index:
		option.selected_index = index
		option.value_changed.emit(index)

# --- Typing ---

func start_typing(edit: CustomLineEdit) -> void:
	typing = edit
	edit.grab_focus()
	keys.reset()
	layer.show()
	TouchControls.hide_for_menu(true)

func stop_typing() -> void:
	typing.release_focus()
	typing = null
	layer.hide()
	TouchControls.hide_for_menu(false)

func key_pressed(key: String) -> void:
	match key:
		"done":
			var edit := typing
			stop_typing()
			edit.text_submitted.emit(edit.input_text)
		"delete":
			typing.input_text = typing.input_text.left(-1)
		_:
			key = key.to_upper()
			if CustomLineEdit.FONT_MAIN.base_font.has_char(key.unicode_at(0)):
				typing.input_text += key
