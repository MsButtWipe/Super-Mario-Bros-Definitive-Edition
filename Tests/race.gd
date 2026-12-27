extends "res://Tests/battle.gd"
## Races: the menus, computer players, several players and every level.
## godot --headless --path . res://Tests/race.tscn -- --online-here --part=1 (to 5, and 11 to 16 for every level)

const Map := preload("res://Scripts/Parts/LevelMaps.gd")
const PARTS := 6

func run(part: String) -> void:
	PORT += 200
	match int(part):
		1:
			plans()
			await race_menus()
		2: await alone()
		3: await one_device()
		4: await race_with_a_friend()
		5: await race_as_a_guest()
		_: await all_of_them(int(part) - 11)

func racing() -> bool:
	return settled() and scene() is Level and Race.playing and Race.started and Race.my_player() != null

func to_title(campaign := "SMB1") -> void:
	Global.current_campaign = campaign
	Settings.file.game.campaign = campaign
	await go("res://Scenes/Levels/TitleScreen.tscn")

## Straight into a race through this level.
func race(level: String, bots := 7) -> bool:
	Race.set_option("choice", Race.Choice.HOST)
	Race.set_option("level", level)
	Race.set_option("bots", bots)
	Race.begin()
	return await until(racing, 20)

func plans() -> void:
	var all: Array = Race.all_levels()
	check("every level can be raced, Boo's too", all.size() == 172 and all.filter(Race.is_boo).size() == 24)
	check("and has a name", Race.label("SMBLL/World13/13-2") == "Lost Levels D-2" and Race.label("SMB1/YouVSBoo/Boo1-1") == "Super Mario Bros. Boo 1-1" if "SMB1/YouVSBoo/Boo1-1" in all else false)
	var usual := []
	for strength in 3:
		var times := []
		for level: String in all:
			Race.level = level
			Race.route = Map.route_of(level)
			for i in 4:
				var racer := {"plan": [], "finish": -1.0}
				Race.plan_run(racer, hash([i, level]), strength)
				times.append(racer.finish / Race.route.time)
				if Race.run_of(racer, 0.0) != 0.0 or not is_equal_approx(Race.run_of(racer, racer.finish), Race.route.time):
					check("%s begins and ends" % level, false)
		times.sort()
		usual.append(times[times.size() / 2])
		print("strength %d: %.2f to %.2f times a perfect run, usually %.2f" % [strength, times[0], times[-1], usual[-1]])
	check("stronger ones are faster", usual[0] > usual[1] and usual[1] > usual[2] and usual[2] > 1.0)
	var one := {"plan": [], "finish": -1.0}
	var two := one.duplicate(true)
	Race.plan_run(one, 99, 1)
	Race.plan_run(two, 99, 1)
	check("the same seed gives the same run", one.finish == two.finish and one.plan == two.plan)

