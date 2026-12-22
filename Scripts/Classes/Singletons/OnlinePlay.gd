extends Node
## Playing online, like Super Mario World Definitive Edition: everyone plays their own copy of the game,
## sees the others who are in the same level, and can chat. Rooms are joined with a short code and run on the
## account server (Server/src/room.js), so nobody has to change their router.

## The room, or who is in it, changed.
signal changed

const SENDS_PER_SECOND := 10.0
const CONNECT_TIME := 8.0
const PING_EVERY := 10.0
const SILENT_FOR := 25.0
const REJOIN_TRIES := 6
const REJOIN_WAIT := 3.0
const CODE_LENGTH := 5
const NAME_LENGTH := 16
const CHAT_ACTION := "online_chat"
const COLOURS := [Color("d0d0ff"), Color("ff8a6b"), Color("4fd564"), Color("ffb762"), Color("e58cff"), Color("5fe0e0"), Color("fff07a"), Color("ff9ec4")]

## The code of the room we are in, or "".
var room := ""
var my_id := 0
var my_name := ""
## The others, by number: {name, state, stand_in}. A state is what "my_state" makes.
var players: Dictionary[int, Dictionary] = {}
## True while trying to get back into the room after the connection was lost.
var rejoining := false

var socket: WebSocketPeer = null
var chat := OnlineChat.new()
var last_sent := {}
var send_wait := 0.0
var ping_wait := 0.0
var silence := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputMap.add_action(CHAT_ACTION)
	var key := InputEventKey.new()
	key.keycode = KEY_T
	InputMap.action_add_event(CHAT_ACTION, key)
	var stick := InputEventJoypadButton.new()
	stick.button_index = JOY_BUTTON_RIGHT_STICK
	stick.device = -1
	InputMap.action_add_event(CHAT_ACTION, stick)
	add_child(chat)
	changed.connect(TouchControls.pad.queue_redraw)

func in_room() -> bool:
	return room != ""

# --- Rooms. Each returns "" on success, or an error code. ---

func host(player_name: String) -> String:
	var answer := await AccountManager.send_request(HTTPClient.METHOD_POST, "/games/smb/rooms", {})
	if answer.has("error"):
		return answer.error
	return await join(str(answer.get("room", "")), player_name)

func join(code: String, player_name: String) -> String:
	leave()
	code = code.strip_edges().to_upper()
	if code.length() != CODE_LENGTH:
		return "no_room"
	# A refused connection doesn't say why, so ask first.
	var answer := await AccountManager.send_request(HTTPClient.METHOD_GET, "/games/smb/rooms/" + code)
	if answer.has("error"):
		return answer.error
	my_name = player_name
	if not await connect_to(code):
		return "offline"
	room = code
	changed.emit()
	return ""

func leave() -> void:
	room = ""
	rejoining = false
	disconnect_socket()
	chat.clear()
	changed.emit()

func disconnect_socket() -> void:
	if socket != null:
		socket.close()
	socket = null
	my_id = 0
	last_sent = {}
	for id in players.keys():
		remove_player(id)

func connect_to(code: String) -> bool:
	disconnect_socket()
	var attempt := WebSocketPeer.new()
	var address := AccountManager.server_url.trim_suffix("/").replace("https://", "wss://").replace("http://", "ws://")
	if attempt.connect_to_url("%s/v1/games/smb/rooms/%s" % [address, code]) != OK:
		return false
	socket = attempt
	silence = 0.0
	ping_wait = PING_EVERY
	var greeted := false
	var deadline := Time.get_ticks_msec() + int(CONNECT_TIME * 1000)
	while socket == attempt and my_id == 0 and Time.get_ticks_msec() < deadline:
		var state := attempt.get_ready_state()
		if state == WebSocketPeer.STATE_CLOSED:
			break
		if state == WebSocketPeer.STATE_OPEN and not greeted:
			greeted = true
			send({"t": "hello", "name": my_name})
		await get_tree().process_frame
	if socket == attempt and my_id != 0:
		return true
	if socket == attempt:
		disconnect_socket()
	return false

## Tries to get back in for a while. The server keeps an empty room for two minutes.
func rejoin() -> void:
	if rejoining:
		return
	rejoining = true
	var code := room
	disconnect_socket()
	chat.add_notice(tr("MENU_ONLINE_REJOINING"))
	changed.emit()
	for attempt in REJOIN_TRIES:
		await get_tree().create_timer(REJOIN_WAIT).timeout
		if room != code or not rejoining:
			return
		if await connect_to(code):
			rejoining = false
			chat.add_notice(tr("MENU_ONLINE_BACK_IN"))
			changed.emit()
			return
	if room == code and rejoining:
		leave()
		chat.add_notice(tr("MENU_ONLINE_LOST"))

func send(message: Dictionary) -> void:
	if socket != null and socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(message))

func say(text: String) -> void:
	text = text.strip_edges()
	if text != "":
		send({"t": "say", "text": text})

# --- Messages ---

func _process(delta: float) -> void:
	if socket == null:
		return
	var current := socket
	current.poll()
	while socket == current and current.get_available_packet_count() > 0:
		silence = 0.0
		receive(current.get_packet().get_string_from_utf8())
	if socket != current or my_id == 0:
		return
	silence += delta
	if current.get_ready_state() == WebSocketPeer.STATE_CLOSED or silence > SILENT_FOR:
		rejoin()
		return
	ping_wait -= delta
	if ping_wait <= 0:
		ping_wait = PING_EVERY
		current.send_text("ping")
	send_wait -= delta
	if send_wait <= 0:
		send_wait = 1.0 / SENDS_PER_SECOND
		send_state()

func receive(text: String) -> void:
	if text == "pong":
		return
	var message = JSON.parse_string(text)
	if not message is Dictionary:
		return
	var id := int(message.get("id", 0))
	match message.get("t"):
		"welcome":
			my_id = id
			for player in message.get("players", []):
				add_player(int(player.id), str(player.name))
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

## Only what we know how to use, as what it should be. It comes from someone else's game.
func checked_state(from: Dictionary) -> Dictionary:
	var state := {}
	for key in ["w", "l", "c", "a"]:
		state[key] = from[key] if from.get(key) is String else ""
	for key in ["x", "y", "s", "v", "f", "r"]:
		if from.get(key) is float and is_finite(from[key]):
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

# --- Where everyone is ---

func in_level() -> bool:
	return is_instance_valid(Global.current_level) and Global.current_level.is_inside_tree() and not Global.in_title_screen \
		and not Global.current_game_mode in [Global.GameMode.LEVEL_EDITOR, Global.GameMode.CUSTOM_LEVEL]

func level_key() -> String:
	return Global.current_campaign + "|" + Global.current_level.scene_file_path

func my_player() -> Player:
	for node in Global.current_level.get_children():
		if node is Player and node.player_id == LocalMultiplayer.active_player():
			return node
	return null

func my_state() -> Dictionary:
	if not in_level():
		return {"w": ""}
	var state := {"w": "%d-%d" % [Global.world_num, Global.level_num], "l": level_key()}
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
		send({"t": "p", "d": state})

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

func can_chat() -> bool:
	return in_room() and not rejoining and in_level() and not get_tree().paused and Global.can_pause \
		and not Global.transitioning_scene and my_player() != null

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(CHAT_ACTION) or not can_chat():
		return
	# Someone may have given the key to a move.
	for action in LocalMultiplayer.ACTIONS:
		if event.is_action("%s_%d" % [action, LocalMultiplayer.active_player()]):
			return
	get_viewport().set_input_as_handled()
	chat.start_typing()
