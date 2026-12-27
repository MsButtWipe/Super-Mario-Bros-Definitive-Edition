extends "res://Tests/custom_levels.gd"
## mari0 as its own game (part 20), what its chambers are made of (part 21), and solving each of them (parts 1-8).
## godot --headless --path . res://Tests/mari0.tscn -- --online-here --part=20

const PortalChamber := preload("res://Scripts/Parts/PortalChamber.gd")

var step := ""

func run(part: String) -> void:
	Settings.file.game.campaign = "MARI0"
	Settings.file.mouse.play = 0
	await go("res://Scenes/Levels/TitleScreen.tscn")
	match part:
		"20": await its_own_game()
		"21": await parts_of_a_chamber()
		_: await solve(int(part))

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
	var end := Time.get_ticks_msec() + seconds * 1000
	var stuck := 0
	var was := Vector2.INF
	while Time.get_ticks_msec() < end:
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

func past_portal() -> Callable:
	var was := [mario().global_position]
	return func():
		var jumped: bool = mario().global_position.distance_to(was[0]) > 40
		was[0] = mario().global_position
		return jumped

func held() -> bool:
	return get_tree().get_nodes_in_group("PortalCubes").any(func(cube): return cube.held_by == mario())

## Brings the cube in the player's hands onto the button at that column.
func bring_to(column: float, from_left := true) -> void:
	var at := spot(column, 0).x + 8
	await walk(at - (15 if from_left else -15))
	key("move_right_0" if from_left else "move_left_0", true)
	await wait(0.03)
	key("move_right_0" if from_left else "move_left_0", false)
	await wait(0.1)
	await tap("move_down_0")
	await wait(0.4)

func is_solved() -> bool:
	return is_instance_valid(scene()) and scene().get("is_done") == true

func door_open() -> bool:
	return scene().doors.a.open

func leave_through(column: float) -> void:
	await walk(spot(column, 0).x + 8, 7.0, is_solved)

func solve(number: int) -> void:
	step = "chamber %d" % number
	await enter(number)
	check("chamber %d starts with the player on the floor" % number, mario().is_actually_on_floor() and not mario().is_dead)
	match number:
		1:
			check("a portal on the far wall", await shoot(0, spot(31, 12)))
			check("and one on the near wall", await shoot(1, spot(1, 12)))
			await walk(spot(0, 0).x, 4.0, past_portal())
			check("over the goo", mario().global_position.x > spot(26, 0).x)
			await leave_through(28)
		2:
			await walk(spot(14, 0).x)
			check("a portal above the ledge", await shoot(0, spot(19.5, 1)))
			await walk(spot(8, 0).x)
			check("one in the floor", await shoot(1, spot(11, 13)))
			await walk(spot(11, 0).x, 4.0, past_portal())
			await walk(spot(21, 0).x, 2.0)
			check("up on the ledge", mario().global_position.y < spot(0, 6).y and mario().global_position.x > spot(18, 0).x)
			await leave_through(26)
		3:
			check("the door is shut", not door_open())
			await walk(spot(8, 0).x + 8 - 14)
			await tap("move_up_0")
			check("up picks up the cube", held())
			await bring_to(16)
			check("on the button it opens the door", door_open() and not held())
			await leave_through(28)
		4:
			await walk(spot(3.6, 0).x)
			check("a portal below", await shoot(0, spot(9, 13)))
			check("and another", await shoot(1, spot(14, 13)))
			await fling(9)
			check("the fall throws the player up to the ledge", mario().global_position.x > spot(18, 0).x and mario().global_position.y <= spot(0, 6).y + 1)
			await leave_through(26)
		5:
			await walk(spot(6, 0).x + 8 - 14)
			await tap("move_up_0")
			check("with the cube", held())
			check("a portal on the block", await shoot(0, spot(28, 12)))
			check("one behind", await shoot(1, spot(1, 12)))
			await walk(spot(0, 0).x, 4.0, past_portal())
			check("both are over the goo", mario().global_position.x > spot(22, 0).x and held())
			await bring_to(25, false)
			check("the door opens", door_open())
			await leave_through(35)
		6:
			await walk(spot(8, 0).x + 8 - 14)
			await tap("move_up_0")
			check("with the cube", held())
			await walk(spot(12, 0).x)
			check("the grill stops shots", not await shoot(0, spot(31, 12)))
			await walk(spot(6, 0).x)
			check("a portal behind the wall", await shoot(0, spot(16.2, 1)))
			check("one on this side", await shoot(1, spot(1, 12)))
			await walk(spot(0, 0).x, 4.0, past_portal())
			await walk(spot(17, 0).x)
			check("both are on the other side", mario().global_position.x > spot(15, 0).x and held())
			await bring_to(20)
			check("the door opens", door_open())
			await leave_through(28)
		7:
			await walk(spot(13, 0).x + 8 - 14)
			await tap("move_up_0")
			await bring_to(21)
			check("one button isn't enough", not door_open() and scene().buttons.filter(func(button): return button.down).size() == 1)
			await walk(spot(14, 0).x)
			check("a portal above the ledge", await shoot(0, spot(3, 1)))
			check("one in the floor", await shoot(1, spot(10, 13)))
			await walk(spot(10, 0).x, 4.0, past_portal())
			await wait(0.8)
			check("up on the ledge", mario().global_position.y < spot(0, 6).y)
			await shoot(1, spot(1, 3)) # or the way down leads back up
			await walk(spot(2, 0).x + 8 + 10)
			await tap("move_up_0")
			check("with the second cube", held())
			await bring_to(18)
			check("both buttons open the door", door_open())
			await leave_through(29)
		8:
			await tap("move_up_0")
			check("with the cube", held())
			await walk(spot(3.85, 0).x)
			check("a portal below", await shoot(0, spot(9, 13)))
			check("and one behind the goo", await shoot(1, spot(16.5, 13)))
			await fling(9)
			check("both land on the ledge", mario().global_position.x > spot(18, 0).x and mario().global_position.y <= spot(0, 6).y + 1 and held())
			await bring_to(24)
			check("the door opens", door_open())
			await leave_through(29)
	check("chamber %d is solved" % number, await until(is_solved, 1.0))
	if number < PortalChamber.count():
		check("the next one follows", await until(func(): return settled() and scene().scene_file_path.ends_with("PortalChamber.tscn") and Global.portal_chamber == number + 1 and mario() != null, 6.0))
	else:
		check("after the last one comes the title screen", await until(func(): return settled() and scene() is TitleScreen, 6.0))
	check("and it stays open", PortalChamber.best() == mini(number + 1, PortalChamber.count()))

