extends CharacterBody2D
## A cube in a test chamber. Up picks it up and Down puts it back. It goes through portals and holds buttons down.

const SIZE := 14.0
const REACH := 24.0
const GRAVITY := 900.0
const MOST_FALL := 420.0

var start := Vector2.ZERO
var held_by: Player = null

func _ready() -> void:
	# Players stand on it, and portals carry it like an item. Shots go past it.
	collision_layer = 1 | 8
	collision_mask = 2 | 4
	z_index = 5
	start = position
	add_to_group("PortalCubes")
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(SIZE, SIZE)
	shape.position.y = -SIZE / 2
	add_child(shape)

func start_over() -> void:
	let_go()
	global_position = start
	velocity = Vector2.ZERO
	reset_physics_interpolation()
	AudioManager.play_sfx("magic", global_position)

func _physics_process(delta: float) -> void:
	if held_by != null:
		if not is_instance_valid(held_by) or held_by.is_dead or not held_by.is_inside_tree():
			let_go()
		else:
			global_position = in_hands()
			if Global.player_action_just_pressed("move_down", held_by.player_id):
				put_down()
		return
	for player in near_players():
		if Global.player_action_just_pressed("move_up", player.player_id) and not get_tree().get_nodes_in_group("PortalCubes").any(func(cube): return cube.held_by == player):
			held_by = player
			collision_layer = 0
			AudioManager.play_sfx("shell_spin", global_position)
			return
	velocity.y = minf(velocity.y + GRAVITY * delta, MOST_FALL)
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0, 600 * delta)
	move_and_slide()

func _process(_delta: float) -> void:
	queue_redraw()

func near_players() -> Array:
	return get_tree().get_nodes_in_group("Players").filter(func(player):
		return player is Player and not player.is_dead and player.state_machine.state.name == "Normal" and player.global_position.distance_to(global_position) < REACH)

func in_hands() -> Vector2:
	return held_by.global_position + Vector2(held_by.direction * 9, -4)

func let_go() -> void:
	held_by = null
	collision_layer = 1 | 8

## In front of the player, or where they stand if there is a wall.
func put_down() -> void:
	var player := held_by
	var from := player.global_position - Vector2(0, 1)
	var place := from + Vector2(player.direction * 15, 0)
	global_position = from if test_move(Transform2D(0, from), place - from) else place
	velocity = Vector2(player.velocity.x, minf(player.velocity.y, 0.0))
	let_go()
	reset_physics_interpolation()

func _draw() -> void:
	draw_rect(Rect2(-7, -14, 14, 14), Color("30343c"))
	draw_rect(Rect2(-6, -13, 12, 12), Color("b8c0cc"))
	draw_rect(Rect2(-4, -11, 8, 8), Color("7c8694"))
	for corner in [Vector2(-6, -13), Vector2(3, -13), Vector2(-6, -4), Vector2(3, -4)]:
		draw_rect(Rect2(corner, Vector2(3, 3)), Color("eef2f8"))
	# A heart
	for spot in [Vector2(-3, -9), Vector2(1, -9)]:
		draw_rect(Rect2(spot, Vector2(2, 2)), Color("ff70b0"))
	draw_rect(Rect2(-3, -8, 6, 2), Color("ff70b0"))
	draw_rect(Rect2(-1, -6, 2, 1), Color("ff70b0"))
	if held_by == null and not near_players().is_empty():
		var top := -22 - (Time.get_ticks_msec() / 300) % 2
		for i in 3:
			draw_rect(Rect2(-i - 1, top + i, i * 2 + 2, 1), Color.WHITE)
