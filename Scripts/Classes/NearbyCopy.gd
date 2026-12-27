class_name NearbyCopy
extends Node
## Copies one file straight between two devices of the same player on the same network. Nothing in between sees it.
## Both sides look for each other, asking every address of the network, because that opens the way back through
## most firewalls and works on phones, where asking everyone at once isn't always allowed. Where it is, that is done
## too, for larger networks and for two computers with a cable between them.
## Every message is encrypted and signed with the key that only this account's devices know. Anything else is ignored.
## To the device with the file: find, want {n}, thanks. From it: here {size}, piece {n, d}. Each names the game.

signal arrived(file: PackedByteArray)
signal sent

const PORT := 25566
const GAME := "smb"
const PIECE := 800
const MAX_SIZE := 1_000_000
const MAX_PACKET := 2000
const PIECES_AT_ONCE := 16
const LOOK_EVERY := 2.0
const ADDRESSES_PER_FRAME := 16
const PACKETS_PER_FRAME := 64
const ASK_EVERY := 0.2
const GIVE_UP_AFTER := 5.0

var keys: Array[PackedByteArray] = []
## What to give away. Empty on the device that needs it.
var file := PackedByteArray()
var pieces: Dictionary[int, PackedByteArray] = {}
var size := 0
## The device with the file: [address, port]
var other := []
var delivered := false

var socket := PacketPeerUDP.new()
var target_port := PORT
var to_ask: Array[String] = []
var look_wait := 0.0
var ask_wait := 0.0
var silence := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func give(bytes: PackedByteArray, for_keys: Array[PackedByteArray]) -> bool:
	file = bytes
	return start(for_keys)

func look_for(key: PackedByteArray) -> bool:
	file = PackedByteArray()
	return start([key] as Array[PackedByteArray])

func start(new_keys: Array[PackedByteArray]) -> bool:
	stop()
	keys = new_keys
	# A second copy of the game on this device gets another port, and finds the first one through the usual port.
	if keys.is_empty() or (socket.bind(PORT) != OK and socket.bind(0) != OK):
		return false
	socket.set_broadcast_enabled(true)
	set_process(true)
	return true

func stop() -> void:
	set_process(false)
	socket.close()
	pieces.clear()
	to_ask.clear()
	other = []
	size = 0
	look_wait = 0.0
	delivered = false

func _exit_tree() -> void:
	stop()

func progress() -> float:
	return float(pieces.size()) / piece_count(size) if size > 0 else 0.0

func _process(delta: float) -> void:
	look_around(delta)
	for i in PACKETS_PER_FRAME:
		if not socket.is_bound() or socket.get_available_packet_count() == 0:
			break
		var packet := socket.get_packet()
		var from := [socket.get_packet_ip(), socket.get_packet_port()]
		for key in keys:
			var message := open_message(key, packet)
			if message.get("game") == GAME:
				receive(message, key, from)
				break
	if not other.is_empty():
		silence += delta
		ask_wait -= delta
		if silence > GIVE_UP_AFTER:
			other = []
			look_wait = 0.0
		elif ask_wait <= 0.0:
			ask_for_pieces()

# --- Finding each other ---

func look_around(delta: float) -> void:
	if not other.is_empty() or delivered:
		return
	look_wait -= delta
	if look_wait <= 0.0 and to_ask.is_empty():
		look_wait = LOOK_EVERY
		to_ask = places_nearby(IP.get_local_addresses())
	for i in mini(ADDRESSES_PER_FRAME, to_ask.size()):
		var address: String = to_ask.pop_back()
		for key in keys:
			send(greeting(), key, [address, target_port])

func greeting() -> Dictionary:
	return {"t": "find"} if file.is_empty() else {"t": "here", "size": file.size()}

## Every address that shares its first three numbers with one of ours, on private networks only.
static func addresses_nearby(own: PackedStringArray) -> Array[String]:
	var found: Array[String] = []
	var done := []
	for address in own:
		if not HostCode.is_ip(address) or HostCode.is_public(address) or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		var network := address.get_basename()
		if network in done:
			continue
		done.append(network)
		for i in range(1, 255):
			found.append("%s.%d" % [network, i])
	return found

