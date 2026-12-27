extends "res://Tests/custom_levels.gd"
## Online rooms with a short code, over WebRTC, with a stand-in for Supabase, so that nothing leaves this computer.
## godot --headless --path . res://Tests/rooms.tscn -- --online-here --part=11 --room-server=ws://127.0.0.1:26190
## Without --room-server and --online-here, it uses the real project and relay.

const Room := preload("res://Scripts/Classes/OnlineRoom.gd")

## Passes every broadcast on to the others in the same channel, like Supabase Realtime.
class StandIn extends Node:
	var server := TCPServer.new()
	var lines: Array[Dictionary] = []
	var heard: Array = []
	var beats := 0
	## Leaves only the relay as a way to each other.
	var relay_only := false
	var relays := 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func start() -> bool:
		return server.listen(26190, "127.0.0.1") == OK

	func stop() -> void:
		server.stop()
		for line in lines:
			line.socket.close()
			line.socket.poll()
		lines.clear()

	func _process(_delta: float) -> void:
		while server.is_connection_available():
			var socket := WebSocketPeer.new()
			socket.inbound_buffer_size = 131072
			socket.outbound_buffer_size = 131072
			socket.accept_stream(server.take_connection())
			lines.append({"socket": socket, "topic": ""})
		for line in lines.duplicate():
			line.socket.poll()
			if line.socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
				lines.erase(line)
			while line.socket.get_ready_state() == WebSocketPeer.STATE_OPEN and line.socket.get_available_packet_count() > 0:
				var frame: Array = JSON.parse_string(line.socket.get_packet().get_string_from_utf8())
				match frame[3]:
					"phx_join":
						line.topic = frame[2]
						line.socket.send_text(JSON.stringify([frame[0], frame[1], frame[2], "phx_reply", {"status": "ok", "response": {}}]))
					"heartbeat":
						beats += 1
					"broadcast":
						heard.append(frame[4].payload)
						if relay_only and frame[4].payload.has("sdp"):
							keep_relay(frame[4].payload)
						tell(frame[2], frame[4].payload, line)

	func keep_relay(payload: Dictionary) -> void:
		payload.ice = payload.ice.filter(func(ice): return "typ relay" in ice[2])
		relays += payload.ice.size()
		var lines_left := Array(payload.sdp.split("\n")).filter(func(line): return not line.begins_with("a=candidate") or "typ relay" in line)
		payload.sdp = "\n".join(lines_left)

	func tell(topic: String, payload: Variant, except: Variant = null) -> void:
		for line in lines:
			if line.topic == topic and not is_same(line, except):
				line.socket.send_text(JSON.stringify([null, null, topic, "broadcast", {"type": "broadcast", "event": "rtc", "payload": payload}]))

	func raw(text: String) -> void:
		for line in lines:
			line.socket.send_text(text)

func copy() -> Node:
	var other: Node = load("res://Scripts/Classes/Singletons/OnlinePlay.gd").new()
	add_child(other)
	other.set_process_unhandled_input(false)
	return other

