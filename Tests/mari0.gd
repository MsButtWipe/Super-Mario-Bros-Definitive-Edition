extends "res://Tests/custom_levels.gd"
## mari0 as its own game (part 20), the parts of its portal levels (part 21), every level once (part 22), the rules of the
## portals and everything that aims (part 23), and playing
## them to the flag like a player would (parts 1-9).
## godot --headless --path . res://Tests/mari0.tscn -- --online-here --part=20

const PortalChamber := preload("res://Scripts/Parts/PortalChamber.gd")

var step := ""

func run(part: String) -> void:
	Settings.file.game.campaign = "MARI0"
	Settings.file.mouse.play = 0
	# As fast as the computer can.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await go("res://Scenes/Levels/TitleScreen.tscn")
	# Loading takes real time, and steps go by faster than that.
	var began := Time.get_ticks_msec()
	while not at_title() and Time.get_ticks_msec() - began < 40000:
		await get_tree().process_frame
	await wait(0.5)
	match part:
		"20": await its_own_game()
		"21": await parts_of_a_chamber()
		"22": await every_level()
		"23":
			like_the_original()
			await rules()
			await aiming()
		"24": await own_controls()
		"25": await found_by_robots()
		_: await solve(int(part))

## Counted in steps of the game instead of seconds, so that every run is the same, however busy the computer is.
func wait(seconds: float) -> void:
	for i in maxi(roundi(seconds * 60), 1):
		await get_tree().physics_frame

func until(condition: Callable, seconds := 15.0) -> bool:
	for i in roundi(seconds * 60):
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()

func key(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)

func tap(action: String) -> void:
	key(action, true)
	await wait(0.08)
	key(action, false)
	await wait(0.08)

func mario() -> Player:
	return get_tree().get_first_node_in_group("Players")

func gun() -> Node2D:
	return mario().get_node("PortalGun")

func spot(x: float, y: float) -> Vector2:
	return PortalChamber.ORIGIN + Vector2(x, y) * 16

func enter(number: int) -> void:
	await until(settled)
	Global.set_game("MARI0")
	Global.current_game_mode = Global.GameMode.NONE
	PortalChamber.open_chamber(number)
	await until(func(): return settled() and scene().scene_file_path.ends_with("PortalChamber.tscn") and mario() != null and mario().has_node("PortalGun"))
	await wait(0.4)

func shoot(index: int, place: Vector2) -> bool:
	await until(func(): return gun().wait <= 0, 1.0)
	gun().aim = (place - gun().middle()).normalized()
	gun().shoot(index)
	await until(func(): return gun().shots.all(func(shot): return shot.is_there), 1.0)
	var portal: Dictionary = gun().portals[index]
	if portal.is_empty() or portal.at.distance_to(place) > 20:
		print("SHOT %d towards %s went to %s from %s (%s)" % [index, place, portal, gun().middle(), step])
		return false
	return true

## Walks until the player stands at that place, jumping over whatever is in the way.
func walk(x: float, seconds := 6.0, ends := Callable()) -> bool:
	var stuck := 0
	var was := Vector2.INF
	for i in roundi(seconds * 60):
		if not settled() or mario() == null or (ends.is_valid() and ends.call()):
			break
		var gap: float = x - mario().global_position.x
		if absf(gap) < 3 and absf(mario().velocity.x) < 30:
			break
		var way := signf(gap) if absf(gap) > 3 + absf(mario().velocity.x) * 0.12 else 0.0
		key("move_right_0", way > 0)
		key("move_left_0", way < 0)
		stuck = stuck + 1 if way != 0 and absf(mario().global_position.x - was.x) < 0.1 else maxi(stuck - 1, 0)
		was = mario().global_position
		if stuck > 12 and mario().is_actually_on_floor():
			key("jump_0", true)
		elif stuck == 0:
			key("jump_0", false)
		await get_tree().physics_frame
	for action in ["move_right_0", "move_left_0", "jump_0"]:
		key(action, false)
	await wait(0.15)
	if mario() != null and not (ends.is_valid() and ends.call()) and absf(mario().global_position.x - x) >= 6:
		print("SHOT walk to %d ended at %s, %s, cubes %s" % [x, mario().global_position, mario().state_machine.state.name, scene().cubes().map(func(c): return c.global_position) if scene().has_method("cubes") else ""])
	return true if ends.is_valid() and ends.call() else mario() != null and absf(mario().global_position.x - x) < 6

func _physics_process(_delta: float) -> void:
	if "--trace" in OS.get_cmdline_user_args() and Engine.get_physics_frames() % 6 == 0 and is_instance_valid(scene()) and scene().has_method("cubes") and mario() != null:
		var at: Vector2 = (mario().global_position - PortalChamber.ORIGIN) / 16
		print("AT %.2f %.2f  v %d %d %s %s  cubes %s" % [at.x, at.y, mario().velocity.x, mario().velocity.y, "floor" if on_ground() else "", mario().state_machine.state.name, scene().cubes().map(func(cube): return ((cube.global_position - PortalChamber.ORIGIN) / 16).snappedf(0.1))])

func past_portal() -> Callable:
	var was := [mario().global_position]
	return func():
		var jumped: bool = mario().global_position.distance_to(was[0]) > 40
		was[0] = mario().global_position
		return jumped

func held() -> bool:
	return get_tree().get_nodes_in_group("PortalCubes").any(func(cube): return cube.held_by == mario())

func part_at(x: int, y: int) -> Dictionary:
	return scene().parts.filter(func(part): return part.at == Vector2i(x, y))[0]

func is_open(x: int, y: int) -> bool:
	return part_at(x, y).time >= 1

func is_solved() -> bool:
	return is_instance_valid(scene()) and scene().get("is_done") == true

