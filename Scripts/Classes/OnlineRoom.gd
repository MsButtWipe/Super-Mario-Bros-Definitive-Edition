extends Node
## How players find each other over the internet: the host gets a short code, and whoever types it is connected to them.
## A free Supabase project passes on the few messages that this takes (see "The messages"). After that, the games talk
## to each other directly with WebRTC, or over a relay where a network doesn't allow that.
## Nothing in here is secret: these values are made for being part of a public game.

const PROJECT := "kzyiwwrirzlrorjekpsh.supabase.co"
const KEY := "sb_publishable_MvmRJaAbsURuFTjh-XKg6A_D_xOJXpR"
## Where nobody can connect directly. A login of a free relay that is only for this game, or {} for no relay.
const RELAY := {
	"urls": ["turn:free.expressturn.com:3478?transport=udp"],
	"username": "000000002113761023",
	"credential": "u9AX8nJydVGFauaAOts2II5HjXM=",
}
## Only browsers can use this one, where a network lets nothing but TCP through.
const RELAY_TCP := "turn:free.expressturn.com:3478?transport=tcp"
const STUN := ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"]
## Without 0, O, 1, I and L, which are easy to mistake for others.
const LETTERS := "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
const LENGTH := 6
const HOST_ID := 1

const HEARTBEAT := 20.0
const LINE_TIME := 8.0
const IN_USE_TIME := 0.8
const GATHER_TIME := 2.0
const KNOCK_AGAIN := 2.5
const JOIN_TIME := 20.0
const REPLACE_AFTER := 3.0
const MAX_WAITING := 8
const MAX_FRAME := 65536
const MAX_SDP := 12000
const MAX_CANDIDATES := 40

## The messages, as the payload of a broadcast in the channel of the code. Anyone may send anything there, so none of
## it is trusted. "k" says what it is: ask {} whether a room with this code is there and here {} that it is,
## knock {from} from a guest, offer {to, id, sdp, ice} from the host and answer {from, sdp, ice} from the guest.

var code := ""
var peer: WebRTCMultiplayerPeer = null
var hosting := false
var closed := false
## Whether this room is only for people on the same network.
var nearby := false
var line: WebSocketPeer = null
var line_open := false
## The number of the message that opened the channel, which the others there refer to.
var joined_with := ""
var count := 0
var beat := 0.0
var again := 0.0
var in_use := false
## The host's guests who aren't in yet, by the name they knocked with: {id, connection, since, sdp, ice}. A guest only has "host".
var waiting: Dictionary[String, Dictionary] = {}
var my_mark := ""
var knocks := 0
var knock_second := 0

# --- Codes ---

static func make_code() -> String:
	var made := ""
	while made.length() < LENGTH:
		for byte in Crypto.new().generate_random_bytes(16):
			# The rest would make some letters more likely.
			if byte < 256 - 256 % LETTERS.length() and made.length() < LENGTH:
				made += LETTERS[byte % LETTERS.length()]
	return made

static func tidy(text: String) -> String:
	return text.to_upper().replace("-", "").replace(" ", "")

static func is_code(text: String) -> bool:
	return tidy(text).length() == LENGTH and Array(tidy(text).split("")).all(func(letter): return letter in LETTERS)

static func shown(text: String) -> String:
	return text.left(3) + "-" + text.substr(3)

# --- Hosting and joining. Each returns "" on success, or an error code. ---

func host() -> String:
	hosting = true
	for attempt in 5:
		code = make_code()
		in_use = false
		if not await open_line():
			return "rooms"
		say({"k": "ask"})
		await wait(IN_USE_TIME)
		if closed or not in_use:
			break
		close_line()
	if closed or in_use:
		return "rooms"
	peer = WebRTCMultiplayerPeer.new()
	if peer.create_server() != OK:
		return "rooms"
	stay_awake()
	return ""

func join(new_code: String) -> String:
	code = tidy(new_code)
	my_mark = Crypto.new().generate_random_bytes(8).hex_encode()
	if not await open_line():
		return "rooms"
	var began := Time.get_ticks_msec()
	var knocked := -INF
	var is_there := false
	while not closed:
		var now := Time.get_ticks_msec()
		if peer != null:
			peer.poll()
			if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				close_line()
				return ""
			if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
				break
		elif now - knocked > KNOCK_AGAIN * 1000:
			if knocked > 0 and not in_use and now - began > KNOCK_AGAIN * 2000:
				return "no_room"
			knocked = now
			say({"k": "ask"})
			say({"k": "knock", "from": my_mark})
		if now - began > JOIN_TIME * 1000:
			break
		await get_tree().process_frame
	return "no_way" if in_use else "no_room"

## Whether the line is opened again when it breaks.
func stays_open() -> bool:
	return hosting and peer != null

