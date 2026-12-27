extends Node2D
## What happens in a pair of open portals, by the rules of mari0 by Maurice Guégan (Stabyourself), MIT License:
## the wall behind them opens, whatever moves in is taken to the other side as soon as its middle is through,
## keeps all of its speed, turned the way the portals face, and is seen in both portals until then.
## The original takes the blocks out of the level. Here everyone who gets close touches a copy of the walls
## with holes in it instead, so nothing else in the level has to know.

## Who is in a portal only touches these walls.
const WALLS := 1 << 16
## The ground and blocks.
const SOLID := 2 | 4
## Items, enemies and objects. The players are on no layer at all.
const TRAVELLERS := 8 | 16 | 32
const CELL := 16.0
## Half the length of a portal, which is two blocks long.
const HALF := 16.0
## The copied walls are made of quarters of blocks.
const PIECE := 8.0
const SIDEWAYS := 9
const BEHIND := 5
const BEFORE := 7
const COPY_EVERY := 8
const TURN_SPEED := 15.0
const LEAST_BOUNCE := 2.0 * CELL

var gun: Node2D
var player: Player
var walls := StaticBody2D.new()
## Who is in or close to a portal: {index, taken}, where taken are the layers it doesn't touch meanwhile.
var guests := {}
## Who still turns upright after going through: how far.
var turning := {}
## The pictures of a body that is partly somewhere else.
var twins := {}
var covered := {}
## Where they were a step ago, as the pictures move smoothly in between.
var was := {}
var copied := 0
var copied_pair := []
var copy := []

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("PortalDoorways")
	walls.collision_layer = WALLS
	walls.collision_mask = 0
	add_child(walls)

func _exit_tree() -> void:
	for body in guests.keys():
		let_go(body)
	for body in covered.keys():
		show_whole(body)

func is_open() -> bool:
	return not gun.portals[0].is_empty() and not gun.portals[1].is_empty()

# --- The walls ---

## The two blocks behind a portal.
static func hole(portal: Dictionary) -> Rect2:
	var normal: Vector2 = portal.normal
	var along := Vector2(absf(normal.y), absf(normal.x))
	return Rect2(portal.at - along * HALF, Vector2.ZERO).expand(portal.at + along * HALF).expand(portal.at + along * HALF - normal * CELL)

## Every hole that is open now, of all players.
func open_holes() -> Array:
	var found := []
	# Also those of someone who isn't there at the moment.
	for way in get_tree().get_nodes_in_group("PortalDoorways"):
		if way.is_open():
			for portal: Dictionary in way.gun.portals:
				found.append(hole(portal))
	return found

## 0 for nothing, 1 for a wall and 2 for something that is only solid from above.
func wall_at(point: Vector2) -> int:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = SOLID
	var found := 0
	for hit in get_world_2d().direct_space_state.intersect_point(query):
		var body: Object = hit.collider
		if body is TileMapLayer:
			var tile: TileData = body.get_cell_tile_data(body.get_coords_for_body_rid(hit.rid))
			if tile != null and tile.get_collision_polygons_count(0) > 0 and tile.is_collision_polygon_one_way(0, 0):
				found = maxi(found, 2)
				continue
			return 1
		if body is Block or (body is StaticBody2D and not body is AnimatableBody2D):
			return 1
	return found

func copy_walls() -> void:
	copied = COPY_EVERY
	copied_pair = gun.portals.duplicate()
	var wanted := []
	var holes := open_holes()
	for portal: Dictionary in gun.portals:
		var normal: Vector2 = portal.normal
		var along := Vector2(absf(normal.y), absf(normal.x))
		for row in range(-BEHIND, BEFORE):
			var start := -SIDEWAYS
			var kind := 0
			for step in range(-SIDEWAYS, SIDEWAYS + 1):
				var now := 0
				if step < SIDEWAYS:
					var middle: Vector2 = portal.at + along * (step + 0.5) * PIECE + normal * (row + 0.5) * PIECE
					if not holes.any(func(area: Rect2): return area.has_point(middle)):
						now = wall_at(middle)
				if now != kind:
					if kind != 0:
						var from: Vector2 = portal.at + along * start * PIECE + normal * row * PIECE
						wanted.append([Rect2(from, Vector2.ZERO).expand(from + along * (step - start) * PIECE + normal * PIECE), kind == 2])
					start = step
					kind = now
		# Nobody gets out sideways, even where there is nothing beside the two blocks.
		for side: float in [-1.0, 1.0]:
			var edge: Vector2 = portal.at + along * HALF * side
			wanted.append([Rect2(edge, Vector2.ZERO).expand(edge + along * 2 * side - normal * CELL), false])
	if wanted == copy:
		return
	copy = wanted
	for shape in walls.get_children():
		shape.free()
	for wall: Array in copy:
		add_wall(wall[0], wall[1])

