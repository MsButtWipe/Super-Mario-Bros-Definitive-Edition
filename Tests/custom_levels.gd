extends Node
## Several players in a custom level: on one device, and online with a friend who is a bare connection.
## godot --headless --path . res://Tests/custom_levels.tscn -- --online-here --part=1 (to 4, or all of them without it)
## Uses its own folder, so real saves and settings are never touched.

const HOME := "user://test_custom_levels"
const LETTERS := NewLevelBuilder.base64_charset
var PORT := 26010
var failures := 0
var friend: ENetMultiplayerPeer
var got: Array[Dictionary] = []

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	var part := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
			PORT += int(part)
	# Tests that build on this one run side by side with it, so each has a folder of its own.
	var home: String = HOME + "_" + get_script().resource_path.get_file().get_basename() + part
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--home="):
			home += arg.trim_prefix("--home=")
	SaveManager.delete_folder(home)
	DirAccess.make_dir_recursive_absolute(home.path_join("custom_levels"))
	Global.config_path = home
	Settings.SETTINGS_DIR = home.path_join("settings.cfg")
	SaveManager.reload_slot()
	Settings.file.modifiers = {}
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	JSONParser.save_to_file(level("My Level"), home.path_join("custom_levels/one.lvl"))
	await run(part)
	SaveManager.delete_folder(home)
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func run(part: String) -> void:
	if part in ["", "1"]:
		await together()
	if part in ["", "2"]:
		await against()
	if part in ["", "3"]:
		await online()
	if part in ["", "4"]:
		await a_friends_level()
		await joining()

