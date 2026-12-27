extends "res://Scripts/Classes/OnlineRoom.gd"
## Finds the games on a Wi-Fi network for browsers, which can't ask the other devices there like WifiGames does.
## Everyone on a network has the same address on the internet, so its scrambled form is the name of a channel that only
## they meet in. A host there answers "find" with here {id, room, name, n}, and "room" is the code of a room (see OnlineRoom)
## with "nearby" on, which only connects within the network. The game itself never leaves it.

signal found(game: Dictionary)

const PLACE_TIME := 8.0
## The first question sometimes gets lost, so another one follows.
const PLACE_AGAIN := 1500
const PLACE_LASTS := 60000
const FIND_EVERY := 3.0
const ANSWER_EVERY := 0.5

static var known_place := ""
static var known_since := 0

## Says what to answer: {id, room, name, n}. Whoever only looks has none.
var about := Callable()
var started := false
var find_wait := 0.0
var answer_wait := 0.0
var asked := false

func start() -> void:
	started = true
	var place := await find_place()
	if place == "" or closed:
		started = false
		return
	code = "wifi-" + ("smb " + place).sha256_text().left(32)
	call_line()

func stays_open() -> bool:
	return started and code != "" and not closed

## The address that this network has on the internet, or "".
func find_place() -> String:
	if OS.get_cmdline_user_args().has("--online-here"):
		return "here"
	if known_place != "" and Time.get_ticks_msec() - known_since < PLACE_LASTS:
		return known_place
	var places: Array[String] = []
	var tries: Array[WebRTCPeerConnection] = []
	var began := Time.get_ticks_msec()
	while places.is_empty() and not closed and Time.get_ticks_msec() - began < PLACE_TIME * 1000:
		if Time.get_ticks_msec() - began >= tries.size() * PLACE_AGAIN:
			var connection := ask_place(places)
			if connection == null:
				return ""
			tries.append(connection)
		for connection in tries:
			connection.poll()
		await get_tree().process_frame
	for connection in tries:
		connection.close()
	if places.is_empty():
		return ""
	known_place = places[0]
	known_since = Time.get_ticks_msec()
	return known_place

func ask_place(places: Array[String]) -> WebRTCPeerConnection:
	var connection := WebRTCPeerConnection.new()
	if connection.initialize({"iceServers": [{"urls": STUN}]}) != OK:
		return null
	connection.session_description_created.connect(connection.set_local_description)
	connection.ice_candidate_created.connect(func(_media: String, _index: int, ice: String):
		var parts := ice.split(" ", false)
		if "typ srflx" in ice and parts.size() > 4 and parts[4].count(".") == 3:
			places.append(parts[4]))
	# Without a channel there is nothing to ask for, and a browser's one closes when nobody holds it.
	connection.set_meta("channel", connection.create_data_channel("place"))
	connection.create_offer()
	return connection

func _process(delta: float) -> void:
	super(delta)
	find_wait -= delta
	answer_wait -= delta
	if not line_open:
		# Asked as soon as the line is there.
		find_wait = 0.0
	elif not about.is_valid():
		if find_wait <= 0.0:
			find_wait = FIND_EVERY
			say({"k": "find"})
	elif asked and answer_wait <= 0.0:
		asked = false
		answer_wait = ANSWER_EVERY
		var answer: Dictionary = about.call()
		if answer.room != "":
			say({"k": "here"}.merged(answer))

func receive(message: Dictionary) -> void:
	if about.is_valid():
		asked = asked or str(message.get("k")) == "find"
	elif str(message.get("k")) == "here" and is_mark(message.get("id")) and message.get("room") is String and is_code(message.room) and is_number(message.get("n")):
		found.emit(message)
