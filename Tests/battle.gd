extends "res://Tests/custom_levels.gd"
## Super Mario Bros. 35.
## godot --headless --path . res://Tests/battle.tscn -- --online-here --part=1 (to 7, or the first five without it)
## 8, 9 and 10 only work together: a host and two guests, each a real copy of the game.

func run(part: String) -> void:
	if part in ["", "1"]:
		numbers()
	if part in ["", "2"]:
		await menus()
	if part in ["", "3"]:
		await in_a_level()
	if part in ["", "4"]:
		await with_a_friend()
	if part in ["", "5"]:
		await as_a_guest()

	if part in ["6", "7"]:
		await every_level(0, int(part) - 6, 2)
	if part in ["12", "13", "14", "15"]:
		await every_level(1, int(part) - 12, 4)
	if part in ["16", "17"]:
		await every_level(2, int(part) - 16, 2)
	if part == "11":
		await previews()
	if part in ["8", "9", "10"]:
		await real_copies(int(part) - 8)

## Every level that can come loads, has an end and leads to the next one.
func every_level(game: int, share: int, shares: int) -> void:
	await start_battle()
	var levels: Array[Vector3i] = Battle.level_order(1, game)
	var seen := {}
	for level in levels:
		seen[level] = true
	levels.assign(seen.keys())
	levels.sort()
	check("there are %d of them" % levels.size(), levels.size() == [29, 42, 31][game] and levels.all(func(level): return level.z == game))
	for i in levels.size():
		if i % shares != share:
			continue
		Battle.order.assign([levels[i]])
		Battle.level_index = -1
		Battle.time = 300.0
		Battle.next_level()
		var name := "%d-%d" % [levels[i].x, levels[i].y]
		var there: bool = await until(func(): return battling() and scene().scene_file_path.ends_with("%s/World%d/%s.tscn" % [Battle.GAMES[game], levels[i].x, name]), 15)
		var line: float = Battle.goal_line() if there else 0.0
		# Some start in a short room, and a pipe leads to where the end is.
		var rooms: Array = Battle.LevelMaps.route_of("%s/World%d/%s" % [Battle.GAMES[game], levels[i].x, name]).parts
		var goes_on: bool = rooms.size() > 1 and rooms.all(func(room): return ResourceLoader.exists("res://Scenes/Levels/%s.tscn" % room.scene))
		check("%s begins and has an end at %d, with %d rooms" % [name, int(line), rooms.size()], there and is_finite(line) and (line > 500 or goes_on))
		Battle.my_player().is_invincible = true
	Battle.quit()
	await until(at_title, 15)

func real_copies(number: int) -> void:
	const HERE := 26095
	Global.current_campaign = "SMB35" if number == 0 else "SMB1"
	Settings.file.game.campaign = Global.current_campaign
	await go("res://Scenes/Levels/TitleScreen.tscn")
	if number == 0:
		OnlinePlay.host("Host", HERE)
		check("two others come", await until(func(): return OnlinePlay.players.size() == 2, 30))
		scene().open_lobby()
		await wait(1.0)
		scene().open_online_story()
	else:
		await until(func(): return OnlinePlay.connected, 0.1)
		for attempt in 20:
			if await OnlinePlay.join("127.0.0.1", HERE, "Guest %d" % number) == "":
				break
			await wait(0.5)
		check("comes in", OnlinePlay.in_room())
		scene().open_lobby()
	check("the match starts here", await until(battling, 30))
	Battle.my_player().is_invincible = true
	Battle.my_player().set_physics_process(false)
	check("with three real players", Battle.slots.filter(func(slot): return not slot.bot).size() == 3 and Battle.online)
	await wait(4.0)
	check("whose times are known", range(3).all(func(i): return i == Battle.me or absf(Battle.slots[i].time - Battle.time) < 40 and Battle.slots[i].time > 0))
	if number > 0:
		# Everyone else goes out first, then the host, and then the first guest.
		await until(func(): return not Battle.slots[0].alive, 30)
		check("the host went out", not Battle.slots[0].alive and Battle.playing)
		if number == 1:
			await wait(2.0)
			Battle.time = 0.1
			check("so did I, second", await until(func(): return Battle.place == 2, 8))
			check("and know who won", await until(func(): return Battle.winner != Battle.NOBODY, 8) and Battle.name_of(Battle.winner) == "Guest 2")
		else:
			check("I won", await until(func(): return Battle.winner == Battle.me and Battle.place == 1, 20))
			check("and see it", await until(func(): return Battle.menu.visible and Battle.menu.page == "result", 8))
			Battle.menu.rows[-1].action.call()
			check("the way back leads to the room", await until(at_title, 15) and OnlinePlay.in_room())
		await wait(5.0)
	else:
		for i in range(3, 35):
			Battle.out(i)
		await wait(1.0)
		Battle.time = 0.1
		check("the host goes out third", await until(func(): return Battle.place == 3, 8))
		check("but still counts for the others", await until(func(): return Battle.winner != Battle.NOBODY, 20) and Battle.name_of(Battle.winner) == "Guest 2")
		await until(func(): return Battle.menu.visible, 8)
		await wait(4.0)
	OnlinePlay.leave()

