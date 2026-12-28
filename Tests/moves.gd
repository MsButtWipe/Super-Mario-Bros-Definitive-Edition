extends Node
## Plays the first level with everything from the Moveset settings.
## Uses its own folder, so real saves and settings are never touched.

var HOME := "user://test_moves" + part() + who()
const MoreMoves := preload("res://Scripts/Parts/MoreMoves.gd")
var failures := 0

## "--part=2" is the portal gun, 3 the wall jump, the dive, the twirl in the air and the helpers, and without it the first two moves.
static func part() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg.trim_prefix("--part=")
	return "1"

static func who() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("who="):
			return "_" + arg.trim_prefix("who=")
	return ""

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
	if part() == "3":
		await newer_moves(p)
		return
	if part() == "4":
		await take_pictures()
		return
	await height(p, "spin_jump_0")
	check("nothing happens while they are off", not p.spinning and absf(p.global_position.y - start.y) < 2)
	options.spin_jump = 1
	options.ground_pound = 1
	var jump := await height(p, "jump_0")
	var spin := await height(p, "spin_jump_0")
	check("a Spin Jump goes up, but lower: %d of %d" % [spin, jump], spin > jump * 0.6 and spin < jump * 0.97)
	check("landing ends it", not p.spinning)

	# Enemies
	var spot := start
	for test in [["Goomba", true], ["Spiny", false], ["GreenKoopaTroopa", true], ["Goomba", true, "without holding"]]:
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
		var small := false
		var smoke := false
		for old in p.get_parent().get_children().filter(func(node): return node.scene_file_path.ends_with("SmokeParticle.tscn")):
			old.free()
		hold("spin_jump_0", test.size() == 2)
		for i in 40:
			await steps(1)
			bounced = bounced or p.velocity.y < -100
			small = small or (p.velocity.y < 0 and p.velocity.y > -40)
			smoke = smoke or p.get_parent().get_children().any(func(node): return node.scene_file_path.ends_with("SmokeParticle.tscn"))
		hold("spin_jump_0", false)
		p.dead.disconnect(note)
		check("spinning onto a %s bounces%s" % [test[0], "" if test.size() == 2 else " only a little without holding"], not hurt[0] and (bounced if test.size() == 2 else small and not bounced))
		check("in smoke or not: %s" % smoke, smoke == test[1])
		check("and it is %s" % ("gone" if test[1] else "still there"), (not is_instance_valid(foe) or foe.is_queued_for_deletion()) == test[1])
		if is_instance_valid(foe):
			foe.queue_free()
		await steps(2)

	# A shell
	spot.x += 24
	var shell: Node = load("res://Scenes/Prefabs/Entities/Objects/GreenKoopaShell.tscn").instantiate()
	shell.position = spot
	p.get_parent().add_child(shell)
	shell.process_mode = Node.PROCESS_MODE_ALWAYS
	put(p, spot + Vector2(0, -60))
	await steps(6)
	p.spinning = true
	await steps(40)
	check("a shell is crushed too", not is_instance_valid(shell) and not p.is_dead)

	# Fire
	await grow(p, "Fire")
	put(p, start)
	await steps(5)
	var sides := {}
	hold("spin_jump_0", true)
	for i in 30:
		await steps(1)
		for ball in p.get_parent().get_children().filter(func(node): return node is Projectile):
			sides[signf(ball.velocity.x)] = true
	hold("spin_jump_0", false)
	await steps(40)
	check("with fire, it throws to both sides: %s" % [sides.keys()], sides.has(1.0) and sides.has(-1.0) and p.projectile_amount <= 2)
	await grow(p, "Small")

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
	check("nor does a big one's", is_instance_valid(brick) and not p.spinning)

	# Ground pound
	# Further on, as the edge of the screen never goes back.
	brick = bricks()[-1]
	put(p, brick.global_position + Vector2(0, -44))
	await steps(2)
	hold("move_down_0", true)
	var looks := {}
	for i in 14:
		await steps(1)
		if p.state_machine.state.name == "GroundPound" and p.state_machine.state.hanging < 0.23:
			looks[str(p.sprite.animation)] = true
	hold("move_down_0", false)
	check("Down in the air starts a ground pound", p.state_machine.state.name == "GroundPound")
	check("with one picture from the start: %s" % [looks.keys()], looks.keys() == ["GroundPound"])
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

const PICTURES := ["AirTwirl", "WallSlide", "WallJump", "Dive", "GroundPound"]

func state(p: Player) -> String:
	return p.state_machine.state.name

## A wall to the right of the player, with nothing else near.
func build_wall(at: Vector2, size := Vector2(16, 160)) -> StaticBody2D:
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = size
	wall.add_child(shape)
	wall.position = at
	player().get_parent().add_child(wall)
	return wall

