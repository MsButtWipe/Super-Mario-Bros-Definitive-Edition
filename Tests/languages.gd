extends Node
## Opens the pages of the menus in every language, and checks that they fit on the screen.

const MENUS := {
	"ProfileMenu": [["profiles", "new", "rename", "delete", "restart"], "PROFILE_"],
	"AccountMenu": [["start", "login", "signup", "recover", "code", "account", "saves", "mods", "delete", "conflict", "offline"], "MENU_ACCOUNT_ERROR_"],
	"ImportMenu": [["get", "give", "offer", "linking", "unlink", "find", "send"], "IMPORT_ERROR_"],
	"ModifiersMenu": [["home", "POWERS", "PLAYER", "LEVEL", "PICTURE"], ""],
	"OnlineMenu": [["ways", "start", "host", "join", "wifi"], "MENU_ONLINE_ERROR_"],
	"UpdateMenu": [["home", "rom", "mac", "android", "restart"], "UPDATE_ERROR_"],
}
const SCREEN := Vector2(256, 240)
var failures := 0

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func _ready() -> void:
	SaveManager.delete_folder("user://test_languages")
	DirAccess.make_dir_recursive_absolute("user://test_languages")
	Global.config_path = "user://test_languages"
	Global.shared_path = "user://test_languages"
	for i in 5:
		SaveManager.add_profile("WWWWWWWWWWW")
	Settings.SETTINGS_DIR = "user://test_languages/settings.cfg"
	SaveManager.reload_slot()
	AccountManager.session = {"username": "WWWWWWWWWWWWWWWW", "token": "x", "revision": 1, "synced": "x"}
	AccountManager.can_replace_progress = false
	await get_tree().process_frame
	var words: Dictionary = JSONParser.parse_to_dict("res://Assets/Locale/en.json")
	var layer := CanvasLayer.new()
	add_child(layer)
	for language: String in Global.lang_codes:
		TranslationServer.set_locale(language)
		var too_big := []
		for menu_name: String in MENUS:
			var menu: Control = load("res://Scripts/UI/%s.gd" % menu_name).new()
			layer.add_child(menu)
			menu.set_process(false)
			menu.size = SCREEN
			menu.show()
			for page: String in MENUS[menu_name][0]:
				menu.page = page
				menu.selected_index = 0
				menu.message = ""
				menu.build()
				# The note is another one for each modifier or choice.
				for row in menu.rows.size():
					menu.selected_index = row
					menu.refresh()
					await measure(menu, "%s/%s/%d" % [menu_name, page, row], too_big)
				var longest := ""
				for key: String in words:
					if MENUS[menu_name][1] != "" and key.begins_with(MENUS[menu_name][1]) and tr(key).length() > longest.length():
						longest = tr(key)
				if longest != "":
					menu.message = longest
					menu.refresh()
					await measure(menu, "%s/%s/error" % [menu_name, page], too_big)
			menu.queue_free()
		var play := MultiplayerMenu.new()
		layer.add_child(play)
		play.set_process(false)
		play.size = SCREEN
		play.show()
		play.player_count = 4
		for page: String in ["show_place", "show_counts", "show_modes", "show_joining"]:
			play.call(page)
			for row in play.rows.size():
				play.selected_index = row
				play.refresh()
				await measure(play, "MultiplayerMenu/%s/%d" % [page, row], too_big)
			play.selected_index = 0
		play.queue_free()
		check("%s fits %s" % [language, too_big], too_big.is_empty())
	var button := AccountButton.new()
	layer.add_child(button)
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	check("an entry of the main menu changes with the language", button.text == tr("MENU_ACCOUNT") and button.text != "ACCOUNT")
	SaveManager.delete_folder("user://test_languages")
	print("FAILURES: %d" % failures)
	get_tree().quit(failures)

func measure(menu: Control, what: String, too_big: Array) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: Control = menu.get_child(0).get_child(0)
	if panel.size.x > SCREEN.x or panel.size.y > SCREEN.y:
		too_big.append("%s %dx%d" % [what, panel.size.x, panel.size.y])
