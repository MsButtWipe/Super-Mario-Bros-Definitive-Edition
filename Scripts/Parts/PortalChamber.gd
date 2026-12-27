extends Level
## One of the test chambers of mari0, built from its map in Chambers.txt. Buttons open the doors of the same letter
## while a player or a cube is on all of them. A grill takes away cubes and portals.

const MAPS := "res://Resources/Chambers.txt"
const PortalCube := preload("res://Scripts/Parts/PortalCube.gd")
const CELL := 16
const ROWS := 15
const ORIGIN := Vector2(-256, -208)
const BUTTON_COLOURS := {"a": Color("ff5050"), "b": Color("50d050"), "c": Color("ffd23c"), "d": Color("c070ff")}

static var maps: Array = []

var map: PackedStringArray = []
var buttons: Array[Dictionary] = []
## By letter: {body, open}
var doors: Dictionary[String, Dictionary] = {}
var goo: Array[Rect2] = []
var grills: Array[Rect2] = []
var exit := Rect2()
var is_done := false
var picture: Node2D

static func read_maps() -> Array:
	if maps.is_empty():
		for part in FileAccess.get_file_as_string(MAPS).replace("\r", "").split("\n=").slice(1):
			maps.append(part.strip_edges().split("\n").slice(1))
	return maps

static func count() -> int:
	return read_maps().size()

func _enter_tree() -> void:
	if map.is_empty():
		map = read_maps()[clampi(Global.portal_chamber, 1, count()) - 1]
		build()
	# Whoever was lost had stopped everything.
	get_tree().paused = false
	super()
	Global.can_time_tick = false
	Global.inf_time = true

func cell(x: int, y: int) -> Rect2:
	return Rect2(ORIGIN + Vector2(x, y) * CELL, Vector2(CELL, CELL))

func build() -> void:
	for kind in ["#", "%"]:
		var body := StaticBody2D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		if kind == "%":
			body.add_to_group("NoPortals")
		for area in areas_of(kind):
			add_shape(body, area)
		add_child(body)
	for y in ROWS:
		for x in map[y].length():
			var letter := map[y][x]
			var area := cell(x, y)
			var feet := Vector2(area.get_center().x, area.end.y)
			match letter:
				"P": $Player.position = feet
				"E": exit = Rect2(feet - Vector2(10, 28), Vector2(20, 28))
				"C":
					var cube := PortalCube.new()
					cube.position = feet
					add_child(cube)
				"a", "b", "c", "d": buttons.append({"at": feet, "letter": letter, "down": false})
	for area in areas_of("~"):
		goo.append(area)
	for area in areas_of("|"):
		grills.append(area.grow_individual(-5, 0, -5, 0))
	for letter in ["A", "B", "C", "D"]:
		if letter == "C" or not buttons.any(func(button): return button.letter == letter.to_lower()):
			continue
		var body := StaticBody2D.new()
		body.collision_layer = 2
		body.add_to_group("NoPortals")
		var area: Rect2 = areas_of(letter)[0]
		add_shape(body, area.grow_individual(-4, 0, -4, 0))
		add_child(body)
		doors[letter.to_lower()] = {"body": body, "area": area.grow_individual(-4, 0, -4, 0), "open": false, "share": 0.0}
	var end := CameraRightLimit.new()
	end.position.x = ORIGIN.x + map[0].length() * CELL
	add_child(end)
	picture = Node2D.new()
	picture.z_index = -1
	picture.draw.connect(draw_chamber)
	add_child(picture)

func add_shape(body: StaticBody2D, area: Rect2) -> void:
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = area.size
	shape.position = area.get_center()
	body.add_child(shape)