func add_wall(area: Rect2, from_above: bool) -> void:
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = area.size
	shape.position = area.get_center()
	shape.one_way_collision = from_above
	walls.add_child(shape)

# --- Who is there ---

func can_travel(body: Node) -> bool:
	if not body.is_inside_tree():
		return false
	if body is Player:
		return body.state_machine.state.name in ["Normal", "GroundPound", "Dive", "WallSlide"] and not body.is_dead
	# Most enemies are moved by a part of theirs, so only whether they are active counts.
	return body.can_process()

## What a body takes up, in the level.
func box_of(body: CharacterBody2D) -> Rect2:
	if body is Player:
		# Its other shapes are only for climbing steps.
		# Mods may write it as either a list or a Vector2.
		var size = body.physics_params("CROUCH_COLLISION_SIZE" if body.crouching else "COLLISION_SIZE")
		return Rect2(body.global_position + Vector2(-size[0] / 2.0, -size[1] if body.gravity_vector.y > 0 else 0.0), Vector2(size[0], size[1]))
	var found := Rect2()
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		for i in body.shape_owner_get_shape_count(owner_id):
			var area: Rect2 = body.shape_owner_get_transform(owner_id) * body.shape_owner_get_shape(owner_id, i).get_rect()
			found = area if found.size == Vector2.ZERO else found.merge(area)
	return Rect2(body.global_position + found.position, found.size)

## How far the front of a body is from the wall. Below 0 it is inside.
func gap_of(box: Rect2, portal: Dictionary) -> float:
	return (box.get_center() - portal.at).dot(portal.normal) - absf(box.size.dot(portal.normal)) / 2

func is_beside(box: Rect2, portal: Dictionary) -> bool:
	return absf(box.get_center().dot(tangent(portal)) - portal.at.dot(tangent(portal))) < HALF + box.size.dot(tangent(portal)) / 2

static func tangent(portal: Dictionary) -> Vector2:
	return Vector2(absf(portal.normal.y), absf(portal.normal.x))

func candidates(portal: Dictionary, delta: float) -> Array:
	var found := []
	for guy in get_tree().get_nodes_in_group("Players"):
		if guy is Player and can_travel(guy) and guy.global_position.distance_to(portal.at) < 64 + guy.velocity.length() * delta:
			found.append(guy)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(48, 48)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0, portal.at + portal.normal * 12)
	query.collision_mask = TRAVELLERS
	for hit in get_world_2d().direct_space_state.intersect_shape(query):
		var body: Object = hit.collider
		if body is CharacterBody2D and not body in found and can_travel(body):
			found.append(body)
	return found

## From now on this body touches the walls with the holes.
func take_in(body: CharacterBody2D, index: int) -> void:
	if guests.has(body):
		guests[body].index = index
		return
	# Someone else's portal has it.
	if body.collision_mask & WALLS:
		return
	guests[body] = {"index": index, "taken": body.collision_mask & SOLID}
	body.collision_mask = (body.collision_mask & ~SOLID) | WALLS

## Whoever dies in a portal no longer belongs to it, and touches the same things as before.
func lose(body: Node2D) -> void:
	if guests.has(body):
		let_go(body)
	turning.erase(body)

func let_go(body: Variant) -> void:
	if is_instance_valid(body):
		body.collision_mask = (body.collision_mask & ~WALLS) | guests[body].taken
	guests.erase(body)

