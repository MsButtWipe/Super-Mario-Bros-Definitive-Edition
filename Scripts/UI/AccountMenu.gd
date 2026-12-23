class_name AccountMenu
extends FormMenu
## Everything behind the title screen's Account button: signing up, logging in, setting a new
## password, and choosing between two different saves. Works with keyboard, controller, mouse and touch.

signal devices_chosen

const NAME_LENGTH := 16
const PASSWORD_MIN := 8
const PASSWORD_LENGTH := 64
const CODE_LENGTH := 40
## What can be saved in the account, and what each of them is called.
const SAVES := {"progress": "ACCOUNT_SAVES_PROGRESS", "achievements": "MENU_ACHIEVEMENTS", "recordings": "ACCOUNT_SAVES_RECORDINGS",
	"mods": "ACCOUNT_SAVES_MODS", "settings": "MENU_SETTINGS"}

var recovery_code := ""
var confirming := false
## On the screen that asks for the import, this menu is only there to sign in.
var only_sign_in := false

func _ready() -> void:
	super()
	AccountManager.changed.connect(account_changed)
	AccountManager.busy_changed.connect(refresh)

func open() -> void:
	super()
	if AccountManager.is_signed_in() and AccountManager.conflict.is_empty() and not only_sign_in:
		AccountManager.sync()

func close() -> void:
	values.clear()
	recovery_code = ""
	super()

func home_page() -> String:
	if not AccountManager.is_available():
		return "offline"
	if not AccountManager.is_signed_in():
		return "start"
	return "account" if AccountManager.conflict.is_empty() else "conflict"

func account_changed() -> void:
	if visible and not waiting and page in ["start", "account", "conflict"]:
		if home_page() != page:
			go_to(home_page())
		else:
			refresh()

# --- Pages ---

func go_to(new_page: String) -> void:
	confirming = false
	for secret in ["password", "repeat", "code"]:
		values.erase(secret)
	super(new_page)

func build_page() -> void:
	# The longest page needs the room for a note of four lines.
	list.add_theme_constant_override("separation", 4 if page == "account" else 5)
	match page:
		"offline":
			title.text = tr("MENU_ACCOUNT_TITLE")
			message = tr("MENU_ACCOUNT_NO_SERVER")
			add_row("MENU_ACCOUNT_BACK", close)
		"start":
			title.text = tr("MENU_ACCOUNT_TITLE")
			add_row("slot", next_slot)
			add_row("MENU_ACCOUNT_LOG_IN", go_to.bind("login"))
			add_row("MENU_ACCOUNT_CREATE", go_to.bind("signup"))
			add_row("MENU_ACCOUNT_FORGOT", go_to.bind("recover"))
			add_row("MENU_ACCOUNT_BACK", close)
		"login":
			title.text = tr("MENU_ACCOUNT_LOG_IN")
			add_field("username", "MENU_ACCOUNT_USERNAME")
			add_field("password", "MENU_ACCOUNT_PASSWORD")
			add_row("MENU_ACCOUNT_LOG_IN", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("start"))
		"signup":
			title.text = tr("MENU_ACCOUNT_CREATE")
			add_field("username", "MENU_ACCOUNT_USERNAME")
			add_field("password", "MENU_ACCOUNT_PASSWORD")
			add_field("repeat", "MENU_ACCOUNT_REPEAT")
			add_row("MENU_ACCOUNT_CREATE", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("start"))
		"recover":
			title.text = tr("MENU_ACCOUNT_FORGOT")
			add_field("username", "MENU_ACCOUNT_USERNAME")
			add_field("code", "MENU_ACCOUNT_CODE")
			add_field("password", "MENU_ACCOUNT_NEW_PASSWORD")
			add_row("MENU_ACCOUNT_SET_PASSWORD", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("start"))
		"code":
			title.text = tr("MENU_ACCOUNT_CODE")
			message = recovery_code + "\n\n" + tr("MENU_ACCOUNT_CODE_NOTE")
			add_row("MENU_ACCOUNT_COPY", copy_code)
			add_row("MENU_ACCOUNT_CODE_SAVED", leave_code)
		"account":
			title.text = AccountManager.username().to_upper()
			add_row("slot", next_slot)
			add_row("MENU_ACCOUNT_SYNC", AccountManager.sync)
			add_row("IMPORT_TITLE", choose_devices)
			add_row("ACCOUNT_SAVES", go_to.bind("saves"))
			add_row("MENU_ACCOUNT_MODS", go_to.bind("mods"))
			add_row("MENU_ACCOUNT_LOG_OUT", log_out)
			add_row("MENU_ACCOUNT_DELETE", go_to.bind("delete"))
			add_row("MENU_ACCOUNT_BACK", close)
		"saves":
			title.text = tr("ACCOUNT_SAVES")
			for kind in SAVES:
				add_row(SAVES[kind], change_saved.bind(kind))
			add_row("MENU_ACCOUNT_BACK", go_to.bind("account"))
		"mods":
			title.text = tr("MENU_ACCOUNT_MODS")
			add_row("ACCOUNT_MODS_INSTALL", install_mods)
			add_row("ACCOUNT_MODS_SYNC", sync_own_mods)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("account"))
		"delete":
			title.text = tr("MENU_ACCOUNT_DELETE")
			message = tr("MENU_ACCOUNT_DELETE_NOTE")
			add_field("password", "MENU_ACCOUNT_PASSWORD")
			add_row("MENU_ACCOUNT_DELETE", submit)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("account"))
		"conflict":
			title.text = tr("MENU_ACCOUNT_CONFLICT")
			message = tr("MENU_ACCOUNT_CONFLICT_NOTE")
			add_row("MENU_ACCOUNT_KEEP_DEVICE", resolve.bind(true))
			add_row("MENU_ACCOUNT_KEEP_ONLINE", resolve.bind(false))
			add_row("MENU_ACCOUNT_LATER", close)

