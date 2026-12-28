extends CanvasLayer
## On-screen buttons for phones and tablets. They act as a controller, so menus and
## rebound buttons work the same way. Run with "-- --touch" to try them on a computer.

const DPAD := "dpad"
const BACK := "back"
## Joypad buttons sent by each on-screen button.
const BUTTONS := {
	"A": JOY_BUTTON_A,
	"B": JOY_BUTTON_X,
	"pause": JOY_BUTTON_START,
	"chat": JOY_BUTTON_RIGHT_STICK,
}
## Buttons that no controller has. Each is only there while its setting is on.
const RUN_BUTTON := "run"
const EXTRA_BUTTONS := {"run": 11.0, "spin": 14.0, "dive": 12.0, "pound": 11.0, "blue": 12.0, "orange": 12.0}
## The second stick, which aims the portal gun.
const AIM := "aim"
const AIM_RADIUS := 24.0
const PORTAL_CONTROLS := ["blue", "orange", AIM]
const DIRECTIONS := {
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT,
	JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2.UP,
	JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
}
const DPAD_RADIUS := 30.0

## What the choices in the Touch settings stand for.
const SCALES := [0.7, 0.85, 1.0, 1.2, 1.4]
const DEAD_ZONES := [4.0, 7.0, 12.0]
## How far a finger may be from a direction and still press it. Over 0.71 no two fit at once.
const DIAGONALS := [0.71, 0.39, 0.25]
const REACHES := [1.0, 1.35, 1.7]
const VISIBILITIES := [0.2, 0.4, 0.6, 0.8, 1.0]
const FADE_TIMES := [0.0, 2.0, 5.0]
enum Movement { DPAD, STICK, FLOATING }
enum Run { HOLD, SWITCH, ALWAYS }
enum Look { GLASS, SOLID, OUTLINE }
## A device number that no controller has, so letting go of B doesn't also stop this.
const RUN_DEVICE := 77

const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")

signal editing_done

## Which control each finger is on, by finger number.
var fingers: Dictionary[int, String] = {}
var held_directions: Array[int] = []
var pad := Control.new()
## Holds the pad while the picture is narrower than the screen, so the buttons stay at the edges of the screen.
var edges := ScreenEdges.new()
## Where the pad starts, seen from the game's picture.
var origin := Vector2.ZERO
var menu_open := false
## The Touch settings are open.
var preview := false
## A menu whose entries are big buttons is open, so the D-pad and A and B aren't needed.
var big_buttons := false
## The first menu is open, which there is no way back from.
var first_menu := false
## The Back button on the screen was touched, and not the key that is also used for deleting letters.
var back_touched := false
## iPhones and iPads have no Back button or gesture.
var system_back := OS.get_name() != "iOS"
## Room that a notch or camera takes on the left (x) and right (y).
var insets := Vector2.ZERO
## The player is dragging the buttons to new places.
var editing := false
var idle := 0.0
var drawn_controls := []
var run_switched := false
var running_as := -1
var floating_centre := Vector2.ZERO
## Where the finger on the stick is, from its centre.
var stick := Vector2.ZERO
## The same for the second stick.
var aiming := Vector2.ZERO
var options: Dictionary:
	get: return Settings.file.touch
var enabled := OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available()) or OS.get_cmdline_user_args().has("--touch")

func _ready() -> void:
	layer = 120
	# Only the button on the screen has this one. Keys and controllers use Down.
	for id in LocalMultiplayer.MAX_PLAYERS:
		if not InputMap.has_action("ground_pound_%d" % id):
			InputMap.add_action("ground_pound_%d" % id)
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.draw.connect(draw_controls)
	add_child(pad)
	add_child(edges)
	get_viewport().size_changed.connect(update_area)
	Input.joy_connection_changed.connect(func(_device, _connected): update_visibility())
	update_visibility()

## For menus where every part can be tapped directly.
func hide_for_menu(hidden: bool) -> void:
	# The chat box can be open over another menu, which may close first.
	menu_open = hidden or OnlinePlay.chat.typing.visible
	update_visibility()

