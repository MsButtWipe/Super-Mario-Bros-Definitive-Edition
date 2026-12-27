extends Node
## Playing levels with the mouse, and how the cursor looks and behaves.
## A click in a level takes over the controls: the character walks towards the cursor until
## something else, such as the keyboard, is used.

const RUN_DISTANCE := 72.0
const STOP_DISTANCES := [6.0, 14.0, 30.0]
const IDLE_TIMES := [0.0, 2.0, 5.0]
const MOVES := ["move_left", "move_right", "move_up", "move_down", "jump", "run", "action", "spin_jump", "dive"]
const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")
const COLOURS := [Color.WHITE, Color("f83800"), Color("38b838"), Color("f8b800"), Color("5c94fc")]
## X is the outline and o the filling. The first character is the point.
const ARROW := ["X", "XX", "XoX", "XooX", "XoooX", "XooooX", "XoooooX", "XooooooX", "XoooooXXX", "XooXooX", "XoX XooX", "XX  XooX", "X    XX"]
const GLOVE := ["   XX", "  XooX", "  XooX", "  XooX", "  XooXXX", "  XooXooXXX", "XXXooXooXooX", "XooooooooooX", "XooooooooooX", " XoooooooooX", "  XoooooooX", "   XoooooX", "   XXXXXXX"]

var steering := false
var mouse := Vector2.ZERO
var held: Dictionary[String, bool] = {}
var buttons: Dictionary[int, bool] = {}
var up_time := 0.0
var spin_time := 0.0
var dive_time := 0.0
var idle := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The level editor changes the cursor, so set it again whenever a new screen opens.
	get_tree().scene_changed.connect(update_cursor)
	update_cursor.call_deferred()

func set_option(value: int, key: String) -> void:
	Settings.file.mouse[key] = value
	if key == "play" and value == 0:
		stop_steering()
	update_cursor()

# --- Playing ---

## A portal gun can be aimed even by those who never want to walk with the mouse.
func player(for_portals := false) -> Player:
	if (Settings.file.mouse.play == 0 and not for_portals) or Global.current_level == null or Global.in_title_screen or Global.transitioning_scene:
		return null
	if get_tree().paused or Global.current_game_mode == Global.GameMode.LEVEL_EDITOR or SpeedrunHandler.simulating_inputs:
		return null
	for node in get_tree().get_nodes_in_group("Players"):
		if node is Player and node.player_id == LocalMultiplayer.active_player():
			return node
	return null

func _input(event: InputEvent) -> void:
	# Fingers have their own buttons on the screen.
	if event.device == InputEvent.DEVICE_ID_EMULATION and event is InputEventMouse:
		return
	if event is InputEventMouse:
		mouse = event.position
		idle = 0.0
	if event is InputEventMouseButton and event.pressed and OnlinePlay.chat.has_button_at(event.position):
		get_viewport().set_input_as_handled()
		if event.button_index == MOUSE_BUTTON_LEFT:
			OnlinePlay.chat.start_typing()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Battle.use_hud(event.position):
		get_viewport().set_input_as_handled()
		return
	# With a portal gun, clicking shoots until the wheel is pressed. Then the mouse walks, and turning the wheel shoots.
	if event is InputEventMouseButton and event.pressed and not steering and event.button_index != MOUSE_BUTTON_MIDDLE and shoot(event.button_index):
		return
	if event is InputEventMouseButton:
		if event.pressed and player() != null and (steering or event.button_index == MOUSE_BUTTON_MIDDLE or not player().has_node("PortalGun")):
			steering = true
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				# In the air there is nothing to look up at.
				if MoreMoves.can_dive(player()) and not player().is_actually_on_floor():
					dive_time = 0.2
				else:
					up_time = 0.2
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and not shoot(event.button_index):
				spin_time = 0.2
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
			buttons[event.button_index] = event.pressed
	elif steering and (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
		for move in MOVES:
			if event.is_action("%s_%d" % [move, LocalMultiplayer.active_player()]):
				stop_steering()
				return

## Opens a portal where the mouse is, if this player has a portal gun.
func shoot(button: int) -> bool:
	var character := player(true)
	if character == null or not character.has_node("PortalGun"):
		return false
	var gun: Node = character.get_node("PortalGun")
	match button:
		MOUSE_BUTTON_LEFT: gun.shoot_at(0, mouse)
		MOUSE_BUTTON_RIGHT: gun.shoot_at(1, mouse)
		MOUSE_BUTTON_WHEEL_DOWN: gun.shoot_next(mouse)
		_: return false
	return true

func hold(move: String, pressed: bool) -> void:
	if held.get(move, false) == pressed:
		return
	held[move] = pressed
	var event := InputEventAction.new()
	event.action = "%s_%d" % [move, LocalMultiplayer.active_player()]
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)

