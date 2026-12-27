extends Node2D
## The portal gun of mari0 by Maurice Guégan (Stabyourself), with the same rules: https://github.com/Stabyourself/mari0,
## MIT License. Each player has two portals of their own, and PortalDoorway takes whatever goes into one to the other.
## The mouse aims while anything else moves the player, and so does the right stick of a controller or on the screen.

const PortalDoorway := preload("res://Scripts/Parts/PortalDoorway.gd")
const PORTAL := preload("res://Assets/Sprites/Mari0/portal.png")
const GLOW := preload("res://Assets/Sprites/Mari0/portalglow.png")
const CROSSHAIR := preload("res://Assets/Sprites/Mari0/portalcrosshair.png")
const DOT := preload("res://Assets/Sprites/Mari0/portaldot.png")
const SHOT := preload("res://Assets/Sprites/Mari0/portalprojectile.png")
const SPARK := preload("res://Assets/Sprites/Mari0/portalprojectileparticle.png")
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
const RANGE := 4000.0
## The ground and blocks.
const SOLID := 2 | 4
## Between two shots.
const DELAY := 0.2
const SHOT_SPEED := 1600.0
## The trail of a shot: a spark this often, for as long as it takes to fade.
const SPARK_TIME := 0.002
const SPARK_FADE := 300.0 / 255.0
const SPARK_ALPHA := 0.6
const WAVE := 100.0
const WAVE_SIZE := 0.3 * 16
const DOTS_TIME := 0.8
const DOTS_DISTANCE := 1.2 * 16
const DOTS_INNER := 10.0
const DOTS_OUTER := 70.0
const STICK := 0.5
## What aims: the direction being held, until the mouse or a stick is used.
enum Aim { HELD, MOUSE, STICK }

@onready var player: Player = get_parent()
## Each {at, normal}, or empty. The first is blue and the second is orange, for the first player.
var portals: Array[Dictionary] = [{}, {}]
var doorway: Node2D = PortalDoorway.new()
var next := 0
## On their way: {index, from, to, time, portal, wave}.
var shots := []
var wait := 0.0
var aim := Vector2.RIGHT
## Whoever aimed with something goes on with it in the next level.
static var last_aims := {}
var aims_with := Aim.HELD:
	set(value):
		aims_with = value
		last_aims[player.player_id] = value
var last_mouse := Vector2.INF
## Where the dots end: {to, portal}.
var target := {}

func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_index = 20
	process_physics_priority = -10
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	aims_with = last_aims.get(player.player_id, Aim.HELD)
	if player.direction != 0:
		aim = Vector2(player.direction, 0)
	doorway.gun = self
	doorway.player = player
	add_child(doorway)

func colour(index: int) -> Color:
	return COLOURS[player.player_id % COLOURS.size()][index]

## Where shots start, 6 pixels from the top left corner in the original.
func middle() -> Vector2:
	# Mods may write it as either a list or a Vector2.
	var size = player.physics_params("CROUCH_COLLISION_SIZE" if player.crouching else "COLLISION_SIZE")
	return player.global_position - Vector2(0, maxf(size[1] - 6, 4) * player.gravity_vector.y)

func can_shoot() -> bool:
	return player.state_machine.state.name in ["Normal", "GroundPound", "Dive", "WallSlide"] and not player.is_dead and not Global.transitioning_scene

## Nobody shoots with a cube in their hands.
func has_cube() -> bool:
	return get_tree().get_nodes_in_group("PortalCubes").any(func(cube): return cube.held_by == player)

# --- Aiming ---

func _process(_delta: float) -> void:
	var mouse := MousePlay.mouse
	if uses_mouse() and mouse != last_mouse:
		if last_mouse != Vector2.INF:
			aims_with = Aim.MOUSE
		last_mouse = mouse
	queue_redraw()

## The mouse belongs to whoever plays with the keyboard, or to the only one here.
func uses_mouse() -> bool:
	return player.player_id == LocalMultiplayer.active_player() and (not LocalMultiplayer.together() or device().begins_with("keys"))

## While players come and go, there can be more of them than devices.
func device() -> String:
	return LocalMultiplayer.devices[player.player_id] if player.player_id < LocalMultiplayer.devices.size() else ""

func joypads() -> Array:
	if not LocalMultiplayer.together():
		return Input.get_connected_joypads()
	var held := device()
	return [int(held.trim_prefix("pad"))] if held.begins_with("pad") else []