func row_text(row: Dictionary) -> String:
	if row.text == "ACCOUNT_MODS_INSTALL":
		return tr("GAMEBANANA_CANCEL") if GameBanana.busy_mod != 0 else tr(row.text).replace("{COUNT}", str(GameBanana.missing_mods().size()))
	if page == "saves" and SAVES.values().has(row.text):
		return "%s: %s  ◄►" % [tr(row.text), tr("SETTING_ON" if CloudSaves.choices()[SAVES.find_key(row.text)] else "SETTING_OFF")]
	if row.text != "slot":
		return super(row)
	var text := "%s %d" % [tr("MENU_SLOT_FILE"), SaveManager.current_slot]
	if SaveManager.slot_is_empty(SaveManager.current_slot):
		text += " - " + tr("MENU_SLOT_EMPTY")
	return text + "  ◄►"

func page_note() -> String:
	if page == "mods":
		if GameBanana.busy_mod != 0:
			return "%s %d%%" % [GameBanana.busy_name.left(24), int(GameBanana.progress() * 100)]
		return tr("ACCOUNT_MODS_NOTE" if ImportTransfer.is_linked() else "ACCOUNT_MODS_LINK_NOTE")
	if page == "saves":
		return tr("ACCOUNT_SAVES_SETTINGS_NOTE" if rows[selected_index].text == SAVES.settings else "ACCOUNT_SAVES_NOTE")
	return {"start": tr("MENU_ACCOUNT_SLOT_NOTE"), "account": sync_status()}.get(page, "")

func refresh() -> void:
	super()
	if is_busy():
		return
	if page == "code":
		# The code has to be readable exactly as it is.
		note.text = message
		note.modulate = NORMAL_COLOUR
	elif page == "account" and message == "" and AccountManager.last_error != "":
		note.modulate = WARNING_COLOUR

func is_busy() -> bool:
	return waiting or AccountManager.busy

func is_hidden_field(field: String) -> bool:
	return field in ["password", "repeat"]

func length_of(field: String) -> int:
	return {"username": NAME_LENGTH, "code": CODE_LENGTH}.get(field, PASSWORD_LENGTH)

func step_back() -> void:
	if page in ["login", "signup", "recover", "delete", "mods", "saves"]:
		go_to(home_page())
	elif page != "code":
		close()

func step_sideways(direction: int) -> void:
	if rows[selected_index].text == "slot":
		change_slot(direction)
	elif page == "saves" and selected_index < SAVES.size():
		change_saved(SAVES.keys()[selected_index])

func select_row(index: int) -> void:
	if confirming and index != selected_index:
		confirming = false
		message = tr("MENU_ACCOUNT_DELETE_NOTE")
		message_is_error = false
	super(index)