func in_level() -> bool:
	return is_inside_tree() and is_instance_valid(Global.current_level) and not Global.in_title_screen and not get_tree().paused

## Whether leaving a menu, or pausing, needs a button on the screen.
func needs_back() -> bool:
	return not system_back or options.back_button == 0

## The buttons keep their places on the screen, however wide the game's picture is.
func update_area() -> void:
	var window := get_tree().root
	var bars := edges.measure(window) and enabled
	if bars:
		edges.fit(window)
	if bars != edges.active:
		release_all()
		if bars:
			edges.start(window)
		else:
			edges.stop(window)
		pad.reparent(edges if bars else self, false)
		pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.visible = visible
	var start := edges.area.position if bars else Vector2.ZERO
	if start != origin:
		origin = start
		pad.queue_redraw()

func _exit_tree() -> void:
	if edges.active:
		edges.stop(get_tree().root)

## The part of the insets that reaches into the game's picture.
func picture_insets() -> Vector2:
	var right := pad.size.x + origin.x - get_viewport().get_visible_rect().size.x
	return (insets - Vector2(-origin.x, right)).max(Vector2.ZERO)

func update_insets() -> void:
	if not OS.has_feature("mobile"):
		return
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0:
		return
	var to_game := get_viewport().get_final_transform().affine_inverse()
	var found := (to_game * Vector2(safe.position) - origin).max(Vector2.ZERO)
	var end := to_game * Vector2(safe.end) - origin
	found = Vector2(found.x, maxf(0, pad.size.x - end.x)).round()
	if found != insets:
		insets = found
		pad.queue_redraw()

func update_visibility() -> void:
	var wanted := enabled
	if not editing:
		var controller := not Input.get_connected_joypads().is_empty()
		if in_level():
			wanted = wanted and not menu_open and (options.show != 0 or needs_back())
		# Nothing else on the screen works in the settings.
		if options.show != 2 and not MenuMouse.only_dpad():
			wanted = wanted and not controller
	if not wanted and visible:
		release_all()
	visible = wanted
	set_process_input(wanted)

func set_menu(buttons: bool, first: bool) -> void:
	if big_buttons != buttons or first_menu != first:
		release_all()
		big_buttons = buttons
		first_menu = first
		pad.queue_redraw()

func set_option(value: int, key: String) -> void:
	options[key] = value
	refresh()

func refresh() -> void:
	release_all()
	run_switched = false
	idle = 0.0
	update_visibility()

func _process(delta: float) -> void:
	if not enabled:
		return
	update_area()
	update_insets()
	update_visibility()
	idle += delta
	var controls := shown_controls()
	if controls != drawn_controls:
		drawn_controls = controls
		pad.queue_redraw()
	var fade: float = FADE_TIMES[options.fade]
	var faded := fade > 0.0 and idle > fade and fingers.is_empty() and not editing and in_level()
	pad.modulate.a = move_toward(pad.modulate.a, 0.0 if faded else 1.0, delta * (2.0 if faded else 10.0))
	update_run()
	if editing and Global.multibind_action_just_pressed("ui_back"):
		stop_editing()

## Whether the player runs without holding B. The run button turns that around: from walking to running, or back.
func is_running() -> bool:
	if options.run_button == 1:
		return run_switched != (options.run == Run.ALWAYS)
	return options.run == Run.ALWAYS or (options.run == Run.SWITCH and run_switched)

## Runs without holding B. Only the running, so nothing gets thrown by itself.
func update_run() -> void:
	var wanted := -1
	if visible and in_level() and is_running():
		wanted = LocalMultiplayer.active_player()
	if wanted == running_as:
		return
	for change in [[running_as, false], [wanted, true]]:
		if change[0] >= 0:
			var event := InputEventAction.new()
			event.device = RUN_DEVICE
			event.action = "run_%d" % change[0]
			event.pressed = change[1]
			event.strength = float(change[1])
			Input.parse_input_event(event)
	running_as = wanted

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if editing:
			stop_editing()
			return
		if options.back_button == 0:
			return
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

