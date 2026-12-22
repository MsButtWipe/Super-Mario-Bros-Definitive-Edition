class_name OnlineMenu
extends FormMenu
## Hosting an online game or joining one with its code, and seeing who is in it.

signal ready_to_play

func _ready() -> void:
	super()
	OnlinePlay.changed.connect(room_changed)

func home_page() -> String:
	return "room" if OnlinePlay.in_room() else "start"

func open() -> void:
	for field in ["name", "address", "port"]:
		if values.get(field, "") == "":
			values[field] = str(Settings.file.game.get("online_" + field, ""))
	if values.name == "":
		values.name = AccountManager.username()
	if values.port == "":
		values.port = str(OnlinePlay.DEFAULT_PORT)
	values.internet = ""
	super()

func room_changed() -> void:
	if not visible or waiting:
		return
	if (page == "room") != OnlinePlay.in_room():
		go_to(home_page())
		if page == "start":
			show_error("lost")
	elif page == "room" and editing == "" and needs_internet_address() != rows.any(func(row): return row.field == "internet"):
		build()
	else:
		refresh()

func build_page() -> void:
	title.text = tr("MENU_MULTIPLAYER_ONLINE")
	match page:
		"start":
			add_field("name", "MENU_ONLINE_NAME")
			add_row("MENU_ONLINE_HOST", go_to.bind("host"))
			add_row("MENU_ONLINE_JOIN", go_to.bind("join"))
			selected_index = 0 if values.get("name", "") == "" else 1
		"host":
			title.text = tr("MENU_ONLINE_HOST")
			add_field("port", "MENU_ONLINE_PORT")
			add_row("MENU_ONLINE_HOST", host_game)
			selected_index = 1
		"join":
			title.text = tr("MENU_ONLINE_JOIN")
			add_field("address", "MENU_ONLINE_CODE")
			add_row("MENU_ONLINE_JOIN", join_game)
			selected_index = 0 if values.get("address", "") == "" else 1
		"room":
			title.text = tr("MENU_ONLINE_HOSTING" if OnlinePlay.hosting else "MENU_MULTIPLAYER_ONLINE")
			add_row("MENU_ONLINE_PLAY", play)
			if OnlinePlay.hosting:
				add_row("MENU_ONLINE_INTERNET", copy_code.bind(true))
				add_row("MENU_ONLINE_AT_HOME", copy_code.bind(false))
				if needs_internet_address():
					add_field("internet", "MENU_ONLINE_INTERNET_IP")
			add_row("MENU_ONLINE_STOP" if OnlinePlay.hosting else "MENU_ONLINE_LEAVE", leave_game)
	add_row("MENU_ACCOUNT_BACK", step_back)

func row_text(row: Dictionary) -> String:
	var code := ""
	match row.text:
		"MENU_ONLINE_INTERNET": code = "..." if OnlinePlay.asking_router else OnlinePlay.internet_code()
		"MENU_ONLINE_AT_HOME": code = OnlinePlay.network_code()
		_: return super(row)
	return "%s: %s" % [tr(row.text), code if code != "" else "?"]

func page_note() -> String:
	match page:
		"start": return tr("MENU_ONLINE_NOTE")
		"host": return tr("MENU_ONLINE_HOST_NOTE").replace("{PORT}", values.get("port", ""))
		"join": return tr("MENU_ONLINE_JOIN_NOTE")
		"room": return tr("MENU_ONLINE_REJOINING") if OnlinePlay.rejoining else room_note()
	return ""

func room_note() -> String:
	var names := [OnlinePlay.my_name]
	for id in OnlinePlay.players:
		var player := OnlinePlay.players[id]
		var world := str(player.state.get("w", "")).left(5)
		names.append(player.name + ("" if world == "" else " " + world))
	var text := "%s (%d/%d): %s" % [tr("MENU_ONLINE_PLAYERS"), names.size(), OnlinePlay.MAX_PLAYERS, ", ".join(names)]
	if OnlinePlay.hosting and names.size() == 1:
		text = tr("MENU_ONLINE_CODES_NOTE") + "\n" + text
	return text

## An address that made a code doesn't have to stay in sight.
func is_hidden_field(field: String) -> bool:
	return field == "internet" and editing == "" and OnlinePlay.internet_address != ""

func length_of(field: String) -> int:
	return {"address": 64, "port": 5, "internet": 15}.get(field, OnlinePlay.NAME_LENGTH)

func error_text(error: String) -> String:
	var key := "MENU_ONLINE_ERROR_" + error.to_upper()
	return tr(key) if tr(key) != key else super(error)

func remember() -> void:
	for field in ["name", "address", "port"]:
		values[field] = values.get(field, "").strip_edges()
		Settings.file.game["online_" + field] = values[field]
	Settings.save_settings()

## The port that was typed, or 0 if it can't be one.
func typed_port() -> int:
	var typed: String = values.get("port", "")
	var number := int(typed) if typed.is_valid_int() else 0
	return number if number >= 1024 and number <= 65535 else 0

func host_game() -> void:
	remember()
	if typed_port() == 0:
		show_error("port")
		return
	await enter(OnlinePlay.host.bind(values.name, typed_port()))

func join_game() -> void:
	remember()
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

## The router didn't tell, so the host can type it.
func needs_internet_address() -> bool:
	return OnlinePlay.hosting and not OnlinePlay.asking_router and (OnlinePlay.internet_address == "" or values.get("internet", "") != "")

func copy_code(internet: bool) -> void:
	if internet and OnlinePlay.asking_router:
		return
	var code: String = OnlinePlay.internet_code() if internet else OnlinePlay.network_code()
	if code == "":
		show_error("no_internet" if internet else "no_network")
		return
	DisplayServer.clipboard_set(code)
	message = tr("MENU_ACCOUNT_COPIED")
	message_is_error = false
	refresh()

func finish_editing() -> void:
	var field := editing
	super()
	if field != "internet":
		return
	var typed: String = values.get("internet", "").strip_edges()
	OnlinePlay.internet_address = typed if HostCode.is_public(typed) else ""
	if typed != "" and OnlinePlay.internet_address == "":
		selected_index = rows.find_custom(func(row): return row.field == "internet")
		show_error("internet_ip")
	else:
		selected_index = 1
		refresh()

func select_row(index: int) -> void:
	if page == "room" and index != selected_index:
		message = ""
		message_is_error = false
	super(index)

func leave_game() -> void:
	waiting = true
	OnlinePlay.leave()
	waiting = false
	go_to(home_page())

func play() -> void:
	hide()
	TouchControls.hide_for_menu(false)
	ready_to_play.emit()
