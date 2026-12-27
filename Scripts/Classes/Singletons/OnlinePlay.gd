extends Node
## Playing online, like Super Mario World Definitive Edition: one player hosts the game on their own device and
## the others join with a short code (see OnlineRoom), or find the game on their Wi-Fi (see WifiGames). Everyone plays their own copy of the game, sees the others who
## are in the same level, and can chat.
## The host picks the save that everyone plays, and can let the others pick too. Everyone else plays along
## from the same place, without touching their own saves.
## They can also pick a custom level, which is then sent to everyone in pieces before it starts.
## Messages are JSON texts whose "t" says what they are. To the host: hello {game, name}, p {d}, say {text}, start {g},
## level {h, i, n, d}. From the host: welcome {id, players, pick, by, g, levels}, join {id, name}, leave {id}, p {id, d},
## say {id, text}, start {id, g, late}, level {id, h, i, n, d}, rule {pick}, full, bye.
## A "g" is what "my_game" or "game_of_level" makes, or {} when that game is over.

## The game, or who is in it, changed.
signal changed
## Someone else picked the save to play.
signal game_picked

## The same as Super Mario World Definitive Edition, so one router setting covers both.
const Room := preload("res://Scripts/Classes/OnlineRoom.gd")
const DEFAULT_PORT := 25565
const PORTS_TO_TRY := 4
const MAX_PLAYERS := 8
## Super Mario Bros. 35 has room for more, because nobody sees the others move there.
const MAX_IN_BATTLE := 35
const GAME := "smb"
const HOST_ID := 1
const SENDS_PER_SECOND := 10.0
const CONNECT_TIME := 6.0
const HELLO_WITHIN := 6.0
## How long the others get to hear that the host stopped, in milliseconds.
const GOODBYE_TIME := 400
const REJOIN_TRIES := 5
const REJOIN_WAIT := 3.0
const NAME_LENGTH := 16
const TEXT_LENGTH := 100
const MAX_MESSAGE := 1000
## A piece of a custom level is longer than anything else.
const MAX_PIECE_MESSAGE := 4000
const PIECE_LENGTH := 3000
const MAX_PIECES := 1000
const MAX_LEVEL_SIZE := 32 * 1024 * 1024
const PIECE_WAIT := 0.05
const MAX_PER_SECOND := 40
## The campaign that custom levels say they belong to.
const CUSTOM := "custom"
const CHAT_ACTION := "online_chat"
const COLOURS := [Color("fff07a"), Color("ff8a6b"), Color("4fd564"), Color("ffb762"), Color("e58cff"), Color("5fe0e0"), Color("d0d0ff"), Color("ff9ec4")]

var connected := false
var hosting := false
var address := ""
var port := DEFAULT_PORT
## The first port to try over Wi-Fi. Another one is only for tests.
var wifi_port := DEFAULT_PORT
var my_id := 0
var my_name := ""
## The others, by number: {name, state, stand_in}. A state is what "my_state" makes.
var players: Dictionary[int, Dictionary] = {}
## True while trying to get back in after the connection was lost.
var rejoining := false
## Whether the host lets the others pick the save.
var others_pick := false
## How many fit into this room, as the host says.
var limit := MAX_PLAYERS
## The save being played, and who picked it. Empty while there is none.
var game := {}
var game_by := 0
## The custom level that everyone plays, or last did: {h, file, packed}. The "h" tells one from another.
var shared_level := {}
## The custom level that the room's Play starts, like "shared_level", or {} for the save.
var chosen_level := {}
## Whether the host knows what to do with custom levels. Older versions don't.
var host_takes_levels := false
## Levels that are still on their way here, by who sends them: {h, n, pieces}.
var arriving := {}
## What still has to be sent, one piece of a level at a time, by who it's for.
var waiting_to_send := {}
var piece_wait := 0.0
var known_file: Variant = null
var known_hash := ""

## ENet over Wi-Fi, and WebRTC over the internet and for browsers.
var peer: MultiplayerPeer = null
## A host over Wi-Fi also has these, for the guests who play in a browser.
var side: WebRTCMultiplayerPeer = null
var side_room: Room = null
## What brings the players of a code together, or null over Wi-Fi without browsers.
var room: Room = null
## The code of the room I am in or want to be in, or "".
var room_code := ""
## What the host knows about each connection: {id, since, second, count}. The id is 0 until it said hello.
var guests: Dictionary[int, Dictionary] = {}
var refusal := ""
## Whether this room is for the people on this Wi-Fi, so that nobody needs a code.
var over_wifi := false
var wifi := WifiGames.new()
## A game we just stopped hosting, until the others have left it.
var closing: Array[MultiplayerPeer] = []
var closing_until := 0
var chat := OnlineChat.new()
var last_sent := {}
var send_wait := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(chat)
	add_child(wifi)
	changed.connect(TouchControls.pad.queue_redraw)
	add_chat_action()

