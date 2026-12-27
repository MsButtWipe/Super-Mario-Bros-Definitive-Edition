extends "res://Tests/custom_levels.gd"
## Everyone's own view of the level, for players on one device.
## godot --headless --path . res://Tests/split_screen.tscn -- --online-here --part=8

const FIRST_LEVEL := "res://Scenes/Levels/SMB1/World1/1-1.tscn"
const DEVICES: Array[String] = ["keys", "keys2", "pad0", "pad1", "pad2", "pad3", "pad4", "pad5"]

func split() -> CanvasLayer:
	return LocalMultiplayer.split

func who(id: int) -> Player:
	return split().player_of(id)

func start(count: int, style: int, mode := LocalMultiplayer.Mode.COOP) -> void:
	Settings.file.gameplay.split_screen = style
	LocalMultiplayer.start(mode, DEVICES.slice(0, count))
	Global.lives = 5
	Level.first_load = true
	await go(FIRST_LEVEL)

func put(id: int, x: float, y := 0.0) -> void:
	who(id).global_position = Vector2(x, y)
	who(id).velocity = Vector2.ZERO
	who(id).recenter_camera()

## Every player can be seen in their own view.
func all_seen() -> bool:
	for group in split().groups:
		for id: int in group:
			var place: Rect2 = split().places[split().groups.find(group)]
			if not place.grow(-4).has_point(split().seen_at(id, who(id).global_position)):
				return false
	return true

func camera_x(view: int) -> float:
	return split().views[view].camera.global_position.x

