class_name OnlineMenu
extends FormMenu
## Playing with other devices, with a code or over Wi-Fi: hosting a game or joining one, and seeing who is in it.
## Over Wi-Fi, the games to join are in a list.

## To choose between a new game and going on with the save.
signal ready_to_play
signal save_wanted
signal joining_in
signal level_wanted
signal race_wanted

## What the rows of the room depend on, as they were built.
var room_built := []
## Whether this is about Wi-Fi, not about the internet.
var over_wifi := false
var finder := WifiGames.new()

func _ready() -> void:
	super()
	add_child(finder)
	finder.changed.connect(games_changed)
	OnlinePlay.changed.connect(room_changed)
	OnlinePlay.game_picked.connect(func():
		if visible and page == "room" and not waiting and editing == "":
			join_in())

func home_page() -> String:
	return "room" if OnlinePlay.in_room() else "ways"

## Where to go on without a room.
func way_page() -> String:
	return "wifi" if over_wifi else "start"

func choose_way(wifi: bool) -> void:
	over_wifi = wifi
	go_to(way_page())

func step_back() -> void:
	if page == "join":
		go_to("start")
	elif page in ["wifi", "start"]:
		go_to("ways")
		selected_index = int(over_wifi)
		refresh()
	else:
		super()

## Looks for games as long as the list is on the screen.
func _process(delta: float) -> void:
	var is_list := visible and page == "wifi"
	if is_list != finder.is_looking():
		if is_list:
			finder.look()
		else:
			finder.stop()
	super(delta)

func games_changed() -> void:
	if visible and page == "wifi" and not waiting and editing == "":
		var selected: String = rows[selected_index].text
		build()
		selected_index = maxi(0, row_index(selected))
		refresh()

func open() -> void:
	if OnlinePlay.in_room():
		over_wifi = OnlinePlay.over_wifi
	for field in ["name", "address"]:
		if values.get(field, "") == "":
			values[field] = str(Settings.file.game.get("online_" + field, ""))
	if values.name == "":
		values.name = AccountManager.username()
	super()

func room_changed() -> void:
	if not visible or waiting:
		return
	if (page == "room") != OnlinePlay.in_room():
		go_to("room" if OnlinePlay.in_room() else way_page())
		if page != "room":
			show_error("lost")
	elif page == "room" and editing == "" and room_built != room_needs():
		var selected: String = rows[selected_index].text
		build()
		selected_index = maxi(0, row_index(selected))
		refresh()
	else:
		refresh()

func room_needs() -> Array:
	return [OnlinePlay.may_pick(), OnlinePlay.can_join_in()]

func row_index(text: String) -> int:
	return rows.find_custom(func(row): return row.text == text)

func build_page() -> void:
	title.text = tr("MENU_MULTIPLAYER_WIFI" if over_wifi else "MENU_ONLINE_CODE")
	match page:
		"ways":
			title.text = tr("MENU_MULTIPLAYER_ONLINE")
			add_row("MENU_ONLINE_CODE", choose_way.bind(false))
			add_row("MENU_MULTIPLAYER_WIFI", choose_way.bind(true))
		"wifi":
			add_field("name", "MENU_ONLINE_NAME")
			add_row("MENU_ONLINE_HOST", host_over_wifi)
			for id in finder.games:
				add_row(id, join_over_wifi.bind(id))
			selected_index = 0 if values.get("name", "") == "" else 1
		"start":
			add_field("name", "MENU_ONLINE_NAME")
			add_row("MENU_ONLINE_HOST", host_game)
			add_row("MENU_ONLINE_JOIN", go_to.bind("join"))
			selected_index = 0 if values.get("name", "") == "" else 1
		"join":
			title.text = tr("MENU_ONLINE_JOIN")
			add_field("address", "MENU_ONLINE_CODE")
			add_row("MENU_ONLINE_JOIN", join_game)
			selected_index = 0 if values.get("address", "") == "" else 1
		"room":
			if OnlinePlay.hosting:
				title.text = tr("MENU_ONLINE_HOSTING")
			room_built = room_needs()
			if OnlinePlay.can_join_in():
				add_row("MENU_ONLINE_JOIN_IN", join_in)
			if OnlinePlay.may_pick():
				add_row("MENU_ONLINE_PLAY", play)
				add_row("MENU_ONLINE_SAVE", pick_save)
				add_row("CUSTOM_LEVELS", pick_level)
			if OnlinePlay.hosting:
				add_row("MENU_RACE", go_on.bind(race_wanted))
			if not OnlinePlay.hosting:
				add_row("MENU_ONLINE_CHARACTER", change_character.bind(1))
			add_row("MENU_ONLINE_CHAT", OnlinePlay.chat.start_typing)
			if OnlinePlay.hosting:
				add_row("MENU_ONLINE_OTHERS_PICK", change_others_pick)
			if OnlinePlay.hosting:
				add_row("MENU_ONLINE_ROOM_CODE" if OnlinePlay.room_code != "" else "MENU_ONLINE_AT_HOME", copy_code)
			add_row("MENU_ONLINE_STOP" if OnlinePlay.hosting else "MENU_ONLINE_LEAVE", leave_game)
	add_row("MENU_ACCOUNT_BACK", step_back)
	# The host's room has a lot of rows, and the chat needs some space below it.
	list.add_theme_constant_override("separation", 0 if rows.size() > 9 else 1 if rows.size() > 6 else 5)
	list.get_parent().add_theme_constant_override("separation", 2 if rows.size() > 9 else 5)