## As few rectangles as possible, so that nobody gets stuck where two of them meet.
func areas_of(letter: String) -> Array[Rect2]:
	var found: Array[Rect2] = []
	var used := {}
	var is_free := func(x: int, y: int) -> bool: return y < ROWS and x < map[y].length() and map[y][x] == letter and not used.has(Vector2i(x, y))
	for y in ROWS:
		for x in map[y].length():
			if not is_free.call(x, y):
				continue
			var wide := 1
			while is_free.call(x + wide, y):
				wide += 1
			var high := 1
			while range(wide).all(func(i: int): return is_free.call(x + i, y + high)):
				high += 1
			if wide == 1 or high * 2 > wide:
				# A wall is better off in one piece from top to bottom.
				while is_free.call(x, y + high):
					high += 1
				wide = 1
				while range(high).all(func(i: int): return is_free.call(x + wide, y + i)):
					wide += 1
			for i in wide:
				for j in high:
					used[Vector2i(x + i, y + j)] = true
			found.append(Rect2(ORIGIN + Vector2(x, y) * CELL, Vector2(wide, high) * CELL))
	return found

# --- What happens in it ---

func living() -> Array:
	return get_tree().get_nodes_in_group("Players").filter(func(player): return player is Player and not player.is_dead)

func cubes() -> Array:
	return get_tree().get_nodes_in_group("PortalCubes").filter(func(cube): return is_ancestor_of(cube))

func _physics_process(delta: float) -> void:
	if is_done:
		return
	var all_players := living()
	var all_cubes := cubes()
	for area in goo:
		var deep := area.grow_individual(2, -5, 2, 0)
		for player in all_players:
			if deep.has_point(player.global_position):
				player.die(true)
		for cube in all_cubes:
			if cube.held_by == null and deep.has_point(cube.global_position):
				cube.start_over()
	for area in grills:
		for cube in all_cubes:
			if area.grow(5).has_point(cube.global_position - Vector2(0, 7)):
				cube.start_over()
		for player in all_players:
			if player.has_node("PortalGun") and area.grow(4).has_point(player.global_position - Vector2(0, 7)):
				player.get_node("PortalGun").forget_portals()
	for button in buttons:
		var top := Rect2(button.at - Vector2(13, 8), Vector2(26, 10))
		var is_down: bool = all_players.any(func(player): return top.has_point(player.global_position)) \
			or all_cubes.any(func(cube): return cube.held_by == null and top.has_point(cube.global_position))
		if is_down != button.down:
			button.down = is_down
			AudioManager.play_sfx("switch" if is_down else "bump", button.at)
	for letter in doors:
		var door: Dictionary = doors[letter]
		var should: bool = buttons.all(func(button): return button.letter != letter or button.down)
		if should != door.open and (should or not all_players.any(func(player): return door.area.grow_individual(8, 0, 8, 0).has_point(player.global_position - Vector2(0, 7)))):
			door.open = should
			door.body.collision_layer = 0 if should else 2
		door.share = move_toward(door.share, float(door.open), delta * 5)
	for player in all_players:
		if exit.has_point(player.global_position - Vector2(0, 8)) and player.is_actually_on_floor():
			finish(player)
			return

## Whether a shot is stopped by a grill on its way, and where.
func stop_shot(from: Vector2, to: Vector2) -> Vector2:
	for area in grills:
		if (area.position.x - from.x) * (area.position.x - to.x) >= 0:
			continue
		var at := from.lerp(to, (area.position.x - from.x) / (to.x - from.x))
		if at.y >= area.position.y and at.y <= area.end.y:
			return at
	return Vector2.INF

func finish(player: Player) -> void:
	is_done = true
	LocalMultiplayer.end_level(player, true)
	player.state_machine.transition_to("Freeze")
	player.velocity = Vector2.ZERO
	AudioManager.play_global_sfx("correct")
	Global.can_pause = false
	var next: int = Global.portal_chamber + 1
	save_progress(next)
	await get_tree().create_timer(1.0, false).timeout
	Global.can_pause = true
	if next > count():
		Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")
	else:
		open_chamber(next)

static func open_chamber(number: int) -> void:
	Global.portal_chamber = number
	Level.first_load = true
	Level.can_set_time = true
	Global.reset_values()
	Global.death_load = false
	Global.transition_to_scene("res://Scenes/Levels/PortalChamber.tscn")

