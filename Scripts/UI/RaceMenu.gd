extends FormMenu
## The menu of a race: how the level is chosen, voting, and how it ended.

const CHOICES := ["RACE_CHOICE_HOST", "RACE_CHOICE_VOTE", "RACE_CHOICE_ALL"]
const STRENGTHS := ["BATTLE_EASY", "BATTLE_NORMAL", "BATTLE_HARD"]
const PICTURE := Vector2(224, 60)
const MEDALS := [Color("ffd23c"), Color("d8d8e8"), Color("e09050")]

## The level that is being put together on the page "level" or "pick".
var game := "SMB1"
## 0 is You VS. Boo.
var world := 1
var number := 1
var picture := TextureRect.new()
var part := AtlasTexture.new()
var shown_level := ""
var rolled := 0.0
var drawn_by := 0
var results: Array[Label] = []

func home_page() -> String:
	return "result" if Race.playing else "home"

func _ready() -> void:
	super()
	process_mode = Node.PROCESS_MODE_ALWAYS
	picture.custom_minimum_size = PICTURE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.texture = part
	note.get_parent().add_child(picture)
	note.get_parent().move_child(picture, note.get_index())
	Race.changed.connect(func():
		if visible and page == "result" and can_go_on() != (rows[0].text == "RACE_AGAIN"):
			build()
		elif visible and page in ["result", "vote", "pick"]:
			refresh())

func can_go_on() -> bool:
	return Race.in_charge and Race.over

func build_page() -> void:
	results.clear()
	list.add_theme_constant_override("separation", 5)
	match page:
		"home":
			title.text = tr("MENU_RACE")
			list.add_theme_constant_override("separation", 4)
			add_row("RACE_START", Race.begin)
			add_row("RACE_CHOICE", change_choice.bind(1))
			if Race.option("choice", 0, 2) == Race.Choice.HOST:
				add_row("RACE_LEVEL", choose_level)
			add_row("RACE_BOTS", change_bots.bind(1))
			add_row("BATTLE_LEVEL", change_strength.bind(1))
			if LocalMultiplayer.together():
				add_row("RACE_CHARACTERS", go_to.bind("characters"))
			else:
				add_row("MENU_ONLINE_CHARACTER", change_character.bind(0, 1))
			add_row("MENU_ACCOUNT_BACK", step_back)
		"characters":
			title.text = tr("RACE_CHARACTERS")
			for id in LocalMultiplayer.player_count():
				add_row(str(id), change_character.bind(id, 1))
			add_row("MENU_ACCOUNT_BACK", step_back)
			if rows.size() > 6:
				list.add_theme_constant_override("separation", 1)
		"level", "pick":
			title.text = tr("RACE_LEVEL")
			add_row("RACE_TAKE", take)
			add_row("RACE_GAME", change_game.bind(1))
			add_row("RACE_WORLD", change_world.bind(1))
			add_row("RACE_NUMBER", change_number.bind(1))
			if page == "level" or Race.in_charge:
				add_row("MENU_ACCOUNT_BACK", step_back)
		"vote":
			title.text = tr("RACE_VOTE")
			for option in Race.options:
				add_row(option, vote.bind(option))
			if Race.in_charge:
				add_row("MENU_ACCOUNT_BACK", step_back)
		"drawn":
			title.text = Race.label(Race.level).to_upper()
			list.add_theme_constant_override("separation", 0)
		"result":
			title.text = tr("MENU_RACE")
			for i in Race.racers.size():
				var label := make_label(list)
				label.custom_minimum_size.y = 8
				results.append(label)
			list.add_theme_constant_override("separation", 1)
			# Until then, some still run.
			if can_go_on():
				add_row("RACE_AGAIN", Race.begin)
				add_row("RACE_CHANGE", go_to.bind("home"))
			add_row("BATTLE_LEAVE", Race.quit)

