extends PlayerState
## A leap ahead, flat in the air, that slides on along the ground. As in Super Mario World Definitive Edition.

const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")
const LEAP := 200.0
const FASTER := 90.0
const MIN_SPEED := 50.0
const MAX_SPEED := 200.0
## Slower than this on the ground, and the player stands up.
const STAND_UP_SPEED := 50.0
const SLIDE_STOP := 1.5
const ICE_STOP := 0.25
## What is left of the speed after bumping into a wall in the air.
const BUMP := 0.4

var side := 1

func enter(_msg := {}) -> void:
	var down := signf(player.gravity_vector.y)
	side = player.input_direction if player.input_direction != 0 else player.direction
	player.direction = side
	player.can_dive = false
	player.spinning = false
	player.skidding = false
	player.twirl_time = 0.0
	player.wall_kicked = false
	player.kick_time = 0.0
	player.looking_up = false
	# Lying down is as low as crouching.
	player.crouching = true
	player.velocity.x = side * minf(maxf(player.velocity.x * side, MIN_SPEED) + FASTER, MAX_SPEED)
	if player.is_actually_on_floor():
		player.velocity.y = -LEAP * down
	else:
		player.velocity.y /= 2
	player.has_jumped = false
	player.gravity = player.calculate_speed_param("FALL_GRAVITY")
	AudioManager.play_sfx("kick", player.global_position)

func physics_update(delta: float) -> void:
	var down := signf(player.gravity_vector.y)
	if player.in_water or player.flight_meter > 0 or player.spring_bouncing:
		state_machine.transition_to("Normal")
		return
	player.sprite.speed_scale = 1
	player.sprite.scale.x = player.direction * down
	player.play_animation("Dive")
	var on_floor: bool = player.is_actually_on_floor() and player.actual_velocity_y() >= 0
	if on_floor:
		player.velocity.x = lerpf(player.velocity.x, 0, minf((ICE_STOP if player.on_ice else SLIDE_STOP) * delta, 1.0))
		if Global.player_action_just_pressed("jump", player.player_id) and stands_up():
			state_machine.transition_to("Normal")
			player.jump()
			return
		if absf(player.velocity.x) < STAND_UP_SPEED:
			state_machine.transition_to("Normal")
			return
	elif Global.player_action_just_pressed("move_down", player.player_id) and MoreMoves.is_allowed("ground_pound") and stands_up():
		state_machine.transition_to("GroundPound")
		return
	var speed := player.velocity.x
	player.apply_gravity(delta)
	player.move()
	player.moved.emit()
	if state_machine.state != self:
		return
	if player.is_actually_on_wall() and absf(player.velocity.x) < 5:
		if not player.is_actually_on_floor():
			player.velocity.x = -speed * BUMP
			AudioManager.play_sfx("bump", player.global_position)
		state_machine.transition_to("Normal")
		return
	player.normal_state.handle_death_pits()

func stands_up() -> bool:
	return MoreMoves.has_room(player)

func exit() -> void:
	# In a low tunnel the player goes on crouching.
	player.crouching = not stands_up()
