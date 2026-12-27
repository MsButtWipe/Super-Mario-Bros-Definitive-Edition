extends "res://Tests/custom_levels.gd"
## The menus of the title screen in every game: that they fit below the logo (part 40), and where they lead (part 41).
## Every level of All Night Nippon with its red coins, two worlds each (parts 42-45).
## With a window and out=<folder>, part 40 also saves a picture of each.
## godot --headless --path . res://Tests/titles.tscn -- --online-here --part=40

const GAMES := ["SMB1", "SMBLL", "SMBS", "SMBANN", "SMB35", "MARI0", "MARI0LL", "MARI0S"]

var title: TitleScreen = null

func run(part: String) -> void:
	Settings.file.mouse.play = 0
	await go("res://Scenes/Levels/TitleScreen.tscn")
	await until(at_title, 30.0)
	await wait(0.5)
	title = scene()
	if part == "40":
		await everything_fits()
		await sign_below_logo()
	elif part == "41":
		await where_they_lead()
		await story_of_the_night()
	else:
		await levels_of_the_night(int(part) - 42)

func key(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)

func tap(action: String) -> void:
	key(action, true)
	await wait(0.08)
	key(action, false)
	await wait(0.4)

func names_in(list: TitleScreenOptions) -> Array:
	return list.options.map(func(label): return str(label.name))

func pick(list: TitleScreenOptions, entry: String) -> void:
	list.selected_index = names_in(list).find(entry)
	await tap("ui_accept")

func choose_game(id: String) -> void:
	title.forget_looks()
	Global.set_game(id)
	Global.current_game_mode = Global.GameMode.NONE
	await title.update_title()
	title.campaign_selected()
	await wait(0.4)

## The sign below the names of the games ends there, without its shadow.
const LOGO_BOTTOM := 172

func everything_fits() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=")
	for id: String in GAMES:
		await choose_game(id)
		var menus: Array = [title.get_node("%Options1"), title.get_node("%Options2"), title.get_node("%Extras")]
		if id != "SMB35":
			menus += [title.get_node("%StoryOptions"), title.get_node("%ChallengeOptions")]
		if Global.portal_game:
			menus.append(title.portal_stories)
		for menu: TitleScreenOptions in menus:
			for other: TitleScreenOptions in menus:
				other.close()
			if menu.name == "ChallengeOptions":
				title.arrange_challenges()
			menu.open()
			await wait(0.2)
			var rows := menu.get_children().filter(func(child): return child is Label and child.visible)
			# The letters stand in the middle of their row.
			var first: Label = rows[0]
			var letters := first.global_position.y + (first.size.y - 8) / 2
			var last: Label = rows.back()
			var end := last.global_position.y + (last.size.y + 8) / 2
			var room := title.get_viewport().get_visible_rect().size.y
			check("%s: %s fits below the logo: %d <= %d, %d <= %d" % [id, menu.name, LOGO_BOTTOM, letters, end, room - 16], LOGO_BOTTOM < letters and end <= room - 16)
			if out != "":
				get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, menu.name])
			menu.close()

## The setting at the top of Visuals hides the sign in every game, without a restart.
func sign_below_logo() -> void:
	var settings: Control = title.find_children("*", "", true, false).filter(func(node): return node is Control and node.get_script() != null and node.get_script().resource_path.ends_with("/SettingsMenu.gd"))[0]
	var row: Control = settings.find_child("SubTitle", true, false)
	check("it is the first one in Visuals", settings.find_child("Visuals", true, false) != null and row.get_index() == 0 and row.get_parent().owner == settings)
	var shown: Array = []
	for id: String in GAMES:
		await choose_game(id)
		for value: int in [0, 1]:
			row.value_changed.emit(value)
			await wait(0.1)
			if title.get_node("Logo/Logo2").visible == (value == 1) and title.get_node("Logo").visible and title.get_node("Logo").position.y == [-100.0, -120.0][value] and Settings.file.visuals.subtitle == value:
				shown.append(id)
	check("it hides and shows the sign and centers the logo in all games %s" % [shown], shown.size() == GAMES.size() * 2)
	check("on at first", Settings.defaults.visuals.subtitle == 1)

