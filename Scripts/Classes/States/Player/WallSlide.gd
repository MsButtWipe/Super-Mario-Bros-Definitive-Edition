extends PlayerState
## Falling against a wall: slides down slowly, and Jump kicks off. As in Super Mario World Definitive Edition.

const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")
const FALL_SPEED := 50.0
## How fast letting go of the wall's direction makes the player fall off, and losing touch with it.
const LET_GO := 5.0
const NO_WALL := 0.5

## Which side the wall is on.
var side := 0
var fall_off := 0.0

func enter(_msg := {}) -> void:
	fall_off = 0.0
	side = MoreMoves.wall_beside(player)
	player.direction = -side
	player.spinning = false
	player.skidding = false
	player.twirl_time = 0.0

func physics_update(delta: float) -> void:
	var down := signf(player.gravity_vector.y)
	if player.in_water or player.flight_meter > 0 or player.spring_bouncing or player.crouching:
		state_machine.transition_to("Normal")
		return
	player.sprite.speed_scale = 1
	player.sprite.scale.x = player.direction * down
	player.play_animation("WallSlide")
	if Global.player_action_just_pressed("jump", player.player_id):
		kick_off(false)
		return
	if MoreMoves.wants_spin(player):
		kick_off(true)
		return
	if MoreMoves.wants_dive(player):
		state_machine.transition_to("Dive")
		return
	var pounds: bool = MoreMoves.wants_pound(player)
	if pounds or Global.player_action_just_pressed("move_down", player.player_id):
		player.velocity.x = 0
		state_machine.transition_to("GroundPound" if pounds else "Normal")
		return
	if player.input_direction != side:
		fall_off += LET_GO * delta
	player.velocity.x = FALL_SPEED * side
	player.apply_gravity(delta)
	if player.velocity.y * down > FALL_SPEED:
		player.velocity.y = FALL_SPEED * down
	player.move()
	player.moved.emit()
	if state_machine.state != self:
		return
	if MoreMoves.wall_beside(player) != side:
		fall_off += NO_WALL
	if fall_off >= 1 or player.is_actually_on_floor():
		player.velocity.x = 0
		state_machine.transition_to("Normal")
		return
	player.normal_state.handle_death_pits()

func kick_off(spinning: bool) -> void:
	state_machine.transition_to("Normal")
	# As high as a jump on the spot, whatever the speed is afterwards.
	player.velocity.x = 0
	if spinning:
		MoreMoves.spin_jump(player)
	else:
		player.jump()
	player.velocity.x = -side * MoreMoves.KICK_SPEED
	player.direction = -side
	player.kick_time = MoreMoves.KICK_TIME
	player.wall_kicked = not spinning
	player.can_dive = true
	AudioManager.play_sfx("bump", player.global_position)
