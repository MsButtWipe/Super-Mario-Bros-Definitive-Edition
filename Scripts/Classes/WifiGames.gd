class_name WifiGames
extends Node
## Lets the games that are hosted on a network, over Wi-Fi or a cable, show up on the other devices there, without any code.
## The device that looks asks every address of the network, because asking everyone at once isn't allowed on all phones,
## and every host answers it: find {game}, here {game, id, name, port, n}. Nothing leaves the network.
## Browsers can't do that, so everyone also looks at a list on the internet (see WifiList) as far as there is a connection.

signal changed

const List := preload("res://Scripts/Classes/WifiList.gd")

const PORT := 25567
const MAX_PACKET := 500
const MAX_GAMES := 6
const LOOK_EVERY := 2.0
## How long a game that stopped answering stays in the list, in milliseconds.
const FORGET_AFTER := 7000
const ADDRESSES_PER_FRAME := 16
const PACKETS_PER_FRAME := 32

## Another one is only for tests.
var port := PORT
## The games found so far, by the number that each host made up: {address, seen, game}, and a game is {name, players, address, port},
## or {name, players, room} when it was on the list.
var games: Dictionary[String, Dictionary] = {}
## Whether this is the host, which answers.
var answering := false
## Says what to answer: {name, port, n, room}
var about := Callable()
var id := ""
var socket := PacketPeerUDP.new()
var to_ask: Array[String] = []
var look_wait := 0.0
var looking := false
## Browsers only have the list. Tests can pretend to be one.
var only_list := OS.has_feature("web")
var list: List = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## The host can be found from now on. Another host on this same device is in the way, then only the code is left.
func answer(new_about: Callable) -> bool:
	stop()
	about = new_about
	id = Crypto.new().generate_random_bytes(8).hex_encode()
	answering = only_list or socket.bind(port, "127.0.0.1" if only_here() else "*") == OK
	open_list(func():
		var answer: Dictionary = about.call()
		return {"id": id, "room": answer.room, "name": answer.name, "n": answer.n, "max": answer.max})
	return answering

func look() -> void:
	stop()
	looking = true
	if not only_list:
		socket.bind(0, "127.0.0.1" if only_here() else "*")
		socket.set_broadcast_enabled(not only_here())
	open_list()
	list.found.connect(found_on_list)

func open_list(answer_there := Callable()) -> void:
	list = List.new()
	list.about = answer_there
	add_child(list)
	list.start()

func stop() -> void:
	socket.close()
	if list != null:
		list.close()
		list = null
	answering = false
	looking = false
	games.clear()
	to_ask.clear()
	look_wait = 0.0

func is_looking() -> bool:
	return looking

func _exit_tree() -> void:
	stop()

## For tests: nothing outside of this computer is asked, so the firewall has nothing to ask either.
static func only_here() -> bool:
	return OS.get_cmdline_user_args().has("--online-here")

static func places_to_ask() -> Array[String]:
	return ["127.0.0.1"] as Array[String] if only_here() else NearbyCopy.places_nearby(IP.get_local_addresses())

func _process(delta: float) -> void:
	if looking:
		look_around(delta)
	if not socket.is_bound():
		return
	for i in PACKETS_PER_FRAME:
		if socket.get_available_packet_count() == 0:
			break
		var packet := socket.get_packet()
		var from := [socket.get_packet_ip(), socket.get_packet_port()]
		if packet.size() > MAX_PACKET:
			continue
		var parser := JSON.new()
		if parser.parse(packet.get_string_from_utf8()) == OK and parser.data is Dictionary and parser.data.get("game") == OnlinePlay.GAME:
			receive(parser.data, from)

func look_around(delta: float) -> void:
	look_wait -= delta
	if look_wait <= 0.0 and to_ask.is_empty():
		look_wait = LOOK_EVERY
		if not only_list:
			to_ask = places_to_ask()
		for game in games.keys():
			if Time.get_ticks_msec() - games[game].seen > FORGET_AFTER:
				games.erase(game)
				changed.emit()
	for i in mini(ADDRESSES_PER_FRAME, to_ask.size()):
		send({"t": "find"}, [to_ask.pop_back(), port])

func send(message: Dictionary, to: Array) -> void:
	message.game = OnlinePlay.GAME
	if socket.set_dest_address(to[0], to[1]) == OK:
		socket.put_packet(JSON.stringify(message).to_utf8_buffer())

func receive(message: Dictionary, from: Array) -> void:
	if answering:
		if message.get("t") == "find":
			send({"t": "here", "id": id}.merged(about.call()), from)
		return
	if message.get("t") != "here" or not message.get("id") is String or message.id.length() != 16:
		return
	for key in ["port", "n"]:
		if not message.get(key) is float or not is_finite(message[key]):
			return
	if message.port < 1024 or message.port > 65535:
		return
	# A direct answer is better than one from the list, which strangers could fill.
	if not games.has(message.id) and games.size() >= MAX_GAMES:
		var listed: Variant = games.find_key(games.values().filter(func(other): return other.address == "").front()) if games.values().any(func(other): return other.address == "") else null
		if listed == null:
			return
		games.erase(listed)
	# A device can have several addresses. The first one that answered works.
	var before: Dictionary = games.get(message.id, {})
	if before.get("address", "") == "":
		before = {"address": from[0]}
	if before.address != from[0]:
		return
	var game := {"name": OnlinePlay.cleaned(str(message.get("name", "")), OnlinePlay.NAME_LENGTH, "Host"),
		"players": clampi(int(message.n), 1, OnlinePlay.MAX_IN_BATTLE), "most": most_in(message), "address": from[0], "port": int(message.port)}
	var is_news: bool = game != before.get("game")
	games[message.id] = {"address": from[0], "game": game, "seen": Time.get_ticks_msec()}
	if is_news:
		changed.emit()

## How many have a place there. Older versions don't say.
static func most_in(message: Dictionary) -> int:
	var most: Variant = message.get("max")
	return clampi(int(most), 1, OnlinePlay.MAX_IN_BATTLE) if (most is float or most is int) and is_finite(most) else OnlinePlay.MAX_PLAYERS

func found_on_list(message: Dictionary) -> void:
	var before: Dictionary = games.get(message.id, {})
	if before.get("address", "") != "" or (before.is_empty() and games.size() >= MAX_GAMES):
		return
	var game := {"name": OnlinePlay.cleaned(str(message.get("name", "")), OnlinePlay.NAME_LENGTH, "Host"),
		"players": clampi(int(message.n), 1, OnlinePlay.MAX_IN_BATTLE), "most": most_in(message), "room": message.room}
	games[message.id] = {"address": "", "game": game, "seen": Time.get_ticks_msec()}
	if game != before.get("game"):
		changed.emit()