func race_menus() -> void:
	await to_title()
	var entry: Node = scene().get_node("%Options2")
	check("Race is the fourth way to play", entry.options.size() == 4 and entry.options[3].text == "MENU_RACE" and entry.options.all(func(label): return label.visible))
	entry.selected_index = 3
	entry.option_4_selected.emit()
	await wait(0.2)
	var menu: Node = Race.menu
	check("its menu opens", menu.visible and menu.page == "home")
	for choice in 3:
		Race.set_option("choice", choice)
		menu.build()
		check("way %d of choosing explains itself" % choice, menu.page_note() != "" and not menu.page_note().begins_with("RACE") and menu.rows.any(func(row): return row.text == "RACE_LEVEL") == (choice == 0))
	Race.set_option("bots", 7)
	menu.change_bots(1)
	check("there are at most eight", menu.bots() == 0)
	menu.change_bots(-1)
	check("seven of them computers", menu.bots() == 7)
	Race.set_option("choice", 0)
	menu.build()
	menu.choose_level()
	var seen := {}
	for game in 4:
		for world in menu.worlds() + 1:
			for i in menu.choices().size():
				seen[menu.now_chosen()] = true
				menu.change_number(1)
			menu.change_world(1)
		menu.change_game(1)
	check("every level can be found (%d)" % seen.size(), seen.size() == 172)
	menu.read("SMB1/World1/1-2")
	menu.refresh()
	check("with its picture", menu.picture.visible and menu.part.atlas != null and menu.now_chosen() == "SMB1/World1/1-2")
	menu.take()
	check("and taken", menu.page == "home" and Race.chosen_level() == "SMB1/World1/1-2")
	menu.step_back()
	await wait(0.2)
	check("back leads to the ways to play", not menu.visible and entry.active)
	# Voting
	scene().open_race()
	Race.set_option("choice", Race.Choice.VOTE)
	Race.begin()
	check("four levels to vote for", menu.page == "vote" and Race.options.size() == 4 and Race.vote_left == INF)
	menu.step_back()
	check("which can be called off", menu.page == "home" and not Race.voting and not Race.active)
	Race.begin()
	var options: Array = Race.options.duplicate()
	menu.rows[2].action.call()
	check("everyone votes at once then", not Race.voting and Race.level in options and Race.picks.size() == 8 and menu.page == "drawn")
	check("the level starts", await until(racing, 20) and Map.name_of(scene().scene_file_path) == Race.level and not menu.visible)
	Race.quit()
	check("and can be left", await until(at_title, 15) and not Race.active and not Race.playing)
	Race.set_option("choice", Race.Choice.ALL)
	scene().open_race()
	Race.begin()
	check("any level can be picked", menu.page == "pick" and Race.options.is_empty())
	menu.read("SMBLL/World9/9-1")
	menu.take()
	check("one of the picks is drawn", Race.level in Race.picks.values() and Race.picks[0] == "SMBLL/World9/9-1" and menu.page == "drawn" and menu.drawn_by < 8)
	await until(racing, 20)
	Race.quit()
	await until(at_title, 15)

func alone() -> void:
	await to_title()
	Race.begin.call_deferred()
	Race.set_option("level", "SMB1/World1/1-1")
	Race.set_option("bots", 7)
	check("the level is there", await until(func(): return settled() and scene() is Level and Race.counting, 20))
	var player: Player = Race.my_player()
	check("nobody moves before it starts", player.state_machine.state.name == "Freeze" and Race.clock == 0.0 and Race.hud.visible)
	check("then it does", await until(racing, 6) and player.state_machine.state.name == "Normal")
	await wait(1.5)
	var runners: Array = Race.racers.filter(func(racer): return is_instance_valid(racer.runner))
	check("seven computers run along", runners.size() == 7 and runners.all(func(racer): return racer.runner.visible))
	check("and get ahead", runners.any(func(racer): return racer.runner.position.x > player.global_position.x + 32) and Race.place_of(0) == 8)
	check("they are told apart", Race.name_of(0) == tr("BATTLE_YOU") and Race.name_of(3) == "CPU 3")
	var before := player.global_position
	player.global_position.x += 40
	await wait(0.6)
	var spot := player.global_position
	player.die(true)
	check("falling costs no life", await until(func(): return not player.is_dead and player.state_machine.state.name == "Normal", 5) and Global.lives >= 3 and scene() is Level)
	check("and I come back where I was safe", player.global_position.distance_to(spot) < 48 or player.global_position.distance_to(before) < 48)
	await wait(0.5)
	check("standing", not player.is_dead and player.is_on_floor())
	get_tree().root.find_children("*", "GameHUD", true, false)[0].activate_pause_menu()
	await wait(0.3)
	var paused: float = Race.clock
	await wait(0.5)
	check("a pause stops the clock", Race.clock == paused and get_tree().paused)
	get_tree().call_group("StoryPauses", "close")
	await wait(0.2)
	var pole: Node = scene().find_children("EndFlagpole*", "", true, false)[0]
	player.global_position = pole.global_position + Vector2(-20, -40)
	player.velocity.x = 100
	Input.action_press("move_right_0")
	check("the flagpole is the end", await until(func(): return Race.racers[0].finish > 0, 5))
	Input.action_release("move_right_0")
	check("I am first", Race.place_of(0) == 1 and Race.over and Race.wins.get(Race.name_of(0)) == 1)
	check("the results come", await until(func(): return Race.menu.visible and Race.menu.page == "result", 25))
	check("with everyone's time", Race.menu.results.size() == 8 and Race.menu.results.all(func(label): return ":" in label.text) and Race.menu.results[0].text.contains("(1)"))
	Race.menu.step_back()
	check("which don't go away by accident", Race.menu.visible)
	Race.menu.rows[0].action.call()
	check("another one", await until(racing, 20) and Race.racers[0].finish < 0 and not get_tree().paused)
	Race.quit()
	await until(at_title, 15)
	# The axe
	check("a castle", await race("SMB1/World1/1-4"))
	player = Race.my_player()
	var axe: Node = scene().find_children("CastleBridge*", "", true, false)[0]
	player.is_invincible = true
	player.global_position = axe.get_node("Axe").global_position + Vector2(0, 7) if axe.has_node("Axe") else axe.global_position
	check("ends at the axe", await until(func(): return Race.racers[0].finish > 0, 5))
	check("with the results", await until(func(): return Race.menu.visible and Race.menu.page == "result", 25) and Global.current_game_mode == Global.GameMode.RACE)
	Race.menu.go_to("home")
	Race.menu.step_back()
	check("changing something leads back too", Race.menu.page == "result")
	# Boo
	var boo_level: String = Race.all_levels().filter(Race.is_boo)[0]
	check("a race without Boo in his own level", await race(boo_level))
	var handler: BooRaceHandler = scene().find_children("*", "BooRaceHandler", true, false)[0]
	check("others replace him", not handler.boo.visible and Global.current_game_mode == Global.GameMode.RACE and TimedBooBlock.can_tick)
	await wait(1.0)
	check("and run", Race.racers.filter(func(racer): return is_instance_valid(racer.runner)).size() == 7)
	Race.quit()
	check("back to the title", await until(at_title, 15))
	check("saves are allowed again", Global.current_game_mode != Global.GameMode.RACE)

