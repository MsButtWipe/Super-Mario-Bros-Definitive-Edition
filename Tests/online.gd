extends Node
## Start the local server first: node Server/test/local.mjs 8788
## Then: godot --headless --path . res://Tests/online.tscn -- --account-server=http://127.0.0.1:8788
## A second player is played by a bare connection.

const LEVEL := "res://Scenes/Levels/SMB1/World1/1-1.tscn"

var failures := 0
var friend: WebSocketPeer
var got: Array[Dictionary] = []

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	await run()
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func _process(_delta: float) -> void:
	if friend == null:
		return
	friend.poll()
	while friend.get_available_packet_count() > 0:
		var message = JSON.parse_string(friend.get_packet().get_string_from_utf8())
		if message is Dictionary:
			got.append(message)

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func tell(message: Dictionary) -> void:
	friend.send_text(JSON.stringify(message))

func friend_joins() -> void:
	friend = WebSocketPeer.new()
	friend.connect_to_url("%s/v1/games/smb/rooms/%s" % [AccountManager.server_url.replace("https://", "wss://").replace("http://", "ws://"), OnlinePlay.room])
	while friend.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		await get_tree().process_frame
	tell({"t": "hello", "name": "Friend"})
	await wait(0.4)

func latest(kind: String) -> Dictionary:
	for i in range(got.size() - 1, -1, -1):
		if got[i].t == kind:
			return got[i]
	return {}

func run() -> void:
	check("a wrong code is explained", await OnlinePlay.join("BBBBB", "Me") == "no_room")
	check("a short code is refused", await OnlinePlay.join("BB", "Me") == "no_room")
	check("a room can be made", await OnlinePlay.host("Me") == "" and OnlinePlay.room.length() == 5)
	await friend_joins()
	check("a friend is seen joining", OnlinePlay.players.size() == 1 and OnlinePlay.players.values()[0].name == "Friend")
	check("the friend knows who is here", latest("welcome").get("players", []).size() == 1)
	check("nobody is in a level yet", latest("p").get("d", {}).get("w") == "")

	Global.current_campaign = "SMB1"
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.in_title_screen = false
	Global.transition_to_scene(LEVEL)
	await Global.transition_finished
	await wait(1.5)
	var state: Dictionary = latest("p").get("d", {})
	check("my place in the level is sent", state.get("l", "").ends_with(LEVEL) and state.has("x"))
	var id: int = OnlinePlay.players.keys()[0]
	var theirs := state.duplicate()
	theirs.x += 40
	theirs.a = "Move"
	theirs.s = 1
	theirs.c = "Luigi"
	tell({"t": "p", "d": theirs})
	await wait(0.4)
	var stand_in: OnlineStandIn = OnlinePlay.players[id].stand_in
	check("the friend appears in my level", is_instance_valid(stand_in) and is_equal_approx(stand_in.global_position.x, theirs.x))
	check("as Luigi, big and walking", is_instance_valid(stand_in) and stand_in.sprite.character == "Luigi" and stand_in.sprite.animation == &"Move")
	theirs.x += 20
	tell({"t": "p", "d": theirs})
	await wait(0.18)
	check("the friend moves smoothly", stand_in.global_position.x > theirs.x - 20 and stand_in.global_position.x < theirs.x + 0.1)
	for bad in [{"l": state.l, "x": "a", "y": [], "c": 5, "s": 99, "a": {}, "v": "fast", "f": null, "r": "?"}, {"l": state.l, "x": null}, {"l": 5, "x": 1}, {}]:
		tell({"t": "p", "d": bad})
		await wait(0.15)
	check("nonsense doesn't break anything", OnlinePlay.in_room())
	theirs.l = "SMB1|res://somewhere/else.tscn"
	tell({"t": "p", "d": theirs})
	await wait(0.3)
	check("the friend is gone in another level", not is_instance_valid(OnlinePlay.players[id].stand_in))
	theirs.l = state.l
	tell({"t": "p", "d": theirs})
	tell({"t": "say", "text": "Hello!"})
	await wait(0.3)
	check("and comes back", is_instance_valid(OnlinePlay.players[id].stand_in))
	check("chat is shown", OnlinePlay.chat.lines.get_children().any(func(line): return line.text == "FRIEND: HELLO!"))
	OnlinePlay.say("Hi")
	await wait(0.3)
	check("chat is sent", latest("say").get("text") == "Hi")

	var count := got.size()
	await wait(1.0)
	check("standing still sends next to nothing", got.size() - count <= 2)

	var code := OnlinePlay.room
	OnlinePlay.socket.close()
	await wait(1.0)
	check("a lost connection is noticed", OnlinePlay.rejoining and OnlinePlay.room == code)
	await wait(4.0)
	check("and comes back by itself", OnlinePlay.in_room() and not OnlinePlay.rejoining and OnlinePlay.players.size() == 1)
	tell({"t": "p", "d": theirs})
	await wait(0.3)
	check("with the friend in it", OnlinePlay.players.values()[0].stand_in != null)

	friend.close()
	await wait(0.5)
	check("a friend leaving is noticed", OnlinePlay.players.is_empty())
	OnlinePlay.leave()
	check("leaving works", not OnlinePlay.in_room() and OnlinePlay.socket == null)
