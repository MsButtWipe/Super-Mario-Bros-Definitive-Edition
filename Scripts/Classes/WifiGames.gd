class_name WifiGames
extends Node
## Lets the games that are hosted on a Wi-Fi network show up on the other devices there, without any code.
## The device that looks asks every address of the network, because asking everyone at once isn't allowed on phones,
## and every host answers it: find {game}, here {game, id, name, port, n}. Nothing leaves the network.

signal changed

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
## The games found so far, by the number that each host made up: {address, seen, game}, and a game is {name, players, address, port}
var games: Dictionary[String, Dictionary] = {}
## Whether this is the host, which answers.
var answering := false
## Says what to answer: {name, port, n}
var about := Callable()
var id := ""
var socket := PacketPeerUDP.new()
var to_ask: Array[String] = []
var look_wait := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## The host can be found from now on. Another host on this same device is in the way, then only the code is left.
func answer(new_about: Callable) -> bool:
	stop()
	about = new_about
	id = Crypto.new().generate_random_bytes(8).hex_encode()
	answering = socket.bind(port, "127.0.0.1" if only_here() else "*") == OK
	return answering

func look() -> void:
	stop()
	socket.bind(0, "127.0.0.1" if only_here() else "*")

func stop() -> void:
	socket.close()
	answering = false
	games.clear()
	to_ask.clear()
	look_wait = 0.0

func is_looking() -> bool:
	return socket.is_bound() and not answering

func _exit_tree() -> void:
	stop()

## For tests: nothing outside of this computer is asked, so the firewall has nothing to ask either.
static func only_here() -> bool:
	return OS.get_cmdline_user_args().has("--online-here")

static func places_to_ask() -> Array[String]:
	return ["127.0.0.1"] as Array[String] if only_here() else NearbyCopy.addresses_nearby(IP.get_local_addresses())

func _process(delta: float) -> void:
	if not socket.is_bound():
		return
	if not answering:
		look_around(delta)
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
	if not games.has(message.id) and games.size() >= MAX_GAMES:
		return
	# A device can have several addresses. The first one that answered works.
	var before: Dictionary = games.get(message.id, {"address": from[0]})
	if before.address != from[0]:
		return
	var game := {"name": OnlinePlay.cleaned(str(message.get("name", "")), OnlinePlay.NAME_LENGTH, "Host"),
		"players": clampi(int(message.n), 1, OnlinePlay.MAX_PLAYERS), "address": from[0], "port": int(message.port)}
	var is_news: bool = game != before.get("game")
	games[message.id] = {"address": from[0], "game": game, "seen": Time.get_ticks_msec()}
	if is_news:
		changed.emit()
