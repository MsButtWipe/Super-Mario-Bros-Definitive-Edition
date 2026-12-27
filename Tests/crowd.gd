extends "res://Tests/rooms.gd"
## How many real players one host can take in Super Mario Bros. 35. Two copies of the game: a real host, and one that
## holds all the guests, who behave like players but only are connections. ../Tools/crowd_test.sh starts both.
## --host or --guests, --count=34, --webrtc for a room with a code instead of the same network

const CODE_FILE := "user://crowd_code.txt"
const LENGTH := 20.0

class Guest extends Node:
	var way: MultiplayerPeer
	var id := 0
	var slot := -1
	var said_hello := false
	var last := 0
	var longest_gap := 0
	var numbers := 0
	var hits := 0
	var bytes := 0
	var wait := randf()
	var hit_wait := randf() * 2
	var out_of := false

	func tell(message: Dictionary) -> void:
		way.set_target_peer(1)
		way.put_packet(JSON.stringify(message).to_utf8_buffer())

	func _process(delta: float) -> void:
		if way == null:
			return
		way.poll()
		if way.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			return
		if not said_hello:
			said_hello = true
			tell({"t": "hello", "game": "smb", "name": "Crowd"})
		while way.get_available_packet_count() > 0:
			var packet := way.get_packet()
			bytes += packet.size()
			var message: Variant = JSON.parse_string(packet.get_string_from_utf8())
			if message.t == "welcome":
				id = int(message.id)
			elif message.t == "b":
				match message.k:
					"go":
						slot = message.p.find_custom(func(one): return int(one[0]) == id)
					"d":
						numbers += 1
						if last > 0:
							longest_gap = maxi(longest_gap, Time.get_ticks_msec() - last)
						last = Time.get_ticks_msec()
					"hit": hits += 1
		if slot < 0:
			return
		wait -= delta
		if wait <= 0:
			wait = 0.5
			tell({"t": "b", "k": "s", "d": [100, 5, randi_range(0, 34), randi_range(0, 200), randi_range(-50, 800), -5, 1]})
		hit_wait -= delta
		if hit_wait <= 0:
			hit_wait = randf_range(0.8, 2.4)
			tell({"t": "b", "k": "hit", "to": randi_range(0, 34), "e": 0})

func run(_part: String) -> void:
	Engine.max_fps = 60
	var arguments := OS.get_cmdline_user_args()
	var count := 34
	for argument in arguments:
		if argument.begins_with("--count="):
			count = int(argument.trim_prefix("--count="))
	if "--host" in arguments:
		await be_host(count, "--webrtc" in arguments)
	else:
		await be_guests(count, "--webrtc" in arguments)

func be_host(count: int, webrtc: bool) -> void:
	Global.current_campaign = "SMB35"
	Settings.file.game.campaign = "SMB35"
	await go("res://Scenes/Levels/TitleScreen.tscn")
	if webrtc:
		var stand_in := StandIn.new()
		add_child(stand_in)
		stand_in.start()
		check("hosting", await OnlinePlay.host_room("Host") == "")
		var file := FileAccess.open(CODE_FILE, FileAccess.WRITE)
		file.store_string(OnlinePlay.room_code)
		file.close()
	else:
		check("hosting", OnlinePlay.host("Host", 26077) == "")
	scene().open_lobby()
	var began := Time.get_ticks_msec()
	check("%d come in" % count, await until(func(): return OnlinePlay.players.size() == count, 35))
	print("CAME IN: %d of %d after %.1f s" % [OnlinePlay.players.size(), count, (Time.get_ticks_msec() - began) / 1000.0])
	await wait(1.0)
	scene().open_online_story()
	await until(func(): return settled() and scene() is Level and Battle.playing and Battle.my_player() != null, 15)
	Battle.time = 400.0
	Battle.my_player().set_physics_process(false)
	Battle.my_player().is_invincible = true
	var frames: Array[float] = []
	var end := Time.get_ticks_msec() + int(LENGTH * 1000)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		frames.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000)
	# Loading the level isn't what is measured.
	frames = frames.slice(120)
	frames.sort()
	print("HOST WORK PER PICTURE: middle %.2f ms, 99%% below %.2f ms, longest %.2f ms" % [frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames[-1]])
	check("nobody was lost", OnlinePlay.players.size() == count and Battle.slots.filter(func(slot): return not slot.bot).size() == count + 1)

func be_guests(count: int, webrtc: bool) -> void:
	var guests: Array[Guest] = []
	if webrtc:
		await until(func(): return FileAccess.file_exists(CODE_FILE), 20)
	for i in count:
		var guest := Guest.new()
		add_child(guest)
		guests.append(guest)
		if webrtc:
			enter(guest, FileAccess.get_file_as_string(CODE_FILE))
			await wait(0.3)
		else:
			var peer := ENetMultiplayerPeer.new()
			peer.create_client("127.0.0.1", 26077)
			guest.way = peer
	await until(func(): return guests.all(func(guest): return guest.slot >= 0), 45)
	print("IN THE MATCH: ", guests.filter(func(guest): return guest.slot >= 0).size())
	await wait(LENGTH - 4)
	# The host looks whether everyone is still there.
	get_tree().create_timer(10.0).timeout.connect(func(): get_tree().quit(failures))
	var gaps := guests.map(func(guest): return guest.longest_gap)
	print("GUESTS: news %d to %d times, longest wait for news %d ms, %d enemies arrived, %.1f KB/s sent by the host" % [guests.map(func(guest): return guest.numbers).min(), guests.map(func(guest): return guest.numbers).max(), gaps.max(), guests.reduce(func(sum, guest): return sum + guest.hits, 0), guests.reduce(func(sum, guest): return sum + guest.bytes, 0) / 1024.0 / (LENGTH - 4)])
	await wait(6.0)
	check("everyone kept getting news", gaps.max() < 2000 and guests.all(func(guest): return guest.numbers > 25))

func enter(guest: Guest, code: String) -> void:
	for attempt in 3:
		var room := Room.new()
		guest.add_child(room)
		if await room.join(code) == "":
			guest.way = room.peer
			return
		room.close()