## The same, and everyone at once. Those are last, which is where asking starts.
## How large a network is isn't known, so every possible size is asked. The one address for all networks isn't enough,
## because Windows only sends that through one of them, which can be a virtual machine's.
static func places_nearby(own: PackedStringArray) -> Array[String]:
	var found := addresses_nearby(own)
	if OS.has_feature("ios"):
		return found
	var everyone: Array[String] = []
	for address in own:
		if not HostCode.is_ip(address) or address.begins_with("127."):
			continue
		# Computers without a router make up an address that starts like this.
		var no_router := address.begins_with("169.254.")
		if not no_router and HostCode.is_public(address):
			continue
		var numbers := address.split(".")
		var number := (int(numbers[0]) << 24) | (int(numbers[1]) << 16) | (int(numbers[2]) << 8) | int(numbers[3])
		var most: int = {"10": 24, "172": 20}.get(numbers[0], 16)
		for bits in range(16 if no_router else 8, most + 1):
			var all := number | ((1 << bits) - 1)
			var place := "%d.%d.%d.%d" % [all >> 24, (all >> 16) & 255, (all >> 8) & 255, all & 255]
			if not place in everyone:
				everyone.append(place)
	if not everyone.is_empty():
		everyone.append("255.255.255.255")
	return found + everyone

# --- Messages ---

func receive(message: Dictionary, key: PackedByteArray, from: Array) -> void:
	if file.is_empty():
		match message.get("t"):
			"here":
				var offered := int(message.get("size", 0))
				if other.is_empty() and offered > 0 and offered <= MAX_SIZE:
					if offered != size:
						pieces.clear()
					size = offered
					other = from
					silence = 0.0
					ask_for_pieces()
			"piece":
				if from == other:
					take_piece(int(message.get("n", -1)), Marshalls.base64_to_raw(str(message.get("d", ""))))
		return
	match message.get("t"):
		"find": send(greeting(), key, from)
		"want":
			var wanted = message.get("n")
			if wanted is Array:
				for n in wanted.slice(0, PIECES_AT_ONCE):
					if (n is float or n is int) and n >= 0 and n < piece_count(file.size()):
						var start_at := int(n) * PIECE
						send({"t": "piece", "n": int(n), "d": Marshalls.raw_to_base64(file.slice(start_at, start_at + PIECE))}, key, from)
		"thanks":
			if not delivered:
				delivered = true
				sent.emit()

static func piece_count(bytes: int) -> int:
	return ceili(float(bytes) / PIECE)

func ask_for_pieces() -> void:
	ask_wait = ASK_EVERY
	var missing := range(piece_count(size)).filter(func(n): return not pieces.has(n))
	send({"t": "want", "n": missing.slice(0, PIECES_AT_ONCE)}, keys[0], other)

func take_piece(n: int, bytes: PackedByteArray) -> void:
	if n < 0 or n >= piece_count(size) or bytes.size() != mini(PIECE, size - n * PIECE):
		return
	silence = 0.0
	pieces[n] = bytes
	if pieces.size() == piece_count(size):
		var whole := PackedByteArray()
		for i in pieces.size():
			whole.append_array(pieces[i])
		# Said more than once, because a message can get lost.
		for i in 3:
			send({"t": "thanks"}, keys[0], other)
		stop()
		arrived.emit(whole)
	elif pieces.size() % PIECES_AT_ONCE == 0:
		ask_for_pieces()

func send(message: Dictionary, key: PackedByteArray, to: Array) -> void:
	message.game = GAME
	if socket.set_dest_address(to[0], to[1]) == OK:
		socket.put_packet(close_message(key, message))

# --- Encryption: a random start, the text in AES-256-CBC, and an HMAC of both ---

static func part_key(key: PackedByteArray, use: String) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, use.to_utf8_buffer())

static func close_message(key: PackedByteArray, message: Dictionary) -> PackedByteArray:
	var text := JSON.stringify(message).to_utf8_buffer()
	var padding := 16 - text.size() % 16
	for i in padding:
		text.append(padding)
	var crypto := Crypto.new()
	var start_with := crypto.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, part_key(key, "hide"), start_with)
	var packet := start_with + aes.update(text)
	aes.finish()
	return packet + crypto.hmac_digest(HashingContext.HASH_SHA256, part_key(key, "sign"), packet)

static func open_message(key: PackedByteArray, packet: PackedByteArray) -> Dictionary:
	if packet.size() < 64 or packet.size() > MAX_PACKET or packet.size() % 16 != 0:
		return {}
	var crypto := Crypto.new()
	var signed_part := packet.slice(0, -32)
	if not crypto.constant_time_compare(crypto.hmac_digest(HashingContext.HASH_SHA256, part_key(key, "sign"), signed_part), packet.slice(-32)):
		return {}
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, part_key(key, "hide"), packet.slice(0, 16))
	var text := aes.update(signed_part.slice(16))
	aes.finish()
	var message = JSON.parse_string(text.slice(0, -clampi(text[-1], 1, 16)).get_string_from_utf8())
	return message if message is Dictionary else {}