func battling() -> bool:
	return settled() and scene() is Level and Battle.playing and Battle.my_player() != null

## Matches between computers only, without any level.
func numbers() -> void:
	var order: Array[Vector3i] = Battle.level_order(5)
	check("the same seed gives the same levels", order == Battle.level_order(5) and order != Battle.level_order(6))
	check("they begin easy", order[0] == Vector3i(1, 1, 0) and order[1] == Vector3i(1, 2, 0) and order.slice(0, 6).all(func(level): return level.x < 3))
	check("without the mazes", not Vector3i(4, 4, 0) in order and not Vector3i(7, 4, 0) in order and not Vector3i(8, 4, 0) in order)
	check("every level is there", order.all(func(level): return ResourceLoader.exists(OnlinePlay.level_path("SMB1", level.x, level.y))) and Vector3i(8, 3, 0) in order)
	for game in 4:
		var others: Array = Battle.level_order(5, game)
		check("the same with levels %d" % game, others == Battle.level_order(5, game) and others[0].y == 1 and others[1].y == 2 and others.all(func(level): return ResourceLoader.exists(OnlinePlay.level_path(Battle.GAMES[level.z], level.x, level.y))))
		check("from the right games", range(3).all(func(one): return others.any(func(level): return level.z == one) == (one == game or game == Battle.Levels.ALL)))
	check("mixed, they don't always start in the same game", range(20).map(func(seed): return Battle.level_order(seed, 3)[0].z).max() > 0)
	Settings.file.game["battle_levels"] = 2
	check("alone I choose", range(20).all(func(_i): return Battle.drawn_levels() == 2))
	Settings.file.game["battle_levels"] = 4
	var drawn := range(200).map(func(_i): return Battle.drawn_levels())
	check("or it is drawn", range(4).all(func(one): return one in drawn) and drawn.max() == 3)
	Settings.file.game["battle_levels"] = 0
	check("every enemy is there", Battle.KINDS.all(func(kind): return ResourceLoader.exists(Battle.ENEMIES % kind)))
	check("the clock gets faster", Battle.clock_speed(0, 35) == 1.0 and Battle.clock_speed(400, 35) > 1.0 and Battle.clock_speed(0, 3) > 1.0)
	for level in 3:
		Settings.file.game["battle_level"] = level
		var firsts := []
		var tens := []
		var ends := []
		for match_number in 30:
			Battle.online = false
			Battle.in_charge = true
			Battle.me = 0
			Battle.set_up(match_number, [])
			var first := 0.0
			var ten := 0.0
			while Battle.winner == Battle.NOBODY and Battle.match_time < 3000:
				# Alone, the match would end as soon as only computers are left.
				for i in Battle.PLACES:
					Battle.slots[i].bot = true
				Battle.match_time += Battle.BOT_STEP
				step()
				var left: int = Battle.alive_count()
				if first == 0.0 and left < 35:
					first = Battle.match_time
				if ten == 0.0 and left <= 10:
					ten = Battle.match_time
			firsts.append(first)
			tens.append(ten)
			ends.append(Battle.match_time)
		for list in [firsts, tens, ends]:
			list.sort()
		print("level %d: first out %d (%d-%d), ten left %d (%d-%d), over %d (%d-%d)" % [level, firsts[15], firsts[0], firsts[29], tens[15], tens[0], tens[29], ends[15], ends[0], ends[29]])
		check("a match on level %d is neither short nor endless" % level, ends[15] > 300 and ends[29] < 1200 and firsts[15] > 10)
	Battle.active = false
	Settings.file.game["battle_level"] = 1
	var kinds := {}
	for i in 2000:
		kinds[Battle.ITEMS[Battle.random_item()]] = true
	check("every item can come", kinds.size() == 4)

