extends FormMenu
## The menu of mari0: the story with the portal gun, or the test chambers.

signal story_chosen

const PortalChamber := preload("res://Scripts/Parts/PortalChamber.gd")

func home_page() -> String:
	return "home"

func build_page() -> void:
	if page == "home":
		title.text = tr("CAMPAIGN_MARI0").to_upper()
		add_row("MENU_STORY", choose_story)
		add_row("PORTAL_CHAMBERS", go_to.bind("chambers"))
	else:
		title.text = tr("PORTAL_CHAMBERS").to_upper()
		for number in PortalChamber.best():
			add_row(str(number + 1), enter.bind(number + 1))
		selected_index = rows.size() - 1
	add_row("MENU_ACCOUNT_BACK", step_back)
	list.add_theme_constant_override("separation", 5 if rows.size() < 7 else 1)

func row_text(row: Dictionary) -> String:
	return tr("PORTAL_CHAMBER").replace("{NUMBER}", row.text) if row.text.is_valid_int() else super(row)

func page_note() -> String:
	if page == "home":
		return tr("PORTAL_NOTE")
	var left: int = PortalChamber.count() - PortalChamber.best()
	return tr("PORTAL_MORE_NOTE") if left > 0 else tr("PORTAL_CUBE_NOTE")

func choose_story() -> void:
	hide()
	TouchControls.hide_for_menu(false)
	story_chosen.emit()

func enter(number: int) -> void:
	hide()
	TouchControls.hide_for_menu(false)
	Global.current_game_mode = Global.GameMode.NONE
	PortalChamber.open_chamber(number)
