class_name ImportMenu
extends FormMenu
## The player's other devices. Where the import is missing it gets it from one of them, or from their Google Drive.
## Where it is, it links the drive and sends it over the same Wi-Fi.

signal account_chosen
## The import came from another device or the drive.
signal received(bytes: PackedByteArray, from_drive: bool)

## Asks once, right after importing.
var offering := false
var nearby := NearbyCopy.new()

func _ready() -> void:
	super()
	add_child(nearby)
	nearby.arrived.connect(copy_arrived)
	nearby.sent.connect(copy_sent)
	ImportTransfer.changed.connect(state_changed)

func open() -> void:
	super()
	look_up()

func close() -> void:
	leave()
	offering = false
	super()

## Stops whatever only runs while its page is open.
func leave() -> void:
	nearby.stop()
	ImportTransfer.stop_linking()

func home_page() -> String:
	if offering:
		return "offer"
	return "give" if ImportTransfer.has_copy() else "get"

func state_changed() -> void:
	if visible and not waiting and page in ["give", "get", "offer"]:
		var kept := [message, message_is_error, selected_index]
		build()
		message = kept[0]
		message_is_error = kept[1]
		selected_index = mini(kept[2], rows.size() - 1)
		refresh()

func go_to(new_page: String) -> void:
	leave()
	super(new_page)

## Where the import is missing, being signed in to an account with a linked drive is enough.
func look_up() -> void:
	if not AccountManager.is_signed_in():
		return
	if ImportTransfer.has_copy():
		ImportTransfer.keep_up()
		return
	waiting = true
	refresh()
	var problem := await ImportTransfer.refresh()
	waiting = false
	if not visible:
		return
	if problem != "":
		say(problem)
	elif ImportTransfer.is_linked():
		get_from_drive()
	else:
		state_changed()

func build_page() -> void:
	title.text = tr("IMPORT_TITLE")
	match page:
		"get":
			if AccountManager.is_signed_in():
				if ImportTransfer.is_linked():
					add_row("IMPORT_FROM_DRIVE", get_from_drive)
				if not OS.has_feature("web"):
					add_row("IMPORT_FROM_WIFI", go_to.bind("find"))
				elif not ImportTransfer.is_linked():
					add_row("IMPORT_LOOK_AGAIN", look_up)
				add_row("IMPORT_OWN_FILE", close)
			else:
				add_row("MENU_ACCOUNT_LOG_IN", choose_account)
				add_row("MENU_ACCOUNT_BACK", close)
		"give":
			if ImportTransfer.is_linked():
				add_row("IMPORT_UNLINK", go_to.bind("unlink"))
			elif ImportTransfer.can_link():
				add_row("IMPORT_LINK", link)
			if not OS.has_feature("web"):
				add_row("IMPORT_TO_WIFI", go_to.bind("send"))
			add_row("MENU_ACCOUNT_BACK", close)
		"offer":
			if AccountManager.is_signed_in():
				add_row("IMPORT_LINK", link)
			else:
				add_row("IMPORT_ACCOUNT", choose_account)
			add_row("IMPORT_NOT_NOW", close)
		"linking":
			message = tr("IMPORT_LINKING")
			add_row("IMPORT_CANCEL", step_back)
		"unlink":
			message = tr("IMPORT_UNLINK_NOTE")
			add_row("IMPORT_CANCEL", step_back)
			add_row("IMPORT_UNLINK", unlink)
		"find":
			add_row("MENU_ACCOUNT_BACK", step_back)
			if ImportTransfer.pair_key().is_empty() or not nearby.look_for(ImportTransfer.pair_key()):
				message = tr("IMPORT_ERROR_NETWORK")
				message_is_error = true
		"send":
			add_row("MENU_ACCOUNT_BACK", step_back)
			if not nearby.give(ImportTransfer.own_copy(), ImportTransfer.all_keys()):
				message = tr("IMPORT_ERROR_NETWORK")
				message_is_error = true

func page_note() -> String:
	match page:
		"get":
			if not AccountManager.is_signed_in():
				return tr("IMPORT_LOG_IN_NOTE")
			if not ImportTransfer.has_imported():
				return tr("IMPORT_NONE_NOTE")
			return tr("IMPORT_WEB_NOTE" if OS.has_feature("web") else "IMPORT_GET_NOTE")
		"give":
			if ImportTransfer.is_linked():
				return tr("IMPORT_IN_DRIVE" if AccountManager.session.get("in_drive", false) else "IMPORT_LINKED_NOTE")
			return tr("IMPORT_LINK_NOTE") if ImportTransfer.can_link() else ""
		"offer": return tr("IMPORT_OFFER" if AccountManager.is_signed_in() else "IMPORT_OFFER_ACCOUNT")
		"find":
			if nearby.size > 0:
				return "%s %d%%" % [tr("IMPORT_COPYING"), int(nearby.progress() * 100)]
			return tr("IMPORT_FINDING")
		"send": return tr("IMPORT_SENT" if nearby.delivered else "IMPORT_SENDING")
	return ""

func _process(delta: float) -> void:
	super(delta)
	if visible and page == "find" and nearby.size > 0:
		refresh()

## Shows what went wrong, or what worked.
func say(code: String, is_error := true) -> void:
	message = error_text(code) if is_error else tr(code)
	message_is_error = is_error
	refresh()

func error_text(error: String) -> String:
	# A browser has no Wi-Fi to get it over, so it says how the copy gets into the drive.
	if OS.has_feature("web") and error in ["not_in_drive", "drive_not_linked"]:
		return tr("IMPORT_WEB_NOTE")
	var key := "IMPORT_ERROR_" + error.to_upper()
	return tr(key) if tr(key) != key else super(error)

# --- Actions ---

func choose_account() -> void:
	leave()
	hide()
	account_chosen.emit()

func link() -> void:
	go_to("linking")
	var problem := await ImportTransfer.link_drive()
	if problem == "cancelled" or not visible or page != "linking":
		return
	if problem == "":
		waiting = true
		refresh()
		problem = await ImportTransfer.save_to_drive()
		waiting = false
		if not visible:
			return
	if problem == "" and offering:
		close()
		return
	go_to(home_page())
	if problem != "":
		AudioManager.play_global_sfx("bump")
		say(problem)
	else:
		AudioManager.play_global_sfx("switch")

func unlink() -> void:
	waiting = true
	refresh()
	var problem := await ImportTransfer.unlink_drive()
	waiting = false
	if not visible:
		return
	go_to(home_page())
	if problem != "":
		say(problem)
	else:
		say("IMPORT_UNLINKED", false)

func get_from_drive() -> void:
	waiting = true
	refresh()
	var found := await ImportTransfer.find_in_drive()
	waiting = false
	if not visible:
		return
	if found.error != "":
		if found.error == "drive_not_linked":
			await ImportTransfer.refresh()
		build()
		say(found.error)
		return
	finish(found.bytes, true)

func copy_arrived(bytes: PackedByteArray) -> void:
	if ROMVerifier.is_valid_copy(bytes):
		finish(bytes, false)
	else:
		go_to("get")
		say("damaged")

func copy_sent() -> void:
	AudioManager.play_global_sfx("switch")
	refresh()

func finish(bytes: PackedByteArray, from_drive: bool) -> void:
	close()
	received.emit(bytes, from_drive)