## Before a portal closes or moves, whoever is in it is pushed out.
func clear_out(index: int) -> void:
	if not is_open():
		return
	for body in guests.keys():
		if is_instance_valid(body) and guests[body].index == index:
			var gap := gap_of(box_of(body), gun.portals[index])
			if gap < 0:
				body.global_position += gun.portals[index].normal * (0.1 - gap)
				body.reset_physics_interpolation()
			let_go(body)

# --- Going through ---

func update(delta: float) -> void:
	was.clear()
	was[player] = player.global_position
	for body in guests.keys() + turning.keys():
		if is_instance_valid(body):
			was[body] = body.global_position
	if not is_open():
		for body in guests.keys():
			let_go(body)
		return
	copied -= 1
	if copied_pair != gun.portals or (copied <= 0 and not guests.is_empty()):
		copy_walls()
	for body in guests.keys():
		if not is_instance_valid(body):
			guests.erase(body)
			continue
		var box := box_of(body)
		var portal: Dictionary = gun.portals[guests[body].index]
		if not can_travel(body) or not is_beside(box, portal) or gap_of(box, portal) > maxf(-body.velocity.dot(portal.normal), 0) * delta * 1.5 + 4:
			let_go(body)
	for index in 2:
		var portal: Dictionary = gun.portals[index]
		for body: CharacterBody2D in candidates(portal, delta):
			if guests.has(body) and guests[body].index != index and gap_of(box_of(body), gun.portals[guests[body].index]) < 0:
				continue
			var box := box_of(body)
			if box.size == Vector2.ZERO or not is_beside(box, portal):
				continue
			var gap := gap_of(box, portal)
			var speed: float = -body.velocity.dot(portal.normal)
			if gap < -CELL * 1.5 or gap > maxf(speed, 0) * delta * 1.5 + 3:
				continue
			take_in(body, index)
			if not guests.has(body):
				continue
			var middle: float = (box.get_center() - portal.at).dot(portal.normal)
			if speed > 0 and middle <= speed * delta and fits_in(box, portal):
				go_through(body, index)

## Its upper or left end has to be in the opening.
func fits_in(box: Rect2, portal: Dictionary) -> bool:
	var way := tangent(portal)
	var start: float = box.position.dot(way) - portal.at.dot(way)
	return start > -HALF - 1 and start < HALF and start + box.size.dot(way) < HALF + 5

## Where the middle of a body comes out, how its speed turns and how far it turns itself.
static func other_side(middle: Vector2, size: Vector2, from: Dictionary, to: Dictionary) -> Dictionary:
	var way_in := tangent(from)
	var way_out := tangent(to)
	var beyond: float = -(middle - from.at).dot(from.normal)
	var beside: float = (middle - from.at).dot(way_in)
	var turn: float = (-from.normal).angle_to(to.normal)
	var is_back: bool = from.normal == to.normal
	var room_in := maxf(HALF - size.dot(way_in) / 2, 0)
	var room_out := maxf(HALF - size.dot(way_out) / 2 - 0.1, 0)
	if way_in != way_out:
		var side := signf(way_in.rotated(turn).dot(way_out))
		beside = 0.0 if room_in == 0 else side * beside / room_in * room_out
	return {"at": to.at + to.normal * beyond + way_out * clampf(beside, -room_out, room_out),
		"turn": (-PI if from.normal.y != 0 else 0.0) if is_back else 0.0 if from.normal == -to.normal else turn,
		"flips": is_back and from.normal.x != 0}

static func turned_speed(speed: Vector2, from: Dictionary, to: Dictionary) -> Vector2:
	if from.normal == -to.normal:
		return speed
	if from.normal == to.normal:
		return speed - 2 * speed.dot(from.normal) * from.normal
	var normal: Vector2 = -from.normal
	return speed.rotated(normal.angle_to(to.normal))

func gravity_of(body: CharacterBody2D) -> float:
	if body is Player:
		return body.calculate_speed_param("FALL_GRAVITY") * Modifiers.gravity() * Engine.physics_ticks_per_second
	return Global.entity_gravity * Engine.physics_ticks_per_second