func row_text(row: Dictionary) -> String:
	var code := ""
	if finder.games.has(row.text):
		var found: Dictionary = finder.games[row.text].game
		return "%s: %s %d/%d" % [tr("MENU_WIFI_JOIN"), found.name, found.players, found.most]
	match row.text:
		"MENU_ONLINE_ROOM_CODE": code = OnlinePlay.Room.shown(OnlinePlay.room_code)
		"MENU_ONLINE_AT_HOME": code = OnlinePlay.network_code()
		"MENU_ONLINE_SAVE" when Global.current_campaign in ["SMBANN", "SMB35"]:
			# Those have no level where the save goes on.
			return "%s: %s %d %s" % [tr(row.text), tr("MENU_SLOT_FILE"), SaveManager.current_slot, Global.current_campaign]
		"MENU_ONLINE_SAVE":
			return "%s: %s %d %s %d-%d" % [tr(row.text), tr("MENU_SLOT_FILE"), SaveManager.current_slot, Global.current_campaign, Global.world_num, Global.level_num]
		"MENU_ONLINE_PLAY":
			if OnlinePlay.chosen_level.is_empty():
				return super(row)
			return "%s: %s" % [tr(row.text), OnlinePlay.name_of_level(OnlinePlay.chosen_level)]
		"MENU_ONLINE_CHARACTER":
			return "%s: %s" % [tr(row.text), tr(Player.CHARACTER_NAMES[int(Global.player_characters[0])])]
		"MENU_ONLINE_OTHERS_PICK":
			return "%s: %s" % [tr(row.text), tr("SETTING_ON" if OnlinePlay.others_pick else "SETTING_OFF")]
		_: return super(row)
	return "%s: %s" % [tr(row.text), code if code != "" else "?"]

func page_note() -> String:
	match page:
		"ways":
			return tr(["MENU_ONLINE_CODE_NOTE", "MENU_MULTIPLAYER_WIFI_NOTE", "MENU_ONLINE_NOTE"][selected_index])
		"start": return tr("MENU_ONLINE_NOTE")
		"wifi":
			if not finder.only_list and WifiGames.places_to_ask().is_empty():
				return tr("MENU_ONLINE_ERROR_NO_NETWORK")
			return tr("MENU_WIFI_LOOKING" if finder.games.is_empty() else "MENU_WIFI_FOUND")
		"join": return tr("MENU_ONLINE_JOIN_NOTE")
		"room": return tr("MENU_ONLINE_REJOINING") if OnlinePlay.rejoining else room_note()
	return ""

func room_note() -> String:
	var names := [OnlinePlay.my_name]
	for id in OnlinePlay.players:
		var player := OnlinePlay.players[id]
		var world := str(player.state.get("w", "")).left(10).strip_edges()
		names.append(player.name + ("" if world == "" else " " + world))
	var text := "%s (%d/%d): %s" % [tr("MENU_ONLINE_PLAYERS"), names.size(), OnlinePlay.limit, ", ".join(names)]
	if OnlinePlay.hosting and names.size() == 1:
		text = tr("MENU_WIFI_HOST_NOTE" if OnlinePlay.over_wifi else "MENU_ONLINE_CODES_NOTE")
	elif not OnlinePlay.may_pick() and not OnlinePlay.can_join_in():
		text = tr("MENU_ONLINE_WAITING") + "\n" + text
	return text