## The first ones have to be done before the next ones open.
static func best() -> int:
	var path := SaveManager.save_path("MARI0")
	var save: Dictionary = JSONParser.parse_to_dict(path) if FileAccess.file_exists(path) else {}
	return clampi(int(save.get("Chamber", 1)), 1, count())

static func save_progress(next: int) -> void:
	if next <= best():
		return
	var save: Dictionary = SaveManager.load_save("MARI0").duplicate(true)
	save["Chamber"] = mini(next, count())
	SaveManager.write_save_to_file(save, SaveManager.save_path("MARI0"))

func _process(_delta: float) -> void:
	picture.queue_redraw()

# --- The picture ---

func draw_chamber() -> void:
	var time := Time.get_ticks_msec()
	for y in ROWS:
		for x in map[y].length():
			var at := cell(x, y)
			match map[y][x]:
				"#": draw_panel(at, Color("e4e8ee"), Color("ffffff"), Color("aab2be"))
				"%": draw_panel(at, Color("40464f"), Color("59616c"), Color("2a2e35"))
	for area in goo:
		picture.draw_rect(area.grow_individual(0, -3, 0, 0), Color("6b7a18"))
		for x in range(0, int(area.size.x), 4):
			picture.draw_rect(Rect2(area.position + Vector2(x, 3 + roundf(sin(time / 300.0 + x * 0.4))), Vector2(4, 2)), Color("a8bc30"))
	for area in grills:
		picture.draw_rect(area, Color(0.45, 0.8, 1, 0.25))
		for y in range(0, int(area.size.y), 6):
			picture.draw_rect(Rect2(area.position + Vector2(0, (y + time / 40) % int(area.size.y)), Vector2(area.size.x, 1)), Color(0.8, 0.95, 1, 0.8))
	for button in buttons:
		var high := 2 if button.down else 5
		picture.draw_rect(Rect2(button.at - Vector2(10, high), Vector2(20, high)), BUTTON_COLOURS[button.letter])
		picture.draw_rect(Rect2(button.at - Vector2(13, 2), Vector2(26, 2)), Color("30343c"))
		draw_wire(button)
	for letter in doors:
		var door: Dictionary = doors[letter]
		var half: float = roundf(door.area.size.y / 2 * (1 - door.share))
		for part in [Rect2(door.area.position, Vector2(door.area.size.x, half)), Rect2(door.area.position + Vector2(0, door.area.size.y - half), Vector2(door.area.size.x, half))]:
			picture.draw_rect(part, Color("717a88"))
			picture.draw_rect(part.grow_individual(-3, 0, -3, 0), BUTTON_COLOURS[letter].darkened(0.0 if door.open else 0.35))
	# The exit, a lit doorway
	picture.draw_rect(exit.grow_individual(2, 2, 2, 0), Color("30343c"))
	picture.draw_rect(exit, Color("7fd8ff") if (time / 400) % 2 == 0 or is_done else Color("a8e6ff"))
	for i in 3:
		picture.draw_rect(Rect2(exit.get_center() + Vector2(-3 + i * 2, -4 + i * 2), Vector2(2, 2)), Color.WHITE)
		picture.draw_rect(Rect2(exit.get_center() + Vector2(-3 + i * 2, 4 - i * 2), Vector2(2, 2)), Color.WHITE)

func draw_panel(at: Rect2, colour: Color, light: Color, dark: Color) -> void:
	picture.draw_rect(at, colour)
	picture.draw_rect(Rect2(at.position, Vector2(16, 1)), light)
	picture.draw_rect(Rect2(at.position, Vector2(1, 16)), light)
	picture.draw_rect(Rect2(at.position + Vector2(0, 15), Vector2(16, 1)), dark)
	picture.draw_rect(Rect2(at.position + Vector2(15, 0), Vector2(1, 16)), dark)

## Dots in the floor from a button to its door.
func draw_wire(button: Dictionary) -> void:
	var to: float = doors[button.letter].area.get_center().x
	for x in range(int(button.at.x) + 16, int(to), 8):
		picture.draw_rect(Rect2(x, button.at.y + 7, 3, 3), Color("ff9030") if button.down else Color("4878b0"))