func scale_of(control: String) -> float:
	return SCALES[options.move_size if control == DPAD else options.button_size]

## Measured from the bottom left for the D-pad and from the right for the others.
func centre_of(control: String) -> Vector2:
	if control == DPAD and floating_centre != Vector2.ZERO:
		return floating_centre
	var area := pad.size
	var size := scale_of(control)
	var place := control
	if options.swap == 1 and control in ["A", "B"]:
		place = "B" if control == "A" else "A"
	var at := Vector2(area.x - 7 - 9 * size, 5 + 9 * size)
	match place:
		DPAD: at = Vector2(12 + 30 * size, area.y - 14 - 30 * size)
		"A": at = Vector2(area.x - 8 - 18 * size, area.y - 34 - 18 * size)
		"B": at = Vector2(area.x - 8 - 56 * size, area.y - 14 - 18 * size)
		"chat": at.x -= 26 * size
		"run": at = Vector2(area.x - 8 - 60 * size, area.y - 14 - 56 * size)
		"spin": at = Vector2(area.x - 8 - 18 * size, area.y - 34 - 56 * size)
		"dive": at = Vector2(area.x - 8 - 90 * size, area.y - 14 - 12 * size)
		# Right under the jump button.
		"pound": at = Vector2(area.x - 8 - 24 * size, area.y - 2 - 12 * size)
		AIM: at = Vector2(area.x - 10 - 24 * size, area.y - 34 - 96 * size)
		"blue": at = Vector2(area.x - 8 - 92 * size, area.y - 14 - 40 * size)
		"orange": at = Vector2(area.x - 8 - 87 * size, area.y - 14 - 65 * size)
		BACK:
			# Always in the same corner, opposite the pause button.
			return Vector2(area.x - 22 - insets.y if options.side == 1 else 22 + insets.x, 20)
	at += options.moved.get(control, Vector2.ZERO)
	if options.side == 1:
		at.x = area.x - at.x
	# Beside the notch, whichever side the control ended up on.
	var inset := insets.x if at.x < area.x / 2 else insets.y
	at.x += inset if at.x < area.x / 2 else -inset
	# These would land on the time or the score, so they go below them.
	if control in ["pause", "chat"] and inset > 0 and not options.moved.has(control):
		at.y = maxf(at.y, 34 + radius_of(control))
	var edge := Vector2.ONE * radius_of(control)
	return at.clamp(edge, (area - edge).max(edge))

## Every menu has a Back button in the corner, whatever else is on the screen.
func shown_controls() -> Array:
	if editing:
		return [DPAD] + shown_buttons()
	if OnlinePlay.chat.typing.visible:
		return [BACK]
	var chat := ["chat"] if OnlinePlay.can_chat() else []
	if in_level() and not preview:
		return [DPAD] + shown_buttons() if options.show != 0 else ["pause"] + chat
	var back := chat if first_menu else [BACK] + chat
	if MenuMouse.only_dpad() and not preview:
		return [DPAD, "A"] + back
	if menu_open or (options.show == 0 and not preview) or (options.menus == 0 and not preview):
		return back
	# Everything else can be tapped, so only what is long to go through gets a D-pad.
	if preview or (Global.current_game_mode == Global.GameMode.LEVEL_EDITOR and not MenuMouse.in_levels()):
		return [DPAD] + shown_buttons().filter(func(control): return control != "chat") + back
	if MenuMouse.needs_dpad():
		return [DPAD, "A"] + back
	if big_buttons or MenuMouse.has_menu():
		return back
	# Screens that wait for a button.
	return ["A"] + back

## The chat button is only there while playing online.
func shown_buttons() -> Array:
	return (BUTTONS.keys() + EXTRA_BUTTONS.keys() + [AIM]).filter(func(control):
		if (control in EXTRA_BUTTONS or control == AIM) and not has_extra(control):
			return false
		if editing:
			return true
		if control == "chat":
			return OnlinePlay.in_room()
		# There always has to be some way to pause.
		if control == "pause":
			# In menus the Back button does the same.
			if not in_level() and not preview and Global.current_game_mode != Global.GameMode.LEVEL_EDITOR:
				return false
			return options.pause_button == 1 or needs_back()
		return true)