## The settings also call this, because loading the controls again forgets actions that were added later.
func add_chat_action() -> void:
	if InputMap.has_action(CHAT_ACTION):
		return
	InputMap.add_action(CHAT_ACTION)
	var key := InputEventKey.new()
	key.keycode = KEY_T
	InputMap.action_add_event(CHAT_ACTION, key)
	var stick := InputEventJoypadButton.new()
	stick.button_index = JOY_BUTTON_RIGHT_STICK
	stick.device = -1
	InputMap.action_add_event(CHAT_ACTION, stick)

func in_room() -> bool:
	return connected

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		say_goodbye()
		# The game is closing, so this is the last chance for the goodbye to arrive.
		var deadline := Time.get_ticks_msec() + GOODBYE_TIME
		while not closing.is_empty() and Time.get_ticks_msec() < deadline:
			finish_goodbye()
			OS.delay_msec(5)

# --- Hosting and joining. Each returns "" on success, or an error code. ---

func host(player_name: String, new_port := DEFAULT_PORT, for_wifi := false) -> String:
	leave()
	finish_goodbye(true)
	var server := ENetMultiplayerPeer.new()
	if OS.get_cmdline_user_args().has("--online-here"):
		# For tests: only reachable from this computer, so the firewall has nothing to ask.
		server.set_bind_ip("127.0.0.1")
	if server.create_server(new_port, MAX_IN_BATTLE) != OK:
		return "port"
	port = new_port
	start_hosting(server, player_name, for_wifi)
	return ""

## Hosts for everyone who gets the code.
func host_room(player_name: String, for_wifi := false) -> String:
	leave()
	finish_goodbye(true)
	var new_room := open_room()
	new_room.nearby = for_wifi
	var error: String = await new_room.host()
	if room != new_room:
		return "offline"
	if error != "":
		close_room()
		return error
	room_code = room.code
	start_hosting(room.peer, player_name, for_wifi)
	return ""

func open_room() -> Room:
	close_room()
	room = Room.new()
	add_child(room)
	return room

func close_room() -> void:
	if room != null:
		room.close()
		room = null

func start_hosting(server: MultiplayerPeer, player_name: String, for_wifi: bool) -> void:
	peer = server
	peer.peer_connected.connect(guest_came)
	peer.peer_disconnected.connect(guest_left)
	hosting = true
	connected = true
	others_pick = bool(Settings.file.game.get("online_others_pick", false))
	my_id = HOST_ID
	my_name = cleaned(player_name, NAME_LENGTH, "Host")
	over_wifi = for_wifi
	changed.emit()

## Hosts for the people on this Wi-Fi, who find the game by themselves.
func host_over_wifi(player_name: String) -> String:
	var error := ""
	if wifi.only_list:
		error = await host_room(player_name, true)
		if error == "":
			wifi.answer(about_wifi_game)
		return error
	# Another game on this device, such as a server for something else, can be using a port already.
	for i in PORTS_TO_TRY:
		error = await host(player_name, wifi_port + i, true)
		if error == "":
			wifi.answer(about_wifi_game)
			let_browsers_in()
			break
	return error

func about_wifi_game() -> Dictionary:
	return {"name": my_name, "port": port, "n": players.size() + 1, "max": room_limit(), "room": side_room.code if side != null else room_code}

## Without internet this fails quietly, and everyone who isn't in a browser can still join.
func let_browsers_in() -> void:
	var new_room := Room.new()
	new_room.nearby = true
	side_room = new_room
	add_child(new_room)
	var error: String = await new_room.host()
	if side_room != new_room:
		return
	if error != "":
		side_room = null
		new_room.close()
		return
	side = new_room.peer
	side.peer_connected.connect(guest_came)
	side.peer_disconnected.connect(guest_left)

func join(new_address: String, new_port: int, player_name: String, on_wifi := false) -> String:
	leave()
	address = new_address.strip_edges()
	port = new_port
	if address == "":
		return "address"
	my_name = cleaned(player_name, NAME_LENGTH, "Player")
	return await come_in(on_wifi)

