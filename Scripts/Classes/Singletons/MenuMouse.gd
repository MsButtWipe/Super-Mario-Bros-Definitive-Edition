extends Node
## Mouse and finger control for the menus. Pointing at an entry selects it and clicking presses it,
## by sending the same actions as a keyboard or controller, so each menu keeps its own rules.
## Right click goes back and the wheel moves through a menu.

## Menus whose entries are laid out so that pointing can select them, by script name.
const LISTS := ["TitleScreenOptions", "StoryPause", "SaveSlotSelect", "SpeedrunTypeSelect", "GhostSelect",
	"QuestSelect", "SaveDeletionWarning", "MarathonSelect", "BooSelect", "BooRaceMenu", "WorldSelect",
	"LevelSelect", "CustomWorldSelect", "CustomLevelSelect", "SettingsCategory"]
## Menus that show one choice in the middle and its neighbours at the sides.
const CAROUSELS := ["CampaignSelect", "CharacterSelect"]
## Screens where a click anywhere continues.
const CLICK_THROUGH := ["Credits", "Disclaimer"]
## Menus that take clicks on their entries themselves.
const PANELS := ["AccountMenu", "MultiplayerMenu", "GameBananaMenu", "OnlineMenu", "OnlineChatBox", "UpdateMenu", "ImportMenu", "ModifiersMenu", "BattleMenu", "RaceMenu", "PlayersMenu", "PortalMenu"]
const OTHERS := ["SettingsMenu", "AchievementMenu"]
const SIDEWAYS := ["CampaignSelect", "CharacterSelect", "SaveDeletionWarning", "MarathonSelect", "BooSelect",
	"QuestSelect", "WorldSelect", "LevelSelect", "CustomWorldSelect", "CustomLevelSelect"]

var menus: Dictionary[Node, String] = {}
var dragged_slider: Control = null
## The long list a finger went down on. It scrolls when the finger moves, and is only tapped when it didn't.
var touched_list: Node = null
var touch_start := Vector2.ZERO
var scroll_start := 0
var kinds := {}
var list_moved := false

const TAP_DISTANCE := 6.0
## How far a finger goes to move a carousel by one, and the least that counts as a swipe.
const SWIPE_STEP := 48.0
const SWIPE_DISTANCE := 14.0
## Rows of worlds and levels, which go on past the edge.
const ROWS := ["WorldSelect", "LevelSelect", "CustomWorldSelect", "CustomLevelSelect"]
var touched_carousel: Node = null
var swipe_from := 0.0
var swiped := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(node_added)
	# The pause menus are part of the game's own screen, which was there first.
	for node in get_tree().root.find_children("*", "", true, false):
		node_added(node)
	get_tree().node_removed.connect(func(node: Node): menus.erase(node))

func node_added(node: Node) -> void:
	var script: Script = node.get_script()
	if script == null:
		return
	# A level can have thousands of nodes, but only a few different scripts.
	if not kinds.has(script):
		kinds[script] = kind_of(script)
	var kind: String = kinds[script]
	# The settings menu's input map helper has a script with the same name.
	if kind != "" and (kind != "SettingsMenu" or node is Control):
		menus[node] = kind

## Which menu a script belongs to, or nothing.
func kind_of(script: Script) -> String:
	# Small scripts inside a scene go by that scene's name, which can be the same as a menu's.
	if "::" in script.resource_path:
		return ""
	var kind := script.resource_path.get_file().get_basename()
	return kind if kind in LISTS or kind in CAROUSELS or kind in CLICK_THROUGH or kind in PANELS or kind in OTHERS else ""

