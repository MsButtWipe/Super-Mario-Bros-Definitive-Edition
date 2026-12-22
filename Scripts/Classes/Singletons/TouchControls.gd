extends CanvasLayer
## On-screen buttons for phones and tablets. They act as a controller, so menus and
## rebound buttons work the same way. Run with "-- --touch" to try them on a computer.

const DPAD := "dpad"
## Joypad buttons sent by each on-screen button.
const BUTTONS := {
	"A": JOY_BUTTON_A,
	"B": JOY_BUTTON_X,
	"pause": JOY_BUTTON_START,
	"chat": JOY_BUTTON_RIGHT_STICK,
}
const DIRECTIONS := {
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT,
	JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2.UP,
	JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
}
const DPAD_RADIUS := 30.0
const DPAD_DEADZONE := 7.0

const FILL := Color(0, 0, 0, 0.3)
const HELD := Color(1, 1, 1, 0.45)
const LINE := Color(1, 1, 1, 0.55)

## Which control each finger is on, by finger number.
var fingers: Dictionary[int, String] = {}
var held_directions: Array[int] = []
var pad := Control.new()
var menu_open := false
var enabled := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.draw.connect(draw_controls)
	add_child(pad)
	get_viewport().size_changed.connect(pad.queue_redraw)
	Input.joy_connection_changed.connect(func(_device, _connected): update_visibility())
	update_visibility()

## For menus where every part can be tapped directly.
func hide_for_menu(hidden: bool) -> void:
	menu_open = hidden
	update_visibility()

func update_visibility() -> void:
	visible = enabled and not menu_open and Input.get_connected_joypads().is_empty()
	if not visible:
		release_all()
	set_process_input(visible)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var in_level: bool = Global.current_level != null and not Global.in_title_screen and not get_tree().paused
		tap_action("pause" if in_level else "ui_back")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		release_all()

func tap_action(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().physics_frame

func centre_of(control: String) -> Vector2:
	var area := pad.size
	match control:
		DPAD: return Vector2(42, area.y - 44)
		"A": return Vector2(area.x - 26, area.y - 52)
		"B": return Vector2(area.x - 64, area.y - 32)
		"chat": return Vector2(area.x - 42, 14)
	return Vector2(area.x - 16, 14)

## The chat button is only there while playing online.
func shown_buttons() -> Array:
	return BUTTONS.keys().filter(func(control): return control != "chat" or OnlinePlay.in_room())

func radius_of(control: String) -> float:
	return {DPAD: DPAD_RADIUS, "A": 18.0, "B": 18.0}.get(control, 9.0)

func control_at(point: Vector2) -> String:
	for control in [DPAD] + shown_buttons():
		if point.distance_to(centre_of(control)) <= radius_of(control) * 1.35:
			return control
	return ""

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			var control := control_at(event.position)
			if control != "":
				fingers[event.index] = control
				if control == DPAD:
					set_directions(event.position)
				else:
					send(BUTTONS[control], true)
				get_viewport().set_input_as_handled()
		elif fingers.has(event.index):
			release_finger(event.index)
			get_viewport().set_input_as_handled()
		pad.queue_redraw()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		if fingers[event.index] == DPAD:
			set_directions(event.position)
		else:
			slide_button(event.index, event.position)
		get_viewport().set_input_as_handled()
		pad.queue_redraw()

## Lets a thumb roll between A and B without lifting.
func slide_button(finger: int, point: Vector2) -> void:
	var control := control_at(point)
	if control in ["A", "B"] and control != fingers[finger]:
		send(BUTTONS[fingers[finger]], false)
		fingers[finger] = control
		send(BUTTONS[control], true)

func set_directions(point: Vector2) -> void:
	var offset := point - centre_of(DPAD)
	var wanted: Array[int] = []
	if offset.length() > DPAD_DEADZONE:
		for button in DIRECTIONS:
			# Within about 67 degrees of a direction, so diagonals press two.
			if offset.normalized().dot(DIRECTIONS[button]) > 0.39:
				wanted.append(button)
	for button in DIRECTIONS:
		if wanted.has(button) != held_directions.has(button):
			send(button, wanted.has(button))
	held_directions = wanted

func release_finger(finger: int) -> void:
	var control := fingers[finger]
	fingers.erase(finger)
	if control == DPAD:
		set_directions(centre_of(DPAD))
	else:
		send(BUTTONS[control], false)

func release_all() -> void:
	for finger in fingers.keys():
		release_finger(finger)
	pad.queue_redraw()

func send(button: int, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button as JoyButton
	event.pressed = pressed
	event.pressure = float(pressed)
	Input.parse_input_event(event)

func draw_controls() -> void:
	var held := fingers.values()
	var centre := centre_of(DPAD)
	pad.draw_circle(centre, DPAD_RADIUS, FILL)
	pad.draw_arc(centre, DPAD_RADIUS, 0, TAU, 32, LINE, 1)
	for button in DIRECTIONS:
		var forward: Vector2 = DIRECTIONS[button]
		var side := forward.orthogonal() * 6
		var tip := centre + forward * 25
		var base := centre + forward * 14
		pad.draw_colored_polygon([tip, base + side, base - side], Color.WHITE if held_directions.has(button) else LINE)
	for control in shown_buttons():
		var at := centre_of(control)
		pad.draw_circle(at, radius_of(control), HELD if held.has(control) else FILL)
		pad.draw_arc(at, radius_of(control), 0, TAU, 24, LINE, 1)
		if control == "pause":
			pad.draw_rect(Rect2(at + Vector2(-3, -4), Vector2(2, 8)), LINE)
			pad.draw_rect(Rect2(at + Vector2(1, -4), Vector2(2, 8)), LINE)
		elif control == "chat":
			pad.draw_rect(Rect2(at + Vector2(-5, -4), Vector2(10, 6)), LINE)
			pad.draw_colored_polygon([at + Vector2(-3, 2), at + Vector2(1, 2), at + Vector2(-3, 5)], LINE)
		else:
			pad.draw_string(ThemeDB.fallback_font, at + Vector2(-8, 6), control, HORIZONTAL_ALIGNMENT_CENTER, 16, 16, LINE)