func join_room(code: String, player_name: String, on_wifi := false) -> String:
	leave()
	room_code = Room.tidy(code)
	my_name = cleaned(player_name, NAME_LENGTH, "Player")
	return await come_in(on_wifi)

func come_in(on_wifi: bool) -> String:
	over_wifi = on_wifi
	var error := await connect_to_host()
	if error == "":
		connected = true
		changed.emit()
	elif not connected:
		over_wifi = false
	return error

func leave() -> void:
	say_goodbye()
	connected = false
	hosting = false
	rejoining = false
	over_wifi = false
	wifi.stop()
	close_connection()
	room_code = ""
	chat.clear()
	changed.emit()

## Tells the others that this is on purpose, so that they don't wait for the host to come back.
func say_goodbye() -> void:
	if not hosting or peer == null or guests.is_empty():
		return
	pass_on({"t": "bye"})
	for way: MultiplayerPeer in [peer, side]:
		if way != null:
			way.peer_connected.disconnect(guest_came)
			way.peer_disconnected.disconnect(guest_left)
			closing.append(way)
	closing_until = Time.get_ticks_msec() + GOODBYE_TIME
	peer = null
	side = null

func finish_goodbye(at_once := false) -> void:
	for way: MultiplayerPeer in closing.duplicate():
		way.poll()
		if at_once or is_deserted(way) or Time.get_ticks_msec() > closing_until:
			way.close()
			closing.erase(way)

func is_deserted(server: MultiplayerPeer) -> bool:
	return server.host.get_peers().is_empty() if server is ENetMultiplayerPeer else server.get_peers().is_empty()

func close_connection() -> void:
	close_room()
	if side_room != null:
		side_room.close()
		side_room = null
	if side != null:
		side.close()
		side = null
	if peer != null:
		var old := peer
		peer = null
		old.close()
	my_id = 0
	game = {}
	game_by = 0
	guests.clear()
	arriving.clear()
	waiting_to_send.clear()
	last_sent = {}
	for id in players.keys():
		remove_player(id)

func connect_to_host() -> String:
	close_connection()
	refusal = ""
	var attempt: MultiplayerPeer
	if room_code != "":
		var new_room := open_room()
		new_room.nearby = over_wifi
		var error: String = await new_room.join(room_code)
		if room != new_room:
			return "offline"
		attempt = room.peer
		if error != "":
			close_room()
			return error
	else:
		attempt = ENetMultiplayerPeer.new()
		if attempt.create_client(address, port) != OK:
			return "offline"
	peer = attempt
	var greeted := false
	var deadline := Time.get_ticks_msec() + int(CONNECT_TIME * 1000)
	while peer == attempt and my_id == 0 and refusal == "" and Time.get_ticks_msec() < deadline:
		var status := attempt.get_connection_status()
		if status == MultiplayerPeer.CONNECTION_DISCONNECTED:
			break
		if status == MultiplayerPeer.CONNECTION_CONNECTED and not greeted:
			greeted = true
			be_patient(HOST_ID)
			send(HOST_ID, {"t": "hello", "game": GAME, "name": my_name})
		await get_tree().process_frame
	if peer != attempt:
		return "offline"
	if my_id == 0:
		close_connection()
		return refusal if refusal != "" else "offline"
	return ""

## Tries to get back in for a while.
func rejoin() -> void:
	rejoining = true
	close_connection()
	chat.add_notice(tr("MENU_ONLINE_REJOINING"))
	changed.emit()
	for attempt in REJOIN_TRIES:
		await get_tree().create_timer(REJOIN_WAIT).timeout
		if not rejoining:
			return
		if await connect_to_host() == "":
			rejoining = false
			chat.add_notice(tr("MENU_ONLINE_BACK_IN"))
			changed.emit()
			return
		if not rejoining:
			return
	leave()
	chat.add_notice(tr("MENU_ONLINE_ERROR_LOST"))

## The addresses this device has, for telling to someone on the same network.
func my_addresses() -> Array[String]:
	var found: Array[String] = []
	var without_router: Array[String] = []
	for network in IP.get_local_interfaces():
		var label := str(network.get("friendly", "")).to_lower()
		# These, and VirtualBox's 192.168.56, lead to programs on this computer, not to other people.
		if ["vethernet", "wsl", "virtualbox", "vmware", "docker"].any(func(word): return word in label):
			continue
		for place: String in network.addresses:
			if place.count(".") == 3 and not place.begins_with("127.") and not place.begins_with("192.168.56.") and not place in found:
				(without_router if place.begins_with("169.254.") else found).append(place)
	return found if not found.is_empty() else without_router