func go_through(body: CharacterBody2D, index: int) -> void:
	var from: Dictionary = gun.portals[index]
	var to: Dictionary = gun.portals[1 - index]
	var box := box_of(body)
	var goal := other_side(box.get_center(), box.size, from, to)
	var speed := turned_speed(body.velocity, from, to)
	var down: Vector2 = body.gravity_vector if body is Player else Vector2.DOWN
	if to.normal == -down and from.normal != down:
		# Slower than this it would only fall back in.
		speed += to.normal * maxf(sqrt(2 * gravity_of(body) * box.size.y) - speed.dot(to.normal), 0)
	if body is Player and body.state_machine.state.name in ["GroundPound", "Dive", "WallSlide"]:
		body.state_machine.transition_to("Normal")
	var place := body.global_transform
	place.origin += goal.at - box.get_center()
	if is_free(body, place):
		body.velocity = speed
		body.global_position = place.origin
		body.reset_physics_interpolation()
		was[body] = body.global_position
		guests[body].index = 1 - index
		if goal.turn != 0:
			turning[body] = wrapf(turning.get(body, 0.0) + goal.turn, -PI - 0.01, PI)
		if "direction" in body:
			if goal.flips:
				body.direction = -body.direction
			elif to.normal.x != 0 and from.normal.x == 0:
				body.direction = int(to.normal.x)
		if body is Player:
			AudioManager.play_sfx("magic", body.global_position)
			show_player(body)
	elif from.normal.y != 0:
		body.velocity.y *= -0.95
		if absf(body.velocity.y) < LEAST_BOUNCE:
			body.velocity.y = LEAST_BOUNCE * from.normal.y
	else:
		body.velocity.x = -body.velocity.x
	if body is Player and from.normal != -to.normal or (body is Player and from.normal.x != 0):
		body.velocity_x_jump_stored = body.velocity.x
		body.has_jumped = true
		body.jump_cancelled = true
		body.gravity = body.calculate_speed_param("FALL_GRAVITY")

func show_player(body: Player) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera != null and not Rect2(camera.get_screen_center_position() - get_viewport_rect().size / 2, get_viewport_rect().size).has_point(body.global_position):
		body.recenter_camera()

## The walls at the edges of the screen don't count, because the camera comes along.
func is_free(body: CharacterBody2D, place: Transform2D) -> bool:
	var edges := []
	if body is Player:
		for guy in get_tree().get_nodes_in_group("Players"):
			for edge in ["CameraCenterJoint/RightWall", "CameraCenterJoint/LeftWall"]:
				if guy.has_node(edge):
					edges.append(guy.get_node(edge))
	for edge in edges:
		body.add_collision_exception_with(edge)
	var blocked := body.test_move(place, Vector2.ZERO)
	for edge in edges:
		body.remove_collision_exception_with(edge)
	return not blocked

# --- What is seen ---

## How far the picture of a body is behind.
func lag_of(body: Node2D) -> Vector2:
	if not was.has(body):
		return Vector2.ZERO
	return (was[body] - body.global_position) * (1 - Engine.get_physics_interpolation_fraction())

func _process(delta: float) -> void:
	for body in turning.keys():
		if is_instance_valid(body):
			turning[body] = move_toward(turning[body], 0, TURN_SPEED * delta)
		if not is_instance_valid(body) or turning[body] == 0:
			turning.erase(body)
	var seen := {}
	if is_open():
		for body in guests.keys():
			if is_instance_valid(body) and body.is_inside_tree() and gap_of(box_of(body), gun.portals[guests[body].index]) < 0.5:
				seen[body] = true
	for body in turning:
		if body.is_inside_tree():
			seen[body] = true
	for body in covered.keys():
		if not seen.has(body):
			show_whole(body)
	for body in twins.keys():
		if not seen.has(body):
			twins[body].queue_free()
			twins.erase(body)
	for body in seen:
		show_parts(body)

func show_whole(body: Variant) -> void:
	if is_instance_valid(body):
		RenderingServer.canvas_item_set_clip(body.get_canvas_item(), false)
		RenderingServer.canvas_item_set_custom_rect(body.get_canvas_item(), false)
	covered.erase(body)

