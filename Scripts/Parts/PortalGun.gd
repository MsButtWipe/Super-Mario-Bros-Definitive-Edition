extends Node2D
## A portal gun in the style of the fan game Mari0. Each player has two portals of their own: whatever goes into one
## comes out of the other just as fast, and that includes enemies, shells and items.
## The mouse, the right stick or the direction being held aims, and a tap on the screen opens a portal right there.

const PORTAL := preload("res://Assets/Sprites/Mari0/portal.png")
const GLOW := preload("res://Assets/Sprites/Mari0/portalglow.png")
const COLOURS := [
	[Color("3cbcfc"), Color("fca044")],
	[Color("58d854"), Color("f878f8")],
	[Color("f8d878"), Color("a4e4fc")],
	[Color("f83800"), Color("fcfcfc")],
	[Color("a83ce0"), Color("ffe060")],
	[Color("00a8a8"), Color("ff8890")],
	[Color("ff70b8"), Color("a0ff70")],
	[Color("909090"), Color("ffc8a0")],
]
## Half the length of a portal, which is two blocks long.
const HALF := 16.0
const RANGE := 480.0
## The ground and blocks.
const SOLID := 2 | 4
## Items, enemies and objects. The players are on no layer at all.
const TRAVELLERS := 8 | 16 | 32
## Anything slower than this would fall right back in.
const LEAST_SPEED := 170.0
const LEAST_WALK := 40.0
const MOST_SPEED := 420.0
const MOST_FLING := 720.0
## In the levels of mari0 falling never stops getting faster.
const MOST_IN_CHAMBER := 1600.0
const SHOT_TIME := 0.12
const AIM_TIME := 2.0
const STICK := 0.4
const STEPS := [0, -4, 4, -8, 8, -12, 12, -16, 16]

@onready var player: Player = get_parent()
## Each {at, normal}, or empty. The first is blue and the second is orange, for the first player.
var portals: Array[Dictionary] = [{}, {}]
## Who just came out, until they are away from both portals.
var arrived := {}
var next := 0
var shot := {}
var aim := Vector2.RIGHT
var aim_time := 0.0
## The mouse only aims after it was moved, for whoever plays with just the keys.
var mouse_time := 0.0
var last_mouse := Vector2.INF
## Where the player was highest since they last stood on something.
var highest := Vector2.ZERO

func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_index = 20
	process_physics_priority = -10
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func colour(index: int) -> Color:
	return COLOURS[player.player_id % COLOURS.size()][index]

func middle() -> Vector2:
	return player.global_position - Vector2(0, player.physics_params("COLLISION_SIZE")[1] * (0.35 if player.crouching else 0.6) * player.gravity_vector.y)

func can_shoot() -> bool:
	return player.state_machine.state.name in ["Normal", "GroundPound"] and not player.is_dead and not Global.transitioning_scene

# --- Aiming ---

func _process(delta: float) -> void:
	aim_time -= delta
	mouse_time -= delta
	if not shot.is_empty():
		shot.time -= delta
		if shot.time <= 0:
			shot = {}
	if player.player_id == LocalMultiplayer.active_player() and MousePlay.mouse != last_mouse:
		if last_mouse != Vector2.INF and Settings.file.mouse.play == 1:
			mouse_time = AIM_TIME * 2
		last_mouse = MousePlay.mouse
	queue_redraw()

func joypad() -> int:
	if not LocalMultiplayer.together():
		return 0
	var held: String = LocalMultiplayer.devices[player.player_id]
	return int(held.trim_prefix("pad")) if held.begins_with("pad") else -1

func update_aim() -> void:
	var stick := Vector2.ZERO
	var pad := joypad()
	if pad >= 0:
		stick = Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	if stick.length() > STICK:
		aim = in_level(stick).normalized()
		aim_time = AIM_TIME
		mouse_time = 0.0
	elif mouse_time > 0 and not MousePlay.steering or (MousePlay.steering and player.player_id == LocalMultiplayer.active_player()):
		aim_at(MousePlay.mouse)
	elif aim_time <= 0:
		aim = held_direction()

## In a mirrored or upside-down level, right is still right on the screen.
func in_level(way: Vector2) -> Vector2:
	return Vector2(-way.x if Modifiers.mirrored() else way.x, -way.y if Modifiers.upside_down() else way.y)