## Falls into the first portal and steers to the right after coming out of the second.
func fling(column: float) -> void:
	var out := past_portal()
	# Jumps off the ledge, and then steers in the air to end up in the middle of the portal.
	key("move_right_0", true)
	await wait(0.1)
	await tap("jump_0")
	while not out.call() and not mario().is_dead:
		var gap: float = spot(column, 0).x - mario().global_position.x - mario().velocity.x * 0.12
		key("move_right_0", gap > 2)
		key("move_left_0", gap < -2)
		await get_tree().physics_frame
	key("move_left_0", false)
	key("move_right_0", true)
	await until(func():
		return mario().is_actually_on_floor() or mario().is_dead, 4.0)
	key("move_right_0", false)
	await wait(0.2)

func parts_of_a_chamber() -> void:
	check("eight chambers", PortalChamber.count() == 8)
	check("the first is open", PortalChamber.best() == 1)
	await enter(4)
	await walk(spot(3.6, 0).x)
	check("no portal on dark walls", not await shoot(0, spot(18, 8)))
	check("but on white ones", await shoot(0, spot(9, 13)))
	await enter(1)
	Global.lives = 3
	Settings.file.gameplay.portal_gun = 0
	await walk(spot(16, 0).x, 4.0, func(): return mario() == null or mario().is_dead)
	check("goo is deadly", mario() == null or mario().is_dead)
	check("the chamber starts again", await until(func(): return settled() and mario() != null and not mario().is_dead and Global.portal_chamber == 1 and mario().has_node("PortalGun"), 8.0))
	check("without losing a life", Global.lives == 3)
	await enter(5)
	var cube: Node2D = scene().cubes()[0]
	cube.global_position = spot(14, 11)
	await wait(1.0)
	check("a cube in the goo comes back", cube.global_position.distance_to(cube.start) < 4)
	await enter(6)
	await walk(spot(8, 0).x + 8 - 14)
	await shoot(1, spot(1, 12))
	await tap("move_up_0")
	await walk(spot(16, 0).x)
	check("a grill keeps the cube and the portals", not held() and gun().portals[1].is_empty() and scene().cubes()[0].global_position.distance_to(scene().cubes()[0].start) < 4)
	await enter(3)
	await walk(spot(16, 0).x + 8)
	check("whoever stands on the button opens the door too", door_open())
	await walk(spot(12, 0).x)
	check("until they leave", not door_open())
	# Together
	LocalMultiplayer.start(LocalMultiplayer.Mode.COOP, ["keys", "keys2"])
	await enter(3)
	check("two in a chamber", LocalMultiplayer.players_of(scene()).size() == 2)
	var partner: Player = LocalMultiplayer.players_of(scene())[1]
	partner.global_position = spot(16, 0) * Vector2(1, 0) + Vector2(8, -1)
	await wait(0.3)
	check("one holds the door for the other", door_open())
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
	check("with one chamber at first", title.portal_menu.rows.size() == 2)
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
	check("four chambers are open now", PortalChamber.best() == 4)
	own = JSONParser.parse_to_dict(SaveManager.save_path("MARI0"))
	check("and the story is still there", own.World == 2 and own.Score == 4321)
	Global.world_num = 1
	Global.level_num = 1