## What a player does to get to the flag of each level, written down in short: see do_step. Places are in blocks from the
## top left corner of the level.
const WAYS_THROUGH := {
	1: "l 8.6 12.5; w 14.4; u; ? held; l 13.5 12.5; w 11.35; h -1 0.03; d; t 1.5 open 21 12; w 15; w 17.5; w 24.5; ? right 23; w 34; b 30 3; o 31 13; g 31; t 1 above 7; u; ? held; w 34; d; z 0.2; b 42 3; u; ? held; g 31; h 1 0.3; w 42.4; ? on 42 7; h 1 0.03; d; z 0.3; w 41 1; w 36; w 35.5; t 1 open 41 12; b 45.5 13; l 33 29.5; w 29.3; g 31; h 1 0.6; w 54",
	2: "w 13.5; b 16 9; w 20; k 0.45; o 18 9; t 1 floor; ? above 9.44; k 0.4; o 18 7; t 1 floor; ? above 7.44; w 28; l 28.5 30.5; w 31.5; ? on 31 4; z 1.5; ? cube 22.5 7.4; w 30.3; o 27 13; t 2 on 22 13; h -1 0.2; z 0.5; w 35; ? right 33.5; w 39.3; b 39 3; o 38 13; g 38; t 1 above 7; w 38; u; ? held; w 39.3; l 39.4 41.2; h 1 0.95; z 0.3; ? right 47; d; z 0.2; b 45 2; o 49.4 13; t 2 left 47; w 45.4;  w 45.1; b 47.6 2; u; ? held; w 48 2; t 1 above 4.3; h 1 0.03; d; z 0.3; ? cube 49 4.3; w 46; w 45.4; o 45 8; t 1 open 51 6; l 46.6 51; ? above 7; w 52.5; t 1 shut 55 7; w 58.4; j 1 0.5; z 0.4; ? above 4; w 62.5; w 65",
	3: "l 4 7; ? above 4; w 11.6; o 17 2; b 9 13; t 4 gel 16 13; z 0.6; w 10.7; o 14 2; b 12 13; run; g 14; h 1 1.5; walk; ? above 6; w 40.6 9; b 44.9 8; o 42 2; t 8 on 41 12; o 44 2; z 0.3; l 41 43.5; w 60",
	4: "w 5.5 6; z 0.3; h 1 0.35; z 0.4; ? above 6; ? right 6.6; w 7.8; b 10 12; o 14 12; J; h 1 0.25; z 0.25; up; t 2 right 13; h 1 0.33; h -1 0.1; b 18 7; h -1 0.4; t 1 floor; t 3 cube 13.5 12 0.4; o 10 12; z 0.5; ? cube 13.5 12 0.7; w 15.5; k 0.45; b 3 4.2; r 15.2; walk; h -1 0.4; h 1 0.22; z 0.6; up; ? left 13.4; g 10; h -1 0.7; z 0.4; ? left 5; ? above 9.44; w 4.3; o 3 12.9; j 1 0.1; h 1 1.2; ? cube 13.5 12; ? above 9; b 14.7 12; t 2 on 3 13; t 2 open 20 13; w 2.6; w 5.5 6; z 0.3; h 1 0.35; z 0.4; ? above 6; ? right 6.6; w 9; w 24.5; ? right 22; w 25; u; z 1.2; ? cube 34 13; w 25.6; l 26.2 27.5; w 28.6; ? above 11; b 37 3; o 34 13; t 2 cube 37 13; z 0.3; o 37 13; z 2; b 24 5.2; t 2 on 38 7; t 1 open 22 11; w 25.5; w 24.4; b 23.2 11; w 23.3; J; z 0.2; h 1 0.8; up; ? right 30; w 43; ? right 42; w 49.5; r 51.6; h 1 0.5; up; z 0.4; ? above 10; h 1 0.1; j 1 0.5; z 0.4; ? above 8; w 55.6; ? on 55 7; t 6 gel 48 9; t 4 gel 49 9; b 52 4; o 49 9; t 8 gel 66 10; t 6 gel 66 11; w 59.2; k 0.07; b 66 10.4; z 0.5; w 51; w 47; o 45 11; w 45; J; z 0.3; up; z 1; ? right 60; w 60.3; u; ? held; r 64.6; h 1 0.6; up; z 0.8; ? left 55; w 46; h -1 0.05; d; t 1 on 44 12; w 49.5; r 51.6; h 1 0.5; up; z 0.4; ? above 10; h 1 0.1; j 1 0.5; z 0.4; ? above 8; w 55.6; w 58.4; t 1 open 59 3; j 1 0.6; z 0.4; ? above 4; w 74",
}

func on_ground() -> bool:
	return mario().is_actually_on_floor()

func at() -> Vector2:
	return (mario().global_position - PortalChamber.ORIGIN) / 16

func hold(way: float, on: bool) -> void:
	key("move_right_0", on and way > 0)
	key("move_left_0", on and way < 0)

func is_true(words: PackedStringArray) -> bool:
	if is_solved():
		return words[0] == "flag"
	if mario() == null or mario().is_dead or not scene().has_method("cubes"):
		return false
	match words[0]:
		"held": return held()
		"on": return part_at(int(words[1]), int(words[2])).is_on
		"off": return not part_at(int(words[1]), int(words[2])).is_on
		"open": return is_open(int(words[1]), int(words[2]))
		"shut": return part_at(int(words[1]), int(words[2])).time < 1
		"right": return at().x > float(words[1])
		"left": return at().x < float(words[1])
		"above": return at().y < float(words[1]) + 0.1
		"below": return at().y > float(words[1]) - 0.1
		"floor": return on_ground()
		"rising": return mario().velocity.y < -float(words[1])
		"falling": return mario().velocity.y > 0
		"fast": return absf(mario().velocity.x) > float(words[1])
		"gel": return scene().gels.get(Vector2i(int(words[1]), int(words[2])), {}).size() > 0
		"cube": return scene().cubes().any(func(cube): return ((cube.global_position - PortalChamber.ORIGIN) / 16).distance_to(Vector2(float(words[1]), float(words[2]))) < (float(words[3]) if words.size() > 3 else 0.5))
	return false

