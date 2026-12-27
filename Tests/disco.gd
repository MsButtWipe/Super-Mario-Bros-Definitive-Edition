extends "res://Tests/custom_levels.gd"
## Several players in All Night Nippon: on one device, and online with a friend who is a bare connection.
## godot --headless --path . res://Tests/disco.tscn -- --online-here --part=5 (or 6, or both without it)

func run(part: String) -> void:
	Settings.file.game.campaign = "SMBANN"
	SaveManager.apply_save(SaveManager.load_save("SMBANN"))
	if part in ["", "5"]:
		await disco_here()
	if part in ["", "6"]:
		await disco_online()

func in_disco() -> bool:
	return settled() and scene() is Level and not scene() is TitleScreen and Global.current_level == scene() and not players().is_empty()

func players() -> Array[Player]:
	return LocalMultiplayer.players_of(scene())

func title() -> TitleScreen:
	return scene() as TitleScreen

func worlds() -> Control:
	return title().get_node("CanvasLayer/AllNightNippon/WorldSelect")

func to_menu(for_several := false) -> void:
	await go("res://Scenes/Levels/TitleScreen.tscn")
	title().playing_local = for_several
	title().campaign_selected()
	await wait(0.3)

## The entry in what is open now: the ways to play, or alone the challenges.
func open_ranked() -> void:
	await wait(0.4)
	for menu: TitleScreenOptions in [title().get_node("%Options2"), title().get_node("%ChallengeOptions")]:
		if menu.active:
			menu.selected_index = menu.options.map(func(label): return str(label.name)).find("Ranked")
			await press("ui_accept")
			await wait(0.4)
			return

## World 1 and level 1 are already selected.
func choose_level(count: int) -> void:
	await wait(0.4)
	check("the levels to choose from are shown", worlds().visible)
	await press("ui_accept")
	await wait(0.4)
	await press("ui_accept")
	await wait(0.4)
	await choose_characters(count)
	await until(in_disco, 12.0)
	await wait(0.4)

func start_with(mode: LocalMultiplayer.Mode, devices: Array[String]) -> void:
	await to_menu(true)
	var menu := title().multiplayer_menu
	check("Local asks how to play together", menu.visible and not menu.choosing_place and menu.rows.size() == MultiplayerMenu.MODES.size() + 3)
	menu.selected_index = MultiplayerMenu.MODES.values().find(mode)
	menu.player_count = devices.size()
	menu.show_joining()
	menu.devices = devices
	menu.start()
	await open_ranked()
	await choose_level(devices.size())

func ranks_in_save() -> String:
	return str(SaveManager.load_save("SMBANN").get("Ranks", "")).replace("Z", "")

## Player "id" reaches the flagpole.
func finish(id: int) -> void:
	LocalMultiplayer.end_level(players()[id], true)
	Global.time = 0
	scene().get_node("DiscoLevel").level_finished()
	Global.tally_time()
	await wait(1.0)