func aim_at(place: Vector2) -> void:
	var from := Modifiers.seen_at(LocalMultiplayer.seen_at(player)) + in_level(middle() - player.global_position)
	if place.distance_to(from) > 2:
		aim = in_level(place - from).normalized()

func held_direction() -> Vector2:
	var way := Vector2(player.input_direction, 0)
	if Global.player_action_pressed("move_up", player.player_id):
		way.y -= 1
	if Global.player_action_pressed("move_down", player.player_id):
		way.y += 1
	return Vector2(player.direction, 0) if way == Vector2.ZERO else way.normalized()

# --- Shooting ---

func shoot_at(index: int, place: Vector2) -> void:
	aim_at(place)
	aim_time = AIM_TIME
	shoot(index)

## One portal after the other, for whoever has only one button. Without a place, where the player looks.
func shoot_next(place := Vector2.INF) -> void:
	if place == Vector2.INF:
		aim = held_direction()
	else:
		aim_at(place)
	aim_time = AIM_TIME
	shoot(next)

func shoot(index: int) -> void:
	if not can_shoot():
		return
	next = 1 - index
	# In mari0 it is part of the game.
	if not Global.portal_game:
		Modifiers.used = true
	var from := middle()
	var ray := PhysicsRayQueryParameters2D.create(from, from + aim * RANGE, SOLID, [player.get_rid()])
	if Global.portal_chamber > 0:
		ray.to = from + aim * 4000
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	shot = {"index": index, "from": from, "to": ray.to if hit.is_empty() else hit.position, "time": SHOT_TIME}
	var portal := {} if hit.is_empty() else fit(hit.position, hit.normal, portals[1 - index], portals[index])
	if is_instance_valid(Global.current_level) and Global.current_level.has_method("stop_shot"):
		var stopped: Vector2 = Global.current_level.stop_shot(from, shot.to)
		if stopped != Vector2.INF:
			shot.to = stopped
			portal = {}
	if portal.is_empty():
		AudioManager.play_sfx("bump", player.global_position)
		return
	portals[index] = portal
	AudioManager.play_sfx("fireball", player.global_position)

func forget_portals() -> void:
	if not portals[0].is_empty() or not portals[1].is_empty():
		portals.assign([{}, {}])
		AudioManager.play_sfx("magic", player.global_position)

## The nearest place on that side of the wall where a whole portal has room, or {}.
func fit(at: Vector2, normal: Vector2, other: Dictionary, old := {}) -> Dictionary:
	var side := normal.round()
	if side.length() != 1 or side.dot(normal) < 0.99:
		return {}
	if Global.portal_chamber > 0:
		return Global.current_level.fit_portal(at, side, old)
	var along := Vector2(absf(side.y), absf(side.x))
	# Walls lie on whole pixels, and portals on half blocks.
	at = (at * (Vector2.ONE - along)).round() + (at * along / 8).round() * 8
	for step in STEPS:
		var place: Vector2 = at + along * step
		if not other.is_empty() and other.normal == side and absf((other.at - place).dot(side)) < 8 and absf((other.at - place).dot(along)) < HALF * 2:
			continue
		if has_room(place, side):
			return {"at": place, "normal": side}
	return {}

func has_room(at: Vector2, normal: Vector2) -> bool:
	if Global.portal_chamber > 0:
		return Global.current_level.holds_portal({"at": at, "normal": normal})
	var along := Vector2(absf(normal.y), absf(normal.x))
	for step in range(-14, 15, 4):
		if not is_wall(at + along * step - normal * 4) or is_wall(at + along * step + normal * 4, true):
			return false
	return true

## Lifts and other things that move are no place for a portal.
func is_wall(point: Vector2, any := false) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = SOLID
	return get_world_2d().direct_space_state.intersect_point(query).any(func(hit):
		if hit.collider.is_in_group("NoPortals"):
			return any
		return hit.collider is TileMapLayer or hit.collider is Block or (hit.collider is StaticBody2D and not hit.collider is AnimatableBody2D))

# --- Going through ---