func run(part: String) -> void:
	if part in ["17", "18"]:
		await wifi_with_someone(part == "17")
		return
	if part == "16":
		await over_wifi()
		return
	if part == "15":
		await over_the_relay()
		return
	if part in ["13", "14"]:
		await with_someone(part)
		return
	var is_real := not OS.get_cmdline_user_args().has("--online-here")
	var stand_in := StandIn.new()
	add_child(stand_in)
	var codes := {}
	for i in 300:
		codes[Room.make_code()] = true
	check("codes are short, typeable and different", codes.size() == 300 and codes.keys().all(Room.is_code) and codes.keys()[0].length() == 6)
	check("they can be typed carelessly", Room.is_code(" k7m-2qx ") and Room.tidy(" k7m-2qx ") == "K7M2QX" and not Room.is_code("K7M2Q") and not Room.is_code("K7M2Q0"))
	if not is_real:
		check("without Supabase, it says so", await OnlinePlay.host_room("Me") == "rooms" and not OnlinePlay.in_room())
		check("the stand-in starts", stand_in.start())
	check("a code nobody has is explained", await OnlinePlay.join_room("222222", "Me") == "no_room" and not OnlinePlay.in_room())

	var other := copy()
	var started := Time.get_ticks_msec()
	check("a room can be hosted", await other.host_room("Other") == "" and other.in_room() and Room.is_code(other.room_code))
	print("HOSTED AFTER ", Time.get_ticks_msec() - started, " ms")
	started = Time.get_ticks_msec()
	check("its code leads there", await OnlinePlay.join_room(Room.shown(other.room_code).to_lower(), "Me") == "" and OnlinePlay.name_of(1) == "Other" and OnlinePlay.my_id == 2)
	print("JOINED AFTER ", Time.get_ticks_msec() - started, " ms")
	check("the guest needs no line to Supabase any more", OnlinePlay.room.line == null and other.room.line != null)
	other.say("From the host")
	OnlinePlay.say("From the guest")
	await until(func(): return other.chat.lines.get_child_count() >= 3)
	await wait(0.3)
	check("chat goes both ways", latest_line(OnlinePlay, "OTHER: FROM THE HOST") and latest_line(other, "ME: FROM THE GUEST"))
	if is_real:
		OnlinePlay.leave()
		other.leave()
		return

	var topic: String = "realtime:smb-" + other.room_code
	for nonsense in ["", "{", "[]", "[1,2,3,4,5]", JSON.stringify([null, null, topic, "broadcast", []])]:
		stand_in.raw(nonsense)
	for nonsense in [7, {}, {"k": 5}, {"k": "knock"}, {"k": "knock", "from": "short"}, {"k": "knock", "from": 5}, {"k": "answer", "from": "0123456789abcdef", "sdp": "x", "ice": []},
			{"k": "offer", "to": "", "id": "x", "sdp": 5, "ice": 5}]:
		stand_in.tell(topic, nonsense)
	await wait(0.3)
	check("nonsense is ignored", other.in_room() and other.players.size() == 1 and other.room.waiting.is_empty())
	for i in 40:
		stand_in.tell(topic, {"k": "knock", "from": "%016x" % i})
	await wait(0.4)
	check("a flood of knocks has a limit", other.room.waiting.size() <= Room.MAX_WAITING)
	other.room.waiting.keys().map(func(mark): other.room.waiting[mark].since -= 60000)
	await wait(5.2)
	check("and is forgotten again", other.room.waiting.is_empty() and other.in_room())

	var others: Array[Node] = []
	for i in 6:
		others.append(copy())
		await others[i].join_room(other.room_code, "P%d" % i)
	await wait(0.5)
	check("eight can play", other.players.size() == 7 and OnlinePlay.players.size() == 7 and others[5].players.size() == 7)
	check("a ninth is told that it is full", await copy().join_room(other.room_code, "Ninth") == "full")
	for node in others:
		node.leave()
	await until(func(): return other.players.size() == 1)
	check("they are gone again", other.players.size() == 1)

	stand_in.stop()
	await wait(1.0)
	check("playing goes on without Supabase", OnlinePlay.in_room() and other.players.size() == 1 and not OnlinePlay.rejoining)
	stand_in.start()
	await until(func(): return other.room.line_open, 12.0)
	check("the host's line comes back", other.room.line_open)

	OnlinePlay.peer.close()
	await until(func(): return OnlinePlay.rejoining)
	check("a lost connection is noticed", OnlinePlay.rejoining)
	await until(func(): return not OnlinePlay.rejoining, 25.0)
	check("and comes back by itself", OnlinePlay.in_room() and OnlinePlay.players.size() == 1)

	OnlinePlay.leave()
	await until(func(): return other.players.is_empty())
	other.leave()
	await wait(0.6)
	check("a room that stopped is gone", await OnlinePlay.join_room("333333", "Me") == "no_room")

	await go("res://Scenes/Levels/TitleScreen.tscn")
	var menu: OnlineMenu = scene().online_menu
	menu.open()
	menu.choose_way(false)
	menu.values.name = "Me"
	menu.rows[1].action.call()
	await until(func(): return menu.page == "room")
	var texts := menu.rows.map(func(row): return row.text)
	check("the menu hosts with a code", OnlinePlay.hosting and "MENU_ONLINE_ROOM_CODE" in texts and not "MENU_ONLINE_AT_HOME" in texts)
	check("and shows it", menu.row_text(menu.rows[texts.find("MENU_ONLINE_ROOM_CODE")]).ends_with(Room.shown(OnlinePlay.room_code)))
	check("a friend joins with it", await other.join_room(OnlinePlay.room_code, "Other") == "")
	await custom_level_over(other)
	OnlinePlay.leave()
	await until(func(): return not other.in_room())
	check("the host stopping ends it", not other.in_room() and not other.rejoining and latest_line(other, "THE HOST STOPPED THE GAME"))