## One step of the computers, without ending the match while there are still several.
func step() -> void:
	Battle.slots[0].bot = true
	Battle.watching_computers = true
	Battle.step_bots(Battle.BOT_STEP)
	Battle.watching_computers = false

func menus() -> void:
	Global.current_campaign = "SMB35"
	Settings.file.game.campaign = "SMB35"
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("the title screen knows the game", at_title() and Global.current_campaign == "SMB35" and scene().battle_logo.visible)
	var select: Node = scene().get_node("%CampaignSelect")
	check("it has its own place", select.campaign.find("SMB35") == 4 and select.campaign_icons.size() == select.campaign.size() and select.campaign_icons[4].region.position.x == 272 and select.campaign_icons[select.PORTALS].region.position.x == 340 and select.campaign_icons[select.CUSTOM].region.position.x == 408)
	check("and its own name", select.get_node("%CampaignNames").get_child(4).text == "CAMPAIGN_SMB35" and select.get_node("%CampaignNames").get_child(5).text == "CAMPAIGN_MARI0" and select.get_node("%CampaignNames").get_child(6) == select.get_node("%Custom"))
	select.with_packs = false
	check("which is skipped for several players on one device", select.next_to(3, 1) == 5 and select.next_to(5, -1) == 3)
	select.with_packs = true
	check("but not otherwise", select.next_to(3, 1) == 4)
	scene().open_battle()
	await wait(0.2)
	check("its menu opens", Battle.menu.visible and Battle.menu.page == "home")
	Battle.menu.change_level(1)
	check("the computers can be stronger", Settings.file.game.battle_level == 2)
	Battle.menu.change_levels(1)
	check("the levels can come from another game", Battle.chosen_levels() == 1 and Battle.menu.rows.any(func(row): return Battle.menu.row_text(row).ends_with(tr("PORTAL_LOST_LEVELS"))))
	Battle.menu.change_levels(-1)
	Battle.menu.change_previews(1)
	check("everyone can be seen", Battle.previews() == Battle.Previews.EVERYONE)
	Battle.menu.change_previews(1)
	Battle.menu.go_to("how")
	Battle.menu.step_back()
	Battle.menu.step_back()
	await wait(0.2)
	check("and goes back to Play", not Battle.menu.visible and scene().get_node("%Options2").active)
	scene().open_battle()
	await wait(0.2)
	Battle.menu.rows[0].action.call()
	check("a battle starts", await until(battling, 15))
	check("in 1-1 or as the seed says", Global.world_num == 1 and Global.level_num == 1 and Global.current_game_mode == Global.GameMode.BATTLE)
	check("with everyone", Battle.alive_count() == 35 and not Battle.online)
	Settings.save_settings()
	var file := ConfigFile.new()
	file.load(Settings.SETTINGS_DIR)
	check("the chosen game is remembered", file.get_value("game", "campaign") == "SMB35")
	Battle.quit()
	check("and it can be left", await until(at_title, 15) and not Battle.active and not Battle.playing and Global.current_campaign == "SMB35")

func start_battle() -> void:
	Battle.begin()
	await until(battling, 15)
	await wait(0.3)
	# Nobody else gets in the way of what is looked at.
	for i in range(1, Battle.PLACES):
		Battle.bot_wait = -1000.0
		Battle.slots[i].time = 300.0

