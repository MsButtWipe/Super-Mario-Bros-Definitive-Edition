extends PlayerState

const SLOW_SPEED := 300.0
const FAST_SPEED := 800.0

var old_layers := []

func enter(_msg := {}) -> void:
	player.can_hurt = false
	for i in 3:
		player.set_collision_mask_value(i + 1, false)

func physics_update(_delta: float) -> void:
	var id := "_%d" % player.player_id
	player.velocity = Input.get_vector(Modifiers.action_for("move_left") + id, Modifiers.action_for("move_right") + id, "move_up" + id, "move_down" + id) * (FAST_SPEED if Input.is_action_pressed("run" + id) else SLOW_SPEED)
	player.move()

func exit() -> void:
	player.can_hurt = false
	for i in 3:
		player.set_collision_mask_value(i + 1, true)
	player.velocity = Vector2.ZERO
