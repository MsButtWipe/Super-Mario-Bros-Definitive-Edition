extends FormMenu
## Adds and removes players in the middle of a level, from the pause menu. A Jump button that nobody uses adds its
## player, and choosing a player removes them. The level changes once the game goes on.

## What each player is going to hold, and which player it was before, or -1. See LocalMultiplayer.wanted.
var players: Array[Dictionary] = []

func home_page() -> String:
	return "home"

func open() -> void:
	players = LocalMultiplayer.players_wanted()
	super()

func close() -> void:
	LocalMultiplayer.want_players(players)
	super()

func build_page() -> void:
	title.text = tr("PAUSE_PLAYERS").to_upper()
	list.add_theme_constant_override("separation", 5 if players.size() < 6 else 1)
	for i in players.size():
		add_row(str(i), remove.bind(i))
	add_row("MENU_ACCOUNT_BACK", step_back)
	selected_index = rows.size() - 1

func row_text(row: Dictionary) -> String:
	if not row.text.is_valid_int():
		return super(row)
	var id := int(row.text)
	return "%d: %s" % [id + 1, LocalMultiplayer.device_name(players[id].device)]

func page_note() -> String:
	if selected_index > 0 and selected_index < players.size():
		return tr("PLAYERS_REMOVE_NOTE")
	if players.size() >= LocalMultiplayer.MAX_PLAYERS:
		return tr("PLAYERS_FULL_NOTE")
	return tr("PLAYERS_ADD_NOTE").replace("{KEY}", OS.get_keycode_string(LocalMultiplayer.KEY_SETS[LocalMultiplayer.second_key_set()]["jump"]))

## The first player always stays: the camera and the story belong to them.
func remove(id: int) -> void:
	if id == 0:
		AudioManager.play_global_sfx("bump")
		return
	players.remove_at(id)
	AudioManager.play_global_sfx("switch")
	build()

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo() or players.size() >= LocalMultiplayer.MAX_PLAYERS:
		return
	var device: String = LocalMultiplayer.device_that_jumped(event)
	if device == "" or players.any(func(player): return player.device == device):
		return
	get_viewport().set_input_as_handled()
	# The same press shouldn't also choose a row.
	opened_on_frame = Engine.get_process_frames()
	players.append({"device": device, "id": -1})
	AudioManager.play_global_sfx("switch")
	build()