func _input(event: InputEvent) -> void:
	# Touching the screen always works, whatever the mouse is set to.
	var options: Dictionary = Settings.file.mouse
	var is_touch := event.device == InputEvent.DEVICE_ID_EMULATION
	if TouchControls.editing or OnlinePlay.chat.typing.busy:
		return
	if options.menus == 0 and not is_touch:
		return
	# On a touch screen, only the D-pad and its buttons go through the settings, unless the player wants otherwise.
	if is_touch and TouchControls.enabled and only_dpad():
		return
	if is_touch and (use_finger_on_carousel(event) or use_finger_on_list(event)):
		return
	if event is InputEventMouseMotion:
		for menu in open_menus(["SettingsMenu"]):
			menu.pointed_at_header = is_under(menu.get_node("%Category").get_parent(), event.position)
		if dragged_slider != null:
			set_slider(dragged_slider, event.position)
		elif options.hover == 1 or is_touch:
			point_at(event.position)
	elif event is InputEventMouseButton:
		if not event.pressed:
			dragged_slider = null
			return
		if TouchControls.visible and TouchControls.control_under(event.position) != "":
			return
		var wheel: int = [0, 1, -1][options.wheel]
		match event.button_index:
			MOUSE_BUTTON_LEFT: click(event.position)
			MOUSE_BUTTON_RIGHT:
				if options.right_click == 1:
					go_back()
			MOUSE_BUTTON_WHEEL_UP: scroll(-wheel)
			MOUSE_BUTTON_WHEEL_DOWN: scroll(wheel)