func where_they_lead() -> void:
	# Only what is asked here. Nothing is deleted.
	for path in ["", ".", "res://", "res://Scenes", "user://", "/", "C:/", "Scenes/Levels"]:
		check("\"%s\" is never deleted" % path, not SaveManager.can_delete_folder(path))
	check("a folder inside the saves can be", SaveManager.can_delete_folder("user://test_titles"))
	var ways: TitleScreenOptions = title.get_node("%Options2")
	var challenges: TitleScreenOptions = title.get_node("%ChallengeOptions")
	var story: TitleScreenOptions = title.get_node("%StoryOptions")
	await choose_game("SMB35")
	check("35 has Play on its title screen", ways.active and names_in(ways) == ["Play"] and not Global.battle.menu.visible)
	var play: Label = ways.options[0]
	var middle := title.get_viewport().get_visible_rect().size.x / 2
	check("in the middle of the screen: %s, %s" % [play.get_global_rect(), middle], absf(play.get_global_rect().get_center().x - middle) <= 1)
	await tap("ui_accept")
	check("which opens the setup of a match", Global.battle.menu.visible and not ways.active)
	await tap("ui_back")
	check("and back is Play again", ways.active and not Global.battle.menu.visible)
	await tap("ui_back")
	check("and then the first menu", title.get_node("%Options1").active and not ways.visible)
	await choose_game("SMB1")
	var usual := names_in(ways)
	check("the usual entries start where they always did", absf(ways.options[0].global_position.x - (middle - 36)) <= 1)
	await pick(ways, "Challenges")
	check("the first game has its two challenges", challenges.active and names_in(challenges) == ["BooRace", "ChallengeHunt"])
	await tap("ui_back")
	await choose_game("SMBANN")
	check("All Night Nippon has the same as the first game", ways.active and names_in(ways) == usual and usual == ["Story", "Challenges", "Marathon", "Race"])
	await pick(ways, "Race")
	check("Race opens", Global.race.menu.visible)
	await tap("ui_back")
	await pick(ways, "Marathon")
	var marathon: Control = title.get_node("CanvasLayer/MarathonMode/MarathonSelect")
	check("Marathon opens", marathon.visible)
	await tap("ui_back")
	check("and leads back", ways.active)
	await pick(ways, "Challenges")
	check("its challenges have the ranked levels too", challenges.active and names_in(challenges) == ["BooRace", "ChallengeHunt", "Ranked"])
	await pick(challenges, "Ranked")
	var levels: Control = title.get_node("CanvasLayer/AllNightNippon/WorldSelect")
	check("which are the levels for a rank", levels.visible and Global.current_game_mode == Global.GameMode.DISCO)
	await tap("ui_back")
	check("and lead back to the challenges", challenges.active and Global.current_game_mode != Global.GameMode.DISCO)
	await pick(challenges, "ChallengeHunt")
	var hunt: Control = title.get_node("CanvasLayer/ChallengeHunt/WorldSelect")
	check("Challenge Hunt opens", hunt.visible)
	await tap("ui_back")
	await tap("ui_back")
	await pick(ways, "Story")
	check("Story has a new game and going on", story.active and names_in(story) == ["New Game", "Continue"])

func play_level(mode: Global.GameMode, world: int, level: int) -> void:
	Global.current_campaign = "SMBANN"
	Global.current_game_mode = mode
	Global.second_quest = false
	Global.reset_values()
	Global.clear_saved_values()
	Global.world_num = world
	Global.level_num = level
	Level.first_load = true
	await go(Level.get_scene_string(world, level))
	await wait(0.3)