func one_device() -> void:
	for count in [2, 8]:
		await to_title()
		var menu: MultiplayerMenu = scene().multiplayer_menu
		menu.open()
		menu.activate_row(MultiplayerMenu.LOCAL)
		menu.show()
		menu.show_modes()
		var entry := MultiplayerMenu.MODES.size()
		check("Local has it too", menu.rows[entry].text.to_upper().contains(tr("MENU_RACE").to_upper()))
		menu.selected_index = entry
		menu.player_count = count
		menu.show_joining()
		var devices: Array[String] = []
		for i in count:
			devices.append(["keyboard", "keyboard2"][i] if i < 2 else str(i))
		menu.devices = devices
		menu.start()
		await wait(0.2)
		check("%d players get to its menu" % count, Race.menu.visible and LocalMultiplayer.player_count() == count and Race.menu.rows.any(func(row): return row.text == "RACE_CHARACTERS"))
		check("computers fill the rest", await race("SMB1/World1/1-1", 7) and Race.racers.size() == 8 and Race.racers.filter(func(racer): return racer.bot).size() == 8 - count)
		check("everyone has their own picture", LocalMultiplayer.is_split())
		var here: Array = LocalMultiplayer.players_of(scene())
		check("all are there", here.size() == count)
		await wait(0.5)
		var pole: Node = scene().find_children("EndFlagpole*", "", true, false)[0]
		var second: Player = here.filter(func(one): return one.player_id == 1)[0]
		second.global_position = pole.global_position + Vector2(-12, -40)
		second.velocity.x = 100
		check("the first at the goal wins", await until(func(): return Race.over, 6) and Race.order()[0] == 1 and Race.racers[1].finish > 0)
		check("everyone else is ranked", await until(func(): return Race.menu.visible and Race.menu.page == "result", 25) and Race.menu.results.size() == 8)
		Race.set_option("choice", Race.Choice.VOTE)
		Race.begin()
		check("each one votes", Race.voters.size() == count and Race.menu.page == "vote" and Race.menu.page_note().contains(Race.name_of(0)))
		for i in count:
			Race.menu.rows[i % 4].action.call()
		check("until all have", not Race.voting and await until(racing, 20))
		Race.quit()
		await until(at_title, 15)
		LocalMultiplayer.stop()