## w X (S): walk to X, and jump over what is in the way. g X (S): the same until a portal. l X TO: run, jump at X and hold on until
## TO or the ground. h X S: hold right (1) or left (-1) for that long. j X S: the same and jump. b X Y and o X Y: the blue and the orange portal.
## u and d: Up and Down. z S: wait. ? ...: this has to be true now. t S ...: this has to become true within that time.
## r X: run and jump at X. J: jump and hold on until up. k S: jump and hold it that long. run: hold the run button from now on. walk: let it go.
func do_step(text: String) -> bool:
	var words := text.split(" ", false)
	var first := float(words[1]) if words.size() > 1 else 0.0
	var second := float(words[2]) if words.size() > 2 else 0.0
	match words[0]:
		"tp":
			mario().global_position = spot(first, second)
			await wait(0.1)
		"w": await walk(spot(first, 0).x, second if second > 0 else 6.0, is_solved)
		"g":
			var through := past_portal()
			await walk(spot(first, 0).x, second if second > 0 else 6.0, through)
		"l":
			var way := signf(second - at().x)
			key("run_0", true)
			hold(way, true)
			await until(func(): return (at().x - first) * way > 0, 4.0)
			key("jump_0", true)
			await wait(0.1)
			await until(func(): return on_ground() or (at().x - second) * way > 0, 3.0)
			hold(0, false)
			key("jump_0", false)
			key("run_0", false)
			await until(on_ground, 2.0)
			await wait(0.25)
		"h":
			hold(first, true)
			await wait(second)
			hold(0, false)
		"j":
			hold(first, true)
			key("jump_0", true)
			await wait(second)
			key("jump_0", false)
			hold(0, false)
		"k":
			key("jump_0", true)
			await wait(first)
			key("jump_0", false)
		"b", "o": return await shoot(int(words[0] == "o"), spot(first, second))
		"u": await tap("move_up_0")
		"d": await tap("move_down_0")
		"z": await wait(first)
		"r":
			var side := signf(first - at().x)
			key("run_0", true)
			hold(side, true)
			await until(func(): return (at().x - first) * side > 0, 4.0)
			key("jump_0", true)
		"J": key("jump_0", true)
		"up":
			key("jump_0", false)
			key("run_0", false)
		"run": key("run_0", true)
		"walk": key("run_0", false)
		"?": return is_true(words.slice(1))
		"t": return await until(func(): return is_true(words.slice(2)), first)
	return true

func solve(number: int) -> void:
	step = "level %d" % number
	var steps: String = WAYS_THROUGH.get(number, "")
	var is_trial := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--steps="):
			steps = arg.trim_prefix("--steps=")
			is_trial = true
	await enter(number)
	check("level %s starts with the player on the ground" % PortalChamber.name_of(number), mario().is_actually_on_floor() and not mario().is_dead)
	for text in steps.replace("\n", ";").replace("\t", " ").split(";", false):
		if text.strip_edges() == "":
			continue
		var worked: bool = await do_step(text.strip_edges())
		if is_trial or not worked:
			print("STEP %s %s: %s" % ["ok " if worked else "BAD", text.strip_edges(), "gone" if mario() == null or not scene().has_method("cubes") else "%s %s v %s %s cubes %s portals %s" % [at().snappedf(0.01), mario().state_machine.state.name, mario().velocity.round(), "floor" if on_ground() else "air", scene().cubes().map(func(cube): return ((cube.global_position - PortalChamber.ORIGIN) / 16).snappedf(0.01)), gun().portals.map(func(portal): return "" if portal.is_empty() else str((portal.at - PortalChamber.ORIGIN) / 16))]])
		if not worked:
			print("SHOT gel on ", scene().gels if scene().has_method("cubes") else "")
			check("%s: %s" % [PortalChamber.name_of(number), text.strip_edges()], false)
			return
	if is_trial:
		return
	check("the flag of %s" % PortalChamber.name_of(number), await until(is_solved, 1.0))
	if number < PortalChamber.count():
		check("the next one follows", await until(func(): return settled() and scene().scene_file_path.ends_with("PortalChamber.tscn") and Global.portal_chamber == number + 1 and mario() != null, 6.0))
		check("and is remembered", PortalChamber.best() == number + 1)
	else:
		check("the title screen after the last one", await until(at_title, 8.0))

## Tools/portal_cases.py asked the original's own portalcoords where things come out.
func like_the_original() -> void:
	var doorway := load("res://Scripts/Parts/PortalDoorway.gd")
	var vector := func(list: Array) -> Vector2: return Vector2(list[0], list[1])
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://Tests/mari0_portals.json"))
	var wrong := {}
	for case: Dictionary in cases:
		var from := {"at": vector.call(case.at) * 16, "normal": vector.call(case.normal)}
		var to := {"at": vector.call(case.to) * 16, "normal": vector.call(case.out)}
		var goal: Dictionary = doorway.other_side(vector.call(case.middle) * 16, vector.call(case.size) * 16, from, to)
		var speed: Vector2 = doorway.turned_speed(vector.call(case.speed), from, to)
		if goal.at.distance_to(vector.call(case.end) * 16) > 0.25 or speed.distance_to(vector.call(case.fast)) > 0.01 or absf(angle_difference(goal.turn, case.turn)) > 0.01 or goal.flips != case.flips:
			wrong[case.way] = [goal, speed, case]
	check("all %d ways through portals are those of the original %s" % [cases.size(), wrong], cases.size() == 48 and wrong.is_empty())

func type_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func type(code: Key) -> void:
	type_key(code, true)
	await wait(0.1)
	type_key(code, false)
	await wait(0.2)