## Falls beside the wall while holding towards it, and returns how fast after a while.
func slide(p: Player, from: Vector2, count := 45) -> float:
	put(p, from)
	await steps(2)
	hold("move_right_0", true)
	await steps(count)
	return p.velocity.y

func newer_moves(p: Player) -> void:
	var options: Dictionary = Settings.file.gameplay
	check("new players have them off", options.wall_jump == 0 and options.dive == 0 and options.coyote_time == 0 and options.jump_buffer == 1)
	# Pictures
	for who in 4:
		for power: String in ["Small", "Big", "Fire", "Superball"]:
			var frames: SpriteFrames = pictures_of(who, power)
			var missing := PICTURES.filter(func(picture: String) -> bool: return frames == null or not frames.has_animation(picture) or frames.get_frame_count(picture) == 0)
			check("%s %s has a picture for each move %s" % [Player.CHARACTERS[who], power, missing], missing.is_empty())

	# Wall jump
	start.x += 60
	var wall := build_wall(start + Vector2(28, -88))
	var from := start + Vector2(12, -150)
	check("without it, walls hold nobody", await slide(p, from, 25) > 100 and state(p) == "Normal")
	hold("move_right_0", false)
	options.wall_jump = 1
	var speed := await slide(p, from)
	check("holding towards a wall slides slowly: %d" % speed, state(p) == "WallSlide" and speed > 0 and speed < 60)
	check("facing away from it", p.direction == -1 and p.sprite.animation == "WallSlide")
	var before := p.global_position
	hold("jump_0", true)
	await steps(3)
	check("jump kicks off: %s" % p.velocity, state(p) == "Normal" and p.velocity.x < -100 and p.velocity.y < -100)
	check("with its picture", p.sprite.animation == "WallJump")
	await steps(12)
	check("and away from the wall, though it's still held: %s" % (p.global_position - before), p.global_position.x < before.x - 15 and p.global_position.y < before.y - 20)
	hold("jump_0", false)
	hold("move_right_0", false)
	await steps(50)
	await slide(p, from)
	hold("move_right_0", false)
	await steps(20)
	check("letting go falls off", state(p) == "Normal")
	await slide(p, from + Vector2(0, 90))
	await steps(60)
	check("and the ground ends it", state(p) == "Normal" and p.is_actually_on_floor())
	hold("move_right_0", false)
	options.spin_jump = 1
	await slide(p, from)
	await tap("spin_jump_0")
	check("the twirl button kicks off twirling", p.spinning and p.velocity.x < 0)
	await steps(60)
	var foe: Node = await enemy("Goomba", from + Vector2(16, 40))
	foe.queue_free()
	wall.queue_free()
	await steps(2)

	# In the air, with the button of the Spin Jump
	options.air_twirl = 2
	put(p, start + Vector2(0, -150))
	await steps(20)
	var falling := p.velocity.y
	await tap("spin_jump_0")
	await steps(3)
	check("a twirl in the air slows the fall: %d to %d" % [falling, p.velocity.y], falling > 60 and p.velocity.y <= 41 and p.sprite.animation == "AirTwirl")
	await steps(14)
	falling = p.velocity.y
	check("only for a moment", falling > 41 and p.sprite.animation != "AirTwirl")
	await tap("spin_jump_0")
	check("and not again at once", p.velocity.y > falling)
	await steps(50)
	# With Jump, which is what turning it on gives.
	options.air_twirl = 1
	for test in [["spin_jump_0", -150, 20, false], ["jump_0", -150, 20, true], ["jump_0", -14, 8, false]]:
		put(p, start + Vector2(0, test[1]))
		await steps(test[2])
		await tap(test[0])
		check("%s at %d %s" % [test[0], test[1], "twirls" if test[3] else "doesn't twirl"], (p.twirl_time > 0) == test[3])
		if test[1] == -14:
			await steps(6)
			check("but jumps after landing", p.velocity.y < 0)
		await steps(60)
	put(p, start)
	await steps(5)
	await tap("jump_0")
	await tap("jump_0")
	check("a second press on the way up twirls too", p.twirl_time > 0 and p.sprite.animation == "AirTwirl")
	await steps(60)
	options.spin_jump = 0
	put(p, start + Vector2(0, -150))
	await steps(20)
	await tap("jump_0")
	check("it needs no Spin Jump", p.twirl_time > 0)
	await steps(60)
	options.air_twirl = 0
	put(p, start + Vector2(0, -150))
	await steps(20)
	await tap("jump_0")
	check("off is off", p.twirl_time <= 0)
	await steps(60)

	# Dive
	put(p, start)
	await steps(4)
	await tap("dive_0")
	check("no dive while it's off", state(p) == "Normal")
	options.dive = 1
	before = p.global_position
	await tap("dive_0")
	check("the dive leaps ahead: %s" % p.velocity, state(p) == "Dive" and absf(p.velocity.x) > 100 and p.velocity.y < 0 and p.sprite.animation == "Dive")
	var slid := false
	for i in 200:
		await steps(1)
		slid = slid or (state(p) == "Dive" and p.is_actually_on_floor() and i > 10)
		if state(p) == "Normal":
			break
	check("slides on, then stands up: %d" % (p.global_position.x - before.x), slid and state(p) == "Normal" and not p.crouching and absf(p.global_position.x - before.x) > 40)
	await steps(5)
	put(p, start + Vector2(0, -60))
	await steps(5)
	await tap("dive_0")
	check("it also works in the air", state(p) == "Dive")
	hold("jump_0", false)
	for i in 60:
		await steps(1)
		if p.is_actually_on_floor():
			break
	await tap("jump_0")
	check("a jump ends the slide", state(p) == "Normal" and p.velocity.y < 0)
	await steps(60)
	for test in [["Goomba", true], ["Spiny", false]]:
		# The level remembers by the place who was beaten.
		start.x += 20
		await grow(p, "Big")
		p.can_hurt = true
		put(p, start)
		p.direction = 1
		await steps(4)
		foe = await enemy(test[0], start + Vector2(60, -8))
		await tap("dive_0")
		var hits := p.times_hit
		await steps(35)
		var beaten: bool = not is_instance_valid(foe) or foe.is_queued_for_deletion() or foe.get("dead") == true
		check("diving into a %s %s" % [test[0], "beats it" if test[1] else "hurts"], beaten == test[1] and (p.times_hit == hits) == test[1])
		if is_instance_valid(foe):
			foe.queue_free()
		await steps(90)
	await grow(p, "Big")
	wall = build_wall(start + Vector2(70, -88))
	put(p, start + Vector2(0, -40))
	p.direction = 1
	await steps(2)
	await tap("dive_0")
	for i in 6:
		await steps(5)
	check("a wall ends it", state(p) == "Normal" and p.global_position.x < start.x + 62)
	wall.queue_free()
	await steps(40)
	# A roof just high enough for someone who lies down.
	var roof := build_wall(start + Vector2(90, -30), Vector2(400, 24))
	put(p, start + Vector2(-60, 0))
	p.velocity.x = 0
	await steps(3)
	p.crouching = true
	p.global_position.x = start.x - 20
	await steps(1)
	p.crouching = true
	p.state_machine.transition_to("Dive")
	p.velocity.y = 0
	for i in 200:
		await steps(1)
		if state(p) == "Normal":
			break
	check("nobody stands up inside a roof: %s" % [p.global_position - start], p.crouching and p.global_position.y > start.y - 2)
	roof.queue_free()
	await steps(20)
	options.dive = 0

	# The ground pound from its own button on the screen, and Down on the D-pad beside it.
	options.ground_pound = 1
	for test in [["ground_pound_0", [], 1, true], ["move_down_0", [JOY_BUTTON_DPAD_DOWN], 1, false], ["move_down_0", [JOY_BUTTON_DPAD_DOWN], 0, true], ["move_down_0", [], 1, true]]:
		TouchControls.held_directions.assign(test[1])
		Settings.file.touch.pound_button = test[2]
		put(p, start + Vector2(0, -80))
		await steps(3)
		await tap(test[0])
		check("%s %s with the button %s" % [test[0], "pounds" if test[3] else "doesn't pound", "on" if test[2] else "off"], (state(p) == "GroundPound") == test[3])
		TouchControls.held_directions.clear()
		await steps(60)
	# From the slide down a wall as well.
	wall = build_wall(start + Vector2(28, -88))
	options.wall_jump = 1
	await slide(p, start + Vector2(12, -150), 30)
	var sliding := state(p) == "WallSlide"
	await tap("ground_pound_0")
	check("the button pounds from a wall", sliding and state(p) == "GroundPound")
	hold("move_right_0", false)
	wall.queue_free()
	await steps(60)
	Settings.file.touch.pound_button = 1
	options.ground_pound = 0
	options.wall_jump = 0

	# Coyote time
	for on in 2:
		options.coyote_time = on
		var ledge := build_wall(start + Vector2(0, -60), Vector2(32, 8))
		put(p, start + Vector2(0, -64))
		await steps(6)
		p.velocity.x = 0
		var stood := p.is_actually_on_floor()
		ledge.queue_free()
		await steps(4)
		var height_before := p.global_position.y
		hold("jump_0", true)
		await steps(4)
		var jumped := p.velocity.y < -50 and p.global_position.y < height_before
		check("a jump just after an edge %s" % ("counts" if on else "is too late without it"), stood and jumped == bool(on))
		hold("jump_0", false)
		await steps(60)
	options.coyote_time = 0

	# Jump buffer
	var results := []
	for choice in 3:
		options.jump_buffer = choice
		check("remembers a jump for %d steps" % MoreMoves.jump_buffer(p), MoreMoves.jump_buffer(p) == [0, p.physics_params("JUMP_BUFFER"), 10][choice])
		put(p, start + Vector2(0, -40))
		p.has_jumped = true
		# Pressed a few steps before landing.
		while p.global_position.y < start.y - 14:
			await steps(1)
		hold("jump_0", true)
		var rose := false
		for i in 16:
			await steps(1)
			rose = rose or p.velocity.y < -50
		hold("jump_0", false)
		results.append(rose)
		await steps(60)
	check("pressed too early it only jumps with the buffer: %s" % [results], not results[0] and results[2])
	options.jump_buffer = 1
	for option in ["wall_jump", "dive", "coyote_time"]:
		options[option] = 1
	Global.current_game_mode = Global.GameMode.MARATHON
	options.jump_buffer = 0
	check("not in marathons", not MoreMoves.is_allowed("dive") and not MoreMoves.is_allowed("wall_jump") and not MoreMoves.is_allowed("coyote_time") and MoreMoves.jump_buffer(p) == p.physics_params("JUMP_BUFFER"))
	Global.current_game_mode = Global.GameMode.CAMPAIGN

