extends Node
## godot --headless --path . res://Tests/online.tscn -- --online-here
## First the game hosts, with a friend who is a bare connection. Then it joins a second copy of the online code.

const LEVEL := "res://Scenes/Levels/SMB1/World1/1-1.tscn"

var failures := 0
const PORT := 25999

var friend: ENetMultiplayerPeer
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
	if is_out():
		return
	friend.poll()
	while friend.get_available_packet_count() > 0:
		var message = JSON.parse_string(friend.get_packet().get_string_from_utf8())
		if message is Dictionary:
			got.append(message)

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func tell(message: Dictionary) -> void:
	tell_raw(JSON.stringify(message))

func tell_raw(text: String) -> void:
	friend.set_target_peer(1)
	friend.put_packet(text.to_utf8_buffer())

func friend_comes(hello := {"t": "hello", "game": "smb", "name": "Friend"}) -> void:
	got.clear()
	friend = ENetMultiplayerPeer.new()
	friend.create_client("127.0.0.1", PORT)
	while friend.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
		await get_tree().process_frame
	if not hello.is_empty():
		tell(hello)
	await wait(0.4)

func is_out() -> bool:
	return friend.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED

func latest(kind: String) -> Dictionary:
	for i in range(got.size() - 1, -1, -1):
		if got[i].t == kind:
			return got[i]
	return {}

## Codes for addresses of every kind come back the same, and mistakes are noticed.
func codes() -> void:
	var same := true
	var noticed := 0
	var tried := 0
	for place in [["0.0.0.0", 1], ["255.255.255.255", 65535], ["192.168.1.20", 25565], ["192.168.1.21", 25565], ["203.0.113.7", 1024]]:
		var code := HostCode.make(place[0], place[1])
		same = same and code.length() == 14 and HostCode.read(code) == {"address": place[0], "port": place[1]}
		for i in code.length():
			if code[i] != "-":
				tried += 1
				var wrong := code.left(i) + ("7" if code[i] != "7" else "8") + code.substr(i + 1)
				noticed += int(HostCode.read(wrong).is_empty())
	check("codes lead back to the address and port", same)
	check("typing mistakes in codes are noticed", noticed == tried)
	var one := HostCode.make("192.168.1.20", 25565)
	var other := HostCode.make("192.168.1.21", 25565)
	var alike := 0
	for i in one.length():
		alike += int(one[i] == other[i] and one[i] != "-")
	check("neighbours have quite different codes", alike <= 4)
	check("codes can be typed carelessly", HostCode.read(" " + one.to_lower().replace("-", " ").replace("0", "o").replace("1", "l")).get("address") == "192.168.1.20")
	check("addresses aren't codes", not HostCode.looks_like_one("192.168.1.20") and not HostCode.looks_like_one("localhost") and HostCode.make("nonsense", 5) == "" and HostCode.make("", 25565) == "")
	check("only internet addresses count as such", HostCode.is_public("203.0.113.7") and not ["192.168.1.2", "10.1.1.1", "172.20.0.1", "100.70.0.1", "", "1.2.3"].any(HostCode.is_public))

func run() -> void:
	codes()
	check("no address is explained", await OnlinePlay.join(" ", PORT, "Me") == "address")
	check("nobody there is explained", await OnlinePlay.join("127.0.0.1", PORT, "Me") == "offline" and not OnlinePlay.in_room())
	check("a game can be hosted", await OnlinePlay.host("Me", PORT) == "" and OnlinePlay.in_room() and OnlinePlay.hosting)
	print("ADDRESSES ", OnlinePlay.my_addresses().size())

	await friend_comes({"t": "hello", "game": "smw", "name": "Lost"})
	check("another game is turned away", is_out() and OnlinePlay.players.is_empty())
	await friend_comes({})
	tell_raw("not json")
	await wait(0.4)
	check("nonsense instead of hello is turned away", is_out())
	await friend_comes({})
	tell({"t": "say", "text": "I never said hello"})
	await wait(0.2)
	check("a stranger can't chat", OnlinePlay.chat.lines.get_child_count() == 0)
	friend.close()
	await wait(0.2)

	await friend_comes()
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

	friend.close()
	await wait(0.5)
	check("a friend leaving is noticed", OnlinePlay.players.is_empty())
	await friend_comes()
	for i in 80:
		tell({"t": "p", "d": {}})
	await wait(0.5)
	check("someone who floods the game is turned away", is_out() and OnlinePlay.players.is_empty())
	await friend_comes()
	OnlinePlay.leave()
	await wait(0.4)
	check("the others are told that the host stopped", not latest("bye").is_empty() and not OnlinePlay.in_room())
	friend = null

	# The other way around: another copy of the same code hosts.
	var other: Node = load("res://Scripts/Classes/Singletons/OnlinePlay.gd").new()
	add_child(other)
	check("another copy hosts", await other.host("Other", PORT) == "")
	check("a used port is explained", await OnlinePlay.host("Me", PORT) == "port")
	check("joining works", await OnlinePlay.join("127.0.0.1", PORT, "Me") == "" and OnlinePlay.name_of(1) == "Other" and OnlinePlay.my_id == 2)
	await wait(0.6)
	check("both see each other in the level", OnlinePlay.players[1].stand_in != null and other.players[2].stand_in != null)
	other.say("From the host")
	OnlinePlay.say("From the guest")
	await wait(0.3)
	check("chat goes both ways", latest_line(OnlinePlay, "OTHER: FROM THE HOST") and latest_line(other, "ME: FROM THE GUEST") and latest_line(OnlinePlay, "ME: FROM THE GUEST"))
	var others: Array[Node] = []
	for i in 6:
		others.append(load("res://Scripts/Classes/Singletons/OnlinePlay.gd").new())
		add_child(others[i])
		await others[i].join("127.0.0.1", PORT, "P%d" % i)
	await wait(0.3)
	check("eight can play", other.players.size() == 7 and OnlinePlay.players.size() == 7 and others[5].players.size() == 7)
	var ninth: Node = load("res://Scripts/Classes/Singletons/OnlinePlay.gd").new()
	add_child(ninth)
	check("a ninth is told that it is full", await ninth.join("127.0.0.1", PORT, "Ninth") == "full")
	for node in others:
		node.leave()
	await wait(0.5)
	check("they are gone again", other.players.size() == 1)

	other.connected = false
	other.hosting = false
	other.close_connection()
	await wait(0.8)
	check("a lost connection is noticed", OnlinePlay.rejoining and OnlinePlay.in_room())
	await other.host("Other", PORT)
	await wait(4.5)
	check("and comes back by itself", not OnlinePlay.rejoining and OnlinePlay.players.size() == 1 and other.players.size() == 1)
	other.leave()
	await wait(0.5)
	check("the host stopping ends it", not OnlinePlay.in_room() and not OnlinePlay.rejoining and latest_line(OnlinePlay, "THE HOST STOPPED THE GAME"))

func latest_line(play: Node, text: String) -> bool:
	return play.chat.lines.get_children().any(func(line): return line.text == text)
