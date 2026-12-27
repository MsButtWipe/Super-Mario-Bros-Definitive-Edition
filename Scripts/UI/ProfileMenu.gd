extends FormMenu
## The title screen's list of profiles: choosing, adding, renaming and deleting them.

const Profiles := preload("res://Scripts/Classes/Profiles.gd")
const NAME_LENGTH := 11
const CHOSEN_COLOUR := Color("ffd866")

## The profile that is deleted with the next press.
var confirming := ""

func home_page() -> String:
	return "profiles"

func go_to(new_page: String) -> void:
	confirming = ""
	super(new_page)
	if page == "profiles":
		selected_index = maxi(rows.find_custom(func(row): return row.text == SaveManager.profile()), 0)
	refresh()

func build_page() -> void:
	var known: Array = SaveManager.profiles()
	# The full list needs the room.
	list.add_theme_constant_override("separation", 4 if known.size() < 4 else 0)
	match page:
		"profiles":
			title.text = tr("PROFILES_TITLE").to_upper()
			for id: String in known:
				add_row(id, choose.bind(id))
			if known.size() < Profiles.LIMIT:
				add_row("PROFILE_NEW", go_to.bind("new"))
			add_row("PROFILE_RENAME", go_to.bind("rename"))
			if known.size() > 1:
				add_row("PROFILE_DELETE", go_to.bind("delete"))
			add_row("MENU_ACCOUNT_BACK", close)
		"new":
			title.text = tr("PROFILE_NEW").to_upper()
			values.name = ""
			add_field("name", "PROFILE_NAME")
			add_row("PROFILE_CREATE", create)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("profiles"))
		"rename":
			title.text = tr("PROFILE_RENAME").to_upper()
			values.name = SaveManager.given_name(SaveManager.profile())
			add_field("name", "PROFILE_NAME")
			add_row("PROFILE_RENAME", give_name)
			add_row("MENU_ACCOUNT_BACK", go_to.bind("profiles"))
		"delete":
			title.text = tr("PROFILE_DELETE").to_upper()
			for id: String in known:
				if can_delete(id):
					add_row(id, delete.bind(id))
			add_row("MENU_ACCOUNT_BACK", go_to.bind("profiles"))
		"restart":
			title.text = tr("PROFILES_TITLE").to_upper()
			message = tr("PROFILE_RESTART_NOTE")
			add_row("UPDATE_RESTART", start_again)

func is_profile(row: Dictionary) -> bool:
	return str(row.text).is_valid_int()

func can_delete(id: String) -> bool:
	return id != Profiles.FIRST and id != SaveManager.profile()

func row_text(row: Dictionary) -> String:
	return SaveManager.profile_name(row.text) if is_profile(row) else super(row)

func refresh() -> void:
	super()
	for row in rows:
		if page == "profiles" and row.text == SaveManager.profile():
			row.label.modulate = CHOSEN_COLOUR

func page_note() -> String:
	var row := rows[selected_index]
	if page in ["new", "rename"]:
		return tr("PROFILE_NEW_NOTE" if page == "new" else "PROFILE_NAME_NOTE")
	if page == "delete" and rows.size() == 1:
		return tr("PROFILE_DELETE_NONE")
	if not is_profile(row):
		return tr("PROFILES_NOTE") if page == "profiles" else ""
	var player: String = SaveManager.profile_account(row.text)
	var note_text := tr("PROFILE_ACCOUNT").replace("{NAME}", player) if player != "" else tr("PROFILE_NO_ACCOUNT")
	return (tr("PROFILE_IN_USE") + "\n" if row.text == SaveManager.profile() else "") + note_text

func length_of(_field: String) -> int:
	return NAME_LENGTH

func select_row(index: int) -> void:
	if index != selected_index:
		confirming = ""
		message = ""
		message_is_error = false
	super(index)

func step_back() -> void:
	if page != "restart":
		super()

func warn(key: String) -> void:
	message = tr(key)
	message_is_error = true
	refresh()

# --- Actions ---

func choose(id: String) -> void:
	if id == SaveManager.profile():
		close()
	elif not SaveManager.can_change_profile():
		warn("PROFILE_BUSY")
	elif SaveManager.choose_profile(id):
		AudioManager.play_global_sfx("switch")
		if SaveManager.needs_restart():
			go_to("restart")
		else:
			show_title_again()
	else:
		warn("PROFILE_FAILED")

## Everything on the title screen depends on the profile.
func show_title_again() -> void:
	waiting = true
	refresh()
	Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")

func start_again() -> void:
	if not Updater.restart():
		message = tr("PROFILE_RESTART_BY_HAND")
		refresh()

func create() -> void:
	if not SaveManager.can_change_profile():
		warn("PROFILE_BUSY")
		return
	var id: String = SaveManager.add_profile(str(values.get("name", "")).strip_edges())
	if id == "":
		warn("PROFILE_FAILED")
	else:
		choose(id)

func give_name() -> void:
	Profiles.rename(Global.shared_path, SaveManager.profile(), str(values.get("name", "")).strip_edges())
	AudioManager.play_global_sfx("switch")
	go_to("profiles")

func delete(id: String) -> void:
	if confirming != id:
		confirming = id
		warn("PROFILE_DELETE_CONFIRM")
		return
	var worked: bool = SaveManager.delete_profile(id)
	go_to("delete")
	if worked:
		AudioManager.play_global_sfx("switch")
	else:
		warn("PROFILE_FAILED")
