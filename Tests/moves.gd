extends Node
## Plays the first level with the spin jump, the ground pound and the portal gun.
## Uses its own folder, so real saves and settings are never touched.

var HOME := "user://test_moves" + part()
const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")
var failures := 0

## "--part=2" is the portal gun, and without it the moves.
static func part() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg.trim_prefix("--part=")
	return "1"

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	SaveManager.delete_folder(HOME)
	DirAccess.make_dir_recursive_absolute(HOME)
	Global.config_path = HOME
	Settings.SETTINGS_DIR = HOME.path_join("settings.cfg")
	Settings.file.gameplay = Settings.defaults.gameplay.duplicate_deep()
	SaveManager.reload_slot()
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	await run()
	SaveManager.delete_folder(HOME)
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func steps(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func player() -> Player:
	return get_tree().get_first_node_in_group("Players")

func hold(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = float(pressed)
	Input.parse_input_event(event)

func tap(action: String) -> void:
	hold(action, true)
	await steps(3)
	hold(action, false)
	await steps(1)

func enter_level() -> void:
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.current_campaign = "SMB1"
	Level.first_load = true
	Global.transition_to_scene("res://Scenes/Levels/SMB1/World1/1-1.tscn")
	await Global.transition_finished
	await steps(20)
	player().can_hurt = true

func put(p: Player, at: Vector2) -> void:
	p.state_machine.transition_to("Normal")
	p.spinning = false
	p.velocity = Vector2.ZERO
	p.global_position = at
	p.reset_physics_interpolation()
	# Or the edge of the screen would push the player along.
	p.recenter_camera()

func grow(p: Player, power: String) -> void:
	p.power_state = p.get_node("PowerStates/" + power)
	p.handle_power_up_states(0)
	await steps(2)

func enemy(scene: String, at: Vector2) -> Node:
	var made: Node = load("res://Scenes/Prefabs/Entities/Enemies/%s.tscn" % scene).instantiate()
	made.position = at
	player().get_parent().add_child(made)
	await steps(2)
	# Nothing is ever on the screen without a window.
	made.process_mode = Node.PROCESS_MODE_ALWAYS
	await steps(1)
	return made

## How high a jump with this button goes.
func height(p: Player, action: String) -> float:
	put(p, start)
	await steps(5)
	hold(action, true)
	var top := 0.0
	for i in 60:
		await steps(1)
		top = maxf(top, start.y - p.global_position.y)
	hold(action, false)
	await steps(20)
	return top

var start := Vector2.ZERO

func bricks() -> Array:
	return get_tree().root.find_children("*", "BrickBlock", true, false).filter(func(brick): return brick.item == null and brick.global_position.y > -100)

func run() -> void:
	var options: Dictionary = Settings.file.gameplay
	await enter_level()
	var p := player()
	start = p.global_position
	for other in get_tree().get_nodes_in_group("Enemies"):
		other.queue_free()
	await steps(2)

	if part() == "2":
		await portals(p)
		return
	await height(p, "spin_jump_0")
	check("nothing happens while they are off", not p.spinning and absf(p.global_position.y - start.y) < 2)
	options.spin_jump = 1
	options.ground_pound = 1
	var jump := await height(p, "jump_0")
	var spin := await height(p, "spin_jump_0")
	check("a spin jump goes up, but lower: %d of %d" % [spin, jump], spin > jump * 0.6 and spin < jump * 0.97)
	check("landing ends it", not p.spinning)

	# Enemies
	var spot := start
	for test in [["Goomba", true], ["Spiny", false], ["GreenKoopaTroopa", true]]:
		# The level remembers by the place who was beaten.
		spot.x += 24
		put(p, spot + Vector2(0, -100))
		var foe: Node = await enemy(test[0], spot + Vector2(0, -8))
		put(p, spot + Vector2(0, -50))
		await steps(1)
		p.has_jumped = true
		p.spinning = true
		p.can_hurt = true
		var hurt := [false]
		var note := func(): hurt[0] = true
		p.dead.connect(note)
		var bounced := false
		for i in 40:
			await steps(1)
			bounced = bounced or p.velocity.y < -100
		p.dead.disconnect(note)
		check("spinning onto a %s bounces" % test[0], bounced and not hurt[0])
		check("and it is %s" % ("gone" if test[1] else "still there"), (not is_instance_valid(foe) or foe.is_queued_for_deletion()) == test[1])
		if is_instance_valid(foe):
			foe.queue_free()
		await steps(2)

	# Bricks
	var found := bricks()
	var brick: Node = found[0]
	var above: Vector2 = brick.global_position + Vector2(0, -40)
	put(p, above)
	await steps(1)
	p.spinning = true
	await steps(40)
	check("a small player's spin breaks nothing", is_instance_valid(brick))
	await grow(p, "Big")
	put(p, above)
	await steps(1)
	p.spinning = true
	await steps(40)
	check("a big one's does", not is_instance_valid(brick))

	# Ground pound
	# Further on, as the edge of the screen never goes back.
	brick = bricks()[-1]
	put(p, brick.global_position + Vector2(0, -44))
	await steps(2)
	await tap("move_down_0")
	check("Down in the air starts a ground pound", p.state_machine.state.name == "GroundPound")
	for i in 45:
		await steps(1)
	check("it goes through bricks to the ground: %s" % p.global_position, not is_instance_valid(brick) and absf(p.global_position.y - start.y) < 2)
	check("and ends", p.state_machine.state.name == "Normal")
	start.x = p.global_position.x
	put(p, start + Vector2(0, -60))
	await steps(2)
	await tap("move_down_0")
	await steps(16)
	await tap("move_up_0")
	check("Up stops it", p.state_machine.state.name == "Normal" and p.global_position.y < start.y - 4)
	await steps(30)
	put(p, start + Vector2(0, -100))
	var goomba: Node = await enemy("Goomba", start + Vector2(8, -1))
	put(p, start + Vector2(0, -60))
	await steps(2)
	await tap("move_down_0")
	for i in 30:
		await steps(1)
	check("it beats a Goomba", not is_instance_valid(goomba) and not p.is_dead and p.power_state.state_name == "Big")
	Global.current_game_mode = Global.GameMode.MARATHON
	check("not in marathons", not MoreMoves.is_allowed("spin_jump") and not MoreMoves.is_allowed("ground_pound"))
	Global.current_game_mode = Global.GameMode.CAMPAIGN

## A shot takes a moment, and then there is a pause.
func shoot(gun: Node2D, index: int) -> void:
	gun.wait = 0
	gun.shoot(index)
	for i in 60:
		await steps(1)
		if gun.shots.is_empty():
			return

func portals(p: Player) -> void:
	check("no portal gun while it's off", not p.has_node("PortalGun"))
	Settings.file.gameplay.portal_gun = 1
	Modifiers.used = false
	put(p, start)
	await steps(4)
	var gun: Node2D = p.get_node("PortalGun")
	# The first pipe is a wall to the right, and the ground is below.
	gun.aim = Vector2.DOWN
	await shoot(gun, 0)
	check("a portal opens in the ground", not gun.portals[0].is_empty() and gun.portals[0].normal == Vector2.UP)
	check("the score doesn't count any more", Modifiers.used)
	gun.portals[0] = {}
	var wall := {}
	for x in range(0, 2000, 40):
		put(p, start + Vector2(x, 0))
		await steps(1)
		gun.aim = Vector2.RIGHT
		await shoot(gun, 1)
		if not gun.portals[1].is_empty():
			wall = gun.portals[1]
			break
	check("one opens in a wall: %s" % wall, not wall.is_empty() and wall.normal == Vector2.LEFT)
	if wall.is_empty():
		return
	put(p, start)
	await steps(3)
	gun.aim = Vector2.DOWN
	await shoot(gun, 0)
	var floor_portal: Dictionary = gun.portals[0]
	check("with the first one still there", not floor_portal.is_empty() and not gun.portals[1].is_empty())
	put(p, floor_portal.at + Vector2(0, -60))
	var there := false
	var fastest := 0.0
	for i in 60:
		await steps(1)
		if p.global_position.distance_to(wall.at) < 40:
			there = true
			fastest = minf(fastest, p.velocity.x)
	check("falling in comes out of the wall, fast: %d" % fastest, there and fastest < -120)
	put(p, wall.at + Vector2(-30, 15.9))
	await steps(3)
	hold("move_right_0", true)
	var back := false
	for i in 90:
		await steps(1)
		back = back or p.global_position.distance_to(floor_portal.at) < 60
	hold("move_right_0", false)
	check("and walking into the wall comes out of the ground", back)
	await steps(30)
	var goomba: CharacterBody2D = await enemy("Goomba", floor_portal.at + Vector2(0, -30))
	put(p, start + Vector2(200, 0))
	var far := false
	for i in 60:
		await steps(1)
		far = far or (is_instance_valid(goomba) and goomba.global_position.distance_to(wall.at) < 40)
	check("enemies go through too", far)
