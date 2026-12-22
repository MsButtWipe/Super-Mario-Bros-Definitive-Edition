class_name AccountKeyboard
extends Control
## On-screen keyboard for controllers, mice and fingers. Between its two layers it has every
## character of a standard keyboard, so a password made on one device can be typed on any other.

signal key_pressed(key: String)

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const LOWER := ["abcdefghijklm", "nopqrstuvwxyz", "0123456789-_.", "!?@#$%&*+=/:;", ",\"'()<>[]{}\\|"]
const UPPER := ["ABCDEFGHIJKLM", "NOPQRSTUVWXYZ", "0123456789~`^", "!?@#$%&*+=/:;", ",\"'()<>[]{}\\|"]
const ACTIONS := ["shift", " ", "delete", "done"]
const ACTION_NAMES := ["MENU_ACCOUNT_KEY_SHIFT", "MENU_ACCOUNT_KEY_SPACE", "MENU_ACCOUNT_KEY_DELETE", "MENU_ACCOUNT_KEY_DONE"]
const COLUMNS := 13
## Symbols that the game's font doesn't have, as rows of five pixels.
const SYMBOLS := {
	"@": [14, 17, 23, 21, 23, 16, 14],
	"$": [4, 15, 20, 14, 5, 30, 4],
	"=": [0, 0, 31, 0, 31, 0, 0],
	"<": [2, 4, 8, 16, 8, 4, 2],
	">": [8, 4, 2, 1, 2, 4, 8],
	"[": [14, 8, 8, 8, 8, 8, 14],
	"]": [14, 2, 2, 2, 2, 2, 14],
	"{": [6, 8, 8, 16, 8, 8, 6],
	"}": [12, 2, 2, 1, 2, 2, 12],
	"\\": [16, 16, 8, 4, 2, 1, 1],
	"|": [4, 4, 4, 4, 4, 4, 4],
	"~": [0, 0, 8, 21, 2, 0, 0],
	"`": [8, 4, 2, 0, 0, 0, 0],
	"^": [4, 10, 17, 0, 0, 0, 0],
}
const CELL := Vector2(17, 16)
const REPEAT_DELAY := 0.35
const REPEAT_RATE := 0.08

var upper := false
var cell := Vector2i.ZERO
var held_time := 0.0

func _ready() -> void:
	custom_minimum_size = CELL * Vector2(COLUMNS, LOWER.size() + 1)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func reset() -> void:
	upper = false
	cell = Vector2i.ZERO
	queue_redraw()

func handle_input() -> void:
	var step := Vector2i(pushed("ui_right") - pushed("ui_left"), pushed("ui_down") - pushed("ui_up"))
	var held := Vector2i(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").round())
	if step != Vector2i.ZERO:
		held_time = 0.0
	elif held != Vector2i.ZERO:
		held_time += get_process_delta_time()
		if held_time > REPEAT_DELAY:
			held_time -= REPEAT_RATE
			step = held
	if step != Vector2i.ZERO:
		move(step)
	if Global.multibind_action_just_pressed("ui_accept"):
		press(cell)

func pushed(action: String) -> int:
	return int(Global.multibind_action_just_pressed(action))

func move(step: Vector2i) -> void:
	var last_row := LOWER.size()
	var was_action := cell.y == last_row
	cell.y = wrapi(cell.y + step.y, 0, last_row + 1)
	var is_action := cell.y == last_row
	# The bottom row has fewer, wider keys.
	if is_action and not was_action:
		cell.x = cell.x * ACTIONS.size() / COLUMNS
	elif was_action and not is_action:
		cell.x = int((cell.x + 0.5) * COLUMNS / ACTIONS.size())
	cell.x = wrapi(cell.x + step.x, 0, ACTIONS.size() if is_action else COLUMNS)
	queue_redraw()

func press(at: Vector2i) -> void:
	if at.y < LOWER.size():
		key_pressed.emit((UPPER if upper else LOWER)[at.y][at.x])
	elif ACTIONS[at.x] == "shift":
		upper = not upper
		queue_redraw()
	else:
		key_pressed.emit(ACTIONS[at.x])

func cell_at(point: Vector2) -> Vector2i:
	var row := clampi(int(point.y / CELL.y), 0, LOWER.size())
	var count := ACTIONS.size() if row == LOWER.size() else COLUMNS
	return Vector2i(clampi(int(point.x / size.x * count), 0, count - 1), row)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		cell = cell_at(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		cell = cell_at(event.position)
		queue_redraw()
		press(cell)
		accept_event()

func _draw() -> void:
	var layer := UPPER if upper else LOWER
	for y in layer.size():
		for x in COLUMNS:
			draw_key(Rect2(Vector2(x, y) * CELL, CELL), layer[y][x], cell == Vector2i(x, y), upper and y < 2)
	var width := size.x / ACTIONS.size()
	for i in ACTIONS.size():
		var text := tr(ACTION_NAMES[i]).to_upper()
		draw_key(Rect2(Vector2(i * width, layer.size() * CELL.y), Vector2(width, CELL.y)), text, cell == Vector2i(i, layer.size()), ACTIONS[i] == "shift" and upper)

func draw_key(area: Rect2, text: String, selected: bool, lit := false) -> void:
	if selected:
		draw_rect(area.grow(-1), Color(1, 1, 1, 0.3))
	var colour := Color("ffd94a") if lit else Color.WHITE
	if SYMBOLS.has(text):
		var corner := area.position + Vector2(6, 5)
		for y in 7:
			for x in 5:
				if SYMBOLS[text][y] & (16 >> x):
					draw_rect(Rect2(corner + Vector2(x, y), Vector2.ONE), colour)
		return
	# The game's font only has capitals, so capital letters are lit up instead.
	text = text.to_upper()
	var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var at := area.position + Vector2(floorf((area.size.x - width) / 2), 16)
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)