func disco_here() -> void:
	await to_menu()
	var ways: TitleScreenOptions = title().get_node("%Options2")
	check("Solo has the usual ways to play", ways.active and ways.options.size() == 4)
	ways.selected_index = 1
	await press("ui_accept")
	await open_ranked()
	check("whose challenges have the levels", worlds().visible and Global.current_game_mode == Global.GameMode.DISCO)
	await press("ui_back")
	await wait(0.3)
	check("and going back leads there", not worlds().visible and title().get_node("%ChallengeOptions").active)

	await start_with(LocalMultiplayer.Mode.VS, ["keys", "keys2"])
	check("two race", in_disco() and players().size() == 2 and Global.current_game_mode == Global.GameMode.DISCO and Global.current_campaign == "SMBANN")
	if not in_disco():
		return
	await finish(1)
	check("the first at the goal wins, without a rank in the save", LocalMultiplayer.wins.slice(0, 4) == [0, 1, 0, 0] and ranks_in_save() == "")
	Global.open_disco_results()
	await wait(0.2)
	Global.get_node("GameHUD/DiscoResults").continue_to_next_level()
	await until(func(): return in_disco() and Global.level_num == 2, 12.0)
	check("the next level goes on with both", Global.level_num == 2 and LocalMultiplayer.wins.slice(0, 4) == [0, 1, 0, 0])

	await start_with(LocalMultiplayer.Mode.COOP, ["keys", "keys2", "pad0"])
	check("three play together", in_disco() and players().size() == 3)
	check("the race's rank is forgotten", DiscoLevel.level_ranks.replace("Z", "") == "")
	var lives: int = Global.lives
	players()[1].die()
	await wait(4.0)
	check("someone lost comes back without costing lives", LocalMultiplayer.living_players().size() == 3 and Global.lives == lives)
	for player in players():
		player.die()
	await until(func(): return not in_disco())
	await until(in_disco, 12.0)
	check("losing everyone starts the level again", in_disco() and players().size() == 3 and Global.level_num == 1)
	await finish(0)
	check("a rank earned together is saved", ranks_in_save() != "")

	await start_with(LocalMultiplayer.Mode.TURNS, ["keys", "keys"])
	check("the first turn", players().size() == 1 and LocalMultiplayer.turn == 0)
	players()[0].die()
	await until(func(): return LocalMultiplayer.turn == 1 and not in_disco())
	await until(in_disco, 12.0)
	check("after losing it's the other's turn", in_disco() and LocalMultiplayer.turn == 1 and players()[0].player_id == 1)

func disco_online() -> void:
	OnlinePlay.host("Me", PORT)
	await friend_comes()
	OnlinePlay.set_others_pick(true)
	await go("res://Scenes/Levels/TitleScreen.tscn")
	var room: OnlineMenu = title().online_menu
	check("the room is open", room.visible and room.page == "room")
	room.play()
	await wait(0.4)
	var ways: TitleScreenOptions = title().get_node("%Options2")
	check("Play has the story and the levels", ways.active and ways.options.map(func(label): return str(label.name)) == ["Story", "Ranked"])
	await open_ranked()
	check("which are shown", worlds().visible)
	await press("ui_back")
	await wait(0.4)
	check("going back leads to the choice", ways.active and not worlds().visible)
	await press("ui_back")
	await wait(0.4)
	check("and going back leads to the room", room.visible and not worlds().visible and OnlinePlay.in_room())
	room.play()
	await open_ranked()
	await choose_level(1)
	check("the host plays it", in_disco() and Global.current_game_mode == Global.GameMode.DISCO)
	check("and the friend is told", latest("start").get("g", {}).get("c") == "SMBANN" and latest("start").g.get("d") == true)
	var id: int = OnlinePlay.players.keys()[0]
	tell({"t": "p", "d": latest("p").d})
	await wait(0.4)
	check("both see each other", is_instance_valid(OnlinePlay.players[id].stand_in))
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("afterwards the room is still there", title().online_menu.page == "room" and OnlinePlay.in_room())
	tell({"t": "p", "d": {"w": ""}})
	tell({"t": "start", "g": {"c": "SMBANN", "w": 2, "l": 1, "q": false, "n": 3, "o": 0, "s": 0, "d": true}})
	await until(in_disco, 12.0)
	await wait(0.3)
	check("a level that the friend picks starts here too", in_disco() and Global.world_num == 2 and Global.current_game_mode == Global.GameMode.DISCO)
	scene().get_node("DiscoLevel").write_final_rank()
	check("without changing the save", ranks_in_save() == "")
	await go("res://Scenes/Levels/TitleScreen.tscn")
	tell({"t": "start", "g": {"c": "SMBANN", "w": 3, "l": 1, "q": false, "n": 3, "o": 0, "s": 0, "d": false}})
	await until(in_disco, 12.0)
	await wait(0.3)
	check("and so does the story", in_disco() and Global.world_num == 3 and Global.current_game_mode == Global.GameMode.CAMPAIGN and not scene().has_node("DiscoLevel"))
	OnlinePlay.leave()