## For looking at. It needs a window: --part=4 "out=<folder>" and perhaps who=<0 to 3> for only one character
func take_pictures() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=")
	var only := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("who="):
			only = int(arg.trim_prefix("who="))
	for option in ["spin_jump", "ground_pound", "wall_jump", "dive"]:
		Settings.file.gameplay[option] = 1
	Settings.file.gameplay.air_twirl = 2
	for who in 4:
		if only >= 0 and who != only:
			continue
		Global.player_characters = [who, 1, 2, 3, 0, 1, 2, 3]
		await enter_level()
		var p := player()
		for other in get_tree().get_nodes_in_group("Enemies"):
			other.queue_free()
		start = p.global_position + Vector2(60, 0)
		var wall := build_wall(start + Vector2(28, -88))
		var block := Polygon2D.new()
		block.polygon = [Vector2(-8, -80), Vector2(8, -80), Vector2(8, 80), Vector2(-8, 80)]
		block.color = Color.SADDLE_BROWN
		wall.add_child(block)
		for power: String in ["Small", "Big", "Fire", "Superball"]:
			await grow(p, power)
			var name_of := func(what: String) -> void:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, Player.CHARACTERS[who], power, what])
			await slide(p, start + Vector2(12, -120), 30)
			await name_of.call("1slide")
			hold("jump_0", true)
			await steps(8)
			await name_of.call("2kick")
			hold("jump_0", false)
			hold("move_right_0", false)
			await steps(50)
			put(p, start + Vector2(-20, -100))
			await steps(14)
			hold("spin_jump_0", true)
			await steps(6)
			await name_of.call("3twirl")
			hold("spin_jump_0", false)
			await steps(40)
			put(p, start + Vector2(-60, 0))
			p.direction = 1
			await steps(4)
			await tap("dive_0")
			await steps(6)
			await name_of.call("4dive")
			await steps(24)
			await name_of.call("5slide")
			await steps(90)
			put(p, start + Vector2(-20, -80))
			await steps(4)
			await tap("move_down_0")
			await steps(3)
			await name_of.call("6pound0")
			await steps(19)
			await name_of.call("6pound")
			await steps(40)
			# Everything that can be seen of a twirl from the ground.
			put(p, start + Vector2(-20, 0))
			p.direction = 1
			await steps(4)
			hold("spin_jump_0", true)
			for i in 16:
				await steps(2)
				await name_of.call("7twirl%02d" % i)
			hold("spin_jump_0", false)
			await steps(50)
	check("pictures taken", true)

## What the game shows for this character.
func pictures_of(who: int, power: String) -> SpriteFrames:
	var setter := ResourceSetterNew.new()
	add_child(setter)
	var path := "res://Assets/Sprites/Players/%s/%s.json" % [Player.CHARACTERS[who], power]
	var frames: Resource = setter.get_resource(load(path))
	setter.queue_free()
	return frames as SpriteFrames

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