## The biggest thing that is ever sent.
func custom_level_over(other: Node) -> void:
	var random := Crypto.new().generate_random_bytes(150000)
	OnlinePlay.shared_level = {"h": "test", "file": {}, "packed": Marshalls.raw_to_base64(random)}
	var got := []
	OnlinePlay.send_level(OnlinePlay.guests.keys()[0], 1)
	var count: int = OnlinePlay.waiting_to_send.values()[0].size()
	await until(func():
		if other.arriving.has(1.0) or other.arriving.has(1):
			got.assign([other.arriving.get(1, other.arriving.get(1.0)).pieces.size()])
		return OnlinePlay.waiting_to_send.is_empty(), 60.0)
	await wait(1.0)
	print("PIECES ", count, " ARRIVED ", got)
	check("a big custom level gets through", OnlinePlay.waiting_to_send.is_empty() and other.in_room() and not got.is_empty() and got[0] >= count - 1)

func latest_line(play: Node, text: String) -> bool:
	return play.chat.lines.get_children().any(func(line): return line.text == text)

## For trying two devices: --part=13 hosts a real room and says its code, and --part=14 --code=ABC234 joins one.
## Either plays 1-1 as soon as someone is there, for a minute and a half.
func with_someone(part: String) -> void:
	if part == "13":
		check("hosting", await OnlinePlay.host_room("Windows") == "")
		print("CODE ", OnlinePlay.room_code)
	else:
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--code="):
				check("joining", await OnlinePlay.join_room(argument.trim_prefix("--code="), "Windows") == "")
	await until(func(): return not OnlinePlay.players.is_empty(), 60.0)
	print("PLAYERS ", OnlinePlay.players.values().map(func(player): return player.name))
	await wait(1.0)
	OnlinePlay.say("Hello from Windows")
	Global.current_campaign = "SMB1"
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.in_title_screen = false
	await go("res://Scenes/Levels/SMB1/World1/1-1.tscn")
	for i in 30:
		await wait(3.0)
		if OnlinePlay.players.is_empty():
			break
		var other = OnlinePlay.players.values()[0]
		print("STATE ", other.state, " SEEN ", other.stand_in != null)
	for line in OnlinePlay.chat.lines.get_children():
		print("CHAT ", line.text)
	OnlinePlay.leave()
	await wait(1.0)

## With the real relay: --part=15 --room-server=ws://127.0.0.1:26190
func over_the_relay() -> void:
	var stand_in := StandIn.new()
	add_child(stand_in)
	stand_in.start()
	stand_in.relay_only = true
	var other := copy()
	check("hosting", await other.host_room("Other") == "")
	var started := Time.get_ticks_msec()
	check("joining over nothing but the relay", await OnlinePlay.join_room(other.room_code, "Me") == "")
	print("JOINED AFTER ", Time.get_ticks_msec() - started, " ms, RELAY CANDIDATES ", stand_in.relays)
	OnlinePlay.say("Over the relay")
	await wait(1.5)
	check("chat gets through", latest_line(other, "ME: OVER THE RELAY"))
	OnlinePlay.leave()
	other.leave()
	await wait(0.5)