## Of the level and the parts of it that pipes lead to: the red coins lying around or in blocks, and the egg.
func levels_of_the_night(pair: int) -> void:
	for world in range(1 + pair * 2, 3 + pair * 2):
		for level in range(1, 5):
			var place := "%d-%d" % [world, level]
			var ids := {}
			var eggs := 0
			var stuck := []
			for part: String in ["", "a", "b", "c", "d"]:
				var path := "res://Scenes/Levels/SMBANN/World%d/%s%s.tscn" % [world, place, part]
				if not ResourceLoader.exists(path):
					continue
				var parts: Node = load(path).instantiate()
				var layers := parts.find_children("*", "TileMapLayer", true, false)
				for node in parts.find_children("*", "", true, false):
					if node is RedCoin:
						ids[node.id] = true
						for layer: TileMapLayer in layers:
							var tile := layer.get_cell_tile_data(layer.local_to_map(node.position - layer.position))
							if tile != null and layer.tile_set.get_physics_layers_count() > 0 and tile.get_collision_polygons_count(0) > 0:
								stuck.append(node.id)
					elif node.has_meta("r_coin_id"):
						ids[int(node.get_meta("r_coin_id"))] = true
					elif node is Block and node.item != null and node.item.resource_path.contains("SpinningRedCoin"):
						ids[0] = true
					if node is Block and node.item != null and node.item.resource_path.contains("Egg"):
						eggs += 1
				parts.free()
			var found := ids.keys()
			found.sort()
			check("%s has its five red coins and the egg: %s, %d, in the wall: %s" % [place, found, eggs, stuck], found == [0, 1, 2, 3, 4] and eggs == 1 and stuck.is_empty())
	# Playing one of them.
	await play_level(Global.GameMode.CHALLENGE, 1 + pair * 2, 1)
	check("and is played as a challenge of this game", scene() is Level and Global.current_campaign == "SMBANN" and scene().find_children("*", "Node", true, false).any(func(node): return node is ChallengeNodes) and Global.get_node("GameHUD").visible)

func story_of_the_night() -> void:
	SaveManager.apply_save(SaveManager.load_save("SMBANN"))
	DiscoLevel.level_ranks = "S" + DiscoLevel.level_ranks.substr(1)
	Global.current_game_mode = Global.GameMode.DISCO
	SaveManager.write_save("SMBANN")
	await play_level(Global.GameMode.CAMPAIGN, 1, 1)
	check("the story has no party meter", scene() is Level and scene().find_children("*", "DiscoLevel", true, false).filter(func(node): return not node.is_queued_for_deletion()).is_empty())
	scene().update_next_level_info()
	check("it goes on with the next level", Level.next_level_file_path.contains("SMBANN/World1/1-2"))
	Global.coins = 99
	Global.lives = 3
	Global.coins += 1
	await wait(0.1)
	check("a hundred coins are a life", Global.lives == 4)
	Global.level_num = 2
	SaveManager.write_save()
	var save := SaveManager.load_save("SMBANN")
	check("the story is saved", save.World == 1 and save.Level == 2)
	check("next to the ranks", str(save.Ranks).begins_with("S"))
	await play_level(Global.GameMode.MARATHON_PRACTICE, 5, 3)
	SpeedrunHandler.load_best_times()
	SpeedrunHandler.is_warp_run = false
	SpeedrunHandler.timer = 12.5
	SpeedrunHandler.timer_active = true
	SpeedrunHandler.run_finished()
	Global.open_marathon_results()
	await wait(0.5)
	check("a level's best time is kept, with a gold one to beat", SpeedrunHandler.best_level_warpless_times[4][2] == 12.5 and SpeedrunHandler.LEVEL_GOLD_WARPLESS_TIMES.SMBANN[4][2] == 21)
	get_tree().paused = false
	Global.current_game_mode = Global.GameMode.BOO_RACE
	await go("res://Scenes/Levels/SMB1/YouVSBoo/Boo1-1.tscn")
	check("its Boo races are the first game's, and count for this one", scene() is Level and Global.current_campaign == "SMBANN")
	await play_level(Global.GameMode.DISCO, 1, 1)
	check("for a rank the meter is there", not scene().find_children("*", "DiscoLevel", true, false).is_empty())
	check("lending no lives", Global.current_game_mode == Global.GameMode.DISCO)
	SaveManager.write_save()
	save = SaveManager.load_save("SMBANN")
	check("which leaves the story where it was", save.World == 1 and save.Level == 2)