func race_with_a_friend() -> void:
	await to_title()
	check("hosting", OnlinePlay.host("Host", PORT) == "")
	scene().open_lobby()
	friend = await a_friend()
	await wait(0.2)
	check("the room has it", scene().online_menu.rows.any(func(row): return row.text == "MENU_RACE"))
	scene().open_race()
	Race.set_option("choice", Race.Choice.VOTE)
	Race.set_option("bots", 3)
	Race.begin()
	check("the friend is asked", await until(func(): return heard("vote") != {}) and heard("vote").o.size() == 4 and heard("vote").p.size() == 2 and Race.racers.size() == 5)
	for wrong in [{"k": "pick"}, {"k": "pick", "l": "x"}, {"k": "pick", "l": 4}, {"k": "fin", "c": 5}, {"k": 5}, {}]:
		tell({"t": "r"}.merged(wrong))
	await wait(0.3)
	check("nonsense doesn't count", Race.voting and Race.picks.is_empty() and Race.racers[1].finish < 0)
	Race.pick(Race.options[0])
	check("I voted, the friend not yet", Race.voting and Race.menu.page_note().begins_with(tr("RACE_WAITING")))
	tell({"t": "r", "k": "pick", "l": Race.options[0]})
	check("then it starts for both", await until(func(): return heard("go") != {}) and heard("go").l == Race.level)
	check("here as well", await until(racing, 25) and Race.online and Race.racers[1].name == "Friend")
	get_tree().root.find_children("*", "GameHUD", true, false)[0].activate_pause_menu()
	var before: float = Race.clock
	await wait(0.6)
	check("nobody can pause the others", Race.clock > before + 0.4)
	get_tree().call_group("StoryPauses", "close")
	tell({"t": "r", "k": "fin", "c": 1e40})
	await wait(0.2)
	check("no impossible times", Race.racers[1].finish < 0)
	tell({"t": "r", "k": "fin", "c": 12.5})
	check("the friend is there", await until(func(): return Race.racers[1].finish == 12.5) and Race.last_call < 31 and not Race.over)
	Race.last_call = 0.3
	check("my time runs out", await until(func(): return Race.over and Race.menu.visible, 5) and Race.order()[0] == 1 and heard("end") != {})
	got.clear()
	Race.set_option("choice", Race.Choice.HOST)
	Race.set_option("level", "SMBS/World1/1-1")
	check("no portals without mari0", not Race.my_player().has_node("PortalGun"))
	Global.set_game("MARI0")
	Race.menu.rows[0].action.call()
	check("another one for both", await until(func(): return heard("go") != {}) and heard("go").l == "SMBS/World1/1-1" and await until(racing, 25))
	await wait(0.1)
	check("in mari0 with portals, which the friend is told", heard("go").m == true and Race.my_player().has_node("PortalGun"))
	Global.set_game("SMB1")
	tell({"t": "r", "k": "gone"})
	check("the friend gives up", await until(func(): return Race.racers[1].gone))
	Race.menu.show_result()
	check("no other race while I still run", not Race.menu.rows.any(func(row): return row.text == "RACE_AGAIN"))
	Race.reached(Race.my_player())
	check("so I am the last one", Race.menu.rows[0].text == "RACE_AGAIN" and Race.over and Race.racers[0].finish > 0)
	Race.quit()
	await until(at_title, 15)
	check("the room stays", OnlinePlay.in_room())
	OnlinePlay.leave()
	friend.close()

