class_name UpdateMenu
extends FormMenu
## The Updates entry in Extras: says whether there is a newer version, downloads it and starts its installer.

var working := false

func _ready() -> void:
	super()
	Updater.changed.connect(state_changed)

func open() -> void:
	super()
	Updater.check(not Updater.is_available())

func home_page() -> String:
	return "home"

func close() -> void:
	if not working:
		super()

func state_changed() -> void:
	if visible and not working:
		go_to("home")

func build_page() -> void:
	title.text = tr("UPDATE_TITLE")
	match page:
		"home":
			if Updater.is_available():
				if Updater.uses_browser():
					add_row("UPDATE_OPEN_PAGE", open_browser)
				else:
					add_row("UPDATE_DOWNLOAD", start)
			elif Updater.state != "checking":
				add_row("UPDATE_CHECK", Updater.check.bind(true))
		"rom":
			message = tr("UPDATE_ROM_NOTE_REPLACE" if Updater.platform == "macOS" else "UPDATE_ROM_NOTE")
			add_row("UPDATE_ANYWAY", download)
		"mac":
			message = tr("UPDATE_MAC_NOTE")
			add_row("UPDATE_QUIT", get_tree().quit)
		"android":
			message = tr("UPDATE_ANDROID_NOTE")
			add_row("UPDATE_INSTALL", Updater.install)
			add_row("UPDATE_BROWSER", open_browser)
		"restart":
			message = tr("UPDATE_RESTART_NOTE")
			add_row("UPDATE_RESTART", restart)
	add_row("MENU_ACCOUNT_BACK", step_back)

func page_note() -> String:
	if working:
		return "%s %d%%" % [tr("UPDATE_DOWNLOADING"), int(Updater.progress() * 100)]
	var version := {"VERSION": Global.EDITION_VERSION, "NEW": Updater.release.get("version", "")}
	var note_text := tr("UPDATE_STATE_" + Updater.state.to_upper()).format(version) if Updater.state != "" else ""
	if Updater.is_available():
		if not Updater.release.has("url"):
			note_text += "\n\n" + tr("UPDATE_NO_FILE")
		elif Updater.has_rom and Updater.platform == "Android" and not Updater.is_patch():
			note_text += "\n\n" + tr("UPDATE_ROM_NOTE_REPLACE")
	return note_text

func open_browser() -> void:
	Updater.open_in_browser()

func start() -> void:
	if Updater.has_rom and not Updater.is_patch():
		go_to("rom")
	else:
		download()

func download() -> void:
	working = true
	waiting = true
	message = ""
	refresh()
	var problem := await Updater.fetch()
	working = false
	waiting = false
	if not is_inside_tree():
		return
	if problem == "" and not Updater.install():
		problem = "start"
	if problem != "":
		AudioManager.play_global_sfx("bump")
		go_to("home")
		message = tr("UPDATE_ERROR_" + problem.to_upper())
		message_is_error = true
		refresh()
	elif Updater.closes_game():
		get_tree().quit()
	elif Updater.is_patch():
		go_to("restart")
	else:
		go_to("mac" if Updater.platform == "macOS" else "android")

func restart() -> void:
	if not Updater.restart():
		message = tr("UPDATE_RESTART_BY_HAND")
		refresh()

func is_busy() -> bool:
	return false

func _process(delta: float) -> void:
	super(delta)
	if visible and working:
		refresh()