func stop_steering() -> void:
	steering = false
	for move in MOVES:
		hold(move, false)

func _physics_process(delta: float) -> void:
	if not steering:
		return
	var character := player()
	if character == null:
		for move in MOVES:
			hold(move, false)
		return
	var jump_button := MOUSE_BUTTON_LEFT if Settings.file.mouse.play_buttons == 0 else MOUSE_BUTTON_RIGHT
	var run_button := MOUSE_BUTTON_RIGHT if jump_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_LEFT
	var offset := mouse - Modifiers.seen_at(LocalMultiplayer.seen_at(character))
	if Modifiers.upside_down():
		offset.y = -offset.y
	var stop: float = STOP_DISTANCES[Settings.file.mouse.play_distance]
	# Once walking, go all the way instead of stuttering at the edge.
	if held.get("move_left", false) or held.get("move_right", false):
		stop *= 0.5
	var climbing := character.state_machine.state.name == "Climb"
	up_time -= delta
	spin_time -= delta
	dive_time -= delta
	hold("spin_jump", spin_time > 0 or buttons.get(MOUSE_BUTTON_XBUTTON1, false))
	hold("dive", dive_time > 0 or buttons.get(MOUSE_BUTTON_XBUTTON2, false))
	hold("move_right", offset.x > stop and not climbing)
	hold("move_left", offset.x < -stop and not climbing)
	hold("move_up", up_time > 0 or (climbing and offset.y < -24))
	hold("move_down", buttons.get(MOUSE_BUTTON_MIDDLE, false) or (climbing and offset.y > 16))
	hold("jump", buttons.get(jump_button, false))
	hold("action", buttons.get(run_button, false))
	hold("run", buttons.get(run_button, false) or (Settings.file.mouse.play_run == 1 and absf(offset.x) > RUN_DISTANCE))

# --- The cursor ---

func _process(delta: float) -> void:
	idle += delta
	var options: Dictionary = Settings.file.mouse
	var hidden: bool = options.hide_idle > 0 and idle > IDLE_TIMES[options.hide_idle]
	if options.hide_play == 1 and not steering and idle > 1.0 and player() != null:
		hidden = true
	var full_screen := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	var confined: bool = options.confine == 2 or (options.confine == 1 and full_screen)
	var mode := Input.MOUSE_MODE_VISIBLE
	if confined:
		mode = Input.MOUSE_MODE_CONFINED_HIDDEN if hidden else Input.MOUSE_MODE_CONFINED
	elif hidden:
		mode = Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode

func update_cursor() -> void:
	var options: Dictionary = Settings.file.mouse
	var picture: ImageTexture = null
	var point := Vector2.ZERO
	if options.cursor_style > 0:
		var pixel_size: int = options.cursor_size + 1
		var rows: Array = ARROW if options.cursor_style == 1 else GLOVE
		picture = draw_cursor(rows, COLOURS[options.cursor_colour], pixel_size)
		if options.cursor_style == 2:
			point = Vector2(4, 0) * pixel_size
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(picture, shape, point)

func draw_cursor(rows: Array, colour: Color, pixel_size: int) -> ImageTexture:
	var width := 0
	for row: String in rows:
		width = maxi(width, row.length())
	var image := Image.create_empty(width, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != " ":
				image.set_pixel(x, y, Color.BLACK if rows[y][x] == "X" else colour)
	image.resize(width * pixel_size, rows.size() * pixel_size, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
