extends "res://Tests/custom_levels.gd"
## Finding and joining a game on the same Wi-Fi, without leaving this computer.
## godot --headless --path . res://Tests/wifi.tscn -- --online-here --part=7

const WIFI_PORT := 26090

func title() -> TitleScreen:
	return scene() as TitleScreen

func menu() -> OnlineMenu:
	return title().online_menu

func open_wifi() -> void:
	await go("res://Scenes/Levels/TitleScreen.tscn")
	menu().finder.port = WIFI_PORT
	title().multiplayer_menu.open()
	title().multiplayer_menu.activate_row(MultiplayerMenu.ONLINE)
	check("Online has Code and Wi-Fi", menu().page == "ways" and menu().rows.size() == 3)
	menu().rows[1].action.call()
	await wait(0.4)

func throw(text: String) -> void:
	var stranger := PacketPeerUDP.new()
	stranger.set_dest_address("127.0.0.1", menu().finder.socket.get_local_port())
	stranger.put_packet(text.to_utf8_buffer())

func run(_part: String) -> void:
	OnlinePlay.wifi_port = PORT
	OnlinePlay.wifi.port = WIFI_PORT
	await open_wifi()
	check("Wi-Fi has its own page", menu().visible and menu().page == "wifi" and menu().finder.is_looking())
	check("which starts without games", menu().rows.size() == 3)
	for text in ["", "{", "[]", "{\"game\":\"smb\",\"t\":\"here\"}", "{\"game\":\"smb\",\"t\":\"here\",\"id\":\"0123456789abcdef\",\"port\":\"x\",\"n\":1}",
			"{\"game\":\"smb\",\"t\":\"here\",\"id\":\"0123456789abcdef\",\"port\":80,\"n\":1}", "{\"game\":\"smw\",\"t\":\"here\",\"id\":\"0123456789abcdef\",\"port\":25565,\"n\":1}"]:
		throw(text)
	await wait(0.3)
	check("nonsense from the network is ignored", menu().rows.size() == 3)

	# Another copy of the same code hosts.
	var other: Node = load("res://Scripts/Classes/Singletons/OnlinePlay.gd").new()
	add_child(other)
	other.set_process_unhandled_input(false)
	other.wifi_port = PORT
	other.wifi.port = WIFI_PORT
	check("someone hosts", await other.host_over_wifi("Other") == "")
	await until(func(): return menu().rows.size() == 4)
	check("and their game shows up", menu().rows.size() == 4 and menu().row_text(menu().rows[2]).ends_with("Other 1/8"))
	check("without moving the arrow", menu().rows[menu().selected_index].text in ["MENU_ONLINE_NAME", "MENU_ONLINE_HOST"])
	menu().values.name = "Me"
	menu().rows[2].action.call()
	await until(func(): return menu().page == "room")
	check("choosing it joins", OnlinePlay.in_room() and not OnlinePlay.hosting and OnlinePlay.over_wifi and other.players.size() == 1 and other.players.values()[0].name == "Me")
	await wait(0.1)
	check("and the list isn't needed any more", not menu().finder.is_looking())
	OnlinePlay.leave()
	await wait(0.4)
	check("leaving goes back to the list", menu().page == "wifi")
	await until(func(): return menu().rows.size() == 4)
	other.leave()
	var started := Time.get_ticks_msec()
	await until(func(): return menu().rows.size() == 3, 12.0)
	check("a game that stopped disappears", menu().rows.size() == 3 and Time.get_ticks_msec() - started < 11000)

	menu().values.name = "Me"
	menu().rows[1].action.call()
	await until(func(): return menu().page == "room")
	var texts := menu().rows.map(func(row): return row.text)
	check("the host's room needs no internet address", OnlinePlay.hosting and OnlinePlay.over_wifi
		and "MENU_ONLINE_AT_HOME" in texts and not "MENU_ONLINE_ROOM_CODE" in texts)
	var finder := WifiGames.new()
	finder.port = WIFI_PORT
	add_child(finder)
	finder.look()
	await until(func(): return not finder.games.is_empty())
	check("and others find it", finder.games.size() == 1 and finder.games.values()[0].game == {"name": "Me", "players": 1, "most": 8, "address": "127.0.0.1", "port": OnlinePlay.port})
	await go("res://Scenes/Levels/TitleScreen.tscn")
	check("after a level it's still the room for Wi-Fi", menu().page == "room" and menu().over_wifi)
	menu().leave_game()
	check("and after stopping, the list", menu().page == "wifi" and not OnlinePlay.wifi.answering)
	menu().close()
	await wait(0.2)
	check("nothing looks for games once it's closed", not menu().finder.is_looking())
	OnlinePlay.host("Me", PORT)
	finder.look()
	await wait(2.5)
	check("a game for the internet doesn't show up", finder.games.is_empty())
	OnlinePlay.leave()

	await open_level()
	button().get_node("Button").pressed.emit()
	await wait(0.1)
	scene().multiplayer_menu.activate_row(MultiplayerMenu.ONLINE)
	await until(at_title)
	await wait(0.4)
	check("a custom level can be taken there", at_title() and menu().page == "ways" and OnlinePlay.name_of_level(OnlinePlay.chosen_level) == "My Level")
