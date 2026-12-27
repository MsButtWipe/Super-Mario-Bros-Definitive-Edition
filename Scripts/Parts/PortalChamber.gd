extends Level
## One of the portal levels of mari0 by Maurice Guégan (Stabyourself), built from Mari0Levels.txt.
## Its parts work like in the original: https://github.com/Stabyourself/mari0, MIT License.
## Places are counted in cells here, from 0, and one cell further to the right and down in the original.

const MAPS := "res://Resources/Mari0Levels.txt"
const PortalCube := preload("res://Scripts/Parts/PortalCube.gd")
const GOOMBA := "res://Scenes/Prefabs/Entities/Enemies/Goomba.tscn"
const CELL := 16
const ROWS := 15
const ORIGIN := Vector2(-256, -208)
## The tiles before these are of Super Mario Bros., and the levels leave those cells empty.
const FIRST_TILE := 133
## What the numbers behind a tile stand for.
const KINDS := {8: "spawn", 6: "goomba", 11: "flag", 20: "box", 26: "grill hor", 27: "grill ver", 28: "door ver", 29: "door hor", 30: "indicator",
	36: "bridge right", 37: "bridge left", 38: "bridge down", 39: "bridge up", 40: "button", 43: "light 0", 44: "light 1", 45: "light 2", 46: "light 3", 47: "light 4", 48: "light 5",
	49: "plate up", 50: "plate right", 51: "plate left", 52: "laser right", 53: "laser down", 54: "laser left", 55: "laser up",
	56: "detector right", 57: "detector down", 58: "detector left", 59: "detector up", 61: "gel1 down", 62: "gel1 right", 63: "gel1 left",
	64: "gel2 down", 65: "gel2 right", 66: "gel2 left", 67: "dispenser", 68: "push left", 69: "push right", 71: "gel3 down", 72: "gel3 right", 73: "gel3 left",
	74: "timer", 92: "platform"}
const WAYS := {"right": Vector2i.RIGHT, "left": Vector2i.LEFT, "up": Vector2i.UP, "down": Vector2i.DOWN}
## Blocks a second of the original, which falls with 80 blocks a second squared. Speeds are scaled to how our players fall,
## so that everybody flies along the same curve.
const FALL := 80.0 * CELL
const GEL_FALL := 50.0 * CELL
const GEL_MOST := 30.0 * CELL
const GEL_TIME := 2.0
const GEL_EVERY := 0.05
const BLUE := 1
const ORANGE := 2
const WHITE := 3
## Cubes and players stand on light bridges, but shots go past them.
const BRIDGE_LAYER := 1 | (1 << 15)
const PUSH_TIME := 1.0
const PLATE_TIME := 0.3

static var maps: Array = []
static var tile_kinds := ""
## Kept, because what is only drawn would be gone again before it is seen.
static var pictures := {}

var tiles: Array[PackedInt32Array] = []
var width := 0
var parts: Array[Dictionary] = []
## By kind, the cells of all tubes, and the doors by cell
var kinds := {}
var tubes := {}
var doors := {}
var portal_cells := {}
## By cell: {side: colour}
var gels := {}
var drops: Array[Dictionary] = []
var bridge_cells := {}
var bridge_bodies := {}
## How fast everyone was before they hit something.
var before := {}
var flag := {}
var is_done := false
## What always looks the same: the walls and what is behind them.
var still := Node2D.new()
var picture := Node2D.new()
var front := Node2D.new()

static func read_maps() -> Array:
	if maps.is_empty():
		for line in FileAccess.get_file_as_string(MAPS).split("\n", false):
			var words := line.strip_edges().split(" ", true, 1)
			if words[0] == "tiles":
				tile_kinds = words[1]
			elif words[0] != "#":
				maps.append({"name": words[0], "cells": words[1].split(",")})
	return maps

static func count() -> int:
	return read_maps().size()

## Like in the original: 1-1 to 3-1.
static func name_of(number: int) -> String:
	return read_maps()[clampi(number, 1, count()) - 1].name

static func picture_of(file: String) -> Texture2D:
	if not pictures.has(file):
		pictures[file] = load("res://Assets/Sprites/Mari0/%s.png" % file)
	return pictures[file]

func _enter_tree() -> void:
	if tiles.is_empty():
		build(read_maps()[clampi(Global.portal_chamber, 1, count()) - 1].cells)
	# Whoever was lost had stopped everything.
	get_tree().paused = false
	super()
	Global.can_time_tick = false
	Global.inf_time = true

# --- Building it ---

func place(x: float, y: float) -> Vector2:
	return ORIGIN + Vector2(x, y) * CELL

func cell(at: Vector2) -> Vector2i:
	return Vector2i(((at - ORIGIN) / CELL).floor())

func area_of(at: Vector2i) -> Rect2:
	return Rect2(place(at.x, at.y), Vector2(CELL, CELL))