## The settings menu shows and changes the controls of either game, and they work in a level.
func own_controls() -> void:
	Settings.reset()
	Global.set_game("SMB1")
	var menu: Control = scene().get_node("CanvasLayer/SettingsMenu")
	menu.open()
	await wait(0.3)
	var page: Control = menu.get_node("PanelContainer/MarginContainer/VBoxContainer/KeyboardControls")
	var pads: Control = menu.get_node("PanelContainer/MarginContainer/VBoxContainer/Controller")
	while menu.current_container != page:
		menu.change_category(1)
	await wait(0.2)
	var row: Control = page.options[0]
	var jump: Control = page.options[1]
	check("the profile is on top", row.name == "Profile" and row.selected_index == 0 and jump.input_events[0].keycode == KEY_Z)
	await type(KEY_DOWN)
	await type(KEY_RIGHT)
	check("the other one is mari0's", row.selected and Settings.profile() == 1 and jump.input_events[0].keycode == KEY_SPACE and pads.options[0].selected_index == 1)
	await type(KEY_DOWN)
	await type(KEY_SPACE)
	await wait(0.3)
	await type(KEY_J)
	await wait(0.3)
	check("a button can be changed", jump.input_events[0].keycode == KEY_J)
	await type(KEY_UP)
	await type(KEY_LEFT)
	check("only there", row.selected_index == 0 and jump.input_events[0].keycode == KEY_Z and Settings.file.keyboard_mari0.jump == ["J"])
	menu.close()
	await wait(0.3)
	check("the game keeps its own", Settings.shown_profile == -1 and Settings.file.keyboard.jump == ["Z"] and Settings.file.keyboard_mari0.jump == ["J"])
	Settings.reset()
	await enter(1)
	mario().global_position = spot(36, 13) - Vector2(0, 1)
	await wait(0.3)
	var before: float = mario().global_position.x
	type_key(KEY_D, true)
	await wait(0.2)
	type_key(KEY_D, false)
	check("D walks", mario().global_position.x > before + 2)
	await wait(0.4)
	type_key(KEY_SPACE, true)
	await wait(0.15)
	type_key(KEY_SPACE, false)
	check("Space jumps", not on_ground())
	await until(on_ground, 2.0)
	var cubes: Array = scene().cubes()
	cubes[0].global_position = mario().global_position + Vector2(8, -1)
	await wait(0.2)
	await type(KEY_E)
	check("E takes a cube", held())
	await type(KEY_SHIFT)
	check("Shift doesn't drop it", held())
	await type(KEY_E)
	check("E puts it down", not held())
	Global.set_game("SMB1")

func rules() -> void:
	await enter(1)
	var floor_place := spot(33, 13)
	mario().global_position = spot(36, 13) - Vector2(0, 1)
	await wait(0.3)
	gun().aim = (floor_place - gun().middle()).normalized()
	gun().shoot(1)
	check("a shot takes a moment", gun().portals[1].is_empty() and gun().shots.size() == 1)
	gun().shoot(0)
	check("and there is a pause between two", gun().shots.size() == 1)
	await until(func(): return not gun().portals[1].is_empty(), 1.0)
	check("then the portal is there", gun().portals[1].get("at") == floor_place)
	check("nobody falls into only one", await stays_above(floor_place))
	mario().global_position = spot(36, 13) - Vector2(0, 1)
	await wait(0.2)
	check("a portal on the ceiling", await shoot(0, spot(33, 3)))
	var old: Dictionary = gun().portals[0]
	await shoot(0, spot(33, 13))
	check("not where the other one is", gun().portals[0] == old and gun().portals[1].at == floor_place)
	# Falling in
	mario().global_position = floor_place - Vector2(0, 20)
	mario().velocity = Vector2.ZERO
	var deepest := [-INF]
	var was_in_both := [false]
	var layers: int = mario().collision_mask
	var through := await until(func():
		if mario().global_position.y > floor_place.y - 40:
			deepest[0] = maxf(deepest[0], mario().global_position.y - floor_place.y)
		var twins: Dictionary = gun().doorway.twins
		was_in_both[0] = was_in_both[0] or (twins.has(mario()) and twins[mario()].get_child_count() == 2 and twins[mario()].get_child(0).visible)
		return mario().global_position.y < spot(0, 9).y, 2.0)
	check("a player sinks into the floor by half: %.1f" % deepest[0], through and deepest[0] > 1 and deepest[0] < 14)
	check("and is seen in both portals", was_in_both[0])
	await until(func(): return mario().velocity.y > 900, 4.0)
	check("falling for ever gets faster and faster: %d" % mario().velocity.y, mario().velocity.y > 900 and absf(mario().global_position.x - floor_place.x) < 9)
	await tap("portal_reset_0")
	check("R closes both", gun().portals[0].is_empty() and gun().portals[1].is_empty())
	await until(on_ground, 2.0)
	await wait(0.2)
	check("and the floor is back", on_ground() and absf(at().y - 13) < 0.1 and mario().collision_mask == layers and gun().doorway.guests.is_empty())
	# Pushed out when a portal closes
	mario().global_position = spot(36, 13) - Vector2(0, 1)
	await wait(0.2)
	await shoot(1, floor_place)
	await shoot(0, spot(33, 3))
	mario().velocity = Vector2.ZERO
	mario().global_position = floor_place - Vector2(0, 1)
	await until(func(): return mario().global_position.y > floor_place.y + 2, 1.0)
	gun().forget_portals()
	check("whoever is in a portal is pushed out when it closes", mario().global_position.y <= floor_place.y)
	await wait(0.3)
	check("onto the floor", on_ground() and absf(at().y - 13) < 0.1)
	# Enemies, from floor to floor
	mario().global_position = spot(36, 13) - Vector2(0, 1)
	await wait(0.2)
	await shoot(1, floor_place)
	await shoot(0, spot(39, 13))
	mario().recenter_camera()
	await wait(0.2)
	# One falls in, the other walks in. They walk to the left.
	for way: Array in [["falling", Vector2(8, -20)], ["walking", Vector2(24, 0)], ["walking (2)", Vector2(27, 0)], ["walking (3)", Vector2(29.3, 0)]]:
		var goomba: Node2D = load(PortalChamber.GOOMBA).instantiate()
		# Nothing is ever on the screen without a window.
		goomba.get_node("VisibleOnScreenEnabler2D").free()
		goomba.position = floor_place + way[1]
		scene().add_child(goomba)
		check("a Goomba %s in comes out of the other floor" % way[0], await until(func():
			return is_instance_valid(goomba) and goomba.global_position.x > spot(37, 0).x and goomba.global_position.y < spot(0, 12.7).y, 3.0))
		if is_instance_valid(goomba):
			goomba.queue_free()
		await wait(0.1)
	# Hands full
	var cube: Node2D = scene().cubes()[0]
	cube.global_position = mario().global_position + Vector2(8, -1)
	await wait(0.2)
	await tap("move_up_0")
	gun().wait = 0
	gun().shots.clear()
	gun().shoot(0)
	check("nobody shoots with a cube in their hands", held() and gun().shots.is_empty())
	await tap("move_down_0")