func length_of(field: String) -> int:
	return {"address": 64}.get(field, OnlinePlay.NAME_LENGTH)

func error_text(error: String) -> String:
	var key := "MENU_ONLINE_ERROR_" + error.to_upper()
	if over_wifi and error in ["offline", "no_way", "no_room"]:
		key = "MENU_WIFI_ERROR"
	return tr(key) if tr(key) != key else super(error)

func remember() -> void:
	for field in ["name", "address"]:
		values[field] = values.get(field, "").strip_edges()
		Settings.file.game["online_" + field] = values[field]
	Settings.save_settings()

func host_game() -> void:
	remember()
	await enter(OnlinePlay.host_room.bind(values.name))

func join_game() -> void:
	remember()
	if OnlinePlay.Room.is_code(values.address):
		await enter(OnlinePlay.join_room.bind(values.address, values.name))
		return
	# Only the room codes work from a page.
	if OS.has_feature("web"):
		show_error("code" if values.address != "" else "address")
		return
	# The longer codes of older versions and of Wi-Fi rooms, which stand for an address.
	var place := HostCode.read(values.address)
	if place.is_empty():
		if HostCode.looks_like_one(values.address):
			show_error("code")
			return
		# An IP works as well, with its port behind it if that isn't the usual one.
		var parts: PackedStringArray = values.address.split(":")
		place = {"address": parts[0], "port": OnlinePlay.DEFAULT_PORT}
		if parts.size() == 2:
			place.port = int(parts[1]) if parts[1].is_valid_int() else 0
		if place.port < 1 or place.port > 65535:
			show_error("port")
			return
	await enter(OnlinePlay.join.bind(place.address, place.port, values.name))

func host_over_wifi() -> void:
	remember()
	await enter(OnlinePlay.host_over_wifi.bind(values.name))

func join_over_wifi(id: String) -> void:
	remember()
	# It can have stopped in this very moment.
	if finder.games.has(id):
		var found: Dictionary = finder.games[id].game
		if found.has("room"):
			await enter(OnlinePlay.join_room.bind(found.room, values.name, true))
		else:
			await enter(OnlinePlay.join.bind(found.address, found.port, values.name, true))

func enter(action: Callable) -> void:
	if waiting:
		return
	waiting = true
	message = ""
	refresh()
	var error: String = await action.call()
	waiting = false
	if not visible:
		return
	if error != "":
		show_error(error)
		return
	AudioManager.play_global_sfx("switch")
	go_to("room")

func copy_code() -> void:
	var code: String = OnlinePlay.Room.shown(OnlinePlay.room_code) if OnlinePlay.room_code != "" else OnlinePlay.network_code()
	if code == "":
		show_error("no_network")
		return
	DisplayServer.clipboard_set(code)
	message = tr("MENU_ACCOUNT_COPIED")
	message_is_error = false
	refresh()

func select_row(index: int) -> void:
	if page == "room" and index != selected_index:
		message = ""
		message_is_error = false
	super(index)

func leave_game() -> void:
	waiting = true
	OnlinePlay.chosen_level = {}
	OnlinePlay.leave()
	waiting = false
	go_to(way_page())

func step_sideways(direction: int) -> void:
	match rows[selected_index].text:
		"MENU_ONLINE_CHARACTER": change_character(direction)
		"MENU_ONLINE_OTHERS_PICK": change_others_pick()

func change_others_pick() -> void:
	OnlinePlay.set_others_pick(not OnlinePlay.others_pick)

func change_character(direction: int) -> void:
	var chosen := wrapi(int(Global.player_characters[0]) + direction, 0, Player.CHARACTERS.size())
	Global.player_characters[0] = chosen
	# Added characters aren't remembered, like when choosing one for a story.
	if chosen < 4:
		Settings.file.game.characters = Global.player_characters
		Settings.save_settings()
	refresh()

func go_on(next: Signal) -> void:
	hide()
	TouchControls.hide_for_menu(false)
	next.emit()

func play() -> void:
	go_on(ready_to_play)

func pick_save() -> void:
	go_on(save_wanted)

func pick_level() -> void:
	go_on(level_wanted)

func join_in() -> void:
	go_on(joining_in)