## Everything in front of a portal.
func front_of(portal: Dictionary) -> Rect2:
	var way := tangent(portal) * 256
	return Rect2(portal.at - way, Vector2.ZERO).expand(portal.at + way + portal.normal * 256)

func show_parts(body: CharacterBody2D) -> void:
	var box := box_of(body)
	var now := body.global_transform
	now.origin += lag_of(body)
	var middle: Vector2 = box.get_center() + lag_of(body)
	var angle: float = turning.get(body, 0.0)
	var upright := Transform2D(0, middle) * Transform2D(angle, Vector2.ZERO) * Transform2D(0, -middle)
	var is_in: bool = guests.has(body) and is_open()
	var area := Rect2(middle - Vector2.ONE * 256, Vector2.ONE * 512)
	var parts := []
	if is_in:
		var portal: Dictionary = gun.portals[guests[body].index]
		var other: Dictionary = gun.portals[1 - guests[body].index]
		area = front_of(portal)
		var goal := other_side(middle, box.size, portal, other)
		var there := Transform2D(goal.turn, goal.at) * Transform2D(Vector2(-1 if goal.flips else 1, 0), Vector2(0, 1), Vector2.ZERO) * Transform2D(0, -middle)
		parts.append([there * upright, front_of(other)])
	if angle != 0:
		parts.append([upright, area])
		area = Rect2(middle, Vector2.ZERO)
	covered[body] = true
	var item := body.get_canvas_item()
	RenderingServer.canvas_item_set_custom_rect(item, true, now.affine_inverse() * area)
	RenderingServer.canvas_item_set_clip(item, true)
	if not twins.has(body):
		var twin := Node2D.new()
		twin.z_as_relative = false
		add_child(twin)
		twins[body] = twin
	twins[body].z_index = body.z_index
	draw_twins(twins[body], body, parts)

## Copies of all pictures of a body, somewhere else and only as far as they are in front of the wall.
func draw_twins(twin: Node2D, body: Node2D, parts: Array) -> void:
	while twin.get_child_count() < 2:
		twin.add_child(Node2D.new())
	var pictures := body.find_children("*", "AnimatedSprite2D", true, false) + body.find_children("*", "Sprite2D", true, false)
	pictures = pictures.filter(func(picture): return picture.is_visible_in_tree() and not gun.is_ancestor_of(picture) and picture_of(picture) != null)
	for i in 2:
		var part: Node2D = twin.get_child(i)
		part.visible = i < parts.size()
		if not part.visible:
			continue
		RenderingServer.canvas_item_set_custom_rect(part.get_canvas_item(), true, parts[i][1])
		RenderingServer.canvas_item_set_clip(part.get_canvas_item(), true)
		while part.get_child_count() < pictures.size():
			part.add_child(Sprite2D.new())
		for number in part.get_child_count():
			var copy: Sprite2D = part.get_child(number)
			copy.visible = number < pictures.size()
			if not copy.visible:
				continue
			var picture: Node2D = pictures[number]
			copy.texture = picture_of(picture)
			for property in ["centered", "offset", "flip_h", "flip_v", "material", "self_modulate", "use_parent_material"]:
				copy.set(property, picture.get(property))
			if picture is Sprite2D:
				for property in ["hframes", "vframes", "frame", "region_enabled", "region_rect"]:
					copy.set(property, picture.get(property))
			else:
				copy.hframes = 1
				copy.vframes = 1
				copy.region_enabled = false
			copy.modulate = tint_of(picture, body)
			copy.global_transform = parts[i][0] * Transform2D(0, lag_of(body)) * picture.global_transform

func picture_of(picture: Node2D) -> Texture2D:
	if picture is AnimatedSprite2D:
		var frames: SpriteFrames = picture.sprite_frames
		if frames == null or not frames.has_animation(picture.animation) or picture.frame >= frames.get_frame_count(picture.animation):
			return null
		return frames.get_frame_texture(picture.animation, picture.frame)
	return picture.texture

func tint_of(picture: CanvasItem, body: Node) -> Color:
	var colour := Color.WHITE
	var node: Node = picture
	while node is CanvasItem:
		colour *= node.modulate
		if node == body:
			break
		node = node.get_parent()
	return colour