## The code for someone on the same network, or "".
func network_code() -> String:
	var places := my_addresses()
	return "" if places.is_empty() else HostCode.make(places[0], port)

# --- Sending ---

func send(target: int, message: Dictionary) -> void:
	var way := way_to(target)
	if way == null or way.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if not is_reachable(target):
		return
	way.set_target_peer(target)
	way.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	way.put_packet(JSON.stringify(message).to_utf8_buffer())

func way_to(target: int) -> MultiplayerPeer:
	return side if side != null and side.has_peer(target) else peer

func is_reachable(target: int) -> bool:
	var way := way_to(target)
	if way is WebRTCMultiplayerPeer:
		return way.has_peer(target) and way.get_peer(target).connected and way.get_peer(target).channels[0].get_ready_state() == WebRTCDataChannel.STATE_OPEN
	var other: ENetPacketPeer = way.get_peer(target)
	return other != null and other.get_state() == ENetPacketPeer.STATE_CONNECTED

## From the host to everyone who has said hello.
func pass_on(message: Dictionary, except := 0) -> void:
	for guest in guests:
		if guests[guest].id != 0 and guest != except:
			send_in_order(guest, message)

## From the host to one player.
func send_to(id: int, message: Dictionary) -> void:
	for guest in guests:
		if guests[guest].id == id:
			send(guest, message)

## Nothing overtakes the pieces of a level that are still waiting.
func send_in_order(target: int, message: Dictionary) -> void:
	if waiting_to_send.has(target) and message.t in ["level", "start"]:
		waiting_to_send[target].append(message)
	else:
		send(target, message)

func send_level(target: int, id: int) -> void:
	var packed: String = shared_level.packed
	var count := ceili(packed.length() / float(PIECE_LENGTH))
	var pieces: Array = waiting_to_send.get_or_add(target, [])
	for i in count:
		pieces.append({"t": "level", "id": id, "h": shared_level.h, "i": i, "n": count, "d": packed.substr(i * PIECE_LENGTH, PIECE_LENGTH)})

## Spread out, so that everything else still gets through.
func send_pieces(delta: float) -> void:
	piece_wait -= delta
	if piece_wait > 0 or waiting_to_send.is_empty():
		return
	piece_wait = PIECE_WAIT
	for target in waiting_to_send.keys():
		var messages: Array = waiting_to_send[target]
		while not messages.is_empty():
			var message: Dictionary = messages.pop_front()
			send(target, message)
			if message.t == "level":
				break
		if messages.is_empty():
			waiting_to_send.erase(target)

func say(text: String) -> void:
	text = cleaned(text, TEXT_LENGTH)
	if text == "" or not connected:
		return
	if hosting:
		pass_on({"t": "say", "id": my_id, "text": text})
		chat.add_message(my_name, text, colour_of(my_id))
	else:
		send(HOST_ID, {"t": "say", "text": text})

## The game's font only has these characters.
func cleaned(text: String, length: int, otherwise := "") -> String:
	var result := ""
	for letter in text:
		if letter >= " " and letter <= "~":
			result += letter
	result = result.strip_edges().left(length)
	return result if result != "" else otherwise

func be_patient(target: int) -> void:
	# Notices a lost connection after 5 to 12 seconds, instead of up to 30.
	var other: ENetPacketPeer = peer.get_peer(target) if way_to(target) is ENetMultiplayerPeer else null
	if other != null:
		other.set_timeout(32, 5000, 12000)

func _process(delta: float) -> void:
	finish_goodbye()
	if peer == null:
		return
	var current := peer
	for way: MultiplayerPeer in [peer, side]:
		if way != null and peer == current:
			hear_from(way)
	if peer != current or my_id == 0:
		return
	if hosting:
		for guest in guests.keys():
			if guests[guest].id == 0 and Time.get_ticks_msec() - guests[guest].since > HELLO_WITHIN * 1000:
				drop(guest)
	elif current.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED or (current is WebRTCMultiplayerPeer and not is_reachable(HOST_ID)):
		rejoin()
		return
	send_pieces(delta)
	send_wait -= delta
	if send_wait <= 0:
		# With a lot of players, all of that together would be too much for the host.
		send_wait = maxf(1.0, players.size() / float(MAX_PLAYERS)) / SENDS_PER_SECOND
		send_state()