func run(_part: String) -> void:
	await menu()
	await start(2, 0)
	put(1, 700.0)
	await wait(0.1)
	var ahead: Array = LocalMultiplayer.markers.markers()
	check("someone outside of a shared picture gets a marker", ahead.size() == 1 and ahead[0].way.y == 0 and ahead[0].way.x == signf(float(ahead[0].text) - 1.5))
	put(1, who(0).global_position.x)
	await wait(0.1)
	check("which goes away with them back", LocalMultiplayer.markers.markers().is_empty())
	check("None keeps one picture", not split().active and not split().visible and not LocalMultiplayer.is_split())
	Settings.file.gameplay.split_screen = 1
	await wait(0.2)
	check("it can be changed in the middle of a level", split().active)
	check("Dynamic shares one picture up close", split().groups.size() == 1 and split().views[0].rect.visible and not split().blend.visible)
	# The players must see the same spot right before and after it splits.
	put(0, 300.0)
	put(1, 426.0)
	await wait(0.15)
	var before := camera_x(0)
	check("almost too far is still one", split().groups.size() == 1)
	put(1, 431.0)
	await wait(0.15)
	check("a little further is two", split().groups.size() == 2 and split().blend.visible)
	check("and nothing jumps (%.1f, %.1f, %.1f)" % [before, camera_x(0), camera_x(1)], absf(camera_x(0) - before) < 5 and absf(camera_x(1) - camera_x(0)) < 5)
	put(1, 1500.0)
	await wait(0.2)
	check("far apart, both are seen", split().groups.size() == 2 and all_seen())
	check("so nothing has to point to them", LocalMultiplayer.markers.markers().is_empty())
	check("nobody is pulled along", absf(who(0).global_position.x - 300) < 5 and absf(who(1).global_position.x - 1500) < 5)
	await wait(1.2)
	check("not even after a while", absf(who(0).global_position.x - 300) < 5)
	put(0, 1700.0)
	await wait(0.2)
	check("they can swap sides", split().groups.size() == 2 and all_seen())
	put(0, -400.0)
	await wait(0.2)
	check("the level still has a left edge", who(0).global_position.x >= -250)

	who(1).die()
	await wait(0.3)
	check("a lost player's view waits", LocalMultiplayer.living_players().size() == 1 and split().active and camera_x(1) > 1000)
	await until(func(): return LocalMultiplayer.living_players().size() == 2, 8.0)
	await wait(0.2)
	check("they come back next to the other, in one picture", LocalMultiplayer.living_players().size() == 2 and split().groups.size() == 1)

	put(1, 1500.0)
	await wait(0.1)
	LocalMultiplayer.end_level(who(1), true)
	await wait(0.2)
	check("the end of a level is one picture, of whoever got there", not split().active and absf(get_viewport().get_camera_2d().global_position.x - 1500) < 60)
	check("with the usual background", split().usual.all(func(item): return item.visibility_layer == 1))

	await start(2, 2, LocalMultiplayer.Mode.VS)
	check("Static is split from the start", split().active and split().groups.size() == 2 and split().views[0].rect.visible and split().views[1].rect.visible)
	check("in halves", split().places[0].size == split().places[1].size and split().places[0].get_area() * 2 == split().screen().x * split().screen().y)
	check("sharp in any size", get_tree().root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	put(0, -200.0)
	put(1, 700.0)
	await wait(0.2)
	check("both are seen", all_seen())
	get_tree().root.content_scale_size = Vector2i(426, 240)
	await wait(0.2)
	check("next to each other on a wide screen", split().places[1].position == Vector2(213, 0) and split().zoom == 1.0 and all_seen())
	check("then the picture is drawn as usual", get_tree().root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT)
	get_tree().root.content_scale_size = Vector2i(256, 240)

	await wait(0.2)
	var pointing: Array = LocalMultiplayer.markers.markers()
	check("each half points to the other player", pointing.size() == 2 and pointing.any(func(it): return it.text == "2" and it.way == Vector2.RIGHT and it.at.y < 120) and pointing.any(func(it): return it.text == "1" and it.way == Vector2.LEFT and it.at.y > 120))

	await start(3, 2)
	check("three players get quarters, with one free", split().places.size() == 3 and split().places[2] == Rect2(0, 120, 128, 120))
	await start(4, 2)
	put(1, 300.0)
	put(2, 900.0)
	put(3, 1500.0)
	await wait(0.2)
	check("four players get quarters", split().places.size() == 4 and split().places[3] == Rect2(128, 120, 128, 120) and all_seen())
	Settings.file.gameplay.split_screen = 1
	# It started at the checkpoint that someone passed before.
	put(0, -200.0)
	put(1, -180.0)
	put(2, 1480.0)
	await wait(0.3)
	check("Dynamic keeps two pairs in two views", split().groups.size() == 2 and split().blend.visible and all_seen())
	put(1, 600.0)
	await wait(0.3)
	check("and gives everyone a quarter when they are all over the place", split().groups.size() == 4 and not split().blend.visible and all_seen())

	await start(8, 2)
	check("eight players all start inside of the level", range(8).all(func(id): return who(id) != null and who(id).global_position.x > -256))
	for id in 8:
		put(id, 100.0 + id * 250)
	await wait(0.3)
	check("and get three rows", split().places.size() == 8 and split().places[7].position.is_equal_approx(Vector2(256.0 / 3, 160)) and all_seen())
	check("with lines between them", split().lines.all(func(line): return line.visible))
	get_tree().root.content_scale_size = Vector2i(426, 240)
	await wait(0.2)
	check("or two on a wide screen", split().places[7].position == Vector2(319.5, 120) and all_seen())
	get_tree().root.content_scale_size = Vector2i(256, 240)
	await start(5, 2)
	await wait(0.2)
	check("five players get two rows", split().places[4].position.y == 120 and all_seen())
	await start(4, 1)
	put(0, -200.0)
	put(1, 600.0)
	put(2, 1480.0)
	put(3, 1500.0)
	await wait(0.3)
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Modifiers.finished_games["SMB1"] = true
	Modifiers.choose("flip", 1)
	await wait(0.1)
	var flipped: Array = LocalMultiplayer.markers.markers()
	check("in a mirrored level the markers turn around too", Modifiers.mirrored() and flipped.any(func(it): return it.view.position == Vector2.ZERO and it.text == "4" and it.way == Vector2.LEFT and it.at.x > 128))
	Modifiers.turn_all_off()

	get_tree().paused = true
	Settings.file.gameplay.split_screen = 0
	await wait(0.2)
	check("it can be turned off while paused", not split().active)
	Settings.file.gameplay.split_screen = 2
	await wait(0.2)
	check("and on again", split().active and all_seen())
	get_tree().paused = false
	LocalMultiplayer.stop()
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("the picture is as usual afterwards", get_tree().root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT and not LocalMultiplayer.is_split())

func menu() -> void:
	await go("res://Scenes/Levels/TitleScreen.tscn")
	var page: MultiplayerMenu = scene().multiplayer_menu
	page.open()
	page.activate_row(MultiplayerMenu.LOCAL)
	page.show()
	page.show_modes()
	var row := MultiplayerMenu.MODES.size() + 1
	check("None is what everyone starts with", page.rows[row].text.ends_with(tr("DIFFI_SPLIT_0")))
	page.select_row(row)
	page.activate_row(row)
	check("the menu changes it", Settings.file.gameplay.split_screen == 1 and page.rows[row].text.ends_with(tr("DIFFI_SPLIT_1")) and not page.joining)
	page.change_split(-1)
	page.change_split(-1)
	check("in both directions", Settings.file.gameplay.split_screen == 2)
	page.close()