func _physics_process(delta: float) -> void:
	update_aim()
	if player.is_actually_on_floor() or not can_travel(player) or (player.global_position - highest).dot(player.gravity_vector) < 0:
		highest = player.global_position
	if can_shoot() and not SpeedrunHandler.simulating_inputs:
		for index in 2:
			if Global.player_action_just_pressed(["portal_blue", "portal_orange"][index], player.player_id):
				shoot(index)
	for index in 2:
		# The blocks behind it may be gone.
		if not portals[index].is_empty() and not has_room(portals[index].at, portals[index].normal):
			portals[index] = {}
	if portals[0].is_empty() or portals[1].is_empty():
		arrived.clear()
		return
	var near := {}
	for index in 2:
		for body in bodies_at(portals[index]):
			near[body] = true
			if not arrived.has(body) and goes_in(body, portals[index], delta):
				go_through(body, portals[index], portals[1 - index])
				near[body] = true
	for body in arrived.keys():
		if not near.has(body):
			arrived.erase(body)

func bodies_at(portal: Dictionary) -> Array:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(28, 28)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0, portal.at + portal.normal * 14)
	query.collision_mask = TRAVELLERS
	var found := []
	for traveller in get_tree().get_nodes_in_group("Players"):
		if traveller is Player and can_travel(traveller) and traveller.global_position.distance_to(portal.at) < 40:
			found.append(traveller)
	for hit in get_world_2d().direct_space_state.intersect_shape(query):
		var body: Object = hit.collider
		if body is CharacterBody2D and not body in found and can_travel(body):
			found.append(body)
	return found

func can_travel(body: CharacterBody2D) -> bool:
	if body is Player:
		return body.state_machine.state.name in ["Normal", "GroundPound"] and not body.is_dead
	return body.is_physics_processing()

## What a body takes up, from its place.
func size_of(body: CharacterBody2D) -> Rect2:
	if body is Player:
		# Its other shapes are only for climbing steps.
		# Mods may write it as either a list or a Vector2.
		var size = body.physics_params("CROUCH_COLLISION_SIZE" if body.crouching else "COLLISION_SIZE")
		return Rect2(-size[0] / 2.0, -size[1] if body.gravity_vector.y > 0 else 0.0, size[0], size[1])
	var found := Rect2()
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		for i in body.shape_owner_get_shape_count(owner_id):
			var area: Rect2 = body.shape_owner_get_transform(owner_id) * body.shape_owner_get_shape(owner_id, i).get_rect()
			found = area if found.size == Vector2.ZERO else found.merge(area)
	return found

func goes_in(body: CharacterBody2D, portal: Dictionary, delta: float) -> bool:
	var area := size_of(body)
	if area.size == Vector2.ZERO:
		return false
	area.position += body.global_position
	var normal: Vector2 = portal.normal
	var along := Vector2(absf(normal.y), absf(normal.x))
	if absf((area.get_center() - portal.at).dot(along)) > maxf(HALF - (area.size * along).length() / 2, 0) + 4:
		return false
	var gap: float = (area.get_center() - portal.at).dot(normal) - absf((area.size * normal).x + (area.size * normal).y) / 2
	var speed := -body.velocity.dot(normal)
	if gap < -8 or gap > maxf(speed, 0) * delta + 1.5:
		return false
	if speed > 5:
		return true
	# Whoever stands on it falls in, and whoever pushes against it walks in.
	var down: Vector2 = body.gravity_vector if body is Player else Vector2.DOWN
	return normal == -down or (body is Player and normal.x != 0 and body.input_direction == -int(normal.x))

## The walls at the edges of the screen don't count, because the camera comes along.
func is_free(body: CharacterBody2D, place: Transform2D) -> bool:
	var walls := []
	if body is Player:
		walls = get_tree().get_nodes_in_group("Players").map(func(other): return other.get_node_or_null("CameraCenterJoint/RightWall")) \
			+ get_tree().get_nodes_in_group("Players").map(func(other): return other.get_node_or_null("CameraCenterJoint/LeftWall"))
		walls = walls.filter(func(wall): return wall != null)
	for wall in walls:
		body.add_collision_exception_with(wall)
	var blocked := body.test_move(place, Vector2.ZERO)
	for wall in walls:
		body.remove_collision_exception_with(wall)
	return not blocked