func close() -> void:
	closed = true
	hosting = false
	close_line()
	waiting.clear()
	# When the game itself closes, this goes with it.
	if not is_inside_tree():
		return
	# Whoever still waits for an answer gets one first.
	get_tree().create_timer(2.0, true, false, true).timeout.connect(queue_free)

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

# --- The line to Supabase ---

func address() -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--room-server="):
			return argument.trim_prefix("--room-server=")
	if OS.get_cmdline_user_args().has("--online-here"):
		return ""
	return "wss://%s/realtime/v1/websocket?apikey=%s&vsn=2.0.0" % [PROJECT, KEY]

func topic() -> String:
	return "realtime:smb-" + code

func open_line() -> bool:
	call_line()
	var deadline := Time.get_ticks_msec() + int(LINE_TIME * 1000)
	while line != null and not line_open and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return line_open

func call_line() -> void:
	close_line()
	if address() == "":
		return
	line = WebSocketPeer.new()
	line.inbound_buffer_size = MAX_FRAME * 2
	line.outbound_buffer_size = MAX_FRAME * 2
	if line.connect_to_url(address()) != OK:
		line = null

func close_line() -> void:
	if line != null:
		line.close()
		# A last look, so that it is really sent.
		line.poll()
	line = null
	line_open = false
	joined_with = ""

func send_frame(place: String, event: String, payload: Dictionary) -> void:
	count += 1
	var is_phoenix := place == "phoenix"
	line.send_text(JSON.stringify([null if is_phoenix else joined_with, str(count), place, event, payload]))

func say(payload: Dictionary) -> void:
	if line_open:
		send_frame(topic(), "broadcast", {"type": "broadcast", "event": "rtc", "payload": payload})

func _process(delta: float) -> void:
	for mark: String in waiting.keys():
		var guest := waiting[mark]
		if guest.sdp != "" and not guest.told and (guest.connection.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE or Time.get_ticks_msec() - guest.since > GATHER_TIME * 1000):
			guest.told = true
			if hosting:
				say({"k": "offer", "to": mark, "id": guest.id, "sdp": guest.sdp, "ice": guest.ice})
			else:
				say({"k": "answer", "from": my_mark, "sdp": guest.sdp, "ice": guest.ice})
		if hosting and (peer == null or not peer.has_peer(guest.id) or peer.get_peer(guest.id).connected or Time.get_ticks_msec() - guest.since > JOIN_TIME * 1000):
			if peer != null and peer.has_peer(guest.id) and not peer.get_peer(guest.id).connected:
				peer.remove_peer(guest.id)
			waiting.erase(mark)
	if line == null:
		# The room stays open for others when the line breaks.
		if stays_open():
			again -= delta
			if again <= 0:
				again = REPLACE_AFTER
				call_line()
		return
	line.poll()
	match line.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if joined_with == "":
				joined_with = str(count + 1)
				send_frame(topic(), "phx_join", {"config": {"broadcast": {"ack": false, "self": false}, "presence": {"enabled": false}, "private": false}})
				beat = HEARTBEAT
			beat -= delta
			if beat <= 0:
				beat = HEARTBEAT
				send_frame("phoenix", "heartbeat", {})
			while line != null and line.get_available_packet_count() > 0:
				hear(line.get_packet())
		WebSocketPeer.STATE_CLOSED:
			line = null
			line_open = false
			joined_with = ""
			again = REPLACE_AFTER

func hear(packet: PackedByteArray) -> void:
	var parser := JSON.new()
	if packet.size() > MAX_FRAME or parser.parse(packet.get_string_from_utf8()) != OK:
		return
	var frame: Variant = parser.data
	if not frame is Array or frame.size() != 5 or str(frame[2]) != topic() or not frame[4] is Dictionary:
		return
	match frame[3]:
		"phx_reply":
			if str(frame[1]) == joined_with:
				line_open = str(frame[4].get("status")) == "ok"
				if not line_open:
					close_line()
		"phx_error", "phx_close":
			close_line()
			again = REPLACE_AFTER
		"broadcast":
			if str(frame[4].get("event")) == "rtc" and frame[4].get("payload") is Dictionary:
				receive(frame[4].payload)

func receive(message: Dictionary) -> void:
	match message.get("k"):
		"ask":
			if hosting and peer != null:
				say({"k": "here"})
		"here":
			in_use = true
		"knock":
			if hosting and peer != null and is_mark(message.get("from")) and may_knock():
				welcome(message.from)
		"offer":
			if not hosting and peer == null and str(message.get("to")) == my_mark and is_description(message) and is_number(message.get("id")) and message.id > HOST_ID and message.id < 0x7fffffff:
				in_use = true
				take_offer(message)
		"answer":
			if hosting and is_mark(message.get("from")) and waiting.has(message.from) and is_description(message):
				var guest := waiting[message.from]
				if not guest.answered:
					guest.answered = true
					use_description(guest.connection, "answer", message)