## A swipe goes through the games and characters like through pages, a tap works as a click.
func use_finger_on_carousel(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		touched_carousel = null
		if TouchControls.visible and TouchControls.control_under(event.position) != "":
			return false
		if not open_menus(PANELS + LISTS.filter(func(kind: String): return not kind in ROWS)).is_empty():
			return false
		for menu in open_menus(CAROUSELS + ROWS):
			touched_carousel = menu
			touch_start = event.position
			swipe_from = event.position.x
			swiped = false
	if touched_carousel == null:
		return false
	if not is_instance_valid(touched_carousel) or not is_open(touched_carousel):
		touched_carousel = null
		return false
	var distance: float = event.position.x - swipe_from
	if event is InputEventMouseMotion:
		if absf(distance) >= SWIPE_STEP:
			swipe_from += SWIPE_STEP * signf(distance)
			swiped = true
			send_sideways(distance > 0)
	elif event is InputEventMouseButton and not event.pressed:
		touched_carousel = null
		if not swiped:
			if absf(distance) >= SWIPE_DISTANCE:
				send_sideways(distance > 0)
			elif event.position.distance_to(touch_start) < SWIPE_DISTANCE:
				click(touch_start)
	return true

## The scrolling part of a long list.
func scroller_of(menu: Node) -> ScrollContainer:
	if menus[menu] == "AchievementMenu":
		return menu.get_node("BG/Border/MarginContainer/VBoxContainer/ScrollContainer")
	return menu.scroll_container

func use_finger_on_list(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		touched_list = null
		if TouchControls.visible and TouchControls.control_under(event.position) != "":
			return false
		for menu in open_menus(["SettingsCategory", "AchievementMenu"]):
			if scroller_of(menu) != null and is_under(scroller_of(menu), event.position):
				touched_list = menu
				touch_start = event.position
				scroll_start = scroller_of(menu).scroll_vertical
				list_moved = false
	if not is_instance_valid(touched_list):
		return false
	if event is InputEventMouseMotion:
		var distance: float = event.position.y - touch_start.y
		if not list_moved and absf(distance) > TAP_DISTANCE:
			list_moved = true
			# With nothing selected, the list always goes back to the top.
			if menus[touched_list] == "SettingsCategory" and touched_list.selected_index < 0:
				select(touched_list, maxi(0, item_at(touched_list, touch_start)))
		if list_moved:
			scroller_of(touched_list).scroll_vertical = scroll_start - roundi(distance)
	elif event is InputEventMouseButton and not event.pressed:
		var list := touched_list
		touched_list = null
		if not list_moved and menus[list] == "AchievementMenu":
			for entry: Control in scroller_of(list).get_child(0).get_children():
				if is_under(entry, touch_start):
					entry.grab_focus()
		elif not list_moved:
			click(touch_start)
	return true

func send(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		event.strength = float(pressed)
		Input.parse_input_event(event)

func is_open(menu: Node) -> bool:
	if SelectableInputOption.rebinding_input or not menu.is_inside_tree():
		return false
	if menu is CanvasItem and not menu.is_visible_in_tree():
		return false
	if menus[menu] == "SettingsCategory" and not menu.can_input:
		return false
	return menu.get("active") != false

func open_menus(kinds: Array) -> Array[Node]:
	var found: Array[Node] = []
	for menu in menus:
		if menus[menu] in kinds and is_open(menu):
			found.append(menu)
	return found

func in_settings() -> bool:
	return menus.keys().any(func(menu: Node):
		return menus[menu] == "SettingsMenu" and menu.is_inside_tree() and menu.is_visible_in_tree() and menu.active)

## Whether the settings are open and fingers only work on the buttons.
func only_dpad() -> bool:
	return Settings.file.touch.settings == 0 and in_settings()

## Whether a menu is open that is long to go through by tapping.
func needs_dpad() -> bool:
	for menu in menus:
		if menus[menu] in CAROUSELS + ["SettingsMenu"] and is_open(menu):
			return true
	return in_levels() and get_tree().current_scene.get_node("AutosaveSettings").visible

## The lists of levels, which a finger can scroll.
func in_levels() -> bool:
	return get_tree().current_scene is CustomLevelMenu

## Whether a menu is on the screen, where every entry can be tapped.
func has_menu() -> bool:
	if in_levels():
		return true
	return menus.keys().any(func(menu: Node):
		return menus[menu] != "OnlineChatBox" and menu.is_inside_tree() and (not menu is CanvasItem or menu.is_visible_in_tree()))

# --- Finding what is under the mouse ---

func area_of(item: CanvasItem) -> Rect2:
	if item is Control:
		return item.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, item.size)
	return Rect2(item.get_global_transform_with_canvas().origin - Vector2(12, 24), Vector2(24, 32))

func is_under(item: CanvasItem, point: Vector2) -> bool:
	if not is_instance_valid(item) or not item.is_visible_in_tree() or not area_of(item).has_point(point):
		return false
	# Entries scrolled out of view can't be pointed at.
	var parent := item.get_parent()
	while parent is Control:
		if parent is ScrollContainer and not area_of(parent).has_point(point):
			return false
		parent = parent.get_parent()
	return true

func items_of(menu: Node) -> Array:
	match menus[menu]:
		"TitleScreenOptions", "StoryPause", "SettingsCategory": return menu.options
		"SaveSlotSelect": return menu.rows
		"SpeedrunTypeSelect": return [menu.get_node("Panel/VBoxContainer/Warpless"), menu.get_node("Panel/VBoxContainer/Any")]
		"GhostSelect": return [menu.get_node("%NoGhost"), menu.get_node("%Ghost")]
		"QuestSelect": return [menu.get_node("%FirstQuest"), menu.get_node("%SecondQuest")]
		"SaveDeletionWarning": return menu.choices
		"MarathonSelect": return menu.get_node("PanelContainer/VBoxContainer/HBoxContainer").get_children()
		"BooSelect": return menu.boos
		"BooRaceMenu": return menu.get_node("%LevelLabels").get_children()
	return menu.get_node("%SlotContainer").get_children()

func item_at(menu: Node, point: Vector2) -> int:
	var items := items_of(menu)
	var found := -1
	var nearest := INF
	for i in items.size():
		if is_under(items[i], point):
			# Entries that sit close together overlap, so the one with the nearest middle counts.
			var distance := (area_of(items[i]).get_center() - point).abs()
			if distance.y + distance.x / 1000 < nearest:
				nearest = distance.y + distance.x / 1000
				found = i
		elif found < 0 and menus[menu] == "SaveSlotSelect" and i < menu.details.size() and is_under(menu.details[i], point):
			return i
	return found

# --- Selecting ---

func point_at(point: Vector2) -> void:
	for menu in open_menus(LISTS):
		var index := item_at(menu, point)
		if index >= 0:
			select(menu, index)

func select(menu: Node, index: int) -> void:
	var item: Control = items_of(menu)[index]
	match menus[menu]:
		"BooRaceMenu", "WorldSelect", "LevelSelect", "CustomWorldSelect", "CustomLevelSelect", "QuestSelect":
			# These follow the focus.
			if not item.has_focus():
				item.grab_focus()
		"MarathonSelect":
			menu.selected = index
		"BooSelect":
			if menu.selected_boo != index:
				menu.selected_boo = index
				menu.boo_changed.emit()
		_:
			if menu.selected_index == index:
				return
			menu.selected_index = index
			if menus[menu] == "SaveSlotSelect":
				menu.confirming = false
				menu.refresh()
			elif menus[menu] == "SettingsCategory":
				item.grab_focus()
			if Settings.file.audio.extra_sfx == 1:
				AudioManager.play_global_sfx("menu_move")

# --- Clicking ---

func click(point: Vector2) -> void:
	if not open_menus(PANELS).is_empty():
		return
	for menu in open_menus(LISTS):
		var index := item_at(menu, point)
		if index >= 0:
			select(menu, index)
			if menus[menu] == "SettingsCategory":
				click_setting(menu.options[index], point)
			else:
				send("ui_accept")
			return
	for menu in open_menus(["SettingsMenu"]):
		if menu.get_node("CanvasLayer").visible:
			send("ui_accept")
			return
		var header: Control = menu.get_node("%Category").get_parent()
		if is_under(header, point):
			menu.current_container.selected_index = -1
			menu.category_select_active = true
			send_sideways(point.x < area_of(menu.get_node("%Category")).get_center().x)
			return
	for menu in open_menus(CAROUSELS):
		click_carousel(menu, point)
		return
	if not open_menus(CLICK_THROUGH).is_empty():
		send("ui_accept")

func send_sideways(left: bool) -> void:
	send("ui_left" if left else "ui_right")

func click_carousel(menu: Node, point: Vector2) -> void:
	var is_campaign: bool = menus[menu] == "CampaignSelect"
	var panel: Control = menu.get_node("PanelContainer" if is_campaign else "Panel")
	if not is_under(panel, point):
		return
	var middle := area_of(menu.get_node("%Middle" if is_campaign else "%Selected"))
	if point.x < middle.position.x or point.x > middle.end.x:
		send_sideways(point.x < middle.position.x)
	else:
		send("ui_accept")

func click_setting(option: Control, point: Vector2) -> void:
	if option is ResourcePackContainer:
		send("ui_right" if is_under(option.get_node("Edit/EditLabel"), point) else "ui_accept")
	elif option is SelectableInputOption:
		option.current_binding_idx = int(point.x > area_of(option.get_node("Value")).get_center().x)
		send("ui_accept")
	elif option.has_signal("button_pressed"):
		send("ui_accept")
	elif option.has_node("SFX"):
		dragged_slider = option
		set_slider(option, point)
	elif option.has_node("%LeftArrow"):
		var left := area_of(option.get_node("%LeftArrow"))
		var right := area_of(option.get_node("%RightArrow"))
		if option.has_signal("deleted") and point.x > left.end.x and point.x < right.position.x:
			send("ui_accept")
		elif point.x >= left.position.x:
			send_sideways(point.x < left.end.x + 2)

func set_slider(option: Control, point: Vector2) -> void:
	# The value is drawn as 15 characters: an arrow, an end, eleven steps, an end and an arrow.
	var bar := area_of(option.get_node("Value"))
	if point.x < bar.position.x and dragged_slider != option:
		return
	var step := clampi(int((point.x - bar.position.x) / (bar.size.x / 15)) - 2, 0, 10)
	if step != option.selected_index:
		option.selected_index = step
		option.sfx.play()
		option.value_changed.emit(step)

# --- Going back and scrolling ---

func go_back() -> void:
	for menu in open_menus(LISTS + CAROUSELS + OTHERS):
		# Going back from the first title menu quits the game, which a stray right click shouldn't do.
		if not (menu is TitleScreenOptions and menu.name == "Options1"):
			send("ui_back")
			return

func scroll(direction: int) -> void:
	if direction == 0:
		return
	for menu in open_menus(["GameBananaMenu"]):
		menu.scroll(direction)
	if not open_menus(PANELS).is_empty():
		return
	for menu in open_menus(LISTS + CAROUSELS + ["AchievementMenu"]):
		if menus[menu] in SIDEWAYS:
			send_sideways(direction < 0)
		else:
			send("ui_up" if direction < 0 else "ui_down")
		return