func go_through(body: CharacterBody2D, from: Dictionary, to: Dictionary) -> void:
	var area := size_of(body)
	var normal: Vector2 = to.normal
	var speed := maxf(-body.velocity.dot(from.normal), 0)
	if body is Player and body.state_machine.state.name == "GroundPound":
		body.state_machine.transition_to("Normal")
	# On the other side it starts just outside of the wall. Out of a wall, its feet are where the portal ends.
	var at: Vector2 = to.at + normal * 0.6
	if normal.x != 0:
		at.x -= area.end.x if normal.x < 0 else area.position.x
		at.y += HALF - 0.1 - area.end.y
	else:
		at.x -= area.get_center().x
		at.y -= area.end.y if normal.y < 0 else area.position.y
	var place := body.global_transform
	place.origin = at
	if not is_free(body, place):
		return
	var most := MOST_SPEED
	if body is Player and Global.portal_chamber == 0 and from.normal == -body.gravity_vector and body.has_node("PortalGun"):
		# Falling only gets so fast, but the height still counts.
		var fallen: float = (body.global_position - body.get_node("PortalGun").highest).dot(body.gravity_vector)
		speed = maxf(speed, sqrt(2 * maxf(fallen, 0) * body.calculate_speed_param("FALL_GRAVITY") * Modifiers.gravity() * Engine.physics_ticks_per_second))
		if normal == from.normal:
			most = MOST_FLING
	if Global.portal_chamber > 0:
		most = MOST_IN_CHAMBER
	speed = minf(maxf(speed, LEAST_WALK if normal.x != 0 else LEAST_SPEED if normal.y < 0 else 0.0), most)
	var along_wall: bool = from.normal.x != 0 and normal.x != 0
	body.velocity = normal * speed + (Vector2(0, body.velocity.y) if along_wall else Vector2(body.velocity.x, 0) if from.normal.y != 0 and normal.y != 0 else Vector2.ZERO)
	body.global_position = at
	if body is Player and body.has_node("PortalGun"):
		body.get_node("PortalGun").highest = at
	body.reset_physics_interpolation()
	arrived[body] = true
	if normal.x != 0 and "direction" in body:
		body.direction = int(normal.x)
	if not body is Player:
		return
	AudioManager.play_sfx("magic", at)
	# As much speed going up as there was going down brings the player back to the same height.
	body.velocity_x_jump_stored = body.velocity.x
	body.has_jumped = true
	body.jump_cancelled = true
	body.gravity = body.calculate_speed_param("FALL_GRAVITY")
	var camera := get_viewport().get_camera_2d()
	if camera != null and not Rect2(camera.get_screen_center_position() - get_viewport_rect().size / 2, get_viewport_rect().size).has_point(at):
		body.recenter_camera()

# --- The picture ---

func _draw() -> void:
	for index in 2:
		if not portals[index].is_empty():
			draw_portal(portals[index], colour(index))
	if not can_shoot():
		return
	var from := middle()
	if not shot.is_empty():
		draw_dots(from if shot.from.distance_to(from) < 32 else shot.from, shot.to, 4.0, colour(shot.index))
	elif aim_time > 0 or mouse_time > 0 or MousePlay.steering:
		draw_dots(from + aim * 14, from + aim * 62, 8.0, Color(1, 1, 1, 0.7))
	# The gun
	for step in 5:
		var at := (from + aim * (4 + step * 2)).round()
		draw_rect(Rect2(at - Vector2.ONE * (2 if step < 3 else 1), Vector2.ONE * (4 if step < 3 else 2)), Color("fcfcfc") if step < 4 else colour(next))

func draw_dots(from: Vector2, to: Vector2, gap: float, dot_colour: Color) -> void:
	for step in int(from.distance_to(to) / gap) + 1:
		draw_rect(Rect2((from.move_toward(to, step * gap)).round() - Vector2.ONE, Vector2(2, 2)), dot_colour)

## The portal of mari0, on the wall and with a glow while both are open.
func draw_portal(portal: Dictionary, light: Color) -> void:
	var step := (Time.get_ticks_msec() / 80) % 6 + 1
	draw_set_transform(portal.at, portal.normal.angle() + PI / 2)
	if not portals[0].is_empty() and not portals[1].is_empty():
		draw_texture_rect(GLOW, Rect2(-16, -15, 32, 16), false, Color(1, 1, 1, (80 - absi(step - 3) * 10) / 255.0))
	draw_texture_rect_region(PORTAL, Rect2(-16, -3, 32, 4), Rect2(0, step * 4, 32, 4), light)
	draw_set_transform(Vector2.ZERO)