func in_a_level() -> void:
	Settings.file.difficulty.time_limit = 0
	await start_battle()
	var before: float = Battle.time
	await wait(1.0)
	check("the time runs, whatever the settings say", Battle.time < before - 0.7 and Battle.time > before - 1.5 and Global.time == ceili(Battle.time))
	var player: Player = Battle.my_player()
	player.set_physics_process(false)
	before = Battle.time
	var goomba: Enemy = load(Battle.ENEMIES % "Goomba").instantiate()
	goomba.global_position = player.global_position + Vector2(60, 0)
	scene().add_child(goomba)
	await wait(0.1)
	Battle.choose_someone(5)
	var pressure: float = Battle.slots[5].pressure
	goomba.stomped_on(player)
	check("defeating someone gives time", Battle.time > before + 0.7 and Battle.defeated == 1)
	check("and goes to whom I picked", Battle.slots[5].pressure > pressure and Battle.slots[5].blame == 0)
	var koopa: Enemy = load(Battle.ENEMIES % "GreenKoopaTroopa").instantiate()
	koopa.global_position = player.global_position + Vector2(70, 0)
	scene().add_child(koopa)
	await wait(0.1)
	koopa.stomped_on(player)
	await wait(0.2)
	var shells := scene().find_children("*", "Shell", true, false)
	check("a Koopa counts once", Battle.defeated == 2 and shells.size() == 1 and shells[0].has_meta("battle_done"))
	shells[0].die()
	check("and not again with its shell", Battle.defeated == 2)
	Battle.set_aim(Battle.Aim.LEAST_TIME)
	Battle.slots[9].time = 20.0
	check("the one with the least time", Battle.aim() == 9)
	Battle.set_aim(Battle.Aim.MOST_COINS)
	Battle.slots[8].coins = 500
	check("the one with the most coins", Battle.aim() == 8)
	Battle.set_aim(Battle.Aim.ATTACKERS)
	for i in range(1, 35):
		Battle.slots[i].aim = 0 if i == 7 else 1
	check("the one who attacks me", Battle.aim() == 7)
	Battle.step_someone(1)
	check("or anyone, one by one", Battle.aim() == 8 and Battle.aim_mode == Battle.Aim.SOMEONE)
	await wait(0.2)
	Battle.slots[20].alive = true
	var box: Rect2 = Battle.hud.box_of(20)
	check("a tap on a box picks who it is", Battle.use_hud(box.get_center()) and Battle.chosen_one == 20)
	check("a tap on the aim changes it", Battle.use_hud(Battle.hud.aim_box().get_center()) and Battle.aim_mode == Battle.Aim.RANDOM)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Battle.hud.box_of(21).get_center()
	get_viewport().push_input(click, true)
	await wait(0.1)
	check("so does a real click, without steering", Battle.chosen_one == 21 and not MousePlay.steering)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Battle.hud.box_of(22).get_center()
	get_viewport().push_input(touch, true)
	await wait(0.1)
	check("and a finger", Battle.chosen_one == 22)
	Global.coins = 19
	Battle.use_hud(Battle.hud.item_box().get_center())
	check("19 coins buy nothing", Battle.rolling <= 0 and Global.coins == 19)
	Global.coins = 25
	await press("battle_item")
	check("20 coins buy an item", Battle.rolling > 0 and Global.coins == 5)
	Battle.rolling = 0.0
	Battle.use_item("Flower")
	check("such as a flower", await until(func(): return player.power_state.state_name == "Fire"))
	before = Battle.time
	Battle.use_item("Flower")
	check("which is worth time when I have one", Battle.time > before + 14)
	Global.lives += 1
	check("and so is a life", Battle.time > before + 29)
	Global.coins = 150
	check("coins only buy items", Global.coins == 150)
	Battle.use_item("Star")
	check("or a star", player.has_star)
	player.has_star = false
	player.is_invincible = false
	player.star_meter = 0
	await wait(0.2)
	Battle.incoming.clear()
	for kind in Battle.KINDS.size():
		Battle.here.clear()
		Battle.arrive(3, kind)
		Battle.spawn_wait = 0.0
		var arrived: bool = await until(func(): return Battle.incoming.is_empty(), 3)
		var one: Node = null if Battle.here.is_empty() else Battle.here[0]
		check("%s comes in" % Battle.KINDS[kind], arrived and is_instance_valid(one) and one.get_meta("battle_sender") == 3)
		await wait(0.15)
		check("  and stays grey", is_instance_valid(one) and one.find_children("*", "AnimatedSprite2D", true, false).any(func(sprite): return sprite.material is ShaderMaterial and sprite.material.shader == Battle.GREY))
		if is_instance_valid(one):
			var sent: int = Battle.slots.reduce(func(sum, slot): return sum + slot.blamed, 0)
			var defeated: int = Battle.defeated
			one.die()
			check("  and isn't passed on", Battle.defeated == defeated + 1 or KINDS_WITHOUT.has(Battle.KINDS[kind]))
	Battle.here.clear()
	# The end of a level.
	before = Battle.time
	player.set_physics_process(true)
	Global.score = 0
	var time_before: float = Battle.time
	Global.tally_time()
	await wait(0.2)
	check("a finished level gives time instead of taking it", Battle.time > time_before + 13 and Global.time > 0)
	Global.current_level.transition_to_next_level()
	check("then comes the next", await until(func(): return battling() and Global.level_num == 2, 15))
	check("without a save", SaveManager.load_save("SMB1").Level == 1)
	Battle.warped()
	check("a warp pipe leads to the next one of the order too", Global.world_num == Battle.order[2].x and Global.level_num == Battle.order[2].y and LevelTransition.level_to_transition_to.ends_with("%d-%d.tscn" % [Battle.order[2].x, Battle.order[2].y]))
	Battle.slots[4].blame = 0
	Battle.slots[4].blamed = Time.get_ticks_msec()
	Battle.slots[4].coins = 30
	Global.coins = 1
	before = Battle.time
	var left: int = Battle.alive_count()
	Battle.out(4)
	check("knocking someone out gives their coins and time", Battle.kos == 1 and Global.coins == 31 and Battle.time > before + 14 and Battle.slots[4].place == left)
	# Pausing alone stops everything.
	get_tree().root.find_children("*", "GameHUD", true, false)[0].activate_pause_menu()
	await wait(0.3)
	before = Battle.time
	var matched: float = Battle.match_time
	await wait(0.5)
	check("pausing alone stops everything", Battle.time == before and Battle.match_time == matched)
	get_tree().call_group("StoryPauses", "close")
	await wait(0.2)
	Battle.time = 0.3
	check("without time I'm out", await until(func(): return not Battle.i_am_alive, 5) and Battle.place > 0)
	check("and see how it ended", await until(func(): return Battle.menu.visible, 8) and Battle.menu.page == "result")
	check("which is remembered", Battle.records().matches == 1 and Battle.records().kos == 1 and Battle.records().best == Battle.place)
	Battle.menu.rows[0].action.call()
	check("another one can start", await until(func(): return battling() and Battle.i_am_alive and Battle.match_time < 10, 15))
	for i in range(2, Battle.PLACES):
		Battle.slots[i].alive = false
	Battle.out(1)
	check("the last one wins", Battle.winner == 0 and Battle.place == 1)
	check("and sees that", await until(func(): return Battle.menu.visible, 8) and Battle.records().wins == 1)
	Battle.quit()
	await until(at_title, 15)
	check("the save shows the best place", not SaveManager.slot_is_empty(SaveManager.current_slot) and scene().get_node("CanvasLayer/SaveSlotSelect").campaign_summary(SaveManager.current_slot).contains("35:1"))

