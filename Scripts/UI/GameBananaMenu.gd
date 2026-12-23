class_name GameBananaMenu
extends Control
## Browsing GameBanana inside the game. Works with keyboard, controller, mouse and touch.

signal closed

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")
const DIM_COLOUR := Color("9c9c9c")
const WARNING_COLOUR := Color("ff8170")
const GOOD_COLOUR := Color("8ce08c")
const FILES_SHOWN := 4

var category := 0
var sort := 0
var search := ""
var typed := ""
var typing := false
var page_number := 1
var page_count := 1
var mods: Array = []
## The mod on screen, or empty for the list.
var mod := {}
var message := ""
var message_colour := DIM_COLOUR
var selected_index := 0
var return_index := 0
var asking := ""
var pending_file := {}
## Which of a mod's files are listed, when it has many.
var files_page := 0
## Goes up with every page, so that late answers for an earlier one are ignored.
var visit := 0
var opened_on_frame := -1

var title: Label
var list: VBoxContainer
var note: Label
var keys: AccountKeyboard
var rows: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PANEL)
	panel.custom_minimum_size.x = 248
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", -3)
	panel.add_child(column)
	title = make_label(column)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", -5)
	column.add_child(list)
	note = make_label(column)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys = AccountKeyboard.new()
	keys.key_pressed.connect(key_pressed)
	column.add_child(keys)
	keys.hide()
	hide()
	GameBanana.finished.connect(mod_finished)