func has_extra(control: String) -> bool:
	match control:
		"run": return options.run_button == 1
		"spin":
			var used: bool = Settings.file.gameplay.spin_jump == 1 or Settings.file.gameplay.air_twirl == MoreMoves.TWIRL_WITH_SPIN
			return used and (editing or preview or not MoreMoves.is_fair_game())
		"dive": return Settings.file.gameplay.dive == 1 if editing or preview else MoreMoves.is_allowed("dive")
		"pound": return options.pound_button == 1 and (Settings.file.gameplay.ground_pound == 1 if editing or preview else MoreMoves.is_allowed("ground_pound"))
		"blue", "orange", AIM: return Global.portal_game or Settings.file.gameplay.portal_gun == 1 if editing or preview else MoreMoves.has_portals()
	return false

## Whether Down comes from the D-pad on the screen while the ground pound has its own button there.
func is_only_down(player_id: int) -> bool:
	return held_directions.has(JOY_BUTTON_DPAD_DOWN) and player_id == LocalMultiplayer.active_player() and has_extra("pound")

func radius_of(control: String) -> float:
	if control in EXTRA_BUTTONS:
		return EXTRA_BUTTONS[control] * scale_of(control)
	if control == BACK:
		return 16.0
	if control == AIM:
		return AIM_RADIUS * scale_of(control)
	return {DPAD: DPAD_RADIUS, "A": 18.0, "B": 18.0}.get(control, 9.0) * scale_of(control)

## The control at a place in the game's picture, where the other menus get their touches.
func control_under(point: Vector2) -> String:
	return control_at(point - origin)

## The nearest control within reach, as large touch areas can overlap.
func control_at(point: Vector2) -> String:
	var found := ""
	var nearest: float = REACHES[options.reach]
	for control in shown_controls():
		var distance := point.distance_to(centre_of(control)) / radius_of(control)
		if distance <= nearest:
			nearest = distance
			found = control
	if found != "" or editing or options.show == 0 or not in_level():
		return found
	var on_move_side: bool = (point.x < pad.size.x / 2) == (options.side == 0)
	if on_move_side and options.movement == Movement.FLOATING:
		return DPAD
	if not on_move_side and options.jump_area == 1:
		return "A"
	return ""

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		idle = 0.0
	if editing:
		edit(event)
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var control := control_at(event.position - origin)
			# Two fingers can't share the D-pad.
			if control != "" and not (control in [DPAD, AIM] and fingers.values().has(control)):
				press_control(event.index, control, event.position - origin)
				get_viewport().set_input_as_handled()
			elif control == "" and in_level() and shoot_portal("", event.position):
				get_viewport().set_input_as_handled()
		elif fingers.has(event.index):
			release_finger(event.index)
			get_viewport().set_input_as_handled()
		pad.queue_redraw()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		if fingers[event.index] == DPAD:
			set_directions(event.position - origin)
		elif fingers[event.index] == AIM:
			aiming = event.position - origin - centre_of(AIM)
		else:
			slide_button(event.index, event.position - origin)
		get_viewport().set_input_as_handled()
		pad.queue_redraw()
	# A finger beside the buttons doesn't scroll the settings either.
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and MenuMouse.only_dpad():
		get_viewport().set_input_as_handled()

func press_control(finger: int, control: String, point: Vector2) -> void:
	fingers[finger] = control
	vibrate()
	if control == DPAD:
		if options.movement == Movement.FLOATING and in_level():
			floating_centre = point
		set_directions(point)
		return
	if control == AIM:
		aiming = point - centre_of(AIM)
		return
	if control == BACK:
		back_touched = true
		await tap_action("ui_back")
		back_touched = false
		return
	if control in EXTRA_BUTTONS:
		if control == "run":
			run_switched = not run_switched
		elif control == "spin":
			send_extra("spin_jump", true)
		elif control == "dive":
			send_extra("dive", true)
		elif control == "pound":
			# On the ground it crouches, like Down.
			send_extra("ground_pound", true)
			send_extra("move_down", true)
		elif in_level():
			shoot_portal(control)
		return
	if control == "B" and in_level() and options.run_button == 0:
		run_switched = not run_switched
	send_button(control, true)

