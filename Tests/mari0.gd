extends "res://Tests/custom_levels.gd"
## mari0 as its own game (part 20), the parts of its portal levels (part 21), every level once (part 22), and playing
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
	await until(at_title)
	await wait(0.5)
	match part:
		"20": await its_own_game()
		"21": await parts_of_a_chamber()
		"22": await every_level()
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
	gun().aim = (place - gun().middle()).normalized()
	gun().shoot(index)
	await wait(0.1)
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
	1: "l 8.6 12.5; w 14.4; u; ? held; l 13.5 12.5; w 11.35; h -1 0.03; d; t 1.5 open 21 12; w 15; w 17.5; w 24.5; ? right 23; w 34; b 30 3; o 31 13; g 31; t 1 above 7; u; ? held; w 34; b 42 3; g 31; h 1 0.3; w 42.4; ? on 42 7; h 1 0.03; d; z 0.3; w 41 1; w 36; w 35.5; t 1 open 41 12; b 45.5 13; g 31; w 54",
	2: "w 13.5; b 16 9; w 20; k 0.45; o 18 9; t 1 floor; ? above 9.44; k 0.4; o 18 7; t 1 floor; ? above 7.44; w 28; l 28.5 30.5; w 31.5; ? on 31 4; z 1.5; ? cube 22.5 7.4; w 30.3; o 27 13; t 2 on 22 13; w 28; w 35; ? right 33.5; w 39.3; b 39 3; o 38 13; g 38; t 1 above 7; w 38; u; ? held; w 39.3; l 39.4 41.2; h 1 1.05; z 0.3; ? right 47; h 1 0.2; z 0.2; b 45 2; o 49.4 13; t 2 left 47; w 45.4;  w 45.1; b 47.6 2; w 48 2; t 1 above 4.3; h 1 0.03; d; z 0.3; ? cube 49 4.3; w 46; w 45.4; o 45 8; t 1 open 51 6; l 46.6 51; ? above 7; w 52.5; t 1 shut 55 7; w 58.4; j 1 0.5; z 0.4; ? above 4; w 62.5; w 65",
	3: "l 4 7; ? above 4; w 11.6; o 17 2; b 9 13; t 4 gel 16 13; z 0.6; w 10.7; o 14 2; b 12 13; run; g 14; h 1 1.5; walk; ? above 6; w 40.6 9; b 44.9 8; o 42 2; t 8 on 41 12; o 44 2; z 0.3; l 41 43.5; w 60",
	4: "w 5.5 6; z 0.3; h 1 0.35; z 0.4; ? above 6; ? right 6.6; b 10 12; o 14 12; J; h 1 0.2; z 0.25; up; t 2 right 13; t 1 above 3.6; b 18 7; t 3 cube 14 11.6 0.7; o 10 12; z 0.5; ? cube 13.5 12 0.7; w 15.5; k 0.45; b 3 4.2; r 15.2; walk; h -1 0.4; h 1 0.22; z 0.6; up; ? left 13.4; g 10; z 0.8; ? left 5; ? above 9.44; w 4.3; o 3 12.9; j 1 0.1; h 1 1.2; ? cube 14 12; ? above 9; b 14.7 12; t 2 on 3 13; t 2 open 20 13; w 2.6; w 5.5 6; z 0.3; h 1 0.35; z 0.4; ? above 6; ? right 6.6; w 9; w 24.5; ? right 22; w 25; u; z 1.2; ? cube 34 13; w 25.6; l 26.2 27.5; w 28.6; ? above 11; b 37 3; o 34 13; t 2 cube 37 13; z 0.3; o 37 13; z 2; b 24 5.2; t 2 on 38 7; t 1 open 22 11; w 25.5; w 24.4; b 23.2 11; w 23.3; J; z 0.2; h 1 0.8; up; ? right 30; w 43; ? right 42; w 49.5; r 51.6; h 1 0.5; up; z 0.4; ? above 10; h 1 0.1; j 1 0.5; z 0.4; ? above 8; w 55.6; ? on 55 7; t 6 gel 48 9; t 4 gel 49 9; b 52 4; o 49 9; t 8 gel 66 10; t 6 gel 66 11; w 59.2; k 0.07; b 66 10.4; z 0.5; w 51; w 47; o 45 11; w 45; J; z 0.3; up; z 1; ? right 60; w 60.3; u; ? held; r 64.6; h 1 0.6; up; z 0.8; ? left 55; w 46; h -1 0.05; d; t 1 on 44 12; w 49.5; r 51.6; h 1 0.5; up; z 0.4; ? above 10; h 1 0.1; j 1 0.5; z 0.4; ? above 8; w 55.6; w 58.4; t 1 open 59 3; j 1 0.6; z 0.4; ? above 4; w 74",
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

func its_own_game() -> void:
	SaveManager.write_save_to_file(SaveManager.SAVE_TEMPLATE.duplicate(true).merged({"World": 5, "Level": 2, "Score": 777}, true), SaveManager.save_path("SMB1"))
	Settings.file.gameplay.portal_gun = 0
	var title: TitleScreen = scene()
	check("the title screen remembers it", Global.portal_game and Global.game_id() == "MARI0" and title.portal_logo.visible and Global.world_num == 1)
	var choice: Control = title.get_node("%CampaignSelect")
	choice.open()
	await wait(0.2)
	check("it can be chosen", choice.selected_index == choice.PORTALS and choice.campaign[choice.selected_index] == "MARI0")
	await tap("ui_accept")
	await wait(0.4)
	check("and has its own menu", title.portal_menu.visible and title.portal_menu.rows.size() == 3)
	title.portal_menu.go_to("chambers")
	check("with nine levels, open from the start", title.portal_menu.rows.size() == 10)
	title.portal_menu.go_to("home")
	title.portal_menu.choose_story()
	await wait(0.2)
	check("the story has the usual menu", title.get_node("%StoryOptions").visible)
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