func row_text(row: Dictionary) -> String:
	if page == "characters" and row.text.is_valid_int():
		return "%s: %s" % [LocalMultiplayer.player_name(int(row.text)), tr(Player.CHARACTER_NAMES[int(Global.player_characters[int(row.text)])])]
	if page == "vote" and row.text in Race.options:
		var votes: int = Race.picks.values().count(row.text)
		return Race.label(row.text) + (" (%d)" % votes if votes > 0 else "")
	var value := ""
	match row.text:
		"RACE_CHOICE": value = tr(CHOICES[Race.option("choice", 0, 2)])
		"RACE_LEVEL": return Race.label(Race.chosen_level())
		"RACE_BOTS": value = str(bots())
		"BATTLE_LEVEL": value = tr(STRENGTHS[Race.option("strength", 0, 2)])
		"MENU_ONLINE_CHARACTER": value = tr(Player.CHARACTER_NAMES[int(Global.player_characters[0])])
		"RACE_GAME": value = Race.GAMES[game]
		"RACE_WORLD": value = tr("RACE_BOO") if world == 0 else Race.short_label("/World/%d-1" % world).get_slice("-", 0)
		"RACE_NUMBER": value = Race.short_label(now_chosen())
		_: return super(row)
	return "%s: %s" % [tr(row.text), value]

func page_note() -> String:
	match page:
		"home":
			return tr("RACE_NOTE_BOTS").replace("{COUNT}", str(Race.real_count() + bots())) if rows[selected_index].text == "RACE_BOTS" else tr(CHOICES[Race.option("choice", 0, 2)] + "_NOTE")
		"vote", "pick":
			var text := ""
			if Race.voters.is_empty():
				text = tr("RACE_WAITING")
			elif Race.shared:
				text = tr("RACE_YOUR_TURN").replace("{NAME}", Race.name_of(Race.voters[0]))
			if Race.vote_left != INF:
				text += (" " if text != "" else "") + str(ceili(Race.vote_left))
			return text
		"drawn":
			return tr("RACE_VOTED") if drawn_by >= Race.racers.size() else tr("RACE_DRAWN").replace("{NAME}", Race.name_of(drawn_by))
		"result":
			if not Race.over:
				return tr("RACE_STILL")
			return "" if Race.in_charge else tr("MENU_ONLINE_WAITING")
	return ""

func refresh() -> void:
	super()
	if page == "result":
		show_places()
	show_picture()

# --- Settings ---

func bots() -> int:
	return clampi(Race.option("bots", 0, Race.MOST - 1), 0, Race.MOST - Race.real_count())

func change_bots(direction: int) -> void:
	Race.set_option("bots", wrapi(bots() + direction, 0, Race.MOST - Race.real_count() + 1))
	refresh()

func change_choice(direction: int) -> void:
	Race.set_option("choice", wrapi(Race.option("choice", 0, 2) + direction, 0, CHOICES.size()))
	build()

func change_strength(direction: int) -> void:
	Race.set_option("strength", wrapi(Race.option("strength", 0, 2) + direction, 0, STRENGTHS.size()))
	refresh()

func change_character(id: int, direction: int) -> void:
	var chosen := wrapi(int(Global.player_characters[id]) + direction, 0, Player.CHARACTERS.size())
	Global.player_characters[id] = chosen
	if chosen < 4:
		Settings.file.game.characters = Global.player_characters
		Settings.save_settings()
	refresh()

func step_sideways(direction: int) -> void:
	match rows[selected_index].text:
		"RACE_CHOICE": change_choice(direction)
		"RACE_BOTS": change_bots(direction)
		"BATTLE_LEVEL": change_strength(direction)
		"MENU_ONLINE_CHARACTER": change_character(0, direction)
		"RACE_LEVEL": step_level(direction)
		"RACE_GAME": change_game(direction)
		"RACE_WORLD": change_world(direction)
		"RACE_NUMBER": change_number(direction)
		_ when page == "characters" and rows[selected_index].text.is_valid_int():
			change_character(int(rows[selected_index].text), direction)

# --- A level out of all of them ---

func choose_level() -> void:
	read(Race.chosen_level())
	go_to("level")

func read(level: String) -> void:
	game = level.get_slice("/", 0)
	var place := level.get_file()
	if Race.is_boo(level):
		world = 0
		number = (int(place.trim_prefix("Boo").get_slice("-", 0)) - 1) * 4 + int(place.get_slice("-", 1))
	else:
		world = int(place.get_slice("-", 0))
		number = int(place.get_slice("-", 1))

## The levels of the chosen game and world.
func choices() -> Array:
	return Race.all_levels().filter(func(level: String):
		return level.get_slice("/", 0) == game and (Race.is_boo(level) if world == 0 else level.contains("/World%d/" % world)))

func now_chosen() -> String:
	var found := choices()
	return found[clampi(number, 1, found.size()) - 1]

func worlds() -> int:
	return Level.WORLD_COUNTS[game]