## Where the second stick points, from 0 to 1.
func aim_stick() -> Vector2:
	return (aiming / (radius_of(AIM) * 0.6)).limit_length() if fingers.values().has(AIM) else Vector2.ZERO

## A tap anywhere in the level opens a portal there, and the buttons one where the player aims.
func shoot_portal(control: String, at := Vector2.INF) -> bool:
	for player in get_tree().get_nodes_in_group("Players"):
		if player is Player and player.player_id == LocalMultiplayer.active_player() and player.has_node("PortalGun"):
			var gun: Node = player.get_node("PortalGun")
			if control == "":
				gun.shoot_next(at)
			else:
				gun.shoot(int(control == "orange"))
			return true
	return false

func send_extra(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.device = RUN_DEVICE
	event.action = "%s_%d" % [action, LocalMultiplayer.active_player()]
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)

## Two fingers can be on the same button, so it's only let go with the last one.
func send_button(control: String, pressed: bool) -> void:
	if fingers.values().count(control) == int(pressed):
		send(BUTTONS[control], pressed)

func vibrate() -> void:
	match int(options.vibration):
		1: Input.vibrate_handheld(15, 0.3)
		2: Input.vibrate_handheld(35, 1.0)

## Lets a thumb roll between A and B without lifting.
func slide_button(finger: int, point: Vector2) -> void:
	if options.slide == 0:
		return
	# Only the buttons themselves, or half the screen would count as A.
	var control := ""
	for button in ["A", "B"]:
		if point.distance_to(centre_of(button)) <= radius_of(button) * REACHES[options.reach]:
			if control == "" or point.distance_to(centre_of(button)) < point.distance_to(centre_of(control)):
				control = button
	if control != "" and fingers[finger] in ["A", "B"] and control != fingers[finger]:
		var old := fingers[finger]
		fingers.erase(finger)
		send_button(old, false)
		press_control(finger, control, point)

func set_directions(point: Vector2) -> void:
	var offset := point - centre_of(DPAD)
	var radius := radius_of(DPAD)
	# A floating stick comes along when the thumb goes too far.
	if floating_centre != Vector2.ZERO and offset.length() > radius * 1.3:
		floating_centre = point - offset.limit_length(radius * 1.3)
		offset = point - floating_centre
	stick = offset
	var wanted: Array[int] = []
	if offset.length() > DEAD_ZONES[options.dead_zone] * scale_of(DPAD):
		for button in DIRECTIONS:
			if offset.normalized().dot(DIRECTIONS[button]) > DIAGONALS[options.diagonals]:
				wanted.append(button)
	for button in DIRECTIONS:
		if wanted.has(button) != held_directions.has(button):
			send(button, wanted.has(button))
	held_directions = wanted

func release_finger(finger: int) -> void:
	var control := fingers[finger]
	fingers.erase(finger)
	if control == AIM:
		aiming = Vector2.ZERO
		return
	if control == DPAD:
		set_directions(centre_of(DPAD))
		floating_centre = Vector2.ZERO
	elif control == "spin":
		if not fingers.values().has("spin"):
			send_extra("spin_jump", false)
	elif control == "dive":
		if not fingers.values().has("dive"):
			send_extra("dive", false)
	elif control == "pound":
		if not fingers.values().has("pound"):
			send_extra("ground_pound", false)
			send_extra("move_down", false)
	elif control in BUTTONS:
		send_button(control, false)

func release_all() -> void:
	for finger in fingers.keys():
		release_finger(finger)
	pad.queue_redraw()

# --- Moving the buttons ---

func start_editing() -> void:
	release_all()
	editing = true
	update_visibility()
	pad.queue_redraw()

func stop_editing() -> void:
	fingers.clear()
	editing = false
	pad.queue_redraw()
	Settings.save_settings()
	# The same press shouldn't also reach the menu underneath.
	await get_tree().process_frame
	await get_tree().process_frame
	editing_done.emit()

