extends CharacterBody2D
## A cube in a level of mari0. Up picks it up and Down puts it back. It goes through portals and holds buttons down.

signal lost

const PICTURE := preload("res://Assets/Sprites/Mari0/box.png")
const SIZE := 12.0
const REACH := 24.0
const GRAVITY := 1500.0
const MOST_FALL := 1600.0
const PUSHED := 60.0

## The parts that hear about it when the cube is lost.
var outs := []
var held_by: Player = null
static var last_use := -1

func _ready() -> void:
	# Players stand on it, and portals carry it like an item. Shots go past it.
	collision_layer = 1 | 8
	collision_mask = 2 | 4 | (1 << 15)
	z_index = 5
	add_to_group("PortalCubes")
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(SIZE, SIZE)
	shape.position.y = -SIZE / 2
	add_child(shape)

## In a grill or a pit. Its dispenser brings a new one.
func lose() -> void:
	let_go()
	queue_free()
	AudioManager.play_sfx("magic", global_position)
	lost.emit()

func _physics_process(delta: float) -> void:
	# Whoever had it may be gone, and then it isn't held by anyone, but still can't be touched.
	if held_by != null or collision_layer == 0:
		if not is_instance_valid(held_by) or held_by.is_dead or not held_by.is_inside_tree():
			let_go()
		else:
			global_position = in_hands()
			if wants(held_by, "move_down"):
				put_down()
		return
	for player in near_players():
		if wants(player, "move_up") and not get_tree().get_nodes_in_group("PortalCubes").any(func(cube): return cube.held_by == player):
			held_by = player
			last_use = Engine.get_physics_frames()
			collision_layer = 0
			AudioManager.play_sfx("shell_spin", global_position)
			return
	velocity.y = minf(velocity.y + GRAVITY * delta, MOST_FALL)
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0, 320 * delta)
		for player in near_players():
			var gap: Vector2 = global_position - player.global_position
			if player.input_direction != 0 and signf(gap.x) == player.input_direction and absf(gap.x) < 13 and absf(gap.y) < 10:
				velocity.x = PUSHED * player.input_direction
	move_and_slide()

func _process(_delta: float) -> void:
	queue_redraw()

## The button for cubes, or up and down for whoever has none. One press never puts one down and takes the next.
func wants(player: Player, direction: String) -> bool:
	return Engine.get_physics_frames() != last_use and (Global.player_action_just_pressed("portal_use", player.player_id) or Global.player_action_just_pressed(direction, player.player_id))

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
	last_use = Engine.get_physics_frames()
	var from := player.global_position - Vector2(0, 1)
	var place := from + Vector2(player.direction * 15, 0)
	global_position = from if test_move(Transform2D(0, from), place - from) else place
	velocity = Vector2(player.velocity.x, minf(player.velocity.y, 0.0))
	let_go()
	reset_physics_interpolation()

func _draw() -> void:
	draw_texture_rect_region(PICTURE, Rect2(-6, -12, 12, 12), Rect2(0, 0, 12, 12))
	if held_by == null and not near_players().is_empty():
		var top := -22 - (Time.get_ticks_msec() / 300) % 2
		for i in 3:
			draw_rect(Rect2(-i - 1, top + i, i * 2 + 2, 1), Color.WHITE)