func sync_status() -> String:
	if AccountManager.last_error != "":
		return error_text(AccountManager.last_error)
	var synced_at := int(AccountManager.session.get("synced_at", 0))
	if synced_at == 0:
		return tr("MENU_ACCOUNT_NOT_SYNCED")
	var bias: int = Time.get_time_zone_from_system().bias * 60
	return tr("MENU_ACCOUNT_SYNCED") + " " + Time.get_datetime_string_from_unix_time(synced_at + bias, true).left(16)

# --- Actions ---

func change_saved(kind: String) -> void:
	if AccountManager.busy:
		return
	CloudSaves.choose(kind, not CloudSaves.choices()[kind])
	refresh()

func next_slot() -> void:
	change_slot(1)

func change_slot(direction: int) -> void:
	if AccountManager.busy:
		return
	SaveManager.select_slot(wrapi(SaveManager.current_slot + direction, 1, SaveManager.SLOT_COUNT + 1))
	go_to(home_page())

func problem_with_form() -> String:
	var player: String = values.get("username", "")
	if page != "delete":
		var allowed := RegEx.create_from_string("^[A-Za-z0-9_-]{3,16}$")
		if allowed.search(player) == null:
			return "bad_username"
	if values.get("password", "") == "":
		return "no_password"
	if page in ["signup", "recover"] and values.password.length() < PASSWORD_MIN:
		return "short_password"
	if page == "signup" and values.password != values.get("repeat", ""):
		return "repeat"
	if page == "recover" and values.get("code", "") == "":
		return "wrong_recovery"
	return ""

func submit() -> void:
	var problem := problem_with_form()
	if problem != "":
		show_error(problem)
		return
	if page == "delete" and not confirming:
		confirming = true
		message = tr("MENU_ACCOUNT_DELETE_CONFIRM")
		message_is_error = true
		refresh()
		return
	confirming = false
	waiting = true
	refresh()
	var answer := {}
	match page:
		"login": answer = await AccountManager.log_in(values.username, values.password)
		"signup": answer = await AccountManager.sign_up(values.username, values.password)
		"recover": answer = await AccountManager.recover(values.username, values.code.strip_edges(), values.password)
		"delete": answer = await AccountManager.delete_account(values.password)
	waiting = false
	if not visible:
		return
	if answer.has("error"):
		show_error(answer.error)
		return
	AudioManager.play_global_sfx("switch")
	if answer.has("recovery_code"):
		recovery_code = answer.recovery_code
		go_to("code")
	elif only_sign_in and AccountManager.is_signed_in():
		close()
	else:
		go_to(home_page())
	if AccountManager.is_signed_in() and not only_sign_in:
		AccountManager.sync()

func copy_code() -> void:
	DisplayServer.clipboard_set(recovery_code)
	message = recovery_code + "\n\n" + tr("MENU_ACCOUNT_COPIED")
	refresh()

func leave_code() -> void:
	recovery_code = ""
	if only_sign_in:
		close()
		return
	go_to(home_page())

func _process(delta: float) -> void:
	super(delta)
	if visible and page == "mods" and GameBanana.busy_mod != 0 and not waiting:
		message = ""
		refresh()

func install_mods() -> void:
	if GameBanana.busy_mod != 0:
		GameBanana.cancel()
	elif GameBanana.missing_mods().is_empty():
		message = tr("ACCOUNT_MODS_ALL_HERE")
		refresh()
	else:
		await GameBanana.install_missing()
		refresh()

func sync_own_mods() -> void:
	if not ImportTransfer.is_linked():
		message = tr("ACCOUNT_MODS_LINK_NOTE")
		refresh()
		return
	waiting = true
	refresh()
	var answer: Dictionary = await OwnMods.sync()
	waiting = false
	if not visible or page != "mods":
		return
	message_is_error = answer.error != ""
	if answer.error == "":
		message = tr("ACCOUNT_MODS_SYNCED").replace("{GOT}", str(answer.got)).replace("{SAVED}", str(answer.saved))
	else:
		var key: String = "IMPORT_ERROR_" + answer.error.to_upper()
		message = tr(key) if tr(key) != key else error_text(answer.error)
	refresh()

func choose_devices() -> void:
	if AccountManager.busy:
		return
	hide()
	devices_chosen.emit()

func log_out() -> void:
	if AccountManager.busy:
		return
	waiting = true
	refresh()
	await AccountManager.log_out()
	waiting = false
	if visible:
		go_to(home_page())

func resolve(keep_this_device: bool) -> void:
	await AccountManager.resolve_conflict(keep_this_device)
	if visible:
		go_to(home_page())
