extends Node
## Checks the on-screen buttons: what every Touch option does to them, and dragging them somewhere else.

var failures := 0
var t: Node

func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failures += int(not ok)

func touch(at: Vector2, pressed := true, finger := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	t._input(event)
	await frames()

func drag(at: Vector2, by: Vector2, finger := 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	event.relative = by
	t._input(event)
	await frames()

## What a finger does in menus: it counts as the mouse, from its own device.
func finger(at: Vector2, pressed: Variant = null) -> void:
	var event: InputEventMouse = InputEventMouseMotion.new() if pressed == null else InputEventMouseButton.new()
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.position = at
	if pressed != null:
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
	MenuMouse._input(event)
	await frames()

func frames() -> void:
	for i in 3:
		await get_tree().process_frame

func set_options(changes := {}) -> void:
	Settings.file.touch = Settings.defaults.touch.duplicate_deep()
	Settings.file.touch.show = 2
	Settings.file.touch.merge(changes, true)
	t.refresh()
	await frames()

## Where a control is on the screen itself, whatever part of it the game's picture takes.
func on_screen(control: String) -> Vector2:
	return get_tree().root.get_final_transform() * (t.centre_of(control) + t.origin)

func widths() -> void:
	await set_options()
	var window := get_tree().root
	var before := [window.size, window.content_scale_size, window.content_scale_aspect, window.content_scale_stretch]
	window.size = Vector2i(1600, 720)
	var places := []
	for stretch in [Window.CONTENT_SCALE_STRETCH_FRACTIONAL, Window.CONTENT_SCALE_STRETCH_INTEGER]:
		window.content_scale_stretch = stretch
		for index in Global.RESOLUTIONS.size():
			window.content_scale_size = Global.RESOLUTIONS[index]
			window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if index == 3 else Window.CONTENT_SCALE_ASPECT_KEEP
			await frames()
			places.append([t.DPAD, "A", "B", "pause", t.BACK].map(on_screen))
	check("the buttons don't move with the width of the game", places.all(func(place): return range(5).all(func(i): return place[i].distance_to(places[3][i]) < 4)))
	window.content_scale_size = Global.RESOLUTIONS[0]
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await frames()
	check("they are beside a narrow picture", t.edges.active and t.pad.size.x > 500 and t.centre_of("A").x + t.origin.x > window.get_visible_rect().size.x)
	await touch(t.centre_of("A") + t.origin)
	check("and work there", held("jump"))
	await touch(Vector2.ZERO, false)
	await touch(t.centre_of(t.DPAD) + t.origin + Vector2(20, 0))
	check("the D-pad too", held("move_right") and not held("move_left"))
	await touch(Vector2.ZERO, false)
	t.insets = Vector2(30, 20)
	check("a notch beside the picture doesn't move its menus", t.picture_insets() == Vector2.ZERO)
	t.insets = Vector2.ZERO
	window.size = before[0]
	window.content_scale_size = before[1]
	window.content_scale_aspect = before[2]
	window.content_scale_stretch = before[3]
	await frames()
	check("without black bars the game is shown as always", not t.edges.active and t.origin == Vector2.ZERO and t.pad.get_parent() == t)

## A finger as the lists of levels get it.
func tap_levels(helper: LevelsTouch, at: Vector2, to := Vector2.INF) -> void:
	for step in ([0, 6] if to == Vector2.INF else range(7)):
		var event: InputEventMouse = InputEventMouseMotion.new() if step in range(1, 6) else InputEventMouseButton.new()
		event.device = InputEvent.DEVICE_ID_EMULATION
		event.position = at if to == Vector2.INF else at.lerp(to, minf(step / 5.0, 1.0))
		if event is InputEventMouseButton:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = step == 0
		helper._input(event)
		await get_tree().process_frame
	await frames()

## Browsing the levels of Level Share Square, with a made-up answer.
func levels() -> void:
	await set_options()
	Global.current_game_mode = Global.GameMode.LEVEL_EDITOR
	var menu: Node = load("res://Scenes/Levels/CustomLevelMenu.tscn").instantiate()
	var here := get_tree().current_scene
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await frames()
	var helper: LevelsTouch = menu.find_children("*", "LevelsTouch", true, false)[0]
	var browser: Control = menu.get_node("%LSSBrowser")
	menu.get_node("%LevelList").close()
	browser.show()
	browser.http_request.request_completed.disconnect(browser.level_list_retrieved)
	var answer := {"numberOfPages": 4, "levels": range(9).map(func(i: int): return {"name": "Level %d" % i, "author": {"username": "Somebody"}, "difficulty": "Easy", "_id": str(i), "rates": []})}
	browser.level_list_retrieved(0, 200, PackedStringArray(), JSON.stringify(answer).to_utf8_buffer())
	await frames()
	check("the levels only have a way back over them", t.shown_controls() == [t.BACK])
	var opened := []
	browser.level_selected.connect(func(container): opened.append(container.level_name))
	var scroll: ScrollContainer = browser.get_node("ScrollContainer")
	check("they get the whole height", scroll.size.y > 170)
	await tap_levels(helper, Vector2(128, 200), Vector2(128, 80))
	check("a finger scrolls them", scroll.scroll_vertical > 80)
	check("without opening any", opened.is_empty() and browser.visible)
	helper.speed = 0.0
	scroll.scroll_vertical = 0
	await frames()
	var page: Control = menu.get_node("%Page")
	await tap_levels(helper, page.get_node("Value").get_global_rect().end - Vector2(12, 8))
	await tap_levels(helper, page.get_node("Value").get_global_rect().end - Vector2(12, 8))
	check("tapping goes through the pages", page.selected_index == 2 and browser.page_number == 3)
	check("and waits before loading", browser.get_node("%OnlineLevelList").get_child_count() == 9)
	await tap_levels(helper, page.get_node("Value").get_global_rect().position + Vector2(12, 8))
	check("and back", page.selected_index == 1)
	browser.page_changes += 1
	var edit: CustomLineEdit = browser.find_children("*", "CustomLineEdit", true, false)[0]
	await tap_levels(helper, edit.get_global_rect().get_center())
	check("tapping Search brings up a keyboard", helper.layer.visible and edit.focused)
	helper.key_pressed("a")
	helper.key_pressed("b")
	helper.key_pressed("delete")
	check("which types", edit.input_text == "A")
	await tap_levels(helper, Vector2(200, 60))
	check("a tap beside it closes it and does nothing else", not helper.layer.visible and page.selected_index == 1 and menu.get_node("%Sort").selected_index == 0)
	scroll.scroll_vertical = 100
	await frames()
	await tap_levels(helper, browser.get_node("%OnlineLevelList").get_child(0).get_global_rect().get_center())
	check("a tap opens a level", opened == ["Level 0"])
	get_tree().current_scene = here
	menu.queue_free()
	await frames()

func held(action: String) -> bool:
	return Input.is_action_pressed(action + "_0")

func _ready() -> void:
	t = TouchControls
	var home := OS.get_user_data_dir().path_join("touch_test")
	SaveManager.delete_folder(home)
	DirAccess.make_dir_recursive_absolute(home)
	Settings.SETTINGS_DIR = home.path_join("settings.cfg")
	t.enabled = true
	var level := Node.new()
	add_child(level)

	t.preview = true
	await set_options()
	check("the buttons show", t.visible)
	await touch(t.centre_of("A"))
	check("A jumps", held("jump"))
	await touch(t.centre_of("A"), false)
	check("and lets go", not held("jump"))
	await touch(t.centre_of(t.DPAD) + Vector2(20, 0))
	check("the D-pad goes right", held("move_right") and not held("move_left"))
	await drag(t.centre_of(t.DPAD) + Vector2(15, 15), Vector2.ZERO)
	check("diagonals press two", held("move_right") and held("move_down"))
	await touch(Vector2.ZERO, false)
	check("the D-pad lets go", not held("move_right") and not held("move_down"))
	await set_options({"diagonals": 0})
	await touch(t.centre_of(t.DPAD) + Vector2(16, 15))
	check("diagonals off press one", held("move_right") and not held("move_down"))
	await touch(Vector2.ZERO, false)

	await set_options()
	var far_a: Vector2 = t.centre_of("A")
	var far_b: Vector2 = t.centre_of("B")
	await touch(far_a)
	await drag(far_b, Vector2.ZERO)
	check("a thumb slides from A to B", held("run") and not held("jump"))
	await touch(far_b, false)
	await set_options({"slide": 0})
	await touch(far_a)
	await drag(far_b, Vector2.ZERO)
	check("not with sliding off", held("jump") and not held("run"))
	await touch(far_b, false)
	await set_options({"swap": 1})
	check("A and B swap places", t.centre_of("A") == far_b and t.centre_of("B") == far_a)
	await set_options({"side": 1})
	check("left-handed mirrors them", is_equal_approx(t.centre_of("A").x, t.pad.size.x - far_a.x) and t.centre_of(t.DPAD).x > t.pad.size.x / 2)

	for size in 5:
		await set_options({"move_size": size, "button_size": size})
		var ok := true
		for control in [t.DPAD, "A", "B", "pause", "chat"]:
			ok = ok and Rect2(Vector2.ZERO, t.pad.size).grow(0.1).encloses(Rect2(t.centre_of(control), Vector2.ZERO).grow(t.radius_of(control)))
		check("size %d fits on the screen, A beside B" % size, ok and t.centre_of("A").distance_to(t.centre_of("B")) >= t.radius_of("A") * 2)

	t.preview = false
	await set_options({"menus": 0})
	check("hidden in menus, except the way back", t.visible and t.shown_controls() == [t.BACK])
	t.preview = true
	await frames()
	check("but not in the Touch settings", t.shown_controls().has(t.DPAD) and t.shown_controls().has(t.BACK))
	t.preview = false

	# From here on as if in a level.
	Global.current_level = null
	var real_level = load("res://Scripts/Classes/LevelClass.gd") if ResourceLoader.exists("res://Scripts/Classes/LevelClass.gd") else null
	if real_level == null:
		for entry in ProjectSettings.get_global_class_list():
			if entry.class == "Level":
				real_level = load(entry.path)
	level.queue_free()
	var fake: Node = real_level.new()
	Global.current_level = fake
	Global.in_title_screen = false
	await frames()
	check("shown in levels", t.in_level() and t.visible)

	await set_options({"movement": 2})
	var thumb := Vector2(90, t.pad.size.y * 0.4)
	await touch(thumb)
	check("the floating stick starts under the thumb", t.centre_of(t.DPAD) == thumb and not held("move_right"))
	await drag(thumb + Vector2(25, 0), Vector2.ZERO)
	check("and moves", held("move_right"))
	await drag(thumb + Vector2(100, 0), Vector2.ZERO)
	await drag(thumb + Vector2(50, 0), Vector2.ZERO)
	check("it follows a thumb that goes far", held("move_left") and not held("move_right"))
	await touch(thumb, false)
	check("and goes back home", not held("move_left") and t.centre_of(t.DPAD) != thumb)

	await set_options({"jump_area": 1})
	await touch(Vector2(t.pad.size.x * 0.7, t.pad.size.y * 0.4))
	check("half the screen jumps", held("jump"))
	await touch(Vector2.ZERO, false)

	await set_options({"run": 1})
	await touch(far_b)
	await touch(far_b, false)
	check("one tap keeps running", held("run") and not held("action"))
	await touch(far_b)
	await touch(far_b, false)
	check("another tap stops", not held("run"))
	await set_options({"run_button": 1})
	check("the run button is only there when it's on", t.shown_controls().has("run"))
	await touch(t.centre_of("run") + t.origin)
	await touch(Vector2.ZERO, false)
	check("one tap on it runs without throwing", held("run") and not held("action"))
	await touch(t.centre_of("B") + t.origin)
	await touch(Vector2.ZERO, false)
	check("B doesn't switch it off", held("run") and not held("action"))
	await touch(t.centre_of("run") + t.origin)
	await touch(Vector2.ZERO, false)
	check("another tap walks again", not held("run"))
	for size in 5:
		await set_options({"run_button": 1, "button_size": size})
		Settings.file.gameplay.spin_jump = 1
		Settings.file.gameplay.dive = 1
		Settings.file.gameplay.ground_pound = 1
		Settings.file.gameplay.portal_gun = 1
		var controls: Array = t.shown_controls().filter(func(control): return control != t.DPAD)
		check("no button covers another at size %d: %s" % [size, controls.size()], controls.has("spin") and controls.has("dive") and controls.has("pound") and ["aim", "blue", "orange"].all(func(one): return controls.has(one)) and controls.all(func(one): return controls.all(func(two):
			return one == two or t.centre_of(one).distance_to(t.centre_of(two)) >= t.radius_of(one) + t.radius_of(two) - 0.5)))
	await set_options()
	await touch(t.centre_of("spin") + t.origin)
	check("the spin button spins", Input.is_action_pressed("spin_jump_0") and not held("jump"))
	await touch(Vector2.ZERO, false)
	check("until it's let go", not Input.is_action_pressed("spin_jump_0"))
	await touch(t.centre_of("dive") + t.origin)
	check("the dive button dives", Input.is_action_pressed("dive_0") and not held("jump"))
	await touch(Vector2.ZERO, false)
	check("until it's let go too", not Input.is_action_pressed("dive_0"))
	check("the ground pound has its own button from the start", Settings.defaults.touch.pound_button == 1 and t.shown_controls().has("pound"))
	await touch(t.centre_of("pound") + t.origin)
	check("which also crouches", Input.is_action_pressed("ground_pound_0") and held("move_down") and not held("jump"))
	await touch(Vector2.ZERO, false)
	check("until it's let go as well", not Input.is_action_pressed("ground_pound_0") and not held("move_down"))
	var under: Vector2 = t.centre_of(t.DPAD) + t.origin + Vector2(0, 25)
	Settings.file.gameplay.spin_jump = 0
	Settings.file.gameplay.air_twirl = 1
	await frames()
	check("a twirl with Jump needs no button", not t.shown_controls().has("spin"))
	Settings.file.gameplay.air_twirl = 2
	await frames()
	check("one with the Spin Jump button does", t.shown_controls().has("spin"))
	Settings.file.gameplay.air_twirl = 0
	Settings.file.gameplay.spin_jump = 1
	await touch(under)
	check("Down is only Down then", held("move_down") and t.is_only_down(0))
	await touch(under, false)
	await set_options({"pound_button": 0})
	await touch(under)
	check("without the button, Down pounds", held("move_down") and not t.is_only_down(0) and not t.shown_controls().has("pound"))
	await touch(under, false)
	await set_options()
	Settings.file.gameplay.ground_pound = 0
	await frames()
	check("no button without the move", not t.shown_controls().has("pound"))
	Settings.file.gameplay.dive = 0
	Settings.file.gameplay.spin_jump = 0
	Settings.file.gameplay.portal_gun = 0
	await frames()
	check("both are gone with their settings", not t.shown_controls().has("spin") and not t.shown_controls().has("dive") and not t.shown_controls().has("aim") and not t.shown_controls().has("blue") and not t.shown_controls().has("run"))
	await set_options({"run": 2})
	check("always running throws nothing", held("run") and not held("action"))
	await touch(far_b)
	check("B still throws", held("action"))
	await touch(far_b, false)
	check("and running goes on", held("run") and not held("action"))
	await set_options({"show": 0})
	check("off hides everything and stops running", not t.visible and not held("run"))

	await set_options({"fade": 1})
	t.idle = 3.0
	for i in 200:
		await get_tree().process_frame
		if t.pad.modulate.a == 0.0:
			break
	check("fades when unused", t.pad.modulate.a == 0.0)
	await touch(far_a)
	await touch(far_a, false)
	check("comes back with a touch", t.pad.modulate.a > 0.0 and t.idle < 1.0)

	await set_options({"back_button": 0, "pause_button": 0})
	check("there is always a way to pause", "pause" in t.shown_buttons())

	await set_options()
	t.start_editing()
	await touch(far_a)
	check("moving buttons doesn't press them", not held("jump"))
	await drag(far_a, Vector2(-40, -30))
	await touch(far_a, false)
	check("a button can be dragged", t.centre_of("A").is_equal_approx(far_a + Vector2(-40, -30)))
	await touch(far_b)
	await drag(far_b, Vector2(5000, 5000))
	await touch(far_b, false)
	check("but not off the screen", Rect2(Vector2.ZERO, t.pad.size).has_point(t.centre_of("B")))
	await touch(t.edit_choice(0).get_center())
	await frames()
	check("Done goes back", not t.editing)
	var saved := ConfigFile.new()
	saved.load(Settings.SETTINGS_DIR)
	check("the places are saved", saved.get_value("touch", "moved", {}).has("A"))
	t.start_editing()
	await touch(t.edit_choice(1).get_center())
	check("Reset puts them back", t.centre_of("A") == far_a and t.centre_of("B") == far_b)
	t.stop_editing()
	await frames()

	# The settings list itself, with a finger.
	Global.in_title_screen = true
	await set_options({"show": 0})
	var menu: Control = load("res://Scenes/Prefabs/UI/SettingsMenu.tscn").instantiate()
	add_child(menu)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	await frames()
	await menu.open()
	while menu.current_container.name != "Touch":
		menu.change_category(1)
	await frames()
	var list: Node = menu.current_container
	check("there is a Touch section with every option", list.options.size() == TouchSettings.OPTIONS.size() + 1)
	var row := MenuMouse.area_of(list.options[TouchSettings.OPTIONS.keys().find("swap")]).get_center()
	await finger(row, true)
	await finger(row + Vector2(0, -60))
	await finger(row + Vector2(0, -60), false)
	check("a finger doesn't scroll the settings", list.scroll_container.scroll_vertical == 0)
	var arrow := MenuMouse.area_of(list.options[TouchSettings.OPTIONS.keys().find("swap")].get_node("%RightArrow")).get_center()
	await finger(arrow, true)
	await finger(arrow, false)
	check("or change them", Settings.file.touch.swap == 0 and list.selected_index == -1)
	check("the D-pad is there, even with the buttons off", t.visible and t.shown_controls().has(t.DPAD) and t.shown_controls().has("A") and t.shown_controls().has(t.BACK))
	menu.change_category(1)
	await frames()
	check("also on the other pages", t.shown_controls() == [t.DPAD, "A", t.BACK])
	await touch(t.centre_of(t.DPAD) + Vector2(0, 20))
	await touch(Vector2.ZERO, false)
	check("and goes through them", menu.current_container.selected_index == 0)

	# Tapping there works again when the player turns it on.
	while menu.current_container.name != "Touch":
		menu.change_category(1)
	await set_options({"settings": 1})
	arrow = MenuMouse.area_of(list.options[TouchSettings.OPTIONS.keys().find("swap")].get_node("%RightArrow")).get_center()
	row = MenuMouse.area_of(list.scroll_container).get_center()
	await finger(row, true)
	await finger(row + Vector2(0, -60))
	await finger(row + Vector2(0, -60), false)
	check("tapping can be turned on: a finger scrolls", list.scroll_container.scroll_vertical > 0)
	list.scroll_container.scroll_vertical = 0
	await frames()
	var tapped := MenuMouse.area_of(list.options[1].get_node("%LeftArrow")).get_center()
	await finger(tapped, true)
	await finger(tapped, false)
	check("and changes options", Settings.file.touch.menus == 0)
	check("off is the default", Settings.defaults.touch.settings == 0)
	menu.queue_free()
	await frames()

	# Swiping through the characters, with the joystick chosen for playing.
	await set_options({"movement": 1})
	check("the screen without a menu waits for A", t.shown_controls() == ["A", t.BACK])
	var characters: Control = load("res://Scenes/Prefabs/UI/CharacterSelect.tscn").instantiate()
	add_child(characters)
	characters.set_anchors_preset(Control.PRESET_FULL_RECT)
	characters.open()
	await get_tree().create_timer(0.3).timeout
	check("choosing a character has a D-pad", t.shown_controls().has(t.DPAD) and t.shown_controls().has(t.BACK))
	var middle := MenuMouse.area_of(characters.get_node("%Selected")).get_center()
	var chosen := [false]
	characters.selected.connect(func(): chosen[0] = true)
	characters.selected_index = 0
	await finger(middle, true)
	await finger(middle + Vector2(-20, 3))
	await finger(middle + Vector2(-20, 3), false)
	check("a swipe to the left shows the next one", characters.selected_index == 1)
	await finger(middle, true)
	await finger(middle + Vector2(25, 0))
	await finger(middle + Vector2(50, 0))
	await finger(middle + Vector2(50, 0), false)
	check("and to the right the one before", characters.selected_index == 0)
	check("without choosing any", characters.active and not chosen[0])
	await finger(middle, true)
	check("a tap waits for the finger to lift there too", characters.active)
	await finger(middle, false)
	check("then chooses", chosen[0] and not characters.active)
	characters.queue_free()
	await frames()
	SaveManager.apply_save(SaveManager.load_save("SMB1"))
	var stars: Node = load("res://Scenes/Levels/AchievementMenu.tscn").instantiate()
	add_child(stars)
	await frames()
	check("the achievements only have a way back", t.shown_controls() == [t.BACK])
	var star_list := MenuMouse.scroller_of(stars)
	star_list.scroll_vertical = 0
	await frames()
	var star := MenuMouse.area_of(star_list).get_center()
	await finger(star, true)
	await finger(star + Vector2(0, -50))
	await finger(star + Vector2(0, -50), false)
	check("and scroll with a finger", star_list.scroll_vertical == 50)
	stars.queue_free()
	await frames()

	# iPhones: no Back gesture, and a notch.
	t.system_back = false
	Global.in_title_screen = true
	await set_options({"show": 0})
	check("iPhone: off still leaves a way back in menus", t.visible and t.shown_controls() == [t.BACK])
	Global.in_title_screen = false
	await frames()
	check("iPhone: and a way to pause in levels", t.visible and t.shown_controls() == ["pause"])
	Global.in_title_screen = true
	await set_options({"menus": 0})
	check("iPhone: hidden in menus also leaves a way back", t.visible and t.shown_controls() == [t.BACK])
	t.system_back = true
	await set_options()
	var pad_x: float = t.centre_of(t.DPAD).x
	t.insets = Vector2(30, 20)
	check("buttons stay clear of a notch", t.centre_of(t.DPAD).x == pad_x + 30 and t.centre_of("A").x == far_a.x - 20 and t.centre_of("pause").x < t.pad.size.x - 20)
	t.insets = Vector2.ZERO

	# Big buttons in menus.
	await set_options()
	check("menus always have a way back", t.shown_controls().has(t.BACK) and not t.shown_controls().has("pause"))
	t.hide_for_menu(true)
	check("also when every part can be tapped", t.visible and t.shown_controls() == [t.BACK])
	t.hide_for_menu(false)
	Global.in_title_screen = false
	check("but levels don't", not t.shown_controls().has(t.BACK))
	Global.in_title_screen = true
	t.set_menu(true, false)
	check("beside big buttons there is only a way back", t.shown_controls() == [t.BACK] and t.control_at(t.centre_of(t.BACK)) == t.BACK)
	await set_options({"side": 1})
	check("opposite the pause button", (t.centre_of(t.BACK).x > t.pad.size.x / 2) != (t.centre_of("pause").x > t.pad.size.x / 2))
	await set_options()
	t.set_menu(true, true)
	check("the first menu has no way back", t.shown_controls().is_empty())
	t.set_menu(false, false)
	await set_options()
	var pause: Control = load("res://Scenes/Prefabs/UI/BasePauseMenu.tscn").instantiate()
	add_child(pause)
	await frames()
	check("the pause menu has big buttons", pause.options[0].size.y >= 24 and pause.options[0].size.x >= 100)
	await set_options({"menu_side": 0})
	await frames()
	check("and goes back to normal", pause.options[0].size.y < 24 and not pause.options[0].has_theme_stylebox_override("normal"))
	pause.queue_free()
	await frames()

	await levels()
	await widths()

	Settings.file.touch.look = 2
	Settings.file.touch.moved = {"A": Vector2(1, 1)}
	Settings.reset()
	check("Reset settings includes touch", Settings.file.touch.look == 0 and Settings.file.touch.moved.is_empty() and Settings.defaults.touch.moved.is_empty())
	Global.current_level = null
	fake.free()
	SaveManager.delete_folder(home)
	print("FAILURES: ", failures)
	get_tree().quit(failures)
