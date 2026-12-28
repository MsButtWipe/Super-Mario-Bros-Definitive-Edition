extends PlayerState
## Down in the air: a short stop, then straight down. As in Super Mario World Definitive Edition.

const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")
const HANG_TIME := 0.25
const LAND_TIME := 0.2
const START_SPEED := 275.0
const SPEED_UP := 30.0
const MAX_SPEED := 450.0
## Jumping while still on the ground from the landing goes a bit higher.
const HIGH_JUMP := 1.15

var hanging := 0.0
var landed := 0.0
var speed := 0.0

func enter(_msg := {}) -> void:
	hanging = HANG_TIME
	landed = 0.0
	speed = START_SPEED
	player.spinning = false
	player.skidding = false
	player.twirl_time = 0.0
	player.wall_kicked = false
	player.velocity = Vector2.ZERO
	AudioManager.play_sfx("kick", player.global_position)

func physics_update(delta: float) -> void:
	var down := signf(player.gravity_vector.y)
	if player.in_water or player.flight_meter > 0:
		state_machine.transition_to("Normal")
		return
	if landed > 0:
		landed -= delta
		player.play_animation("GroundPound")
		if Global.player_action_just_pressed("jump", player.player_id):
			state_machine.transition_to("Normal")
			player.jump()
			player.velocity.y *= HIGH_JUMP
		elif landed <= 0 or not player.is_actually_on_floor():
			state_machine.transition_to("Normal")
		return
	if MoreMoves.wants_dive(player):
		state_machine.transition_to("Dive")
		return
	if hanging > 0:
		hanging -= delta
		player.velocity = Vector2.ZERO
		player.sprite.speed_scale = 1
		player.sprite.scale.x = player.direction * down
		player.play_animation("GroundPound")
		return
	if Global.player_action_just_pressed("move_up", player.player_id):
		state_machine.transition_to("Normal")
		return
	player.play_animation("GroundPound")
	player.sprite.scale.x = player.direction * down
	player.velocity = Vector2(0, speed * down)
	speed = minf(speed + SPEED_UP, MAX_SPEED)
	player.move()
	player.moved.emit()
	if player.state_machine.state != self:
		return
	if player.is_actually_on_floor():
		land()
	else:
		player.normal_state.handle_death_pits()

func land() -> void:
	# Bricks don't stop it.
	if MoreMoves.break_bricks(player):
		return
	for block in MoreMoves.blocks_below(player):
		block.player_block_hit.emit(player)
	# A spring or a note block has its own idea of what comes next.
	if player.spring_bouncing or player.actual_velocity_y() < 0:
		state_machine.transition_to("Normal")
		return
	landed = LAND_TIME
	player.velocity = Vector2.ZERO
	AudioManager.play_sfx("cannon", player.global_position)
	Global.screen_shaker.shake_screen(8.0, 0.1)