func hear_from(way: MultiplayerPeer) -> void:
	way.poll()
	while way in [peer, side] and way.get_available_packet_count() > 0:
		var sender := way.get_packet_peer()
		var packet := way.get_packet()
		var parser := JSON.new()
		var message = null
		if packet.size() <= MAX_PIECE_MESSAGE and parser.parse(packet.get_string_from_utf8()) == OK:
			message = parser.data
		if hosting:
			hear_guest(sender, message)
		elif message is Dictionary:
			receive(message)

# --- What the host does for the others ---

func guest_came(guest: int) -> void:
	guests[guest] = {"id": 0, "since": Time.get_ticks_msec(), "second": 0, "count": 0}
	be_patient(guest)

func guest_left(guest: int) -> void:
	if not guests.has(guest):
		return
	var id: int = guests[guest].id
	guests.erase(guest)
	waiting_to_send.erase(guest)
	if id != 0:
		pass_on({"t": "leave", "id": id})
		receive({"t": "leave", "id": id})

func drop(guest: int) -> void:
	guest_left(guest)
	var server := way_to(guest)
	if server is WebRTCMultiplayerPeer:
		# It has nothing that waits until the last message is through.
		await get_tree().create_timer(GOODBYE_TIME / 1000.0).timeout
		if server in [peer, side] and server.has_peer(guest):
			server.remove_peer(guest)
	elif peer != null and peer.get_peer(guest) != null:
		peer.get_peer(guest).peer_disconnect_later()

func hear_guest(guest: int, message: Variant) -> void:
	if not guests.has(guest):
		return
	var about := guests[guest]
	var second := Time.get_ticks_msec() / 1000
	# After a hiccup, many pieces of a level can arrive at once.
	var is_piece: bool = message is Dictionary and message.get("t") == "level"
	var weight := 0.2 if is_piece else 1.0
	about.count = about.count + weight if about.second == second else weight
	about.second = second
	if not message is Dictionary or about.count > MAX_PER_SECOND or (not is_piece and JSON.stringify(message).length() > MAX_MESSAGE):
		drop(guest)
		return
	var id: int = about.id
	match message.get("t"):
		"hello":
			if id != 0:
				return
			if message.get("game") != GAME:
				drop(guest)
				return
			id = 2
			while players.has(id):
				id += 1
			if id > room_limit():
				send(guest, {"t": "full"})
				drop(guest)
				return
			var everyone := [{"id": my_id, "name": my_name}]
			for other in players:
				everyone.append({"id": other, "name": players[other].name})
			var is_custom: bool = game.get("c") == CUSTOM
			send(guest, {"t": "welcome", "id": id, "players": everyone, "pick": others_pick, "by": game_by, "g": {} if is_custom else game, "levels": true, "max": room_limit()})
			if is_custom:
				send_level(guest, game_by)
				send_in_order(guest, {"t": "start", "id": game_by, "g": game, "late": true})
			for other in players:
				if not players[other].state.is_empty():
					send(guest, {"t": "p", "id": other, "d": players[other].state})
			var arrival := {"t": "join", "id": id, "name": cleaned(str(message.get("name", "")), NAME_LENGTH, "Player")}
			pass_on(arrival)
			about.id = id
			receive(arrival)
		"p":
			if id != 0 and message.get("d") is Dictionary:
				var state := checked_state(message.d)
				pass_on({"t": "p", "id": id, "d": state}, guest)
				receive({"t": "p", "id": id, "d": state})
		"say":
			var text := cleaned(str(message.get("text", "")), TEXT_LENGTH)
			if id != 0 and text != "":
				pass_on({"t": "say", "id": id, "text": text})
				receive({"t": "say", "id": id, "text": text})
		"b":
			if id != 0:
				Global.battle.hear(id, message)
		"r":
			if id != 0:
				Global.race.hear(id, message)
		"level":
			if id != 0 and others_pick:
				collect(id, message)
		"start":
			var picked := checked_game(message.get("g"))
			if id != 0 and (game_by == id if picked.is_empty() else others_pick):
				share_game(id, picked)

# --- What happens in the game ---