func may_knock() -> bool:
	var second := Time.get_ticks_msec() / 5000
	knocks = knocks + 1 if second == knock_second else 1
	knock_second = second
	return knocks <= MAX_WAITING * 2 and waiting.size() < MAX_WAITING

func is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)

func is_mark(value: Variant) -> bool:
	return value is String and value.length() == 16 and value.is_valid_hex_number()

func is_description(message: Dictionary) -> bool:
	return message.get("sdp") is String and message.sdp.length() <= MAX_SDP and message.get("ice") is Array and message.ice.size() <= MAX_CANDIDATES \
		and message.ice.all(func(ice): return ice is Array and ice.size() == 3 and ice[0] is String and ice[0].length() < 100 and is_number(ice[1]) and ice[2] is String and ice[2].length() < 500)

# --- Connecting to one another ---

func connection_for(mark: String, id: int) -> WebRTCPeerConnection:
	var servers := [{"urls": STUN}]
	if not RELAY.is_empty():
		servers.append(RELAY.duplicate(true))
		if OS.has_feature("web"):
			servers[1].urls.append(RELAY_TCP)
	if nearby or OS.get_cmdline_user_args().has("--online-here"):
		servers.clear()
	var connection := WebRTCPeerConnection.new()
	if connection.initialize({"iceServers": servers}) != OK:
		return null
	waiting[mark] = {"id": id, "connection": connection, "since": Time.get_ticks_msec(), "sdp": "", "ice": [], "told": false, "answered": false}
	connection.session_description_created.connect(func(type: String, sdp: String):
		if waiting.has(mark):
			waiting[mark].sdp = sdp
			waiting[mark].since = Time.get_ticks_msec()
			waiting[mark].connection.set_local_description(type, sdp))
	connection.ice_candidate_created.connect(func(media: String, index: int, ice: String):
		if waiting.has(mark) and waiting[mark].ice.size() < MAX_CANDIDATES:
			waiting[mark].ice.append([media, index, ice]))
	return connection

## Someone wants to come in.
func welcome(mark: String) -> void:
	if waiting.has(mark):
		return
	var id := randi_range(2, 0x7ffffffe)
	while peer.has_peer(id):
		id = randi_range(2, 0x7ffffffe)
	var connection := connection_for(mark, id)
	if connection == null or peer.add_peer(connection, id) != OK or connection.create_offer() != OK:
		waiting.erase(mark)

func take_offer(message: Dictionary) -> void:
	var connection := connection_for("host", HOST_ID)
	if connection == null:
		return
	peer = WebRTCMultiplayerPeer.new()
	if peer.create_client(int(message.id)) != OK or peer.add_peer(connection, HOST_ID) != OK:
		peer = null
		return
	use_description(connection, "offer", message)

func use_description(connection: WebRTCPeerConnection, type: String, message: Dictionary) -> void:
	var sdp: String = message.sdp
	if nearby:
		sdp = "\n".join(Array(sdp.split("\n")).filter(func(text): return not text.begins_with("a=candidate") or is_near(text)))
	if connection.set_remote_description(type, sdp) != OK:
		return
	for ice in message.ice:
		if nearby and not is_near(ice[2]):
			continue
		connection.add_ice_candidate(ice[0], int(ice[1]), ice[2])

## Whether a way to connect leads to the same network. Browsers only tell a made-up name that ends with .local.
static func is_near(candidate: String) -> bool:
	var parts := candidate.split(" ", false)
	if parts.size() < 8 or not "typ host" in candidate:
		return false
	var place := parts[4].to_lower()
	if place.ends_with(".local") or place.begins_with("fe80:") or (":" in place and (place.begins_with("fc") or place.begins_with("fd"))):
		return true
	var numbers := place.split(".")
	return place.is_valid_ip_address() and numbers.size() == 4 and (numbers[0] in ["10", "127"] or place.begins_with("192.168.") or place.begins_with("169.254.")
		or (numbers[0] == "172" and int(numbers[1]) in range(16, 32)))

## Supabase puts a free project to sleep after a quiet week, unless someone reads something now and then.
func stay_awake() -> void:
	if address() != "wss://%s/realtime/v1/websocket?apikey=%s&vsn=2.0.0" % [PROJECT, KEY]:
		return
	var http := HTTPRequest.new()
	http.timeout = 10
	add_child(http)
	http.request_completed.connect(func(_result, _code, _headers, _body): http.queue_free())
	http.request("https://%s/rest/v1/keepalive?select=id" % PROJECT, ["apikey: " + KEY])