## Flat ground with nothing on it, and a second area just like it.
func level(title: String) -> Dictionary:
	var layers := [{}, {}, {}, {}, {}]
	for chunk in [-1, 0, 1]:
		var tiles := ""
		for x in 32:
			for y in [29, 30]:
				tiles += LETTERS[x] + LETTERS[y] + "EEA="
		layers[0][str(chunk)] = {"Tiles": LevelSaver.compress_string(tiles), "Entities": LevelSaver.compress_string("Sc,A8,A=" if chunk == -1 else "=")}
	var area := {"Layers": layers, "Data": "F=A=K=A=A=DQ=GQ=AA=AA=", "BG": "B=C=A=A=A=B=A=A="}
	return JSON.parse_string(JSON.stringify({"Info": {"Name": title, "Author": "Test", "Description": "", "Difficulty": 0}, "Levels": [area, area, {}, {}, {}]}))

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func until(what: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not what.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	return what.call()

func press(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait(0.06)

func scene() -> Node:
	return get_tree().current_scene

func settled() -> bool:
	return not Global.transitioning_scene and scene() != null

func in_menu() -> bool:
	return settled() and scene() is CustomLevelMenu

func in_custom() -> bool:
	return settled() and scene() is CustomLevel and not players().is_empty()

func at_title() -> bool:
	return settled() and scene() is TitleScreen

func players() -> Array[Player]:
	var none: Array[Player] = []
	return LocalMultiplayer.players_of(scene()) if scene() is CustomLevel else none

func go(path: String) -> void:
	Global.transition_to_scene(path)
	await until(settled)
	await wait(0.3)

## Opens the page about the level.
func open_level() -> void:
	if not in_menu():
		await go("res://Scenes/Levels/CustomLevelMenu.tscn")
	await wait(0.2)
	var list: Node = scene().get_node("%LevelList")
	list.container_selected(list.containers[0])
	await wait(0.2)

func button() -> Control:
	return scene().get_node("%Play")

## Everyone takes the character that is already selected.
func choose_characters(count: int) -> void:
	for i in count:
		await wait(0.15)
		await press("ui_accept")

func play(mode: LocalMultiplayer.Mode, devices: Array[String]) -> void:
	await open_level()
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	var menu: MultiplayerMenu = scene().multiplayer_menu
	menu.show_modes()
	menu.selected_index = MultiplayerMenu.MODES.values().find(mode)
	menu.player_count = devices.size()
	menu.show_joining()
	menu.devices = devices
	menu.start()
	await choose_characters(devices.size())
	await until(in_custom)
	await wait(0.3)

# --- One device ---

func together() -> void:
	await open_level()
	check("there is one button for playing", button().visible and scene().get_node("%Play").get_parent().get_node_or_null("Multiplayer") == null)
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	var menu: MultiplayerMenu = scene().multiplayer_menu
	check("it asks for Solo, Local or Online", menu.visible and menu.choosing_place and menu.rows.size() == 4)
	await press("ui_back")
	await wait(0.2)
	check("going back leads to the level", not menu.visible and scene().get_node("%LevelInfo").visible and get_viewport().gui_get_focus_owner() != null)
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	menu.activate_row(MultiplayerMenu.SOLO)
	await choose_characters(1)
	await until(func(): return settled() and scene().name == "LevelTransition" and scene().can_transition)
	await press("ui_accept")
	await until(in_custom)
	await wait(0.3)
	check("Solo plays alone", in_custom() and players().size() == 1 and LocalMultiplayer.mode == LocalMultiplayer.Mode.SINGLE)
	CustomLevelMenu.leave_level()
	await until(in_menu)

	await play(LocalMultiplayer.Mode.COOP, ["keys", "keys2", "pad0"])
	check("three play together", in_custom() and players().size() == 3 and Global.current_game_mode == Global.GameMode.CUSTOM_LEVEL)
	if not in_custom():
		return
	check("and stand on the ground", players().all(func(player): return player.is_on_floor() and player.global_position.y < 40))
	check("everyone has their own controls", players().map(func(player): return player.player_id) == [0, 1, 2])
	var lives: int = Global.lives
	players()[1].die()
	await wait(4.5)
	check("someone lost comes back without costing lives", LocalMultiplayer.living_players().size() == 3 and Global.lives == lives)
	players()[0].global_position.x += 400
	await wait(1.5)
	check("whoever is left behind catches up", absf(players()[2].global_position.x - players()[0].global_position.x) < 200)
	Global.transition_to_scene(LevelEditor.sub_areas[1])
	await until(func(): return in_custom() and scene().sublevel_id == 1)
	check("everyone comes along to the next area", in_custom() and scene().sublevel_id == 1 and players().size() == 3)
	for player in players():
		player.die()
	await wait(1.0)
	await until(func(): return in_custom() and LocalMultiplayer.living_players().size() == 3, 12.0)
	check("losing everyone starts the level again", in_custom() and scene().sublevel_id == 0 and LocalMultiplayer.living_players().size() == 3)
	CustomLevelMenu.finish_level()
	await until(in_menu)
	check("the end leads back to the levels, with one player", in_menu() and LocalMultiplayer.mode == LocalMultiplayer.Mode.SINGLE)

	await open_level()
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	check("the next level starts with the same players", scene().multiplayer_menu.joining and scene().multiplayer_menu.devices == ["keys", "keys2", "pad0"])

func against() -> void:
	await play(LocalMultiplayer.Mode.VS, ["keys", "keys2"])
	LocalMultiplayer.end_level(players()[1], true)
	CustomLevelMenu.finish_level()
	await until(in_menu)
	await open_level()
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	scene().multiplayer_menu.start()
	check("wins add up over the levels", LocalMultiplayer.wins.slice(0, 4) == [0, 1, 0, 0])
	await press("ui_back")
	check("not choosing a character ends it", await until(func(): return LocalMultiplayer.mode == LocalMultiplayer.Mode.SINGLE and in_menu(), 2.0))

	await play(LocalMultiplayer.Mode.TURNS, ["keys", "keys"])
	check("the first turn", in_custom() and players().size() == 1 and players()[0].player_id == 0)
	players()[0].die()
	await until(func(): return not in_custom())
	await until(in_custom)
	check("after losing it's the other's turn", in_custom() and LocalMultiplayer.turn == 1 and players()[0].player_id == 1)
	CustomLevelMenu.finish_level()
	await until(func(): return not in_custom())
	await until(in_custom)
	check("after the end, whoever hasn't finished goes on", in_custom() and LocalMultiplayer.turn == 0)
	players()[0].die()
	await until(func(): return not in_custom())
	await until(in_custom)
	check("and keeps the turn", in_custom() and LocalMultiplayer.turn == 0)
	CustomLevelMenu.finish_level()
	await until(in_menu)
	check("until everyone has", in_menu())

	await open_level()
	scene().get_node("%LevelInfo").level_selected()
	await choose_characters(1)
	await wait(3.0)
	check("which waits for a press", settled() and scene() is LevelTransition)
	await press("ui_accept")
	await until(in_custom)
	check("Play is still for one player", in_custom() and players().size() == 1 and LocalMultiplayer.mode == LocalMultiplayer.Mode.SINGLE)

# --- Online ---

func _process(_delta: float) -> void:
	if friend == null or friend.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	friend.poll()
	while friend.get_available_packet_count() > 0:
		var message = JSON.parse_string(friend.get_packet().get_string_from_utf8())
		if message is Dictionary:
			got.append(message)

func tell(message: Dictionary) -> void:
	friend.set_target_peer(1)
	friend.put_packet(JSON.stringify(message).to_utf8_buffer())

func latest(kind: String) -> Dictionary:
	for i in range(got.size() - 1, -1, -1):
		if got[i].t == kind:
			return got[i]
	return {}

func friend_comes() -> void:
	got.clear()
	friend = ENetMultiplayerPeer.new()
	friend.create_client("127.0.0.1", PORT)
	while friend.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
		await get_tree().process_frame
	tell({"t": "hello", "game": "smb", "name": "Friend"})
	await wait(0.5)

func pieces() -> Array:
	return got.filter(func(message): return message.t == "level")

## The level that the friend got, put together from its pieces.
func friends_level() -> Dictionary:
	var packed := ""
	for piece in pieces():
		packed += piece.d
	return JSON.parse_string(Marshalls.base64_to_raw(packed).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())

func online() -> void:
	await open_level()
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	scene().multiplayer_menu.activate_row(MultiplayerMenu.ONLINE)
	await until(at_title)
	await wait(0.4)
	check("Online leads to the online menu", at_title() and scene().online_menu.visible and OnlinePlay.name_of_level(OnlinePlay.chosen_level) == "My Level")
	if not at_title():
		return
	var room: OnlineMenu = scene().online_menu
	OnlinePlay.host("Me", PORT)
	room.go_to("room")
	check("where Play starts the level", room.row_text(room.rows[room.row_index("MENU_ONLINE_PLAY")]).to_upper().ends_with("MY LEVEL"))
	await friend_comes()
	room.play()
	await until(in_custom)
	await wait(0.6)
	check("the host plays it", in_custom() and scene().sublevel_id == 0)
	check("the friend gets the whole level, and then it starts", friends_level() == level("My Level") and got.find(latest("start")) > got.find(pieces().back()) and latest("start").g.h == pieces()[0].h)
	var state: Dictionary = latest("p").d
	check("and is told where the host is", state.w == "My Level" and state.l == "custom|%s|0" % pieces()[0].h and state.has("x"))
	var id: int = OnlinePlay.players.keys()[0]
	var theirs := state.duplicate()
	theirs.x += 40
	tell({"t": "p", "d": theirs})
	await wait(0.4)
	check("both see each other", is_instance_valid(OnlinePlay.players[id].stand_in))
	theirs.l = state.l.trim_suffix("0") + "1"
	tell({"t": "p", "d": theirs})
	await wait(0.4)
	check("but not from another area", not is_instance_valid(OnlinePlay.players[id].stand_in))
	Global.transition_to_scene(LevelEditor.sub_areas[1])
	await until(func(): return in_custom() and scene().sublevel_id == 1)
	await wait(0.4)
	check("until the host gets there", is_instance_valid(OnlinePlay.players[id].stand_in))

	var first := friend
	await friend_comes()
	await wait(0.4)
	check("someone who comes later gets it too", latest("welcome").g.is_empty() and friends_level() == level("My Level") and latest("start").get("late") == true)
	friend.close()
	friend = first
	CustomLevelMenu.finish_level()
	await until(at_title)
	await wait(0.5)
	check("the end leads back to the room, with everyone in it", at_title() and scene().online_menu.page == "room" and OnlinePlay.in_room() and OnlinePlay.players.has(id))
	check("and the level is over for the others", latest("start").g.is_empty())
	check("the host can play it again right away", OnlinePlay.name_of_level(OnlinePlay.chosen_level) == "My Level")


func send_level(file: Dictionary, spoil := false) -> String:
	var packed := OnlinePlay.packed_level(file)
	var count := ceili(packed.packed.length() / 3000.0)
	for i in count:
		tell({"t": "level", "h": packed.h, "i": i, "n": count, "d": packed.packed.substr(i * 3000, 3000 if not spoil else 40)})
	tell({"t": "start", "g": {"c": "custom", "h": packed.h, "w": 1, "l": 1}})
	return packed.h

func a_friends_level() -> void:
	OnlinePlay.host("Me", PORT)
	await friend_comes()
	var id: int = OnlinePlay.players.keys()[0]
	await go("res://Scenes/Levels/TitleScreen.tscn")
	OnlinePlay.set_others_pick(false)
	send_level(level("Theirs"))
	await wait(0.4)
	check("the others can't pick a level", OnlinePlay.game.is_empty() and at_title())
	OnlinePlay.set_others_pick(true)
	send_level(level("Broken"), true)
	var holey := level("Holey")
	holey.Levels[1].erase("Data")
	send_level(holey)
	tell({"t": "level", "h": 5, "i": "x", "n": -1, "d": []})
	tell({"t": "level", "h": "x", "i": 7, "n": 3, "d": "x"})
	tell({"t": "start", "g": {"c": "custom", "h": "x"}})
	await wait(0.5)
	check("a damaged level is ignored", OnlinePlay.game.is_empty() and OnlinePlay.in_room() and at_title())
	# Big enough for several pieces.
	var big := level("Theirs")
	var noise := RandomNumberGenerator.new()
	noise.seed = 1
	for i in 9000:
		big.Info.Description += char(noise.randi_range(35, 90))
	var hash := send_level(big)
	await until(in_custom)
	check("unless the host lets them", in_custom() and OnlinePlay.game_by == id and OnlinePlay.level_key() == "custom|%s|0" % hash)
	check("with its own name", LevelEditor.level_name == "Theirs")
	CustomLevelMenu.leave_level()
	await until(at_title)
	await wait(0.3)
	check("leaving it early leads back to the room, which can be joined again", at_title() and scene().online_menu.visible and OnlinePlay.can_join_in())
	OnlinePlay.leave()
	await wait(0.4)
	friend = null

## The other way around: another copy of the same code hosts.
func joining() -> void:
	var other: Node = load("res://Scripts/Classes/Singletons/OnlinePlay.gd").new()
	add_child(other)
	other.set_process_unhandled_input(false)
	PORT += 10
	check("another copy hosts", await other.host("Other", PORT) == "")
	other.set_others_pick(true)
	check("which can be joined", await OnlinePlay.join("127.0.0.1", PORT, "Me") == "")
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("a level from the host starts for whoever is in the room", other.pick_level(other.packed_level(level("Hosted"))) and await until(in_custom) and LevelEditor.level_name == "Hosted")
	await wait(0.3)
	CustomLevelMenu.leave_level()
	await until(at_title)
	other.pick_game({})
	await wait(0.3)
	await open_level()
	scene().get_node("%LevelInfo").level_selected()
	await choose_characters(1)
	await until(in_custom)
	await wait(0.3)
	check("Play in Custom Levels brings the others along", in_custom() and other.game.get("c") == "custom" and other.game_by == OnlinePlay.my_id and other.shared_level.file == level("My Level"))
	OnlinePlay.host_takes_levels = false
	check("a host with an older version isn't sent anything", not OnlinePlay.pick_level(OnlinePlay.packed_level(level("Old"))))
	OnlinePlay.leave()
	other.leave()
