extends FormMenu
## The menu of Super Mario Bros. 35: starting a match, and how the last one ended.

signal again_chosen
signal leave_chosen

const LEVELS := ["BATTLE_EASY", "BATTLE_NORMAL", "BATTLE_HARD"]
const PREVIEWS := ["BATTLE_PREVIEWS_OFF", "BATTLE_PREVIEWS_ONE", "BATTLE_PREVIEWS_ALL"]

func home_page() -> String:
	return "result" if Battle.playing else "home"

func _ready() -> void:
	super()
	process_mode = Node.PROCESS_MODE_ALWAYS
	Battle.changed.connect(func():
		if visible and page == "result":
			title.text = result_title()
			refresh())

func build_page() -> void:
	if page == "home":
		title.text = tr("CAMPAIGN_SMB35")
		add_row("BATTLE_START", choose.bind(again_chosen))
		add_row("MENU_ONLINE_CHARACTER", change_character.bind(1))
		add_row("BATTLE_LEVEL", change_level.bind(1))
		add_row("BATTLE_LEVELS", change_levels.bind(1))
		add_row("BATTLE_PREVIEWS", change_previews.bind(1))
		add_row("BATTLE_HOW", go_to.bind("how"))
		add_row("MENU_ACCOUNT_BACK", step_back)
	elif page == "how":
		title.text = tr("BATTLE_HOW")
		add_row("MENU_ACCOUNT_BACK", step_back)
	else:
		title.text = result_title()
		if not Battle.online:
			add_row("BATTLE_AGAIN", choose.bind(again_chosen))
		elif OnlinePlay.hosting:
			add_row("BATTLE_AGAIN", choose.bind(again_chosen))
		add_row("BATTLE_LEAVE", choose.bind(leave_chosen))

func result_title() -> String:
	if Battle.place == 1:
		return tr("BATTLE_WON")
	return tr("BATTLE_PLACE").replace("{PLACE}", str(Battle.place)) if Battle.place > 0 else tr("BATTLE_OUT")

func row_text(row: Dictionary) -> String:
	match row.text:
		"MENU_ONLINE_CHARACTER":
			return "%s: %s" % [tr(row.text), tr(Player.CHARACTER_NAMES[int(Global.player_characters[0])])]
		"BATTLE_LEVEL":
			return "%s: %s" % [tr(row.text), tr(LEVELS[level()])]
		"BATTLE_LEVELS":
			return "%s: %s" % [tr(row.text), tr(Battle.LEVELS[Battle.chosen_levels()])]
		"BATTLE_PREVIEWS":
			return "%s: %s" % [tr(row.text), tr(PREVIEWS[Battle.previews()])]
	return super(row)

func page_note() -> String:
	if page == "how":
		return tr("BATTLE_HOW_TEXT")
	var kept: Dictionary = Battle.records()
	if page == "home":
		if kept.matches == 0:
			return tr("BATTLE_NOTE")
		return tr("BATTLE_RECORDS").replace("{WINS}", str(int(kept.wins))).replace("{MATCHES}", str(int(kept.matches))).replace("{BEST}", str(int(kept.best))).replace("{KOS}", str(int(kept.kos)))
	var text: String = tr("BATTLE_RESULT").replace("{ENEMIES}", str(Battle.defeated)).replace("{KOS}", str(Battle.kos)).replace("{TIME}", "%d:%02d" % [int(Battle.match_time) / 60, int(Battle.match_time) % 60])
	if Battle.winner != Battle.NOBODY and Battle.winner != Battle.me:
		text += "\n" + tr("BATTLE_WINNER").replace("{NAME}", Battle.name_of(Battle.winner))
	elif Battle.winner == Battle.NOBODY and Battle.online:
		text += "\n" + tr("BATTLE_LEFT").replace("{COUNT}", str(Battle.alive_count()))
	return text

func level() -> int:
	return clampi(int(Settings.file.game.battle_level), 0, LEVELS.size() - 1)

func change_level(direction: int) -> void:
	Settings.file.game["battle_level"] = wrapi(level() + direction, 0, LEVELS.size())
	Settings.save_settings()
	refresh()

func change_levels(direction: int) -> void:
	Settings.file.game["battle_levels"] = wrapi(Battle.chosen_levels() + direction, 0, Battle.LEVELS.size())
	Settings.save_settings()
	refresh()

func change_previews(direction: int) -> void:
	Settings.file.game["battle_previews"] = wrapi(Battle.previews() + direction, 0, PREVIEWS.size())
	Settings.save_settings()
	refresh()

func change_character(direction: int) -> void:
	var chosen := wrapi(int(Global.player_characters[0]) + direction, 0, Player.CHARACTERS.size())
	Global.player_characters[0] = chosen
	# Added characters aren't remembered, like when choosing one for a story.
	if chosen < 4:
		Settings.file.game.characters = Global.player_characters
		Settings.save_settings()
	refresh()

func step_sideways(direction: int) -> void:
	match rows[selected_index].text:
		"MENU_ONLINE_CHARACTER": change_character(direction)
		"BATTLE_LEVEL": change_level(direction)
		"BATTLE_LEVELS": change_levels(direction)
		"BATTLE_PREVIEWS": change_previews(direction)

## The result doesn't go away by accident.
func step_back() -> void:
	if page != "result":
		super()

func show_result() -> void:
	open()

func shut() -> void:
	if visible:
		hide()
		TouchControls.hide_for_menu(false)

func choose(what: Signal) -> void:
	shut()
	what.emit()