## The two choices in the middle: done, and back to the normal places.
func edit_choice(index: int) -> Rect2:
	return Rect2(pad.size / 2 + Vector2(-62 + 64 * index, 4), Vector2(60, 20))

func edit(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not event.pressed:
			fingers.erase(event.index)
		elif edit_choice(0).has_point(event.position - origin):
			stop_editing()
		elif edit_choice(1).has_point(event.position - origin):
			options.moved = {}
		else:
			var control := control_at(event.position - origin)
			if control != "":
				fingers[event.index] = control
	elif event is InputEventScreenDrag and fingers.has(event.index):
		var control := fingers[event.index]
		var before := centre_of(control)
		var change: Vector2 = event.relative
		var edge := Vector2.ONE * radius_of(control)
		change = (before + change).clamp(edge, (pad.size - edge).max(edge)) - before
		if options.side == 1:
			change.x = -change.x
		options.moved[control] = options.moved.get(control, Vector2.ZERO) + change
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		get_viewport().set_input_as_handled()
	pad.queue_redraw()

func send(button: int, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button as JoyButton
	event.pressed = pressed
	event.pressure = float(pressed)
	Input.parse_input_event(event)

func draw_controls() -> void:
	if editing:
		pad.draw_rect(Rect2(Vector2.ZERO, pad.size), Color(0, 0, 0, 0.75))
		draw_text(Rect2(0, pad.size.y / 2 - 20, pad.size.x, 16), tr("TOUCH_DRAG"), 8, Color.WHITE)
		for index in 2:
			pad.draw_rect(edit_choice(index), Color.BLACK)
			pad.draw_rect(edit_choice(index), Color.WHITE, false, 1)
			draw_text(edit_choice(index), tr(["TOUCH_DONE", "TOUCH_PUT_BACK"][index]), 8, Color.WHITE)
	var strength: float = VISIBILITIES[options.visibility]
	var colour: Color = MousePlay.COLOURS[options.colour]
	var line := Color(colour, strength)
	var fill := Color(0, 0, 0, strength * 0.5)
	var held_fill := Color(colour, strength * 0.75)
	# What is drawn on top of a filled button.
	var mark := line
	if options.look == Look.SOLID:
		fill = Color(colour, strength * 0.8)
		held_fill = Color(colour.darkened(0.4), strength)
		mark = Color(0, 0, 0, strength)
	elif options.look == Look.OUTLINE:
		fill = Color.TRANSPARENT
	var held := fingers.values()
	var controls := shown_controls()
	if controls.has(BACK):
		var at := centre_of(BACK)
		var clear := Color(colour, maxf(strength, 0.8))
		pad.draw_circle(at, radius_of(BACK), Color(colour, 0.6) if held.has(BACK) else Color(0, 0, 0, 0.6))
		pad.draw_arc(at, radius_of(BACK), 0, TAU, 24, clear, 1)
		pad.draw_colored_polygon([at + Vector2(-8, 0), at + Vector2(4, -7), at + Vector2(4, 7)], clear)
	var centre := centre_of(DPAD)
	var size := scale_of(DPAD)
	if controls.has(DPAD):
		draw_movement(centre, size, line, fill, held_fill, mark, held, colour)
	for control in controls.filter(func(control): return control != DPAD and control != BACK):
		var at := centre_of(control)
		var radius := radius_of(control)
		var on: bool = held.has(control) or (control == "B" and options.run == Run.SWITCH and options.run_button == 0 and run_switched) \
			or (control == RUN_BUTTON and (is_running() or editing))
		pad.draw_circle(at, radius, held_fill if on else fill)
		pad.draw_arc(at, radius, 0, TAU, 24, line, 1)
		var small := scale_of(control)
		if control == AIM:
			pad.draw_circle(at + aiming.limit_length(radius * 0.6), 10 * small, held_fill if on else mark)
		elif control == "pause":
			pad.draw_rect(Rect2(at + Vector2(-3, -4) * small, Vector2(2, 8) * small), mark)
			pad.draw_rect(Rect2(at + Vector2(1, -4) * small, Vector2(2, 8) * small), mark)
		elif control == "chat":
			pad.draw_rect(Rect2(at + Vector2(-5, -4) * small, Vector2(10, 6) * small), mark)
			pad.draw_colored_polygon([at + Vector2(-3, 2) * small, at + Vector2(1, 2) * small, at + Vector2(-3, 5) * small], mark)
		elif control in EXTRA_BUTTONS:
			draw_extra(control, at, small, portal_colour(control, mark))
		elif options.labels == 0:
			draw_text(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2), control, roundi(16 * small), mark)
		elif options.labels == 1:
			draw_text(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2), tr("TOUCH_JUMP" if control == "A" else "TOUCH_RUN_LABEL"), 8, mark)

