class_name OnlineMenu
extends FormMenu
## Making or joining an online room, and seeing who is in it.

signal ready_to_play

func _ready() -> void:
	super()
	OnlinePlay.changed.connect(room_changed)

func home_page() -> String:
	if not AccountManager.is_available():
		return "offline"
	return "room" if OnlinePlay.in_room() else "start"

func open() -> void:
	if values.get("name", "") == "":
		values.name = str(Settings.file.game.get("online_name", ""))
	if values.name == "":
		values.name = AccountManager.username()
	super()

func room_changed() -> void:
	if not visible or waiting:
		return
	if (page == "room") != OnlinePlay.in_room():
		go_to(home_page())
		if page == "start":
			show_error("lost")
	else:
		refresh()

func build_page() -> void:
	title.text = tr("MENU_MULTIPLAYER_ONLINE")
	match page:
		"offline":
			message = tr("MENU_ACCOUNT_NO_SERVER")
		"start":
			add_field("name", "MENU_ONLINE_NAME")
			add_row("MENU_ONLINE_CREATE", create_room)
			add_row("MENU_ONLINE_JOIN", go_to.bind("join"))
			selected_index = 0 if values.get("name", "") == "" else 1
		"join":
			title.text = tr("MENU_ONLINE_JOIN")
			values.erase("code")
			add_field("code", "MENU_ONLINE_CODE")
			add_row("MENU_ONLINE_JOIN", join_room)
		"room":
			title.text = tr("MENU_ONLINE_ROOM") + " " + OnlinePlay.room
			add_row("MENU_ONLINE_PLAY", play)
			add_row("MENU_ONLINE_COPY", copy_code)
			add_row("MENU_ONLINE_LEAVE", leave_room)
	add_row("MENU_ACCOUNT_BACK", step_back)

func page_note() -> String:
	match page:
		"start": return tr("MENU_ONLINE_NOTE")
		"join": return tr("MENU_ONLINE_JOIN_NOTE")
		"room": return tr("MENU_ONLINE_REJOINING") if OnlinePlay.rejoining else player_list()
	return ""

func player_list() -> String:
	var names := [OnlinePlay.my_name]
	for id in OnlinePlay.players:
		var player := OnlinePlay.players[id]
		var world := str(player.state.get("w", "")).left(5)
		names.append(player.name + ("" if world == "" else " " + world))
	return "%s (%d/8)\n%s" % [tr("MENU_ONLINE_PLAYERS"), names.size(), "\n".join(names)]

func length_of(field: String) -> int:
	return OnlinePlay.CODE_LENGTH if field == "code" else OnlinePlay.NAME_LENGTH

func error_text(error: String) -> String:
	var key := "MENU_ONLINE_ERROR_" + error.to_upper()
	return tr(key) if tr(key) != key else super(error)

func finish_editing() -> void:
	var was_code := editing == "code"
	super()
	if was_code and values.get("code", "").length() == OnlinePlay.CODE_LENGTH:
		join_room()

func player_name() -> String:
	var typed: String = values.get("name", "").strip_edges()
	Settings.file.game.online_name = typed
	Settings.save_settings()
	return typed if typed != "" else "Player"

func create_room() -> void:
	await enter(OnlinePlay.host.bind(player_name()))

func join_room() -> void:
	if values.get("code", "").length() != OnlinePlay.CODE_LENGTH:
		show_error("no_room")
		return
	await enter(OnlinePlay.join.bind(values.code, player_name()))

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
	DisplayServer.clipboard_set(OnlinePlay.room)
	message = tr("MENU_ACCOUNT_COPIED")
	refresh()

func select_row(index: int) -> void:
	if page == "room" and index != selected_index:
		message = ""
	super(index)

func leave_room() -> void:
	waiting = true
	OnlinePlay.leave()
	waiting = false
	go_to(home_page())

func play() -> void:
	hide()
	TouchControls.hide_for_menu(false)
	ready_to_play.emit()