func receive(message: Dictionary) -> void:
	var id := int(message.id) if message.get("id") is float or message.get("id") is int else 0
	match message.get("t"):
		"welcome":
			my_id = id
			for player in message.get("players", []):
				add_player(int(player.id), str(player.name))
			# Hosts with an older version don't say, and leave everyone to themselves.
			others_pick = bool(message.get("pick", true))
			hear_limit(message)
			host_takes_levels = message.get("levels") == true
			game = checked_game(message.get("g"))
			game_by = int(message.get("by", 0))
			changed.emit()
		"join":
			add_player(id, str(message.get("name", "")))
			# Whoever is new knows nothing yet about where we are.
			last_sent = {}
			chat.add_notice(tr("MENU_ONLINE_JOINED").replace("{NAME}", name_of(id)))
			changed.emit()
		"leave":
			chat.add_notice(tr("MENU_ONLINE_LEFT").replace("{NAME}", name_of(id)))
			remove_player(id, true)
			if id == game_by:
				game = {}
				game_by = 0
			changed.emit()
		"start":
			game = checked_game(message.get("g"))
			game_by = id
			changed.emit()
			if not game.is_empty() and id != my_id:
				chat.add_notice(tr("MENU_ONLINE_PICKED").replace("{NAME}", name_of(id)).replace("{WORLD}", name_of_game(game)))
				# Whoever just came decides for themselves, like with a save.
				if message.get("late") != true:
					game_picked.emit()
		"level":
			collect(id, message)
		"rule":
			others_pick = bool(message.get("pick"))
			hear_limit(message)
			changed.emit()
		"p":
			if players.has(id) and message.get("d") is Dictionary:
				var state := checked_state(message.d)
				var moved: bool = players[id].state.get("w") != state.w
				players[id].state = state
				show_player(id)
				if moved:
					changed.emit()
		"say":
			chat.add_message(name_of(id), str(message.get("text", "")), colour_of(id))
		"b":
			Global.battle.hear(HOST_ID, message)
		"r":
			Global.race.hear(HOST_ID, message)
		"full":
			refusal = "full"
		"bye":
			leave()
			chat.add_notice(tr("MENU_ONLINE_ERROR_CLOSED"))

## Only what we know how to use, as what it should be. It comes from someone else's game.
func checked_state(from: Dictionary) -> Dictionary:
	var state := {}
	for key in ["w", "l", "c", "a"]:
		state[key] = from[key].left(200) if from.get(key) is String else ""
	for key in ["x", "y", "s", "v", "f", "r"]:
		if (from.get(key) is float or from.get(key) is int) and is_finite(from[key]):
			state[key] = from[key]
	if not (state.has("x") and state.has("y")):
		state.erase("x")
	return state

func add_player(id: int, player_name: String) -> void:
	players[id] = {"name": player_name.left(NAME_LENGTH), "state": {}, "stand_in": null}

func remove_player(id: int, with_smoke := false) -> void:
	if players.has(id) and is_instance_valid(players[id].stand_in):
		players[id].stand_in.leave(with_smoke)
	players.erase(id)

func name_of(id: int) -> String:
	return my_name if id == my_id else players.get(id, {}).get("name", "?")

func colour_of(id: int) -> Color:
	return COLOURS[maxi(id - 1, 0) % COLOURS.size()]

# --- Which save is played ---

func may_pick() -> bool:
	return hosting or others_pick

func set_others_pick(allowed: bool) -> void:
	others_pick = allowed
	Settings.file.game.online_others_pick = allowed
	Settings.save_settings()
	tell_rules()
	changed.emit()

func tell_rules() -> void:
	limit = room_limit()
	pass_on({"t": "rule", "pick": others_pick, "max": limit})

## How many the room I host has places for.
func room_limit() -> int:
	return MAX_IN_BATTLE if Global.current_campaign == Global.battle.CAMPAIGN or Global.battle.active else MAX_PLAYERS

func hear_limit(message: Dictionary) -> void:
	limit = clampi(int(message.max), 1, MAX_IN_BATTLE) if message.get("max") is float else MAX_PLAYERS

## Whether I can be called into a match, and don't have to be taken out of something else.
func is_waiting_in_lobby() -> bool:
	return in_room() and Global.in_title_screen and not Global.transitioning_scene

func level_path(campaign: String, world: int, level: int) -> String:
	return "res://Scenes/Levels/%s/World%d/%d-%d.tscn" % [Global.PORTAL_GAMES.get(campaign, campaign), world, world, level]

## Where the save that was just chosen on the title screen starts.
func my_game() -> Dictionary:
	var game := {"c": Global.game_id(), "w": Global.world_num, "l": Global.level_num, "q": Global.second_quest,
		"n": Global.lives, "o": Global.coins, "s": Global.score}
	# Its levels can be played in the story, or for a rank.
	if game.c == "SMBANN":
		game.d = Global.current_game_mode == Global.GameMode.DISCO
	return game