func stays_above(place: Vector2) -> bool:
	mario().velocity = Vector2.ZERO
	mario().global_position = place - Vector2(0, 2)
	await wait(0.4)
	return on_ground() and absf(mario().global_position.y - place.y) < 1.5

func move_mouse(place: Vector2, button := 0) -> void:
	var event: InputEventMouse = InputEventMouseMotion.new()
	event.position = place
	get_viewport().push_input(event, true)
	if button > 0:
		for pressed in [true, false]:
			event = InputEventMouseButton.new()
			event.position = place
			event.button_index = button
			event.pressed = pressed
			get_viewport().push_input(event, true)

func aiming() -> void:
	await enter(1)
	await until(on_ground, 2.0)
	var middle := func() -> Vector2: return gun().middle() - mario().global_position + LocalMultiplayer.seen_at(mario())
	key("move_up_0", true)
	await wait(0.1)
	check("without a mouse the direction being held aims", gun().aim.is_equal_approx(Vector2.UP))
	key("move_up_0", false)
	move_mouse(middle.call() + Vector2(50, -50))
	await wait(0.05)
	move_mouse(middle.call() + Vector2(60, -60))
	await wait(0.1)
	check("the mouse aims", gun().aim.angle_to(Vector2(1, -1)) < 0.1 and gun().aims_with == gun().Aim.MOUSE)
	key("move_right_0", true)
	await wait(5.0)
	check("still so after a while on the keyboard", gun().aims_with == gun().Aim.MOUSE and not MousePlay.steering and absf(mario().velocity.x) >= 0)
	move_mouse(middle.call() + Vector2(-60, -60))
	await wait(0.1)
	check("while the keys move the player the other way", gun().aim.x < -0.5 and mario().input_direction == 1)
	key("move_right_0", false)
	await wait(0.3)
	for button: int in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		gun().wait = 0
		gun().shots.clear()
		move_mouse(middle.call() + Vector2(60, 10), button)
		await wait(0.02)
		check("button %d of the mouse shoots portal %d" % [button, button], gun().shots.size() == 1 and gun().shots[0].index == button - 1 and not MousePlay.steering)
	# A controller
	for motion: Array in [[JOY_AXIS_RIGHT_X, 0.0], [JOY_AXIS_RIGHT_Y, 1.0]]:
		var event := InputEventJoypadMotion.new()
		event.device = 0
		event.axis = motion[0]
		event.axis_value = motion[1]
		Input.parse_input_event(event)
	await wait(0.1)
	check("the second stick is read", gun().read_stick().y > 0.9 or Input.get_connected_joypads().is_empty())
	var back := InputEventJoypadMotion.new()
	back.axis = JOY_AXIS_RIGHT_Y
	back.axis_value = 0.0
	Input.parse_input_event(back)
	# The screen
	TouchControls.enabled = true
	TouchControls.update_visibility()
	await wait(0.2)
	check("a second stick and two portal buttons on the screen", ["aim", "blue", "orange"].all(func(control): return control in TouchControls.shown_controls()))
	var shown := TouchControls.shown_controls()
	for one: String in shown:
		for other: String in shown:
			if one < other and TouchControls.centre_of(one).distance_to(TouchControls.centre_of(other)) < (TouchControls.radius_of(one) + TouchControls.radius_of(other)) * 0.95:
				check("%s and %s overlap" % [one, other], false)
	var stick: Vector2 = TouchControls.centre_of("aim") + TouchControls.origin
	touch(1, stick, true)
	drag(1, stick + Vector2(-20, -20))
	await wait(0.1)
	check("it aims", gun().aim.distance_to(Vector2(-1, -1).normalized()) < 0.1)
	touch(1, stick, false)
	await wait(0.1)
	check("and the aim stays", gun().aim.distance_to(Vector2(-1, -1).normalized()) < 0.1)
	for name: String in ["blue", "orange"]:
		gun().wait = 0
		gun().shots.clear()
		var place: Vector2 = TouchControls.centre_of(name) + TouchControls.origin
		touch(2, place, true)
		touch(2, place, false)
		await wait(0.02)
		check("the %s button shoots" % name, gun().shots.size() == 1 and gun().shots[0].index == int(name == "orange"))
	TouchControls.enabled = false
	TouchControls.update_visibility()