func in_map(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < width and at.y < ROWS

## 0 is empty, 1 is a white wall for portals and 2 a dark one without.
func wall(at: Vector2i) -> int:
	if not in_map(at):
		return 0
	var tile := tiles[at.y][at.x]
	return 0 if tile < FIRST_TILE else int(tile_kinds[tile - FIRST_TILE])

func in_tube(at: Vector2i) -> bool:
	return tubes.has(at)

func of_kind(kind: String) -> Array:
	return kinds.get(kind, [])

## The parts never change their kind or place, so they are only sorted once.
func sort_parts() -> void:
	for part in parts:
		kinds.get_or_add(part.kind, []).append(part)
		if part.kind in ["dispenser", "gel1", "gel2", "gel3"]:
			for step: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
				tubes[part.at + step] = true
		elif part.kind == "door":
			for at: Vector2i in [part.at, part.at + (Vector2i.UP if part.way == "ver" else Vector2i.RIGHT)]:
				doors.get_or_add(at, []).append(part)

func build(cells: PackedStringArray) -> void:
	width = cells.size() / ROWS
	for y in ROWS:
		var row: PackedInt32Array = []
		for x in width:
			var words := cells[y * width + x].split("-")
			row.append(int(words[0]))
			if words.size() > 1 and KINDS.has(int(words[1])):
				var kind: PackedStringArray = KINDS[int(words[1])].split(" ")
				var part := {"kind": kind[0], "way": kind[1] if kind.size() > 1 else "", "at": Vector2i(x, y), "outs": [], "is_on": false, "time": 0.0}
				var link := words.find("link")
				if link > 0:
					part.link = Vector2i(int(words[link + 1]) - 1, int(words[link + 2]) - 1)
				if words.size() > 2 and link != 2:
					part.value = float(words[2])
				parts.append(part)
		tiles.append(row)
	for part in parts:
		if part.has("link"):
			for other in parts:
				if other.at == part.link and other.kind in ["box", "button", "push", "detector", "timer"]:
					other.outs.append(part)
	sort_parts()
	still.z_index = -1
	still.draw.connect(draw_still)
	add_child(still)
	picture.z_index = -1
	picture.draw.connect(draw_chamber)
	front.z_index = 6
	front.draw.connect(draw_front)
	for shade in [2, 1]:
		var body := new_body(shade == 2)
		for area in areas_of(func(at: Vector2i) -> bool: return wall(at) == shade):
			add_shape(body, area)
	add_child(picture)
	add_child(front)
	for part in parts:
		add_part(part)
	var end := CameraRightLimit.new()
	end.position.x = ORIGIN.x + width * CELL
	add_child(end)

func add_part(part: Dictionary) -> void:
	var at: Vector2i = part.at
	var feet := place(at.x + 0.5, at.y + 1)
	match part.kind:
		"spawn": $Player.position = feet
		"goomba":
			var goomba: Node2D = load(GOOMBA).instantiate()
			goomba.position = feet
			add_child(goomba)
		"flag": flag = {"at": feet, "down": 0.0}
		"box": add_cube(feet, part.outs)
		"door":
			part.area = Rect2(place(at.x + 0.25, at.y - 1), Vector2(8, 32)) if part.way == "ver" else Rect2(place(at.x, at.y + 0.25), Vector2(32, 8))
			part.body = new_body(true)
			add_shape(part.body, part.area)
		"grill": part.area = grill_area(at, part.way == "hor")
		"dispenser", "gel1", "gel2", "gel3":
			part.body = new_body(true)
			add_shape(part.body, Rect2(place(at.x, at.y), Vector2(32, 32)))
			part.time = 1.0 if part.kind == "dispenser" else 0.0
		"laser", "bridge":
			part.is_on = not part.has("link")
			part.path = []
		"push", "plate": part.time = 1.0
		"timer": part.time = part.value
		"platform":
			var body := AnimatableBody2D.new()
			body.collision_layer = 2
			body.collision_mask = 0
			body.sync_to_physics = false
			body.position = place(at.x, at.y + 1.0 / 16)
			body.add_to_group("NoPortals")
			add_shape(body, Rect2(0, 0, 48, 8))
			add_child(body)
			var look := Sprite2D.new()
			look.texture = picture_of("platformbonus")
			look.centered = false
			look.region_enabled = true
			look.region_rect = Rect2(0, 0, 48, 8)
			look.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			body.add_child(look)
			part.body = body

func new_body(is_dark: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	if is_dark:
		body.add_to_group("NoPortals")
	add_child(body)
	return body

func add_shape(body: PhysicsBody2D, area: Rect2) -> void:
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = area.size
	shape.position = area.get_center()
	body.add_child(shape)

func add_cube(feet: Vector2, outs: Array) -> Node2D:
	var cube := PortalCube.new()
	cube.position = feet
	cube.outs = outs
	cube.lost.connect(cube_lost.bind(cube))
	add_child(cube)
	for part in of_kind("dispenser"):
		if part.has("body"):
			cube.add_collision_exception_with(part.body)
	return cube

func cube_lost(cube: Node2D) -> void:
	for part in cube.outs:
		receive(part, "toggle")

## Until the next walls on both sides.
func grill_area(at: Vector2i, is_flat: bool) -> Rect2:
	var way := Vector2i.RIGHT if is_flat else Vector2i.DOWN
	var from := at
	var to := at
	while in_map(from - way) and wall(from - way) == 0:
		from -= way
	while in_map(to + way) and wall(to + way) == 0:
		to += way
	var whole := area_of(from).merge(area_of(to))
	return whole.grow_individual(0, -6, 0, -6) if is_flat else whole.grow_individual(-6, 0, -6, 0)

## As few rectangles as possible, so that nobody gets stuck where two of them meet.
func areas_of(belongs: Callable) -> Array[Rect2]:
	var found: Array[Rect2] = []
	var used := {}
	var is_free := func(x: int, y: int) -> bool: return y < ROWS and x < width and not used.has(Vector2i(x, y)) and belongs.call(Vector2i(x, y))
	for y in ROWS:
		for x in width:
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
			found.append(Rect2(place(x, y), Vector2(wide, high) * CELL))
	return found

# --- Portals ---

## The two cells of the wall behind a portal, always clockwise.
static func cells_behind(portal: Dictionary) -> Array[Vector2i]:
	var normal: Vector2 = portal.normal
	var along := Vector2(-normal.y, normal.x) * 8
	var found: Array[Vector2i] = []
	for at: Vector2 in [portal.at - normal * 8 - along, portal.at - normal * 8 + along]:
		found.append(Vector2i(((at - ORIGIN) / CELL).floor()))
	return found

## Portals lie on whole cells here. A white wall, or white gel on a dark one, takes them.
func fit_portal(at: Vector2, normal: Vector2, old: Dictionary) -> Dictionary:
	var along := Vector2(absf(normal.y), absf(normal.x))
	var middle: float = ((at - ORIGIN) * along).length() / CELL
	var nearest := roundf(middle)
	var other := nearest - 1 if nearest > middle else nearest + 1
	for step: float in [nearest, other]:
		var spot := (at * (Vector2.ONE - along)).round() + (ORIGIN + Vector2.ONE * step * CELL) * along
		var portal := {"at": spot, "normal": normal}
		if cells_behind(portal).all(func(behind: Vector2i): return takes_portal(behind, normal, old)):
			return portal
	return {}

func takes_portal(behind: Vector2i, normal: Vector2, old: Dictionary) -> bool:
	var side := Vector2i(normal)
	var shade := wall(behind)
	if shade == 0 or (shade == 2 and gels.get(behind, {}).get(side, 0) != WHITE) or wall(behind + side) != 0 or in_tube(behind + side) or in_tube(behind):
		return false
	for guy in get_tree().get_nodes_in_group("Players"):
		if guy.has_node("PortalGun"):
			for portal: Dictionary in guy.get_node("PortalGun").portals:
				if not portal.is_empty() and not is_same(portal, old) and behind in cells_behind(portal):
					return false
	return true

func holds_portal(portal: Dictionary) -> bool:
	return cells_behind(portal).all(func(behind: Vector2i): return wall(behind) != 0)

## By cell in the wall: which way it looks, and the cell and way on the other side.
func read_portals() -> void:
	portal_cells = {}
	for guy in get_tree().get_nodes_in_group("Players"):
		if not guy.has_node("PortalGun"):
			continue
		var pair: Array = guy.get_node("PortalGun").portals
		if pair[0].is_empty() or pair[1].is_empty():
			continue
		for index in 2:
			var here := cells_behind(pair[index])
			var there := cells_behind(pair[1 - index])
			var is_same_way: bool = pair[0].normal == pair[1].normal
			for i in 2:
				portal_cells[here[i]] = {"way": Vector2i(pair[index].normal), "to": there[i if is_same_way else 1 - i], "out": Vector2i(pair[1 - index].normal)}

## Which way something moves after going into one portal and out of the other.
static func turned(speed: Vector2, way: Vector2i, out: Vector2i) -> Vector2:
	var from := Vector2(way)
	var to := Vector2(out)
	var sideways := speed.dot(Vector2(-from.y, from.x)) * (1 if way == out else -1)
	return to * maxf(-speed.dot(from), 0) + Vector2(-to.y, to.x) * sideways

# --- Beams ---

func is_shut(at: Vector2i) -> bool:
	return doors.has(at) and doors[at].any(func(door): return door.time < 1)

## The cells a beam goes through: a list of {way, cells} with a new piece behind every portal.
func beam_from(part: Dictionary) -> Array:
	var way: Vector2i = WAYS[part.way]
	var at: Vector2i = part.at
	var found := [{"way": way, "cells": [at]}]
	for step in 600:
		at += way
		if portal_cells.has(at) and portal_cells[at].way == -way:
			var portal: Dictionary = portal_cells[at]
			way = portal.out
			at = portal.to + way
			found.append({"way": way, "cells": []})
		if not in_map(at) or wall(at) != 0 or is_shut(at) or (at == part.at and way == WAYS[part.way]):
			break
		found[-1].cells.append(at)
	found[-1].end = at
	return found

## Two pixels wide, in the middle of the cells.
func beam_area(piece: Dictionary) -> Rect2:
	var whole := area_of(piece.cells[0]).merge(area_of(piece.cells[-1]))
	return whole.grow_individual(0, -7, 0, -7) if piece.way.y == 0 else whole.grow_individual(-7, 0, -7, 0)

func update_bridges() -> void:
	bridge_cells = {}
	var wanted := {}
	for part in of_kind("bridge"):
		part.path = beam_from(part) if part.is_on else []
		for piece in part.path:
			if piece.cells.is_empty():
				continue
			for at in piece.cells:
				bridge_cells[at] = piece.way
			wanted[beam_area(piece)] = piece.way
	for area in bridge_bodies.keys():
		if not wanted.has(area):
			bridge_bodies[area].queue_free()
			bridge_bodies.erase(area)
	for area: Rect2 in wanted:
		if not bridge_bodies.has(area):
			var body := new_body(true)
			body.collision_layer = BRIDGE_LAYER
			add_shape(body, area)
			bridge_bodies[area] = body
			make_room(area, wanted[area].y == 0)

## Whoever is where something solid appears ends up beside it.
func make_room(area: Rect2, is_flat: bool) -> void:
	for body: CharacterBody2D in living() + cubes():
		var box := box_of(body)
		if not box.intersects(area):
			continue
		if is_flat:
			var up := area.position.y - box.end.y - 0.1
			var down := area.end.y - box.position.y + 0.1
			body.global_position.y += up if box.get_center().y <= area.get_center().y else down
		else:
			var left := area.position.x - box.end.x - 0.1
			var right := area.end.x - box.position.x + 0.1
			var goes_left := body.velocity.x > 0 or (body.velocity.x == 0 and box.get_center().x < area.get_center().x)
			body.global_position.x += left if goes_left else right

func box_of(body: CharacterBody2D) -> Rect2:
	var size := Vector2(12, 12)
	if body is Player:
		var found = body.physics_params("CROUCH_COLLISION_SIZE" if body.crouching else "COLLISION_SIZE")
		size = Vector2(found[0], found[1])
	return Rect2(body.global_position - Vector2(size.x / 2, size.y), size)

func update_lasers() -> void:
	var lit := {}
	for part in of_kind("laser"):
		part.path = beam_from(part) if part.is_on else []
		part.drawn = []
		for piece in part.path:
			if piece.cells.is_empty():
				continue
			var area := beam_area(piece)
			var way := Vector2(piece.way)
			var hit: CharacterBody2D = null
			var nearest := INF
			for body: CharacterBody2D in living() + cubes().filter(func(cube): return cube.held_by == null):
				var box := box_of(body)
				if box.intersects(area):
					var far := minf(box.position.dot(way), box.end.dot(way))
					if far < nearest:
						nearest = far
						hit = body
			if hit != null:
				var length := nearest - minf(area.position.dot(way), area.end.dot(way))
				area = Rect2(area.position if way.x + way.y > 0 else area.end - absf(length) * way.abs() - area.size * (Vector2.ONE - way.abs()),
					absf(length) * way.abs() + area.size * (Vector2.ONE - way.abs()))
				if length < 0:
					area.size = area.size * (Vector2.ONE - way.abs())
			part.drawn.append({"area": area, "way": piece.way})
			for at in piece.cells:
				if hit == null or area_of(at).grow(-1).intersects(area):
					lit[at] = true
			if hit != null:
				if hit is Player and not is_covered(hit, piece.way):
					hit.die()
				break
			if piece.has("end"):
				lit[piece.end] = true
	for part in of_kind("detector"):
		var is_on: bool = lit.has(part.at)
		if is_on != part.is_on:
			part.is_on = is_on
			send(part, "on" if is_on else "off")

## A cube in the hands keeps a laser away from that side.
func is_covered(player: Player, way: Vector2i) -> bool:
	if not cubes().any(func(cube): return cube.held_by == player):
		return false
	if way.x != 0:
		return player.direction == -way.x
	return player.has_node("PortalGun") and player.get_node("PortalGun").aim.dot(Vector2(-way)) > 0.7

# --- Who tells whom ---

func send(part: Dictionary, word: String) -> void:
	for other in part.outs:
		receive(other, word)

func receive(part: Dictionary, word: String) -> void:
	match part.kind:
		"dispenser":
			if word == "off":
				return
			if is_instance_valid(part.get("cube")) and not part.cube.is_queued_for_deletion():
				part.cube.queue_free()
			part.cube = null
			if part.time >= 1:
				part.time = 0.0
				part.is_empty = false
		"timer":
			if word == "off":
				part.is_on = false
				part.time = 0.0
			else:
				part.is_on = word == "on"
				part.time = part.value if word == "on" else 0.0
				send(part, "on")
		"light":
			part.is_on = word != "off"
			part.time = 1.0 if word == "toggle" else 0.0
		_:
			var was: bool = part.is_on
			part.is_on = word == "on" if word != "toggle" else not part.is_on
			if part.kind == "door" and part.is_on != was:
				AudioManager.play_sfx("door_open" if part.is_on else "door_close", part.area.get_center())
				if not part.is_on:
					part.time = minf(part.time, 0.99)
					part.body.collision_layer = 2
					make_room(part.area, part.way == "hor")

# --- What happens in it ---

func living() -> Array:
	return get_tree().get_nodes_in_group("Players").filter(func(player): return player is Player and not player.is_dead)

func cubes() -> Array:
	return get_tree().get_nodes_in_group("PortalCubes").filter(func(cube): return is_ancestor_of(cube) and not cube.is_queued_for_deletion())

func _physics_process(delta: float) -> void:
	if is_done:
		return
	read_portals()
	for part in parts:
		update_part(part, delta)
	update_bridges()
	update_lasers()
	update_drops(delta)
	for cube in cubes():
		if cube.held_by == null and cube.global_position.y > place(0, 17).y:
			cube.lose()
	for player: Player in living():
		touch_gel(player)
		if not flag.is_empty() and player.global_position.x > flag.at.x - 8:
			finish(player)
			return

func update_part(part: Dictionary, delta: float) -> void:
	match part.kind:
		"button":
			# It is two cells wide, and starts at its own.
			var top := Rect2(place(part.at.x + 0.375, part.at.y), Vector2(20, 18))
			var is_down: bool = (living() + cubes().filter(func(cube): return cube.held_by == null) + get_tree().get_nodes_in_group("Enemies")).any(func(body): return top.has_point(body.global_position - Vector2(5, 1)) or top.has_point(body.global_position + Vector2(5, -1)))
			if is_down != part.is_on:
				part.is_on = is_down
				AudioManager.play_sfx("switch" if is_down else "bump", place(part.at.x, part.at.y))
				send(part, "on" if is_down else "off")
		"push":
			part.time = minf(part.time + delta, PUSH_TIME)
			if part.time == PUSH_TIME:
				for player in living():
					if (player.global_position - Vector2(0, 6)).distance_to(place(part.at.x + 0.5, part.at.y + 0.6)) < 20 and Global.player_action_just_pressed("move_up", player.player_id):
						part.time = 0.0
						AudioManager.play_sfx("switch", player.global_position)
						send(part, "toggle")
						break
		"door":
			part.time = move_toward(part.time, float(part.is_on), delta * 2)
			if part.time == 1 and part.body.collision_layer != 0:
				part.body.collision_layer = 0
		"dispenser":
			part.time = minf(part.time + delta, 1.0)
			if part.time > 0.6 and not part.get("is_empty", true):
				part.is_empty = true
				part.cube = add_cube(place(part.at.x + 1, part.at.y + 1), [part])
		"light":
			if part.time > 0:
				part.time -= delta
				if part.time <= 0:
					part.is_on = false
		"timer":
			if not part.is_on and part.time < part.value:
				part.time = minf(part.time + delta, part.value)
				if part.time == part.value:
					send(part, "off")
		"grill": update_grill(part.area)
		"plate": update_plate(part, delta)
		"gel1", "gel2", "gel3":
			part.time += delta
			while part.time > GEL_EVERY:
				part.time -= GEL_EVERY
				add_drop(part)
		"platform":
			var body: AnimatableBody2D = part.body
			if living().any(func(player): return player.is_actually_on_floor() and absf(player.global_position.y - body.global_position.y) < 3 and absf(player.global_position.x - body.global_position.x - 24) < 30):
				part.is_on = true
			if part.is_on:
				body.constant_linear_velocity = Vector2(60, 0)
				body.position.x += 60 * delta

func update_grill(area: Rect2) -> void:
	for cube in cubes():
		if box_of(cube).get_center().distance_to(box_of(cube).get_center().clamp(area.position, area.end)) < 3:
			cube.lose()
	for player in living():
		if player.has_node("PortalGun") and box_of(player).grow(-3).intersects(area):
			player.get_node("PortalGun").forget_portals()

func update_plate(part: Dictionary, delta: float) -> void:
	part.time = minf(part.time + delta / PLATE_TIME, 1.0)
	var top := Rect2(place(part.at.x + 0.5, part.at.y - 0.25), Vector2(16, 6))
	for body: CharacterBody2D in living() + cubes().filter(func(cube): return cube.held_by == null):
		if not top.has_point(body.global_position) or body.velocity.y < 0:
			continue
		var speed := Vector2(0, -40) if part.way == "up" else Vector2(30, -30) if part.way == "right" else Vector2(-30, -30)
		throw(body, speed * CELL * share_of(body))
		part.time = 0.0
		AudioManager.play_sfx("spring", body.global_position)

## Whoever falls faster has to start faster for the same curve.
func share_of(body: CharacterBody2D) -> float:
	return sqrt((body.calculate_speed_param("FALL_GRAVITY") * Engine.physics_ticks_per_second if body is Player else PortalCube.GRAVITY) / FALL)

func throw(body: CharacterBody2D, speed: Vector2) -> void:
	body.velocity = speed
	if body is Player:
		if body.state_machine.state.name != "Normal":
			body.state_machine.transition_to("Normal")
		body.velocity_x_jump_stored = speed.x
		body.has_jumped = true
		body.jump_cancelled = true
		body.gravity = body.calculate_speed_param("FALL_GRAVITY")
		if speed.x != 0:
			body.direction = int(signf(speed.x))
	# So that it doesn't count as standing on the ground any more.
	body.move_and_slide()

# --- Gel ---

## Blue throws back, and orange makes fast.
func touch_gel(player: Player) -> void:
	var last: Vector2 = before.get(player, Vector2.ZERO)
	before[player] = player.velocity
	if player.state_machine.state.name != "Normal" or Global.player_action_pressed("move_down", player.player_id):
		return
	if player.is_actually_on_floor():
		if last.y > 13 * CELL and gel_under(player) == BLUE:
			throw(player, Vector2(last.x, -last.y - player.calculate_speed_param("FALL_GRAVITY") * 0.5))
			before[player] = player.velocity
			AudioManager.play_sfx("spring", player.global_position)
	elif player.is_on_wall() and absf(last.x) > 2 * CELL:
		var way := int(signf(last.x))
		var box := box_of(player)
		for height: float in [box.get_center().y, box.end.y - 2, box.position.y + 2]:
			var at := cell(Vector2(box.get_center().x + way * (box.size.x / 2 + 4), height))
			if gels.get(at, {}).get(Vector2i(-way, 0), 0) == BLUE:
				var share := share_of(player)
				throw(player, Vector2(-way * maxf(15 * CELL * share, 0) if absf(last.x) * 1.5 < 15 * CELL * share else -last.x * 1.5, minf(last.y, -20 * CELL * share)))
				before[player] = player.velocity
				AudioManager.play_sfx("spring", player.global_position)
				return

func gel_under(player: Player) -> int:
	for side: float in [0, -5, 5]:
		var found: int = gels.get(cell(player.global_position + Vector2(side, 4)), {}).get(Vector2i.UP, 0)
		if found != 0:
			return found
	return 0

## How fast a player gets on orange gel, and how quickly, or nothing.
func speed_on_ground(player: Player) -> Vector2:
	if gel_under(player) != ORANGE:
		return Vector2.ZERO
	return Vector2(50, 25.0 / Engine.physics_ticks_per_second) * CELL if Global.player_action_pressed("run", player.player_id) else Vector2(25, 12.5 / Engine.physics_ticks_per_second) * CELL

func add_drop(part: Dictionary) -> void:
	var drop := {"colour": int(part.kind[3]), "time": 0.0, "look": randi() % 3}
	var spread := randf() - 0.5
	match part.way:
		"down":
			drop.at = place(part.at.x + 1 + spread, part.at.y + 0.375)
			drop.speed = Vector2(0, 10) * CELL
		"right":
			drop.at = place(part.at.x + 0.375, part.at.y + 1.125 + spread)
			drop.speed = Vector2(20, -4) * CELL
		"left":
			drop.at = place(part.at.x + 1.375, part.at.y + 1.125 + spread)
			drop.speed = Vector2(-20, -4) * CELL
	drops.append(drop)

func update_drops(delta: float) -> void:
	drops = drops.filter(func(drop: Dictionary) -> bool:
		drop.time += delta
		drop.speed.y = minf(drop.speed.y + GEL_FALL * delta, GEL_MOST)
		return drop.time < GEL_TIME and move_drop(drop, delta))

## Whether it is still there afterwards.
func move_drop(drop: Dictionary, delta: float) -> bool:
	for step: Vector2 in [Vector2(drop.speed.x * delta, 0), Vector2(0, drop.speed.y * delta)]:
		if step == Vector2.ZERO:
			continue
		var way := Vector2i(step.sign())
		var to: Vector2 = drop.at + step
		var at := cell(to + Vector2(way) * 6)
		if portal_cells.has(at) and portal_cells[at].way == -way:
			if cell(to) != at:
				drop.at = to
				continue
			var portal: Dictionary = portal_cells[at]
			drop.speed = turned(drop.speed, portal.way, portal.out)
			# As far beside the middle of the cell as it went in.
			var from := Vector2(portal.way)
			var out := Vector2(portal.out)
			var beside: float = (drop.at - area_of(at).get_center()).dot(Vector2(-from.y, from.x)) * (1 if portal.way == portal.out else -1)
			var beyond: float = 8 - (to - area_of(at).get_center()).dot(from)
			drop.at = area_of(portal.to + portal.out).get_center() + out * (beyond - 8) + Vector2(-out.y, out.x) * clampf(beside, -8, 8)
			return true
		if wall(at) != 0:
			stain(at, -way, drop)
			return false
		if is_shut(at) or (bridge_cells.has(at) and (bridge_cells[at].y == 0) == (way.x == 0)):
			return false
		drop.at = to
	return in_map(cell(drop.at))

func stain(at: Vector2i, side: Vector2i, drop: Dictionary) -> void:
	if wall(at + side) != 0:
		# It touched a corner. The cell in front of it is the better one.
		var nearer := cell(drop.at) - side
		if wall(nearer) == 0 or wall(nearer + side) != 0:
			return
		at = nearer
	if side == Vector2i.UP and gels.get(at, {}).get(side, 0) == drop.colour:
		# More of it flows on.
		var way := int(signf(drop.speed.x))
		for i in range(1, int(absf(drop.speed.x) / CELL * 0.2) + 1):
			var beside := at + Vector2i(way * i, 0)
			if wall(beside) == 0 or wall(beside + side) != 0:
				return
			if gels.get(beside, {}).get(side, 0) != drop.colour:
				gels.get_or_add(beside, {})[side] = drop.colour
				return
	gels.get_or_add(at, {})[side] = drop.colour

# --- Shots ---

## Whether a shot is stopped by a grill, a door or the flag on its way, and where.
func stop_shot(from: Vector2, to: Vector2) -> Vector2:
	var found := Vector2.INF
	var areas := []
	for part in parts:
		if part.kind == "grill" or (part.kind == "door" and part.time < 1):
			areas.append(part.area)
	if not flag.is_empty():
		areas.append(Rect2(flag.at.x - 1, ORIGIN.y, 2, ROWS * CELL))
	for area: Rect2 in areas:
		if area.has_point(from):
			return from
		for side in 4:
			var corners := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
			var hit = Geometry2D.segment_intersects_segment(from, to, corners[side], corners[(side + 1) % 4])
			if hit != null and from.distance_to(hit) < from.distance_to(found):
				found = hit
	return found

# --- The end ---

func finish(player: Player) -> void:
	is_done = true
	LocalMultiplayer.end_level(player, true)
	for guy: Player in living():
		guy.state_machine.transition_to("Freeze")
		guy.velocity = Vector2.ZERO
	AudioManager.play_global_sfx("flag_slide")
	Global.can_pause = false
	var next: int = Global.portal_chamber + 1
	save_progress(next)
	player.global_position.x = flag.at.x - 4
	var bottom: float = flag.at.y
	var slide := create_tween().set_parallel()
	slide.tween_property(player, "global_position:y", bottom, 0.9)
	slide.tween_method(func(share: float): flag.down = share, 0.0, 1.0, 0.9)
	await slide.finished
	AudioManager.play_global_sfx("correct")
	await get_tree().create_timer(0.6, false).timeout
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
	front.queue_redraw()

# --- The picture ---

## Around its middle, turned by quarters.
func draw_turned(on: Node2D, file: String, middle: Vector2, angle: float, region := Rect2()) -> void:
	var texture := picture_of(file)
	var part := region if region.size != Vector2.ZERO else Rect2(Vector2.ZERO, texture.get_size())
	on.draw_set_transform(middle.round(), angle)
	on.draw_texture_rect_region(texture, Rect2(-part.size / 2, part.size), part)
	on.draw_set_transform(Vector2.ZERO)

func draw_still() -> void:
	still.draw_rect(Rect2(ORIGIN - Vector2(64, 16), Vector2(width * CELL + 128, 288)), Color.BLACK)
	still.draw_texture_rect(picture_of("portalbackground"), Rect2(ORIGIN + Vector2(0, 8), Vector2(width * CELL, 224)), true)
	var sheet := picture_of("portaltiles")
	for y in ROWS:
		for x in width:
			var tile := tiles[y][x] - FIRST_TILE
			if tile >= 0:
				still.draw_texture_rect_region(sheet, area_of(Vector2i(x, y)), Rect2(tile % 22 * CELL, tile / 22 * CELL, CELL, CELL))

func draw_chamber() -> void:
	for at: Vector2i in gels:
		for side: Vector2i in gels[at]:
			draw_turned(picture, "gel%dground" % gels[at][side], area_of(at).get_center(), Vector2(side).angle() + PI / 2)
	for part in parts:
		var middle := area_of(part.at).get_center()
		match part.kind:
			"light":
				picture.draw_texture_rect_region(picture_of("groundlights"), area_of(part.at), Rect2(int(part.way) * 16, 0, 16, 16), Color("ff7a42") if part.is_on else Color("3cbcfc"))
			"indicator": picture.draw_texture_rect_region(picture_of("wallindicator"), area_of(part.at), Rect2(16 if part.is_on else 0, 0, 16, 16))
			"timer":
				var step := 1 if part.is_on else 0 if part.time >= part.value else clampi(int(part.time / part.value * 10), 1, 9)
				picture.draw_texture_rect_region(picture_of("walltimer"), area_of(part.at), Rect2(step * 16, 0, 16, 16))
			"button":
				picture.draw_texture(picture_of("buttonbutton"), middle + Vector2(-2, 3 + int(part.is_on)))
				picture.draw_texture(picture_of("buttonbase"), middle + Vector2(-8, 5))
			"push":
				picture.draw_set_transform(middle, 0, Vector2(-1 if part.way == "right" else 1, 1))
				picture.draw_texture_rect_region(picture_of("pushbutton"), Rect2(-8, -8, 16, 16), Rect2(0 if part.time >= PUSH_TIME else 16, 0, 16, 16))
				picture.draw_set_transform(Vector2.ZERO)
			"plate":
				var lift: float = part.time / 0.1 if part.time < 0.1 else 1.0 if part.time < 0.3 else 1 - (part.time - 0.3) / 0.7
				var corner := place(part.at.x + (2 if part.way == "right" else 0), part.at.y)
				picture.draw_set_transform(corner - Vector2(0, 8 * lift if part.way == "up" else 0.0), lift * PI / 4 * (1 if part.way == "right" else -1 if part.way == "left" else 0))
				picture.draw_texture_rect(picture_of("faithplateplate"), Rect2(-32 if part.way == "right" else 0, 0, 32, 16), false)
				picture.draw_set_transform(Vector2.ZERO)

func draw_front() -> void:
	for drop in drops:
		front.draw_texture_rect_region(picture_of("gel%d" % drop.colour), Rect2(drop.at.round() - Vector2(6, 6), Vector2(12, 12)), Rect2(drop.look * 12, 0, 12, 12))
	for part in parts:
		var middle := area_of(part.at).get_center()
		match part.kind:
			"bridge", "laser":
				var beams: Array = part.get("drawn", []) if part.kind == "laser" else part.path.filter(func(piece): return not piece.cells.is_empty()).map(func(piece): return {"area": beam_area(piece), "way": piece.way})
				for beam in beams:
					draw_beam("laser" if part.kind == "laser" else "lightbridge", beam.area, beam.way)
				draw_turned(front, "laserside" if part.kind == "laser" else "lightbridgeside", middle, Vector2(WAYS[part.way]).angle())
			"detector": draw_turned(front, "laserdetector", middle, Vector2(WAYS[part.way]).angle())
			"dispenser": front.draw_texture(picture_of("cubedispenser"), place(part.at.x, part.at.y))
			"gel1", "gel2", "gel3": draw_turned(front, "geldispenser", place(part.at.x + 1, part.at.y + 1), {"down": 0.0, "right": -PI / 2, "left": PI / 2}[part.way])
			"door": draw_door(part)
			"grill": draw_grill(part.area)
	if not flag.is_empty():
		front.draw_rect(Rect2(flag.at.x - 1, place(0, 3).y, 2, 9 * CELL), Color("bcbcbc"))
		front.draw_texture(picture_of("flag"), Vector2(flag.at.x - 16, lerpf(place(0, 2.6).y, flag.at.y - 24, flag.down)).round())

func draw_beam(file: String, area: Rect2, way: Vector2i) -> void:
	var length := int(area.size.x + area.size.y) - 2
	front.draw_set_transform(area.get_center().round(), 0.0 if way.y == 0 else PI / 2)
	for x in range(0, length, 16):
		var part := mini(16, length - x)
		front.draw_texture_rect_region(picture_of(file), Rect2(-length / 2 + x, -4, part, 8), Rect2(0, 0, part, 8))
	front.draw_set_transform(Vector2.ZERO)

func draw_door(part: Dictionary) -> void:
	var gap: float = maxf(part.time - 0.5, 0) * 2 * 16
	var turn: float = minf(part.time, 0.5) * PI
	for half: int in [-1, 1]:
		front.draw_set_transform(part.area.get_center(), (0.0 if part.way == "ver" else -PI / 2) + (PI if half < 0 else 0.0))
		front.draw_texture_rect_region(picture_of("doorpiece"), Rect2(-4, 2 + gap, 8, 14 - gap), Rect2(0, 0, 8, 14 - gap))
		if gap < 14:
			front.draw_set_transform(part.area.get_center() + Vector2(0, gap * half).rotated(0.0 if part.way == "ver" else -PI / 2), turn + (PI if half < 0 else 0.0) + (0.0 if part.way == "ver" else -PI / 2))
			front.draw_texture(picture_of("doorcenter"), Vector2(-4, -2))
	front.draw_set_transform(Vector2.ZERO)

func draw_grill(area: Rect2) -> void:
	var is_flat := area.size.x > area.size.y
	var length := maxf(area.size.x, area.size.y)
	front.draw_rect(area, Color(0.4, 0.4, 1, 0.15))
	for i in int(length / 16) + 1:
		var speed := 0.7 + fmod(i * 0.37, 0.6)
		var along := fposmod(i * 23.0 + Time.get_ticks_msec() / 1000.0 * 48 * speed, length + 64) - 64
		along = along if i % 2 == 0 else length - along - 64
		var from := clampf(along, 0, length)
		var to := clampf(along + 64, 0, length)
		if to > from:
			var side := float(i % 4)
			front.draw_set_transform(area.position + (Vector2(from, side) if is_flat else Vector2(side, from)))
			front.draw_texture_rect_region(picture_of("emanceparticle"), Rect2(0, 0, 1, to - from) if not is_flat else Rect2(0, 0, to - from, 1), Rect2(0, from - along, 1, to - from), Color.WHITE, is_flat)
	front.draw_set_transform(Vector2.ZERO)
	var ends := [area.get_center() - Vector2(length / 2, 0), area.get_center() + Vector2(length / 2, 0)] if is_flat else [area.get_center() - Vector2(0, length / 2), area.get_center() + Vector2(0, length / 2)]
	for i in 2:
		var way: Vector2 = ends[1 - i] - ends[i]
		draw_turned(front, "emanceside", ends[i] + way.normalized() * 2.5, way.angle())
