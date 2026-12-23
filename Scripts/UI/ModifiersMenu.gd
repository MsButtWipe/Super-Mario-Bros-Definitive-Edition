class_name ModifiersMenu
extends FormMenu
## The pause menu's list of cheats and changes to the rules. See Modifiers.gd for what they do.

func _ready() -> void:
	super()
	# The longest page only fits when its rows sit closer together.
	list.add_theme_constant_override("separation", 0)

func home_page() -> String:
	return "home"

func build_page() -> void:
	if page == "home":
		title.text = tr("MODIFIERS_TITLE")
		for group: String in Modifiers.GROUPS:
			add_row(group, go_to.bind(group))
		add_row("MODIFIERS_ALL_OFF", turn_all_off)
		add_row("MENU_ACCOUNT_BACK", close)
	else:
		title.text = tr("MODIFIERS_" + page)
		for key: String in Modifiers.GROUPS[page]:
			add_row(key, change.bind(1))
		add_row("MENU_ACCOUNT_BACK", step_back)

func is_modifier(row: Dictionary) -> bool:
	return page != "home" and Modifiers.GROUPS[page].has(row.text)

func row_text(row: Dictionary) -> String:
	if is_modifier(row):
		return "%s: %s  ◄►" % [tr("MODIFIER_" + row.text.to_upper()), choice_text(row.text)]
	if Modifiers.GROUPS.has(row.text):
		var on: int = Modifiers.GROUPS[row.text].filter(func(key: String): return Modifiers.chosen(key) != 0).size()
		return tr("MODIFIERS_" + row.text) + (" (%d)" % on if on > 0 else "")
	return super(row)

func choice_text(key: String) -> String:
	var choice: String = Modifiers.choices(key)[Modifiers.chosen(key)]
	match choice:
		"OFF": return tr("SETTING_OFF")
		"ON": return tr("SETTING_ON")
	return choice if choice[0].is_valid_int() else tr("MODIFIER_CHOICE_" + choice)

func page_note() -> String:
	if page == "home":
		return tr("MODIFIERS_NOTE")
	var row := rows[selected_index]
	return tr("MODIFIER_%s_NOTE" % row.text.to_upper()) if is_modifier(row) else ""

func step_back() -> void:
	var group := page
	super()
	# Back to the row this page belongs to.
	if visible and group != "home":
		selected_index = Modifiers.GROUPS.keys().find(group)
		refresh()

func step_sideways(direction: int) -> void:
	if is_modifier(rows[selected_index]):
		change(direction)

func change(direction: int) -> void:
	var key: String = rows[selected_index].text
	Modifiers.choose(key, Modifiers.chosen(key) + direction)
	AudioManager.play_global_sfx("coin" if Modifiers.chosen(key) != 0 else "bump")
	refresh()

func turn_all_off() -> void:
	Modifiers.turn_all_off()
	AudioManager.play_global_sfx("bump")
	refresh()