func wifi_copy(in_browser: bool) -> Node:
	var made := copy()
	made.wifi_port = 26070
	made.wifi.port = 26075
	made.wifi.only_list = in_browser
	return made

func finder_for(in_browser: bool) -> WifiGames:
	var made := WifiGames.new()
	made.port = 26075
	made.only_list = in_browser
	add_child(made)
	return made

## Browsers and other devices finding each other on one Wi-Fi: --online-here --part=16 --room-server=ws://127.0.0.1:26190
func over_wifi() -> void:
	for text: String in ["candidate:1 1 UDP 2122317823 192.168.1.20 50000 typ host", "a=candidate:1 1 udp 1 7a1c-22.local 50000 typ host", "candidate:1 1 UDP 1 172.20.0.3 5 typ host", "candidate:1 1 UDP 1 fe80::1 5 typ host"]:
		check("near: " + text.get_slice(" ", 4), Room.is_near(text))
	for text: String in ["candidate:1 1 UDP 1 8.8.8.8 5 typ host", "candidate:1 1 UDP 1 172.40.0.3 5 typ host", "candidate:1 1 UDP 1 2001:db8::1 5 typ host", "candidate:1 1 UDP 1 10.example.com 5 typ host",
			"candidate:1 1 UDP 1 192.168.1.20 5 typ srflx raddr 0.0.0.0 rport 0", "candidate:1 1 UDP 1 192.168.1.20 5 typ relay raddr 0.0.0.0 rport 0", "", "candidate:"]:
		check("not near: " + text.get_slice(" ", 4), not Room.is_near(text))
	var alone := wifi_copy(false)
	check("a host doesn't need the internet", await alone.host_over_wifi("Alone") == "" and alone.in_room() and alone.side == null)
	alone.leave()
	await wait(0.6)
	var stand_in := StandIn.new()
	add_child(stand_in)
	stand_in.start()

	for host_in_browser: bool in [false, true]:
		var where := "a browser" if host_in_browser else "a device"
		var other := wifi_copy(host_in_browser)
		check(where + " hosts", await other.host_over_wifi("Other") == "" and other.over_wifi)
		var finders := [finder_for(false), finder_for(true)]
		for finder: WifiGames in finders:
			finder.look()
		await until(func(): return finders.all(func(finder): return finder.games.size() == 1), 8.0)
		check("both find it, once", finders.all(func(finder): return finder.games.size() == 1 and finder.games.values()[0].game.name == "Other"))
		var direct: Dictionary = finders[0].games.values()[0].game
		var listed: Dictionary = finders[1].games.values()[0].game
		check("in the right way", direct.has("address") != host_in_browser and listed.has("room"))
		await wait(3.5)
		check("and it stays there once", finders[0].games.size() == 1 and finders[0].games.values()[0].game.has("address") != host_in_browser)
		check("the browser gets in", await OnlinePlay.join_room(listed.room, "Me", true) == "" and OnlinePlay.over_wifi and OnlinePlay.name_of(1) == "Other")
		var second := wifi_copy(false)
		var error: String = await second.join(direct.address, direct.port, "Third", true) if direct.has("address") else await second.join_room(direct.room, "Third", true)
		check("someone else too", error == "" and other.players.size() == 2)
		await until(func(): return OnlinePlay.players.size() == 2 and second.players.size() == 2)
		check("everyone sees everyone", OnlinePlay.players.size() == 2 and second.players.size() == 2)
		await wait(0.3)
		OnlinePlay.say("From the browser")
		await until(func(): return latest_line(second, "ME: FROM THE BROWSER"))
		second.say("From the other")
		await until(func(): return latest_line(OnlinePlay, "THIRD: FROM THE OTHER"))
		check("chat reaches everyone", latest_line(second, "THIRD: FROM THE OTHER") and latest_line(other, "THIRD: FROM THE OTHER") and latest_line(OnlinePlay, "THIRD: FROM THE OTHER"))
		await until(func(): return finders[1].games.values()[0].game.players == 3, 8.0)
		check("the list counts them", finders[1].games.values()[0].game.players == 3)
		OnlinePlay.leave()
		await until(func(): return other.players.size() == 1 and second.players.size() == 1)
		check("the browser can leave", other.players.size() == 1 and second.players.size() == 1)
		check("and come back", await OnlinePlay.join_room(listed.room, "Me", true) == "")
		# Nobody sees the host's goodbye if the connection just breaks.
		OnlinePlay.peer.close()
		await until(func(): return OnlinePlay.rejoining)
		await until(func(): return OnlinePlay.in_room() and not OnlinePlay.rejoining and OnlinePlay.my_id != 0, 15.0)
		check("also after a broken connection", OnlinePlay.in_room() and OnlinePlay.over_wifi and other.players.size() == 2)
		other.leave()
		await until(func(): return not OnlinePlay.in_room() and not second.in_room())
		check("the host's goodbye reaches both", not OnlinePlay.in_room() and not second.in_room() and other.side == null and other.side_room == null)
		await until(func(): return finders.all(func(finder): return finder.games.is_empty()), 14.0)
		check("and the game disappears", finders.all(func(finder): return finder.games.is_empty()))
		for made: Node in finders + [other, second]:
			made.queue_free()
		await wait(1.0)

	var victim := finder_for(true)
	victim.look()
	await wait(0.5)
	for payload: Variant in [{"k": "here"}, {"k": "here", "id": "0123456789abcdef", "room": 5, "n": 1}, {"k": "here", "id": "0123456789abcdef", "room": "222222", "n": "x"}, {"k": "here", "id": [], "room": "222222", "n": 1}, {"k": ["here"]}]:
		stand_in.tell(victim.list.topic(), payload)
	await wait(0.4)
	check("nonsense on the list is ignored", victim.games.is_empty())
	for i in 20:
		stand_in.tell(victim.list.topic(), {"k": "here", "id": "%016x" % i, "room": "222222", "name": "X", "n": 1})
	await wait(0.4)
	check("it can't grow without end", victim.games.size() == WifiGames.MAX_GAMES)
	victim.receive({"t": "here", "id": "f".repeat(16), "name": "Real", "port": 26070.0, "n": 1.0}, ["127.0.0.1", 26075])
	check("and doesn't hide a direct answer", victim.games.size() == WifiGames.MAX_GAMES and victim.games.has("f".repeat(16)))

## With real browsers on this Wi-Fi and the real services: --part=17 hosts for a while, --part=18 joins the first game it finds.
func wifi_with_someone(as_host: bool) -> void:
	OnlinePlay.wifi.only_list = true
	if as_host:
		check("hosting", await OnlinePlay.host_over_wifi("Device") == "")
	else:
		var finder := finder_for(true)
		finder.look()
		check("a game shows up", await until(func(): return not finder.games.is_empty(), 25.0))
		if finder.games.is_empty():
			return
		print("FOUND ", finder.games.values()[0].game)
		var started := Time.get_ticks_msec()
		check("and lets me in", await OnlinePlay.join_room(finder.games.values()[0].game.room, "Device", true) == "")
		print("JOINED AFTER ", Time.get_ticks_msec() - started, " ms")
	check("someone is there", await until(func(): return OnlinePlay.players.size() > 0, 40.0))
	await wait(1.0)
	OnlinePlay.say("Hello from the device")
	await wait(8.0)
	print("CHAT ", OnlinePlay.chat.lines.get_children().map(func(line): return line.text))
	OnlinePlay.leave()
	await wait(0.6)