func make_label(parent: Control, label := Label.new()) -> Label:
	label.add_theme_font_override("font", FONT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func open() -> void:
	show()
	opened_on_frame = Engine.get_process_frames()
	TouchControls.hide_for_menu(true)
	mod = {}
	selected_index = 0
	load_list()

## Watches the page that is open, so that only the other mods are told in a notice.
func watch() -> void:
	GameBanana.watched_key = GameBanana.key_of(mod) if visible and not mod.is_empty() else ""

func close() -> void:
	visit += 1
	mod = {}
	hide()
	watch()
	TouchControls.hide_for_menu(false)
	if GameBanana.needs_reload and GameBanana.busy_mod == 0:
		# The menus only look for packs, characters and levels when they load.
		GameBanana.needs_reload = false
		Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")
	else:
		closed.emit()

func _exit_tree() -> void:
	GameBanana.watched_key = ""
	TouchControls.hide_for_menu(false)

func say(text: String, colour := DIM_COLOUR) -> void:
	message = text
	message_colour = colour
	refresh()

# --- The list of mods ---

func load_list() -> void:
	visit += 1
	var this_visit := visit
	mods = []
	message = tr("GAMEBANANA_LOADING")
	message_colour = DIM_COLOUR
	build()
	var answer := await GameBanana.get_mods(GameBanana.CATEGORIES.keys()[category], GameBanana.SORTS.keys()[sort], search, page_number)
	if this_visit != visit:
		return
	if answer.has("error"):
		message = tr("GAMEBANANA_OFFLINE")
		message_colour = WARNING_COLOUR
	else:
		mods = answer.mods
		page_count = answer.pages
		message = tr("GAMEBANANA_NONE") if mods.is_empty() else ""
	build()

func change_list(what: String, step: int) -> void:
	match what:
		"category": category = wrapi(category + step, 0, GameBanana.CATEGORIES.size())
		"sort": sort = wrapi(sort + step, 0, GameBanana.SORTS.size())
		"page":
			if page_count == 1:
				return
			page_number = wrapi(page_number + step, 1, page_count + 1)
	if what != "page":
		page_number = 1
	load_list()

func open_mod(entry: Dictionary) -> void:
	return_index = selected_index
	visit += 1
	var this_visit := visit
	say(tr("GAMEBANANA_LOADING"))
	var answer := await GameBanana.get_mod(int(entry._idRow), str(entry.get("_sModelName", "Mod")))
	if this_visit != visit:
		return
	if not answer.has("_idRow"):
		say(tr("GAMEBANANA_OFFLINE"), WARNING_COLOUR)
		return
	mod = answer
	files_page = 0
	selected_index = 0
	message = ""
	# It came in while another page was open, and still needs a yes.
	var waiting_file: int = GameBanana.needs_yes.get(GameBanana.key_of(mod), 0)
	for file: Dictionary in mod.get("_aFiles", []) if mod.get("_aFiles") is Array else []:
		if int(file._idRow) == waiting_file:
			ask_about_code(file)
	build()

func ask_about_code(file: Dictionary) -> void:
	asking = "code"
	pending_file = file
	message = tr("GAMEBANANA_ERROR_CODE")
	message_colour = WARNING_COLOUR

func close_mod() -> void:
	visit += 1
	mod = {}
	asking = ""
	message = ""
	build()
	select_row(mini(return_index, rows.size() - 1))

# --- Building the rows ---

func build() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	watch()
	if mod.is_empty():
		build_list()
	else:
		build_mod()
	selected_index = clampi(selected_index, 0, rows.size() - 1)
	refresh()

func build_list() -> void:
	title.text = "GAMEBANANA"
	add_row(func(): return choice("GAMEBANANA_SHOW", "GAMEBANANA_" + GameBanana.CATEGORIES.keys()[category]), change_list.bind("category", 1), "category")
	add_row(func(): return choice("GAMEBANANA_SORT", "GAMEBANANA_SORT_" + GameBanana.SORTS.keys()[sort]), change_list.bind("sort", 1), "sort")
	add_row(func(): return "%s: %s" % [tr("GAMEBANANA_SEARCH"), typed + "_" if typing else search], start_typing, "search")
	for entry: Dictionary in mods:
		add_mod_row(entry)
	add_row(func(): return "%s %d/%d  ◄►" % [tr("GAMEBANANA_PAGE"), page_number, page_count], change_list.bind("page", 1), "page")
	add_row(func(): return tr("MENU_ACCOUNT_BACK"), close)

func choice(label: String, value: String) -> String:
	return "%s: %s  ◄►" % [tr(label), tr(value)]

func add_mod_row(entry: Dictionary) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	line.custom_minimum_size.y = 22
	var id := GameBanana.key_of(entry)
	var picture := add_picture(line, Vector2(34, 19))
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Music hardly ever has a picture.
	picture.visible = GameBanana.has_picture(entry)
	load_picture(picture, entry, false)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", -7)
	line.add_child(words)
	var name_label := make_label(words, LongLabel.new())
	name_label.clip_text = true
	var details := make_label(words)
	details.clip_text = true
	details.modulate = DIM_COLOUR
	if GameBanana.is_installed(id):
		details.text = ("" if picture.visible else " ") + tr("GAMEBANANA_INSTALLED").to_upper()
		details.modulate = GOOD_COLOUR
	elif not entry.get("_bHasFiles", true):
		details.text = tr("GAMEBANANA_NOT_YET").to_upper()
	else:
		details.text = ("%s%s %s" % ["" if picture.visible else " ", tr("GAMEBANANA_BY"), author(entry)]).to_upper()
	add_line(line, name_label, func(): return str(entry._sName), open_mod.bind(entry), "mod")

func author(entry: Dictionary) -> String:
	var submitter: Variant = entry.get("_aSubmitter")
	return str(submitter.get("_sName", "?")) if submitter is Dictionary else "?"

func add_picture(parent: Control, room: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.custom_minimum_size = room
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture

func load_picture(place: TextureRect, entry: Dictionary, large: bool) -> void:
	var picture := await GameBanana.get_picture(entry, large)
	if is_instance_valid(place):
		place.texture = picture

func build_mod() -> void:
	var id := GameBanana.key_of(mod)
	title.text = str(mod._sName).to_upper()
	# The lines sit closer together than their height, so the picture needs room below it.
	var frame := MarginContainer.new()
	frame.add_theme_constant_override("margin_top", 2)
	frame.add_theme_constant_override("margin_bottom", 8)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(frame)
	frame.visible = GameBanana.has_picture(mod)
	var picture := add_picture(frame, Vector2(0, 66))
	load_picture(picture, mod, true)
	var about := make_label(list)
	about.clip_text = true
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	about.modulate = DIM_COLOUR
	about.text = ("%s %s" % [tr("GAMEBANANA_BY"), author(mod)]).to_upper()
	var counts := make_label(list)
	counts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	counts.modulate = DIM_COLOUR
	counts.text = ("%s %d  %s %d" % [tr("GAMEBANANA_DOWNLOADS"), int(mod.get("_nDownloadCount", 0)), tr("GAMEBANANA_LIKES"), int(mod.get("_nLikeCount", 0))]).to_upper()
	var record: Dictionary = GameBanana.installed.get(id, {})
	var files: Array = mod.get("_aFiles", []) if mod.get("_aFiles") is Array else []
	var pages := ceili(float(files.size()) / FILES_SHOWN)
	if is_working():
		add_row(func(): return tr("GAMEBANANA_CANCEL"), GameBanana.cancel)
		add_row(func(): return tr("GAMEBANANA_BACKGROUND"), close_mod)
		return
	for file: Dictionary in files.slice(files_page * FILES_SHOWN, (files_page + 1) * FILES_SHOWN):
		var action := "GAMEBANANA_INSTALL"
		if int(record.get("file", 0)) == int(file._idRow):
			action = "GAMEBANANA_REINSTALL"
		elif not record.is_empty():
			action = "GAMEBANANA_UPDATE" if int(file.get("_tsDateAdded", 0)) > int(record.get("date", 0)) else "GAMEBANANA_INSTALL_INSTEAD"
		var size := String.humanize_size(int(file.get("_nFilesize", 0)))
		# The size comes first, because long file names don't fit.
		var file_name := "" if files.size() == 1 else ": " + str(file._sFile)
		add_row(func(): return "%s (%s)%s" % [tr(action), size, file_name], install.bind(file, false))
	if pages > 1:
		add_row(func(): return "%s %d/%d  ◄►" % [tr("GAMEBANANA_FILES"), files_page + 1, pages], change_files.bind(1), "files")
	if files.is_empty():
		message = tr("GAMEBANANA_NO_FILES")
	if not GameBanana.packs_of(id).is_empty():
		add_row(func(): return "%s: %s  ◄►" % [tr("GAMEBANANA_USE_PACK"), tr("SETTING_ON" if GameBanana.pack_is_on(id) else "SETTING_OFF")], toggle_packs, "packs")
	if not record.is_empty():
		add_row(func(): return tr("GAMEBANANA_REMOVE_SURE" if asking == "remove" else "GAMEBANANA_REMOVE"), remove)
	add_row(func(): return tr("GAMEBANANA_WEBSITE"), open_website)
	add_row(func(): return tr("MENU_ACCOUNT_BACK"), close_mod)
	if message == "" and record.is_empty():
		message = str(mod.get("_sDescription", "")).left(120)

func change_files(step: int) -> void:
	files_page = wrapi(files_page + step, 0, ceili(float(mod._aFiles.size()) / FILES_SHOWN))
	build()
	# The last page can be shorter, which moves the row that was just used.
	for i in rows.size():
		if rows[i].kind == "files":
			selected_index = i
	refresh()

func add_row(text: Callable, action: Callable, kind := "") -> void:
	var label := make_label(list, LongLabel.new())
	label.clip_text = true
	label.custom_minimum_size.y = 10
	add_line(label, label, text, action, kind)

func add_line(line: Control, label: Label, text: Callable, action: Callable, kind: String) -> void:
	if line.get_parent() == null:
		list.add_child(line)
	line.mouse_filter = Control.MOUSE_FILTER_STOP
	var index := rows.size()
	line.mouse_entered.connect(hover_row.bind(index))
	line.gui_input.connect(row_input.bind(index))
	rows.append({"line": line, "label": label, "text": text, "action": action, "kind": kind})

## Whether the mod on the screen is the one that is being downloaded.
func is_working() -> bool:
	return GameBanana.busy_mod != 0 and not mod.is_empty() and GameBanana.key_of(mod) == GameBanana.busy_key

func progress_text() -> String:
	return tr("GAMEBANANA_UNPACKING") if GameBanana.installing else "%s %d%%" % [tr("GAMEBANANA_DOWNLOADING"), int(GameBanana.progress() * 100)]

func refresh() -> void:
	var working := is_working()
	for i in rows.size():
		rows[i].label.text = ("►" if i == selected_index else " ") + str(rows[i].text.call()).to_upper()
		rows[i].line.visible = not typing or rows[i].kind == "search"
	var text := message
	if working:
		text = progress_text()
	elif GameBanana.busy_mod != 0 and text == "":
		text = "%s: %s" % [GameBanana.busy_name.left(24), progress_text()]
		working = true
	note.text = text.to_upper()
	note.modulate = DIM_COLOUR if working else message_colour
	note.visible = text != "" and not typing
	keys.visible = typing

# --- What a mod's rows do ---

func install(file: Dictionary, allow_code: bool) -> void:
	# The second press on the same file agrees to a mod that contains code.
	allow_code = allow_code or (asking == "code" and pending_file == file)
	asking = ""
	if GameBanana.busy_mod != 0:
		AudioManager.play_global_sfx("bump")
		say(tr("GAMEBANANA_ERROR_BUSY"), WARNING_COLOUR)
		return
	pending_file = file
	message = ""
	GameBanana.start(mod, file, allow_code)
	if GameBanana.busy_mod != 0:
		selected_index = 0
		build()

func mod_finished(key: String, problem: String) -> void:
	if not visible or typing:
		return
	if mod.is_empty() or key != GameBanana.key_of(mod):
		# The list says which mods are installed.
		if mod.is_empty():
			build()
		return
	if problem == "code":
		ask_about_code(pending_file)
	if problem == "":
		AudioManager.play_global_sfx("coin")
		var id := GameBanana.key_of(mod)
		message = tr("GAMEBANANA_DONE_" + kind_of(GameBanana.paths_of(id)))
		message_colour = GOOD_COLOUR
	elif problem == "cancelled":
		message = tr("GAMEBANANA_CANCELLED")
		message_colour = DIM_COLOUR
	else:
		AudioManager.play_global_sfx("bump")
		message = tr("GAMEBANANA_ERROR_" + problem.to_upper())
		message_colour = WARNING_COLOUR
	build()

func kind_of(paths: Array) -> String:
	for kind in ["mods", "level_packs", "custom_levels", "resource_packs", "custom_characters"]:
		if paths.any(func(path: String): return path.begins_with(kind + "/")):
			return kind.to_upper()
	return "CUSTOM_LEVELS"

func toggle_packs() -> void:
	var id := GameBanana.key_of(mod)
	GameBanana.use_packs(id, not GameBanana.pack_is_on(id))
	AudioManager.play_global_sfx("coin" if GameBanana.pack_is_on(id) else "bump")
	say("")

func remove() -> void:
	if asking != "remove":
		asking = "remove"
		refresh()
		return
	asking = ""
	if GameBanana.busy_mod != 0:
		say(tr("GAMEBANANA_ERROR_BUSY"), WARNING_COLOUR)
		return
	GameBanana.remove(GameBanana.key_of(mod))
	AudioManager.play_global_sfx("bump")
	message = tr("GAMEBANANA_REMOVED")
	message_colour = DIM_COLOUR
	build()

func open_website() -> void:
	OS.shell_open("https://gamebanana.com/%ss/%d" % [mod._sModelName.to_lower(), int(mod._idRow)])

# --- Input ---

func _process(_delta: float) -> void:
	# The press that opened the menu shouldn't also choose its first row.
	if not visible or Engine.get_process_frames() == opened_on_frame:
		return
	if GameBanana.busy_mod != 0:
		refresh()
	if typing:
		keys.handle_input()
		if Global.multibind_action_just_pressed("ui_back"):
			if typed == "" or TouchControls.back_touched:
				finish_typing()
			else:
				key_pressed("delete")
		return
	var direction := pushed("ui_down") - pushed("ui_up")
	var sideways := pushed("ui_right") - pushed("ui_left")
	var kind: String = rows[selected_index].kind
	if direction != 0:
		select_row(wrapi(selected_index + direction, 0, rows.size()))
	elif sideways != 0:
		if kind in ["category", "sort", "page"]:
			change_list(kind, sideways)
		elif kind == "mod":
			change_list("page", sideways)
		elif kind == "packs":
			toggle_packs()
		elif kind == "files":
			change_files(sideways)
	elif pushed("ui_accept"):
		rows[selected_index].action.call()
	elif pushed("ui_back"):
		if mod.is_empty():
			close()
		else:
			close_mod()

func pushed(action: String) -> int:
	return int(Global.multibind_action_just_pressed(action))

func select_row(index: int) -> void:
	if index == selected_index:
		return
	selected_index = index
	if asking != "":
		asking = ""
		message = ""
	if Settings.file.audio.extra_sfx == 1:
		AudioManager.play_global_sfx("menu_move")
	refresh()

func hover_row(index: int) -> void:
	if not typing and Settings.file.mouse.hover == 1:
		select_row(index)

func row_input(event: InputEvent, index: int) -> void:
	if typing or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	select_row(index)
	# Rows with a choice go the other way when their left half is clicked.
	if rows[index].kind in ["category", "sort", "page"]:
		change_list(rows[index].kind, -1 if event.position.x < rows[index].line.size.x / 2 else 1)
	else:
		rows[index].action.call()

## The wheel turns the pages of the list.
func scroll(direction: int) -> void:
	if mod.is_empty() and not typing:
		change_list("page", direction)

# --- Typing ---

func start_typing() -> void:
	typing = true
	typed = search
	keys.reset()
	refresh()

func finish_typing() -> void:
	typing = false
	if typed.strip_edges() == search:
		refresh()
		return
	search = typed.strip_edges()
	page_number = 1
	load_list()

func key_pressed(key: String) -> void:
	match key:
		"done": finish_typing()
		"delete": typed = typed.left(-1)
		_:
			if typed.length() < 24:
				typed += key
	refresh()

## A real keyboard types straight into the search. The event stops here, so that letters
## which are also menu buttons only type.
func _input(event: InputEvent) -> void:
	if not visible or not typing or event is not InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_BACKSPACE:
		key_pressed("delete")
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_ESCAPE]:
		if not event.echo:
			finish_typing()
	elif event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return
	elif event.unicode >= 32 and event.unicode != 127:
		key_pressed(char(event.unicode))
	get_viewport().set_input_as_handled()