## Small pictures of the others.
func previews() -> void:
	Settings.file.game["battle_previews"] = Battle.Previews.NONE
	await start_battle()
	await wait(0.3)
	check("no previews", not Battle.preview.visible and Battle.preview.slot_at(Vector2(220, 60)) == -1)
	Settings.file.game["battle_previews"] = Battle.Previews.ONE
	await wait(0.3)
	var first: int = Battle.preview.one
	var area: Rect2 = Battle.preview.area_of(first)
	check("one of the others in the upper right corner", Battle.preview.visible and first > 0 and area.position.x > 170 and area.end.x <= 256 and area.end.y < 120)
	check("a tap picks who it is", Battle.use_hud(area.get_center()) and Battle.chosen_one == first)
	Battle.preview.one_for = 0.0
	await wait(0.1)
	check("then someone else", Battle.preview.one != first and Battle.preview.one > 0)
	first = Battle.preview.one
	Battle.out(first)
	check("also when they are out", await until(func(): return Battle.preview.one != first, 3))
	check("everyone knows where I am", Battle.slots[0].map == Battle.LevelMaps.names().find("SMB1/World1/1-1") and Battle.slots[0].x == -52)
	Battle.bot_wait = 0.0
	# Not the one who just went out, and nobody else does either.
	var other := 3 if first != 3 else 4
	Battle.slots[other].skill = 1.0
	Battle.slots[other].time = 300.0
	var place: int = Battle.slots[other].x
	check("the computers move along", await until(func(): return Battle.slots[other].map == Battle.slots[0].map and Battle.slots[other].x > place + 8, 8))
	Battle.slots[other].stage = 1
	Battle.slots[other].level = 0.0
	check("to the next level too", await until(func(): return Battle.LevelMaps.names()[Battle.slots[other].map] == "SMB1/World1/1-2", 3))
	Battle.quit()
	await until(at_title, 15)
	var root := get_tree().root
	var before := [root.content_scale_size, root.content_scale_aspect]
	Settings.file.game["battle_previews"] = Battle.Previews.EVERYONE
	await start_battle()
	await wait(0.5)
	var screen := get_viewport().get_visible_rect()
	var middle: Rect2 = Battle.middle()
	check("everyone gets a wider screen", root.content_scale_size == Battle.WIDE_SCREEN and screen.size.x >= 426 and Battle.hud.size == Vector2(256, 240))
	check("with the level in the middle", LocalMultiplayer.is_split() and LocalMultiplayer.split.places[0] == middle)
	var player: Player = Battle.my_player()
	check("where I am in view", middle.has_point(LocalMultiplayer.seen_at(player)))
	var areas := range(1, 35).map(func(i): return Battle.preview.area_of(i))
	check("and all 34 around it", areas.all(func(one): return screen.encloses(one) and not one.intersects(middle) and one.size.x >= 20) and areas.all(func(one): return areas.filter(func(two): return two.intersects(one)).size() == 1))
	check("a tap picks them too", Battle.use_hud(areas[20].get_center()) and Battle.chosen_one == 21)
	check("the item stays where it is", Battle.hud.part_at(Battle.hud.item_box().get_center()) == "item" and Battle.hud.item_box().get_center().x == 128)
	Global.current_level.transition_to_next_level()
	await until(func(): return battling() and Global.level_num == 2, 15)
	await wait(0.5)
	check("the next level does the same", root.content_scale_size == Battle.WIDE_SCREEN and LocalMultiplayer.is_split())
	root.size = Vector2i(540, 960)
	await wait(0.3)
	middle = Battle.middle()
	areas = range(1, 35).map(func(i): return Battle.preview.area_of(i))
	check("above it in a tall window", root.content_scale_size == Battle.TALL_SCREEN and middle.position.x == 0 and areas.all(func(one): return one.end.y <= middle.position.y and one.size.y > 12 and one.end.x <= 256))
	root.size = Vector2i(1152, 648)
	Battle.quit()
	await until(at_title, 15)
	await wait(0.3)
	check("and it all goes back afterwards", root.content_scale_size == before[0] and root.content_scale_aspect == before[1] and not Battle.has_wide_screen)