## Only a game that this copy can play. It comes from someone else's.
func checked_game(from: Variant) -> Dictionary:
	if from is Dictionary and from.get("c") is String and from.c == CUSTOM:
		return {"c": CUSTOM, "h": from.h, "w": 1, "l": 1} if from.get("h") is String and from.h == shared_level.get("h") else {}
	if not from is Dictionary or not from.get("c") is String or not from.c in Global.CAMPAIGNS or from.c == Global.battle.CAMPAIGN:
		return {}
	var checked := {"c": from.c, "q": from.get("q") is bool and from.q}
	if from.c == "SMBANN":
		checked.d = not from.get("d") is bool or from.d
	for key in ["w", "l", "n", "o", "s"]:
		var number: Variant = from.get(key)
		if not (number is float or number is int) or not is_finite(number):
			return {}
		checked[key] = clampi(int(number), 0, 99 if key != "s" else 9999999)
	checked.n = maxi(checked.n, 1)
	return checked if ResourceLoader.exists(level_path(checked.c, checked.w, checked.l)) else {}

## The save I picked is the one everyone plays now, or with {} it's over.
func pick_game(picked: Dictionary) -> void:
	if hosting:
		share_game(my_id, picked)
	elif connected:
		if picked.get("c") == CUSTOM:
			send_level(HOST_ID, my_id)
		send_in_order(HOST_ID, {"t": "start", "g": picked})

func share_game(id: int, picked: Dictionary) -> void:
	if picked.get("c") == CUSTOM:
		for guest in guests:
			if guests[guest].id != 0 and guests[guest].id != id:
				send_level(guest, id)
	pass_on({"t": "start", "id": id, "g": picked})
	receive({"t": "start", "id": id, "g": picked})

## Back on the title screen, for example after a Game Over. The room stays as it is.
func back_in_lobby() -> void:
	if game_by == my_id and not game.is_empty():
		pick_game({})

## Whether someone else's save is being played, which I can play along with.
func can_join_in() -> bool:
	return in_room() and not game.is_empty() and game_by != my_id \
		and (game.c != CUSTOM or game.h == shared_level.get("h"))

## The game to play along with, at the level where whoever picked it is by now.
func game_now() -> Dictionary:
	var now := game.duplicate()
	var state: Dictionary = players.get(game_by, {}).get("state", {})
	var place := str(state.get("w", "")).split("-")
	if place.size() == 2 and str(state.get("l", "")).begins_with(game.c + "|"):
		var world := int(place[0])
		var level := int(place[1])
		if ResourceLoader.exists(level_path(game.c, world, level)):
			now.w = world
			now.l = level
	return now

## What to call it for the players.
func name_of_game(which: Dictionary) -> String:
	return name_of_level(shared_level) if which.c == CUSTOM else "%d-%d" % [which.w, which.l]

# --- Custom levels ---

func name_of_level(level: Dictionary) -> String:
	return cleaned(str(level.file.Info.get("Name", "")), NAME_LENGTH, "Custom")

