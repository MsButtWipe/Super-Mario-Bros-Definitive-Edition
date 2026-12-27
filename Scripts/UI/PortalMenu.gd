extends FormMenu
## The list of mari0's test chambers.

const PortalChamber := preload("res://Scripts/Parts/PortalChamber.gd")

func build_page() -> void:
	title.text = tr("PORTAL_CHAMBERS").to_upper()
	for number in PortalChamber.count():
		add_row(str(number + 1), enter.bind(number + 1))
	selected_index = PortalChamber.best() - 1
	add_row("MENU_ACCOUNT_BACK", step_back)
	list.add_theme_constant_override("separation", -4)

func row_text(row: Dictionary) -> String:
	return tr("PORTAL_CHAMBER").replace("{NUMBER}", PortalChamber.name_of(int(row.text))) if row.text.is_valid_int() else super(row)

func page_note() -> String:
	return tr("PORTAL_CUBE_NOTE") + "\n" + tr("PORTAL_CREDIT")

func enter(number: int) -> void:
	hide()
	TouchControls.hide_for_menu(false)
	Global.current_game_mode = Global.GameMode.NONE
	PortalChamber.open_chamber(number)