## Defeated ones that say so later or in another way.
const KINDS_WITHOUT := []

func with_a_friend() -> void:
	Global.current_campaign = "SMB35"
	Settings.file.game.campaign = "SMB35"
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("hosting", OnlinePlay.host("Host", PORT) == "")
	scene().open_lobby()
	friend = await a_friend()
	check("the friend knows how many fit", got.any(func(message): return message.t == "welcome" and message.max == 35))
	got.clear()
	scene().open_online_story()
	check("both start", await until(func(): return battling() and heard("go") != {}, 15))
	# The computers would get in the way of what is looked at.
	Battle.bot_wait = -1000.0
	Battle.incoming.clear()
	got = got.filter(func(message): return message.get("k") == "go")
	check("with the same levels", Battle.online and Battle.in_charge and int(heard("go").seed) >= 0 and int(heard("go").g) == Battle.levels and Battle.levels < 4 and heard("go").p.size() == 2)
	check("and are both real", not Battle.slots[0].bot and not Battle.slots[1].bot and Battle.slots[2].bot)
	tell({"t": "b", "k": "s", "d": [77, 12, 0, 40, -20, -9, 2]})
	check("the friend's time arrives", await until(func(): return Battle.slots[1].time == 77 and Battle.slots[1].coins == 12))
	check("and where they are", Battle.slots[1].map == 40 and Battle.slots[1].x == -20 and Battle.slots[1].y == -9 and Battle.slots[1].look == 2)
	check("the friend hears about everyone", await until(func(): return heard("d") != {} and heard("d").d.size() == 245))
	check("and where I am", await until(func(): return heard("d").d[3] == Battle.slots[0].map and heard("d").d[3] >= 0))
	tell({"t": "b", "k": "hit", "to": 0, "e": 5})
	check("the friend's enemies arrive", await until(func(): return Battle.incoming.has([5, 1]) or not Battle.here.is_empty(), 3))
	Battle.attack(0, 1, 3)
	check("and mine at the friend", await until(func(): return heard("hit") != {} and heard("hit").from == 0 and heard("hit").e == 3))
	for wrong in [{"k": "hit", "to": 99, "e": 1}, {"k": "hit", "to": "x", "e": 1}, {"k": "hit", "to": 1}, {"k": "s", "d": [1]}, {"k": "s", "d": ["a", 1, 1, 0, 0, 0, 0]}, {"k": "s", "d": [1e30, 1, 1, 0, 0, 0, 0]}, {"k": "s", "d": [77, 12, 0, 9000, 1e9, "x", 7]}, {"k": 5}, {}]:
		tell({"t": "b"}.merged(wrong))
	await wait(0.4)
	check("nonsense does nothing", Battle.slots[1].time == 77 and OnlinePlay.players.size() == 1)
	check("others can't see where I am", OnlinePlay.my_state() == {"w": "35"})
	var before: float = Battle.time
	get_tree().root.find_children("*", "GameHUD", true, false)[0].activate_pause_menu()
	await wait(1.0)
	check("pausing doesn't stop the others, or my time", Battle.time < before - 0.6)
	get_tree().call_group("StoryPauses", "close")
	Battle.slots[1].coins = 40
	var coins: int = Global.coins
	tell({"t": "b", "k": "out"})
	check("the friend goes out because of me", await until(func(): return not Battle.slots[1].alive) and Battle.kos == 1 and Global.coins == coins + 40)
	check("and hears that", await until(func(): return heard("out") != {} and heard("out").s == 1 and heard("out").p == 35 and heard("out").by == 0))
	print("HEARD ", got.filter(func(message): return message.get("k") == "out"), " places ", range(Battle.PLACES).filter(func(i): return not Battle.slots[i].alive))
	Battle.bot_wait = 0.0
	Battle.quit()
	await until(at_title, 15)
	check("without anyone real left it is over", await until(func(): return Battle.winner != Battle.NOBODY or not Battle.active, 20))
	OnlinePlay.leave()

