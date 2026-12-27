extends OnlineStandIn
## A computer player in a race. Where it is comes from the way through the level.

var last := Vector2.ZERO

func _process(_delta: float) -> void:
	pass

func show_at(spot: Dictionary, is_moving: bool, clock: float) -> void:
	position = spot.at
	visible = spot.shown
	var animation := "Idle"
	var speed := 1.0
	if spot.how == -1:
		animation = "SwimUp" if is_moving else "SwimIdle"
	elif spot.how != 0:
		animation = "Jump" if position.y <= last.y else "Fall"
	elif is_moving:
		animation = "Move"
		speed = 1.6
	elif fmod(clock, 0.4) < 0.2:
		# Someone made a mistake.
		animation = "Crouch"
	last = position
	var state := {"c": sprite.force_character, "s": 0, "a": animation, "v": speed, "f": spot.way if spot.way != 0 else 1.0}
	look_like(state)