func touch(finger: int, place: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = place
	event.pressed = pressed
	get_viewport().push_input(event, true)

func drag(finger: int, place: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = place
	get_viewport().push_input(event, true)

func every_level() -> void:
	for number in range(1, PortalChamber.count() + 1):
		await enter(number)
		await wait(0.8)
		var kinds := {}
		for part in scene().parts:
			kinds[part.kind] = true
			if part.has("link"):
				check("%s: %s at %s listens to something" % [PortalChamber.name_of(number), part.kind, part.at], scene().parts.any(func(other): return other.outs.any(func(out): return is_same(out, part))))
		check("%s has a player, a flag and a way in" % PortalChamber.name_of(number), not mario().is_dead and mario().is_actually_on_floor() and kinds.has("flag"))
		check("and its beams end somewhere", scene().parts.all(func(part): return not part.kind in ["laser", "bridge"] or not part.is_on or part.path[-1].cells.size() > 0))

func parts_of_a_chamber() -> void:
	check("nine levels", PortalChamber.count() == 9 and PortalChamber.name_of(1) == "1-1" and PortalChamber.name_of(9) == "3-1")
	check("the first is next", PortalChamber.best() == 1)
	await enter(1)
	check("no portal on dark walls", not await shoot(0, spot(13.5, 0.5)))
	check("but on white ones", await shoot(0, spot(3, 1.5)) or await shoot(0, spot(13, 7)) or await shoot(0, spot(5, 6)))
	Global.lives = 3
	# A laser
	await enter(8)
	await enter(2)
	mario().global_position = spot(47.5, 13) - Vector2(0, 1)
	await wait(0.3)
	check("a laser is deadly", mario() == null or mario().is_dead)
	check("the level starts again", await until(func(): return settled() and mario() != null and not mario().is_dead and Global.portal_chamber == 2 and mario().has_node("PortalGun"), 8.0))
	check("without losing a life", Global.lives == 3)
	# Its goal
	await wait(0.8)
	check("the laser opens the door", is_open(51, 6))
	var cube: Node2D = scene().cubes().filter(func(one): return one.global_position.x > spot(30, 0).x)[0]
	cube.global_position = spot(45.5, 13) - Vector2(0, 1)
	await wait(0.2)
	check("a cube in its way closes it", not part_at(51, 6).is_on and part_at(51, 6).body.collision_layer == 2)
	# A grill and a dispenser
	var before: int = scene().cubes().size()
	cube.global_position = spot(33.5, 12)
	await wait(0.1)
	check("a grill takes a cube away", not is_instance_valid(cube) and scene().cubes().size() == before - 1)
	await wait(1.2)
	check("and the dispenser brings another", scene().cubes().size() == before)
	# Gel, as fast as in the original
	await enter(5)
	await until(func(): return scene().gels.size() > 1, 3.0)
	var colours := {}
	for cell in scene().gels:
		for side in scene().gels[cell]:
			colours[scene().gels[cell][side]] = true
	check("blue and orange gel on the walls", colours.has(1) and colours.has(2))
	for x in range(8, 36):
		scene().gels[Vector2i(x, 13)] = {Vector2i.UP: 2}
	mario().global_position = spot(9, 13) - Vector2(0, 1)
	await wait(0.2)
	key("run_0", true)
	key("move_right_0", true)
	var fastest := [0.0]
	await until(func():
		fastest[0] = maxf(fastest[0], mario().velocity.x)
		return mario().global_position.x > spot(35, 0).x, 3.0)
	key("run_0", false)
	key("move_right_0", false)
	check("orange gel makes fast: %d" % fastest[0], fastest[0] > 300)
	for x in range(8, 36):
		scene().gels[Vector2i(x, 13)] = {Vector2i.UP: 1}
	mario().velocity = Vector2.ZERO
	mario().global_position = spot(25, 5)
	await until(func(): return mario().velocity.y < 0, 2.0)
	await until(func(): return mario().velocity.y > 0, 2.0)
	var top: float = (mario().global_position.y - PortalChamber.ORIGIN.y) / 16
	check("blue gel throws back just as high: %.1f" % top, top > 4 and top < 6)
	# White gel makes a dark wall take portals
	scene().gels[Vector2i(20, 13)] = {Vector2i.UP: 3}
	scene().gels[Vector2i(21, 13)] = {Vector2i.UP: 3}
	mario().velocity = Vector2.ZERO
	mario().global_position = spot(18, 13) - Vector2(0, 1)
	await wait(0.2)
	check("white gel takes portals", await shoot(0, spot(21, 13)))
	# A faith plate throws in the same curve as the original: 22 blocks far
	await enter(9)
	mario().global_position = spot(10, 13) - Vector2(0, 1)
	await wait(0.1)
	await until(func(): return mario().global_position.y < spot(0, 12).y, 1.0)
	check("a faith plate throws up to the right", mario().velocity.x > 450 and mario().velocity.y < -350)
	check("the goomba runs over the buttons", await until(func(): return part_at(17, 2).is_on or part_at(19, 2).is_on, 6.0))
	# A button on the wall, and a timer
	mario().velocity = Vector2.ZERO
	mario().global_position = spot(28.4, 3) - Vector2(0, 1)
	before = scene().cubes().size()
	await wait(0.1)
	await tap("move_up_0")
	await wait(1.0)
	check("a button on the wall brings a cube", scene().cubes().size() == before + 1)
	# The platform
	await enter(6)
	var platform: Dictionary = part_at(24, 11)
	mario().global_position = platform.body.global_position + Vector2(24, -2)
	var from: float = platform.body.global_position.x
	await wait(1.0)
	check("the platform carries the player to the right", platform.body.global_position.x > from + 40 and absf(mario().global_position.x - platform.body.global_position.x - 24) < 8)
	# Together
	LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, ["keys", "keys2"])
	await enter(1)
	check("two in a level", LocalMultiplayer.players_of(scene()).size() == 2)
	var partner: Player = LocalMultiplayer.players_of(scene())[1]
	partner.global_position = spot(10, 11) - Vector2(0, 1)
	await wait(0.8)
	check("one holds the door for the other", is_open(21, 12))
	LocalMultiplayer.stop()

## Goes to the entry with this name in the list that is open.
func pick(title: TitleScreen, entry: String) -> void:
	var list := title.active_options
	list.selected_index = list.options.find_custom(func(label): return str(label.name) == entry)
	await tap("ui_accept")
	await wait(0.4)

func back() -> void:
	await tap("ui_back")
	await wait(0.4)

func names_in(list: TitleScreenOptions) -> Array:
	return list.options.map(func(label): return str(label.name))

## Below the logo of the title screen.
func ways_of_playing(title: TitleScreen) -> void:
	var ways: TitleScreenOptions = title.get_node("%Options2")
	var stories: TitleScreenOptions = title.portal_stories
	var story: TitleScreenOptions = title.get_node("%StoryOptions")
	check("its ways to play are below the logo", ways.active and names_in(ways) == ["Story", "Chambers", "Challenges", "Marathon", "Race"])
	var room: float = title.get_viewport().get_visible_rect().size.y
	var logo: Sprite2D = title.portal_logo
	var bottom: float = (logo.get_global_transform_with_canvas() * logo.get_rect()).end.y
	for list: TitleScreenOptions in [ways, stories]:
		var first: Control = list.options[0]
		check("%s fits between the logo and the ground: %s, %s, %s" % [list.name, bottom, first.global_position.y, room], list.options.all(func(label): return label.visible) and list.options.back().get_global_rect().end.y <= room - 10)
	await pick(title, "Chambers")
	check("the chambers are a list of nine, open from the start", title.portal_menu.visible and title.portal_menu.rows.size() == 10 and not ways.active)
	check("with credit to the original", title.portal_menu.note.text.to_upper().contains("MAURICE"))
	await back()
	check("and back", ways.active and not title.portal_menu.visible)
	await pick(title, "Story")
	check("the story asks which one", stories.active and not ways.visible and names_in(stories) == ["MARI0", "MARI0LL", "MARI0S"])
	await back()
	check("and back again", ways.active and not stories.visible)
	for id: String in ["MARI0LL", "MARI0S", "MARI0"]:
		await pick(title, "Story")
		await pick(title, id)
		await until(func(): return story.active, 3.0)
		check("%s has the usual menu" % id, story.active and not stories.visible and Global.game_id() == id and Global.current_campaign == Global.PORTAL_GAMES[id] and title.portal_logo.visible)
		await back()
		check("whose way back is the choice", stories.active and not story.visible)
		await back()
	await pick(title, "Challenges")
	await pick(title, "MARI0S")
	var challenges: TitleScreenOptions = title.get_node("CanvasLayer/ChallengeOptions")
	await until(func(): return challenges.active, 3.0)
	check("challenges", challenges.active and Global.game_id() == "MARI0S")
	await back()
	check("back to the choice", stories.active and not challenges.visible)
	await back()
	await pick(title, "Marathon")
	await pick(title, "MARI0")
	var marathon: Control = title.get_node("CanvasLayer/MarathonMode/MarathonSelect")
	await until(func(): return marathon.visible, 3.0)
	check("marathon", marathon.visible and Global.game_id() == "MARI0")
	await back()
	check("back from it", stories.active and not marathon.visible)
	await back()
	await pick(title, "Race")
	check("race", Race.menu.visible and Race.about_racers().m)
	await back()
	await wait(0.3)
	check("back from the race", ways.active and not Race.menu.visible)
	# Every mode has the gun, and none of them the stars.
	var moves: Script = load("res://Scripts/Parts/MoreMoves.gd")
	for mode in ["CAMPAIGN", "CHALLENGE", "BOO_RACE", "MARATHON", "MARATHON_PRACTICE", "RACE"]:
		Global.current_game_mode = Global.GameMode[mode]
		check("%s has the portal gun" % mode, moves.has_portals())
	Global.current_game_mode = Global.GameMode.NONE
	# Another game has no chambers.
	Global.set_game("SMB1")
	title.arrange_ways()
	check("Super Mario Bros. has the four from before", names_in(ways) == ["Story", "Challenges", "Marathon", "Race"] and not ways.get_node("Chambers").visible)
	Global.set_game("MARI0")
	title.arrange_ways()
	# Several players
	title.playing_local = true
	LocalMultiplayer.mode = LocalMultiplayer.Mode.COOP
	title.open_multiplayer_story()
	await wait(0.2)
	check("together there are the story and the chambers", ways.active and names_in(ways) == ["Story", "Chambers"])
	await pick(title, "Story")
	await back()
	check("back to these", ways.active)
	LocalMultiplayer.mode = LocalMultiplayer.Mode.VS
	ways.close()
	title.open_multiplayer_story()
	await wait(0.2)
	check("against each other only the story", stories.active and not ways.visible)
	await back()
	check("and back to the modes", title.multiplayer_menu.visible)
	title.multiplayer_menu.hide()
	title.playing_local = false
	LocalMultiplayer.mode = LocalMultiplayer.Mode.SINGLE
	title.open_ways()
	await wait(0.2)

func its_own_game() -> void:
	SaveManager.write_save_to_file(SaveManager.SAVE_TEMPLATE.duplicate(true).merged({"World": 5, "Level": 2, "Score": 777}, true), SaveManager.save_path("SMB1"))
	Settings.file.gameplay.portal_gun = 0
	var title: TitleScreen = scene()
	check("the title screen remembers it", Global.portal_game and Global.game_id() == "MARI0" and title.portal_logo.visible and Global.world_num == 1)
	var choice: Control = title.get_node("%CampaignSelect")
	# As after Play and Solo
	title.get_node("%Options1").close()
	choice.open()
	await wait(0.2)
	check("it can be chosen", choice.selected_index == choice.PORTALS and choice.campaign[choice.selected_index] == "MARI0")
	await tap("ui_accept")
	await wait(0.4)
	await ways_of_playing(title)
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.world_num = 1
	Global.level_num = 1
	Modifiers.used = false
	title.enter_level()
	await until(func(): return settled() and scene().scene_file_path.ends_with("1-1.tscn") and mario() != null, 12.0)
	await wait(0.4)
	check("1-1 of Super Mario Bros. with a portal gun", scene().scene_file_path.ends_with("SMB1/World1/1-1.tscn") and mario().has_node("PortalGun"))
	gun().shoot_at(0, Vector2(200, 230))
	check("which doesn't spoil the high score", not Modifiers.used)
	var stars: String = Global.achievements
	Global.unlock_achievement(Global.AchievementID.SMB1_CLEAR)
	check("but earns no stars", Global.achievements == stars)
	Global.score = 4321
	Global.world_num = 2
	Global.level_num = 3
	SaveManager.write_save()
	var own := JSONParser.parse_to_dict(SaveManager.save_path("MARI0"))
	var other := JSONParser.parse_to_dict(SaveManager.save_path("SMB1"))
	check("it saves for itself", own.World == 2 and own.Level == 3 and own.Score == 4321)
	Global.set_game("MARI0LL")
	Global.score = 99
	Global.world_num = 3
	SaveManager.write_save()
	own = JSONParser.parse_to_dict(SaveManager.save_path("MARI0"))
	check("each story has its own save", own.World == 2 and own.Score == 4321 and JSONParser.parse_to_dict(SaveManager.save_path("MARI0LL")).World == 3 and JSONParser.parse_to_dict(SaveManager.save_path("SMBLL")).World == 1)
	check("and its own place online", OnlinePlay.level_path("MARI0LL", 9, 1).contains("SMBLL") and not OnlinePlay.checked_game(OnlinePlay.my_game()).is_empty())
	Global.set_game("MARI0")
	Global.world_num = 2
	Global.score = 4321
	check("and leaves the other game alone", other.World == 5 and other.Level == 2 and other.Score == 777)
	Settings.save_settings()
	var file := ConfigFile.new()
	file.load(Settings.SETTINGS_DIR)
	check("the settings remember it", file.get_value("game", "campaign") == "MARI0")
	check("online it has its own name", OnlinePlay.my_game().c == "MARI0" and OnlinePlay.level_key().begins_with("MARI0|") and not OnlinePlay.checked_game(OnlinePlay.my_game()).is_empty())
	LocalMultiplayer.mode = LocalMultiplayer.Mode.VS
	check("against each other there are portals too", load("res://Scripts/Parts/MoreMoves.gd").has_portals())
	LocalMultiplayer.mode = LocalMultiplayer.Mode.SINGLE
	Global.set_game("SMB1")
	check("Super Mario Bros. has none", not load("res://Scripts/Parts/MoreMoves.gd").has_portals() and Global.game_id() == "SMB1")
	PortalChamber.save_progress(4)
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("the menu knows how far the player came", PortalChamber.best() == 4)
	own = JSONParser.parse_to_dict(SaveManager.save_path("MARI0"))
	check("and the story is still there", own.World == 2 and own.Score == 4321)
	Global.world_num = 1
	Global.level_num = 1

## What pressing random buttons for hours found.
func found_by_robots() -> void:
	LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, ["keys", "keys2"])
	await enter(1)
	var two: Array = LocalMultiplayer.players_of(scene())
	var partner: Player = two[1]
	# Dying in a portal
	var way: Node2D = two[0].get_node("PortalGun").doorway
	var mask := partner.collision_mask
	way.take_in(partner, 0)
	check("in a portal other walls count", partner.collision_mask != mask and partner.collision_mask & way.WALLS != 0)
	Global.lives = 5
	partner.die()
	check("dying in it ends that", partner.is_dead and not way.guests.has(partner))
	await wait(0.2)
	check("and nothing is touched any more", partner.collision_mask & (way.WALLS | way.SOLID) == 0)
	await until(func(): return not partner.is_dead, 8.0)
	await wait(0.2)
	check("back in the level everything is as before", not partner.is_dead and partner.collision_mask == mask)
	# The portals of someone who is away
	var gun_of: Node2D = partner.get_node("PortalGun")
	gun_of.portals.assign([{"at": spot(5, 12), "normal": Vector2.UP}, {"at": spot(9, 12), "normal": Vector2.UP}])
	partner.remove_from_group("Players")
	check("their portals are still open", way.open_holes().size() == 2)
	partner.add_to_group("Players")
	gun_of.portals.assign([{}, {}])
	# Leaving with a cube
	var cube: Node2D = scene().add_cube(partner.global_position, [])
	await wait(0.1)
	cube.held_by = partner
	cube.collision_layer = 0
	partner.get_parent().remove_child(partner)
	partner.free()
	await wait(0.2)
	check("a cube falls when its player leaves", cube.held_by == null and cube.collision_layer != 0)
	LocalMultiplayer.stop()
	# From a chamber into another level
	await enter(1)
	Global.current_level = null
	check("a gun can wait for its level", not gun().in_chamber())
	Global.current_level = scene()
	# Starting beside a wall
	LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, ["keys", "keys2", "pad0", "pad1"])
	for place: Array in [["MARI0LL", 1, 2], ["MARI0S", 8, 3]]:
		Global.set_game(place[0])
		Global.current_game_mode = Global.GameMode.CAMPAIGN
		Global.world_num = place[1]
		Global.level_num = place[2]
		await go(OnlinePlay.level_path(place[0], place[1], place[2]))
		await wait(0.5)
		var four: Array = LocalMultiplayer.players_of(scene())
		check("nobody starts in a wall in %s %d-%d" % place, four.size() == 4 and not four.any(LocalMultiplayer.is_in_wall))
	LocalMultiplayer.stop()
	# A pause that nothing can end any more
	get_tree().paused = true
	Global.game_paused = true
	Global.transition_to_scene("res://Scenes/Levels/SMB1/World1/1-1.tscn")
	await until(func(): return settled() and scene().scene_file_path.ends_with("1-1.tscn"), 12.0)
	check("the next level doesn't stay paused", not get_tree().paused and not Global.game_paused)