func as_a_guest() -> void:
	Global.current_campaign = "SMB35"
	Settings.file.game.campaign = "SMB35"
	await go("res://Scenes/Levels/TitleScreen.tscn")
	friend = ENetMultiplayerPeer.new()
	friend.set_bind_ip("127.0.0.1")
	friend.create_server(PORT, 4)
	friend.peer_connected.connect(func(_id): pass)
	OnlinePlay.join("127.0.0.1", PORT, "Guest")
	check("someone joins", await until(func(): return heard_t("hello")))
	tell({"t": "welcome", "id": 2, "players": [{"id": 1, "name": "Boss"}], "pick": true, "by": 0, "g": {}, "levels": true, "max": 35})
	check("and is in the room", await until(OnlinePlay.in_room) and OnlinePlay.limit == 35)
	await wait(0.2)
	scene().open_lobby()
	Battle.begin()
	check("a guest asks for a match", await until(func(): return heard("ask") != {}))
	for wrong in [{"k": "go"}, {"k": "go", "seed": 1, "p": []}, {"k": "go", "seed": 1, "g": 0, "p": [[1]]}, {"k": "go", "seed": 1, "g": 4, "p": [[1, "Boss"], [2, "Guest"]]}, {"k": "go", "seed": 1, "p": [[1, "Boss"], [2, "Guest"]]}, {"k": "d", "d": []}, {"k": "end", "s": 50}]:
		tell({"t": "b"}.merged(wrong))
	await wait(0.3)
	check("nonsense starts nothing", not Battle.active)
	tell({"t": "b", "k": "go", "seed": 7, "g": 1, "p": [[1, "Boss"], [2, "Guest"]]})
	check("the host starts it", await until(battling, 15) and Battle.me == 1 and not Battle.in_charge and Battle.slots[0].name == "Boss")
	check("in the game that was drawn", scene().scene_file_path.contains("/SMBLL/") and Global.current_campaign == "SMBLL")
	check("which is said", await until(func(): return Battle.hud.note == tr("PORTAL_LOST_LEVELS"), 5))
	check("the host hears about me", await until(func(): return heard("s") != {}))
	var numbers := []
	for i in 35:
		numbers.append_array([100 + i, i, 1, i, 50, -3, 1])
	tell({"t": "b", "k": "d", "d": numbers})
	check("everyone's time arrives", await until(func(): return Battle.slots[10].time == 110) and Battle.slots[1].time < 40)
	check("and where they are", Battle.slots[10].map == 10 and Battle.slots[10].x == 50 and Battle.slots[10].look == 1)
	tell({"t": "b", "k": "hit", "from": 0, "e": 0})
	check("so do enemies", await until(func(): return not Battle.incoming.is_empty() or not Battle.here.is_empty()))
	Battle.choose_someone(12)
	Battle.attack(1, 12, 4)
	check("and mine go out", await until(func(): return heard("hit") != {} and heard("hit").to == 12))
	tell({"t": "b", "k": "out", "s": 12, "p": 35, "by": 1})
	check("a knockout counts for me", await until(func(): return Battle.kos == 1 and not Battle.slots[12].alive and Battle.aim_mode == Battle.Aim.RANDOM))
	friend.close()
	OnlinePlay.leave()
	await wait(0.3)
	check("without the host it goes on alone", Battle.active and Battle.playing and not Battle.online and Battle.in_charge and Battle.slots[0].bot and Battle.i_am_alive)
	Battle.quit()
	await until(at_title, 15)

func _process(_delta: float) -> void:
	if friend == null:
		return
	friend.poll()
	while friend.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(friend.get_packet().get_string_from_utf8())
		if message is Dictionary:
			got.append(message)

func a_friend() -> ENetMultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", PORT)
	friend = peer
	await until(func(): return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	tell({"t": "hello", "game": "smb", "name": "Friend"})
	await until(func(): return heard_t("welcome"))
	return peer

func tell(message: Dictionary) -> void:
	friend.set_target_peer(0)
	friend.put_packet(JSON.stringify(message).to_utf8_buffer())

func heard_t(what: String) -> bool:
	return got.any(func(message): return message.get("t") == what)

func heard(what: String) -> Dictionary:
	for message in got:
		if message.get("t") == "b" and message.get("k") == what:
			return message
	return {}