func change_game(direction: int) -> void:
	var names: Array = Race.GAMES.keys()
	game = names[wrapi(names.find(game) + direction, 0, names.size())]
	world = clampi(world, 0, worlds())
	if choices().is_empty():
		world = 1
	number = clampi(number, 1, choices().size())
	refresh()

## You VS. Boo comes after the last world.
func change_world(direction: int) -> void:
	world = wrapi(world + direction, 0, worlds() + 1)
	if choices().is_empty():
		world = wrapi(world + direction, 0, worlds() + 1)
	number = clampi(number, 1, choices().size())
	refresh()

func change_number(direction: int) -> void:
	number = wrapi(number - 1 + direction, 0, choices().size()) + 1
	refresh()

func step_level(direction: int) -> void:
	var all: Array = Race.all_levels()
	Race.set_option("level", all[wrapi(all.find(Race.chosen_level()) + direction, 0, all.size())])
	refresh()

func take() -> void:
	if page == "pick":
		vote(now_chosen())
	else:
		Race.set_option("level", now_chosen())
		go_to("home")

# --- The picture of a level ---

func level_in_view() -> String:
	match page:
		"level", "pick": return now_chosen()
		"vote": return rows[selected_index].text if rows[selected_index].text in Race.options else ""
		"drawn": return Race.level
		"home": return Race.chosen_level() if rows[selected_index].text == "RACE_LEVEL" else ""
	return ""

func show_picture() -> void:
	var wanted := level_in_view()
	picture.visible = wanted != ""
	if wanted != shown_level:
		shown_level = wanted
		rolled = -24.0
		part.atlas = Race.LevelMaps.picture_of(wanted) if wanted != "" else null
		move_picture()

## Goes from the start of the level to its end, and back.
func move_picture() -> void:
	if part.atlas == null:
		return
	var room := maxf(part.atlas.get_width() - PICTURE.x, 0.0)
	part.region = Rect2(roundf(clampf(pingpong(maxf(rolled, 0.0), room + 24.0), 0.0, room)), 0, minf(PICTURE.x, part.atlas.get_width()), PICTURE.y)

func _process(delta: float) -> void:
	if visible and picture.visible:
		rolled += delta * 40.0
		move_picture()
	if visible and page in ["vote", "pick"] and Race.vote_left != INF:
		note.text = page_note().to_upper()
	if visible and rows.is_empty():
		return
	super(delta)

# --- Voting ---

func show_vote() -> void:
	var wanted := "pick" if Race.options.is_empty() else "vote"
	if not visible:
		open()
	if page != wanted:
		if wanted == "pick":
			read(Race.chosen_level())
		opened_on_frame = Engine.get_process_frames()
		go_to(wanted)
	else:
		refresh()

func vote(level: String) -> void:
	Race.pick(level)

func show_drawn(by: int) -> void:
	drawn_by = by
	if not visible:
		open()
	go_to("drawn")

# --- The result ---

func show_result() -> void:
	open()

func show_places() -> void:
	var order: Array = Race.order()
	var place := 0
	for i in results.size():
		var who: int = order[i]
		var racer: Dictionary = Race.racers[who]
		var there: bool = Race.is_there(racer) or (Race.over and racer.bot and Race.end_clock == INF)
		# Alone, nobody has to wait for the computer.
		var time := "--:--.--"
		if racer.finish >= 0 and (there or (racer.bot and not Race.shared and not Race.online)):
			time = time_text(racer.finish)
		elif not Race.over and not racer.gone:
			time = "%d%%" % int(racer.progress * 100)
		place += 1
		var won: int = Race.wins.get(Race.name_of(who), 0)
		results[i].text = "%d %s %s%s" % [place, Race.name_of(who).to_upper().rpad(OnlinePlay.NAME_LENGTH).left(12), time, " (%d)" % won if won > 0 else ""]
		results[i].modulate = MEDALS[i] if i < MEDALS.size() else NORMAL_COLOUR if not racer.bot else DIM_COLOUR

static func time_text(seconds: float) -> String:
	return "%d:%02d.%02d" % [int(seconds) / 60, int(seconds) % 60, int(seconds * 100) % 100]

# --- Going back ---

## The result doesn't go away by accident.
func step_back() -> void:
	match page:
		"result", "drawn": return
		"vote", "pick":
			if Race.in_charge:
				Race.stop_vote()
				go_to("home")
		"level", "characters": go_to("home")
		"home":
			if Race.playing:
				go_to("result")
			else:
				close()

func shut() -> void:
	if visible:
		hide()
		TouchControls.hide_for_menu(false)