func race_as_a_guest() -> void:
	await to_title()
	friend = ENetMultiplayerPeer.new()
	friend.set_bind_ip("127.0.0.1")
	friend.create_server(PORT, 4)
	OnlinePlay.join("127.0.0.1", PORT, "Guest")
	await until(func(): return heard_t("hello"))
	tell({"t": "welcome", "id": 2, "players": [{"id": 1, "name": "Boss"}], "pick": true, "by": 0, "g": {}, "levels": true, "max": 8})
	check("in the room", await until(OnlinePlay.in_room))
	await wait(0.2)
	scene().open_lobby()
	await wait(0.2)
	check("only the host starts races", not scene().online_menu.rows.any(func(row): return row.text == "MENU_RACE"))
	var about := {"t": "r", "seed": 7, "p": [[1, "Boss", 1], [2, "Guest", 0]], "b": 2, "s": 1}
	for wrong in [{"k": "go"}, {"k": "go", "l": "res://x", "by": -1}, {"k": "go", "l": "SMB1/World1/1-1", "by": -1, "p": [[1]]}, {"k": "go", "l": "SMB1/World1/1-1", "by": -1, "b": 50}, {"k": "vote", "o": ["a", "b", "c", "d"], "w": 5}, {"k": "fin", "i": 0, "c": 5}, {"k": "end", "c": 1}]:
		tell(wrong.merged(about))
	await wait(0.4)
	check("nonsense starts nothing", not Race.active and not Race.voting)
	tell({"k": "vote", "o": [], "w": 60}.merged(about))
	check("I am asked for a level", await until(func(): return Race.menu.visible and Race.menu.page == "pick") and Race.vote_left > 50)
	Race.menu.read("SMB1/World2/2-1")
	Race.menu.take()
	check("the host hears mine", await until(func(): return heard("pick") != {}) and heard("pick").l == "SMB1/World2/2-1")
	tell({"k": "go", "l": "SMB1/World2/2-1", "by": 1, "m": true}.merged(about))
	check("it was drawn", await until(func(): return Race.menu.page == "drawn") and Race.menu.page_note().contains("Guest"))
	check("and starts", await until(racing, 25) and Race.me == 1 and not Race.in_charge and Race.racers.size() == 4)
	await wait(0.1)
	check("with portals, as the host is playing mari0", Race.my_player().has_node("PortalGun") and Global.current_campaign == "SMB1")
	tell({"t": "r", "k": "fin", "i": 0, "c": 20.25})
	check("the host is there", await until(func(): return Race.racers[0].finish == 20.25))
	Race.reached(Race.my_player())
	check("the host hears about me", await until(func(): return heard("fin") != {}) and heard("fin").c > 0)
	check("I wait for the end", not Race.over)
	tell({"t": "r", "k": "end", "c": -1})
	check("which comes", await until(func(): return Race.over))
	friend.close()
	OnlinePlay.leave()
	await wait(0.3)
	check("without the host I can go on alone", Race.in_charge and not Race.online and Race.playing)
	Race.quit()
	check("and leave", await until(at_title, 15) and not Race.active)

## Every level begins, with an end to reach and the computers at its start.
func all_of_them(share: int) -> void:
	await to_title()
	var all: Array = Race.all_levels()
	for i in all.size():
		if i % PARTS != share:
			continue
		Race.set_option("choice", 0)
		Race.set_option("level", all[i])
		Race.set_option("bots", 7)
		Race.begin()
		var there: bool = await until(func(): return settled() and scene() is Level and Map.name_of(scene().scene_file_path) == all[i] and Race.counting, 15)
		var player: Player = Race.my_player() if there else null
		var away := INF
		if player != null:
			Race.counting = false
			Race.started = true
			Race.clock = 0.05
			await get_tree().process_frame
			await get_tree().process_frame
			for racer in Race.racers:
				if is_instance_valid(racer.runner):
					away = minf(away, racer.runner.position.distance_to(player.global_position))
		check("%s begins, computers start %.0f away" % [all[i], away], player != null and away < 140 and Global.current_game_mode == Global.GameMode.RACE)
	Race.quit()
	await until(at_title, 15)

func heard(what: String) -> Dictionary:
	for message in got:
		if message.get("t") == "r" and message.get("k") == what:
			return message
	return {}