func read_stick() -> Vector2:
	var stick := Vector2.ZERO
	if player.player_id == LocalMultiplayer.active_player():
		stick = TouchControls.aim_stick()
	for pad: int in joypads():
		var way := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if way.length() > stick.length():
			stick = way
	return stick

func update_aim() -> void:
	var stick := read_stick()
	if absf(stick.x) > STICK or absf(stick.y) > STICK:
		aim = in_level(stick).normalized()
		aims_with = Aim.STICK
	elif aims_with == Aim.MOUSE:
		aim_at(MousePlay.mouse)
	elif aims_with == Aim.HELD:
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
	aims_with = Aim.MOUSE
	aim_at(place)
	shoot(index)

## One portal after the other, for whoever has only one button. Without a place, where the player already aims.
func shoot_next(place := Vector2.INF) -> void:
	if place != Vector2.INF:
		aim_at(place)
		if not MousePlay.steering:
			aims_with = Aim.STICK
	shoot(next)

## Where a shot would end now, and which portal would open there.
func trace(index: int) -> Dictionary:
	var from := middle()
	var ray := PhysicsRayQueryParameters2D.create(from, from + aim * RANGE, SOLID, [player.get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	var to: Vector2 = ray.to if hit.is_empty() else hit.position
	var portal := {} if hit.is_empty() else fit(hit.position, hit.normal, portals[index])
	var has_hit := not hit.is_empty()
	if is_instance_valid(Global.current_level) and Global.current_level.has_method("stop_shot"):
		var stopped: Vector2 = Global.current_level.stop_shot(from, to)
		if stopped != Vector2.INF:
			to = stopped
			portal = {}
			has_hit = false
	return {"from": from, "to": to, "portal": portal, "side": hit.normal if has_hit else Vector2.ZERO}

func shoot(index: int) -> void:
	if not can_shoot() or wait > 0 or has_cube():
		return
	wait = DELAY
	next = 1 - index
	# In mari0 it is part of the game.
	if not Global.portal_game:
		Modifiers.used = true
	var shot := trace(index)
	shot.index = index
	shot.time = 0.0
	shot.wave = randf_range(0, 31)
	shot.length = shot.from.distance_to(shot.to) / SHOT_SPEED
	shot.is_there = false
	shots.append(shot)
	AudioManager.play_sfx("fireball", player.global_position)

func open_portal(shot: Dictionary) -> void:
	# Something may have changed since the shot started.
	var portal: Dictionary = shot.portal
	if not portal.is_empty():
		portal = fit(shot.to, shot.side, portals[shot.index])
	if portal.is_empty():
		AudioManager.play_sfx("bump", shot.to)
	elif portal != portals[shot.index]:
		doorway.clear_out(shot.index)
		portals[shot.index] = portal
		AudioManager.play_sfx("magic", portal.at)

func forget_portals() -> void:
	if not portals[0].is_empty() or not portals[1].is_empty():
		for index in 2:
			doorway.clear_out(index)
		portals.assign([{}, {}])
		AudioManager.play_sfx("magic", player.global_position)

## The two blocks there where a whole portal has room, or {}. The half of the block that was hit decides what is tried first.
func fit(at: Vector2, normal: Vector2, old := {}) -> Dictionary:
	var side := normal.round()
	if side.length() != 1 or side.dot(normal) < 0.99:
		return {}
	if in_chamber():
		return Global.current_level.fit_portal(at, side, old)
	var along := Vector2(absf(side.y), absf(side.x))
	var wall := (at * (Vector2.ONE - along)).round()
	# Not everything in Super Mario Bros. stands on whole blocks.
	for half: float in [0.0, 8.0]:
		var place := (at.dot(along) - half) / 16
		var nearest := roundf(place)
		for step: float in [nearest, nearest - 1 if nearest > place else nearest + 1]:
			var portal := {"at": wall + along * (step * 16 + half), "normal": side}
			if has_room(portal.at, side) and not is_taken(portal, old):
				return portal
	return {}

## No block can have two portals.
func is_taken(portal: Dictionary, old: Dictionary) -> bool:
	for way in get_tree().get_nodes_in_group("PortalDoorways"):
		for other: Dictionary in way.gun.portals:
			if not other.is_empty() and not is_same(other, old) and PortalDoorway.hole(other).grow(-1).intersects(PortalDoorway.hole(portal).grow(-1)):
				return true
	return false

## The level before a chamber is still there while the chamber loads.
func in_chamber() -> bool:
	return is_instance_valid(Global.current_level) and Global.current_level.has_method("fit_portal")

func has_room(at: Vector2, normal: Vector2) -> bool:
	if in_chamber():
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

func _physics_process(delta: float) -> void:
	update_aim()
	wait = maxf(wait - delta, 0)
	if can_shoot() and not SpeedrunHandler.simulating_inputs:
		for index in 2:
			if Global.player_action_just_pressed(["portal_blue", "portal_orange"][index], player.player_id):
				shoot(index)
		if Global.player_action_just_pressed("portal_reset", player.player_id):
			forget_portals()
	for shot: Dictionary in shots.duplicate():
		shot.time += delta
		if not shot.is_there and shot.time >= shot.length:
			shot.is_there = true
			open_portal(shot)
		if shot.time > shot.length + SPARK_ALPHA / SPARK_FADE:
			shots.erase(shot)
	for index in 2:
		# The blocks behind it may be gone.
		if not portals[index].is_empty() and not has_room(portals[index].at, portals[index].normal):
			for other in 2:
				doorway.clear_out(other)
			portals[index] = {}
	doorway.update(delta)
	target = trace(0) if can_shoot() else {}

# --- The picture ---

func _draw() -> void:
	for index in 2:
		if not portals[index].is_empty():
			draw_portal(portals[index], colour(index))
	for shot: Dictionary in shots:
		draw_shot(shot)
	if can_shoot() and not target.is_empty():
		draw_aim()

func draw_shot(shot: Dictionary) -> void:
	var light := colour(shot.index)
	var way: Vector2 = (shot.to - shot.from).normalized()
	var latest: float = minf(shot.time, shot.length)
	var first := ceili(maxf(shot.time - SPARK_ALPHA / SPARK_FADE, 0) / SPARK_TIME)
	for number in range(first, floori(latest / SPARK_TIME) + 1):
		var time := number * SPARK_TIME
		var at: Vector2 = shot.from + way * time * SHOT_SPEED
		var alpha: float = SPARK_ALPHA - (shot.time - time) * SPARK_FADE
		if alpha <= 0:
			continue
		var beside: Vector2 = way.orthogonal() * sin(time * WAVE + shot.wave) * WAVE_SIZE
		draw_texture(SPARK, (at + beside).floor(), Color(light.darkened(0.5), alpha))
		draw_texture(SPARK, (at - beside).floor(), Color(light.darkened(0.5), alpha))
		draw_texture(SPARK, at.floor(), Color(light, alpha))
	if not shot.is_there:
		draw_texture(SHOT, (shot.from + way * latest * SHOT_SPEED - SHOT.get_size() / 2).floor(), light)

## Dots that wander to where a shot would go, green where a portal fits and red where it doesn't.
func draw_aim() -> void:
	var from: Vector2 = middle() + doorway.lag_of(player)
	var to: Vector2 = target.to
	var light := Color.RED if target.portal.is_empty() else Color.GREEN
	var count: float = from.distance_to(to) / DOTS_DISTANCE
	var moved := fmod(Time.get_ticks_msec() / 1000.0, DOTS_TIME) / DOTS_TIME
	for number in int(count) + 1:
		var share: float = (number + moved) / maxf(count, 0.01)
		if share >= 1:
			break
		var place: Vector2 = from.lerp(to, share)
		var alpha: float = clampf((from.distance_to(place) - DOTS_INNER) / (DOTS_OUTER - DOTS_INNER), 0, 1)
		draw_texture(DOT, place.floor(), Color(light, alpha))
	if target.side != Vector2.ZERO:
		draw_set_transform(to.floor(), target.side.angle() + PI / 2)
		draw_texture(CROSSHAIR, Vector2(-4, -8), light)
		draw_set_transform(Vector2.ZERO)

## The portal of mari0, on the wall and with a glow while both are open.
func draw_portal(portal: Dictionary, light: Color) -> void:
	var step := (Time.get_ticks_msec() / 80) % 6 + 1
	draw_set_transform(portal.at, portal.normal.angle() + PI / 2)
	if not portals[0].is_empty() and not portals[1].is_empty():
		draw_texture_rect(GLOW, Rect2(-16, -15, 32, 16), false, Color(1, 1, 1, (80 - absi(step - 3) * 10) / 255.0))
	draw_texture_rect_region(PORTAL, Rect2(-16, -3, 32, 4), Rect2(0, step * 4, 32, 4), light)
	draw_set_transform(Vector2.ZERO)