## Gets a level ready for sending, or returns {} if it's too big for that.
func packed_level(file: Dictionary) -> Dictionary:
	var text := JSON.stringify(file)
	var packed := Marshalls.raw_to_base64(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	if text.to_utf8_buffer().size() > MAX_LEVEL_SIZE or packed.length() > MAX_PIECES * PIECE_LENGTH:
		return {}
	return {"h": text.md5_text(), "file": file, "packed": packed}

## Everyone in the room gets this level and starts it. Returns whether that works.
func pick_level(level: Dictionary) -> bool:
	if level.is_empty() or not (hosting or host_takes_levels):
		chat.add_notice(tr("MENU_ONLINE_ERROR_LEVEL"))
		return false
	shared_level = level
	pick_game({"c": CUSTOM, "h": level.h, "w": 1, "l": 1})
	return true

## The next piece of someone's level. It comes from someone else's game, so nothing about it is certain.
func collect(id: int, message: Dictionary) -> void:
	for key in ["i", "n"]:
		if not (message.get(key) is float or message.get(key) is int) or not is_finite(message[key]):
			return
	var index := int(message.i)
	var count := int(message.n)
	if not message.get("h") is String or not message.get("d") is String or count < 1 or count > MAX_PIECES or message.d.length() > PIECE_LENGTH:
		return
	if index == 0:
		arriving[id] = {"h": message.h, "n": count, "pieces": PackedStringArray()}
	if not arriving.has(id):
		return
	var level: Dictionary = arriving[id]
	if level.h != message.h or level.n != count or index != level.pieces.size():
		arriving.erase(id)
		return
	level.pieces.append(message.d)
	if level.pieces.size() < count:
		return
	arriving.erase(id)
	var packed := "".join(level.pieces)
	var text := Marshalls.base64_to_raw(packed).decompress_dynamic(MAX_LEVEL_SIZE, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	var parser := JSON.new()
	if text.md5_text() == level.h and parser.parse(text) == OK and ModInstaller.is_whole_level(parser.data):
		shared_level = {"h": level.h, "file": parser.data, "packed": packed}

## Tells the level being played from others, also when nobody picked it for the room.
func hash_of_level() -> String:
	if known_hash == "" or not is_same(known_file, LevelEditor.level_file):
		known_file = LevelEditor.level_file
		known_hash = JSON.stringify(known_file).md5_text()
	return known_hash

# --- Where everyone is ---

func in_level() -> bool:
	return is_instance_valid(Global.current_level) and Global.current_level.is_inside_tree() and not Global.in_title_screen \
		and Global.current_game_mode != Global.GameMode.LEVEL_EDITOR

func in_custom_level() -> bool:
	return Global.current_game_mode == Global.GameMode.CUSTOM_LEVEL and Global.current_level is CustomLevel

func level_key() -> String:
	if in_custom_level():
		return "%s|%s|%d" % [CUSTOM, hash_of_level(), Global.current_level.sublevel_id]
	return Global.game_id() + "|" + Global.current_level.scene_file_path

func my_player() -> Player:
	for node in LocalMultiplayer.players_of(Global.current_level):
		if node.player_id == LocalMultiplayer.active_player():
			return node
	return null

func my_state() -> Dictionary:
	if Global.battle.playing:
		return {"w": str(Global.battle.PLACES)}
	if not in_level():
		return {"w": ""}
	var place := cleaned(LevelEditor.level_name, NAME_LENGTH, "Custom") if in_custom_level() else "%d-%d" % [Global.world_num, Global.level_num]
	var state := {"w": place, "l": level_key()}
	var player := my_player()
	if player == null or not player.is_visible_in_tree() or not player.sprite.visible:
		return state
	state.merge({
		"x": roundi(player.global_position.x), "y": roundi(player.global_position.y),
		"c": player.character, "s": Player.POWER_STATES.find(str(player.power_state.state_name)),
		"a": str(player.sprite.animation), "v": snappedf(player.sprite.speed_scale, 0.1),
		"f": int(signf(player.sprite.scale.x)), "r": roundi(player.global_rotation_degrees)})
	return state

func send_state() -> void:
	var state := my_state()
	if state != last_sent:
		last_sent = state
		if hosting:
			pass_on({"t": "p", "id": my_id, "d": state})
		else:
			send(HOST_ID, {"t": "p", "d": state})

## Gives a player in our level someone to be seen as.
func show_player(id: int) -> void:
	var player := players[id]
	var state: Dictionary = player.state
	if not in_level() or Global.transitioning_scene:
		return
	var is_here: bool = state.get("l") is String and state.l == level_key() and state.has("x")
	if is_instance_valid(player.stand_in):
		if is_here:
			player.stand_in.add_sample(state)
		else:
			player.stand_in.leave()
			player.stand_in = null
	elif is_here:
		player.stand_in = OnlineStandIn.new()
		player.stand_in.setup(player.name, colour_of(id), state)
		Global.current_level.add_child(player.stand_in)

func _physics_process(_delta: float) -> void:
	# Someone who stands still sends nothing, so look again after every change of level.
	for id in players:
		if not is_instance_valid(players[id].stand_in) and players[id].state.has("x"):
			show_player(id)

# --- Chat ---

## Anywhere, except while typing something else.
func can_chat() -> bool:
	return in_room() and not rejoining and not chat.typing.busy and not SelectableInputOption.rebinding_input \
		and not TouchControls.editing and not MenuMouse.open_menus(MenuMouse.PANELS).any(func(menu): return menu.get("editing"))

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(CHAT_ACTION) or not can_chat():
		return
	# Someone may have given the key to a move.
	for action in LocalMultiplayer.ACTIONS:
		if in_level() and not get_tree().paused and event.is_action("%s_%d" % [action, LocalMultiplayer.active_player()]):
			return
	get_viewport().set_input_as_handled()
	chat.start_typing()