## Small pictures made of squares: two arrows for running, one that turns for spinning, one that goes down for diving, one that hits the ground, and a portal.
const EXTRA_PICTURES := {
	"run": ["X...X...", ".X...X..", "..X...X.", "...X...X", "..X...X.", ".X...X..", "X...X..."],
	"spin": ["..XXXX...", ".X....X..", "X......X.", "X.....XXX", "X......X.", "X........", ".X....X..", "..XXXX..."],
	"dive": ["XX.......", "XXX......", ".XXX.....", "..XXX..X.", "...XXX.X.", "....XXXX.", ".....XXX.", "...XXXXX.", "........."],
	"pound": ["...XXX...", "...XXX...", "...XXX...", ".XXXXXXX.", "..XXXXX..", "...XXX...", "....X....", ".........", "XXXXXXXXX"],
	"blue": [".XX.", "X..X", "X..X", "X..X", "X..X", "X..X", "X..X", ".XX."],
	"orange": [".XX.", "X..X", "X..X", "X..X", "X..X", "X..X", "X..X", ".XX."],
}

func portal_colour(control: String, otherwise: Color) -> Color:
	if not control in PORTAL_CONTROLS or options.look == Look.SOLID:
		return otherwise
	var colours: Array = load(MoreMoves.PORTAL_GUN).COLOURS
	var light: Color = colours[LocalMultiplayer.active_player() % colours.size()][int(control == "orange")]
	return Color(light, maxf(otherwise.a, 0.8))

func draw_extra(control: String, at: Vector2, size: float, colour: Color) -> void:
	var rows: Array = EXTRA_PICTURES[control]
	var dot := 1.5 * size
	var start := at - Vector2(rows[0].length(), rows.size()) * dot / 2
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "X":
				pad.draw_rect(Rect2(start + Vector2(x, y) * dot, Vector2.ONE * dot), colour)

func draw_movement(centre: Vector2, size: float, line: Color, fill: Color, held_fill: Color, mark: Color, held: Array, colour: Color) -> void:
	pad.draw_circle(centre, radius_of(DPAD), fill)
	pad.draw_arc(centre, radius_of(DPAD), 0, TAU, 32, line, 1)
	# A stick is for playing. Menus only know four directions.
	if options.movement == Movement.DPAD or not (in_level() or editing):
		for button in DIRECTIONS:
			var forward: Vector2 = DIRECTIONS[button] * size
			var side := forward.orthogonal() * 6
			var base := centre + forward * 14
			pad.draw_colored_polygon([centre + forward * 25, base + side, base - side], Color(colour if options.look != Look.SOLID else Color.WHITE, 1) if held_directions.has(button) else mark)
	else:
		var knob := centre + (stick.limit_length(radius_of(DPAD) * 0.6) if held.has(DPAD) else Vector2.ZERO)
		pad.draw_circle(knob, 13 * size, held_fill if held.has(DPAD) else mark)

func draw_text(area: Rect2, text: String, size: int, colour: Color) -> void:
	var font := ThemeDB.fallback_font
	var baseline := area.get_center().y + (font.get_ascent(size) - font.get_descent(size)) / 2
	pad.draw_string(font, Vector2(area.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, area.size.x, size, colour)
