class_name CustomLevelMenu
extends Node

static var current_level_file := ""

static var has_entered := false

var selected_lvl_idx := 0
const base64_charset := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
static var page_number_save := -1
static var last_played_container = null

static var saved_search_values := [-1, -1, -1]
static var level_id := ""

var multiplayer_menu := MultiplayerMenu.new()
## Which of the two pages about a level the players came from.
var multiplayer_from: Node = null
## The level is for the online room, which is on the title screen.
var choosing_for_room := false

func _input(event: InputEvent) -> void:
	if (event is InputEventKey) and not multiplayer_menu.visible:
		if get_viewport().gui_get_focus_owner() == null or ($CharacterSelect.visible or $LSSCharacterSelect.visible):
			if (%LevelList.visible):
				$BG/Border/Levels/VBoxContainer/LevelList/TopBit/Button.grab_focus()
			if (%LevelInfo.visible):
				%Play.grab_focus()
				if not %Play.visible:
					%Edit.grab_focus()
			if (%LSSBrowser.visible):
				%RefreshList.grab_focus()
			if (%LSSLevelInfo.visible):
				%Download.grab_focus()
				if not %Download.visible:
					%OnlinePlay.grab_focus()
			if (%AutosavesList.visible and not $AutosaveSettings.visible):
				$BG/Border/Levels/VBoxContainer/AutosavesList/OpenSettings/SelectableLabel.grab_focus()
			if $AutosaveSettings.visible:
				$AutosaveSettings/Panel/ScrollContainer/Options/Enable.grab_focus()
			
func _ready() -> void:
	has_entered = true
	LocalMultiplayer.stop()
	setup_multiplayer()
	add_child(LevelsTouch.new(self))
	AudioManager.stop_all_music()
	Global.get_node("GameHUD").hide()
	start_over()
	%LevelList.open(true)
	await get_tree().process_frame
	if last_played_container != null:
		%LSSBrowser.setup_page_numbers()
		%LSSBrowser.page_number = saved_search_values[0]
		%Page.selected_index = saved_search_values[0] - 1
		
		%LSSBrowser.filter = saved_search_values[1]
		%Sort.selected_index = saved_search_values[1]
		
		%LSSBrowser.order = saved_search_values[2]
		%Order.selected_index = %LSSBrowser.order
		
		%LSSLevelInfo.open(last_played_container)
		await get_tree().process_frame
		%LSSBrowser.grab_levels()
		%LevelList.close()
	$BGM.play()

## Forgets the game that was played before.
static func start_over() -> void:
	ResourceSetter.cache.clear()
	ResourceSetterNew.clear_cache()
	Global.clear_saved_values()
	Global.current_campaign = "SMB1"
	Global.world_num = 1
	Global.level_num = 1
	Global.reset_values()
	Global.level_theme_changed.emit()
	Global.second_quest = false
	
	LevelEditor.sub_areas = [null, null, null, null, null]
	LevelEditor.sub_level_id = 0
	LevelEditor.selected_tile_index = 0
	LevelEditor.last_camera_position = Vector2(-128, -88)
	
	Checkpoint.sublevel_id = 0

# --- Several players ---

func setup_multiplayer() -> void:
	multiplayer_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(multiplayer_menu)
	multiplayer_menu.closed.connect(multiplayer_closed)
	multiplayer_menu.ready_to_play.connect(play_together)
	multiplayer_menu.online_chosen.connect(choose_for_room)
	multiplayer_menu.wifi_chosen.connect(choose_for_room.bind(true))
	$CharacterSelect.selected.connect(start_level)
	$LSSCharacterSelect.selected.connect(start_level)
	$CharacterSelect.cancelled.connect(LocalMultiplayer.stop)
	$LSSCharacterSelect.cancelled.connect(LocalMultiplayer.stop)
	var button: Control = load(%Play.scene_file_path).instantiate()
	button.name = "Multiplayer"
	button.get_node("Label").text = "MENU_MULTIPLAYER"
	button.get_node("Icon").texture = preload("res://Assets/Sprites/UI/Multiplayer.png")
	put_beside(button, %Play, %Edit)
	# One more button than there used to be, whose name is long in some languages.
	button.get_parent().add_theme_constant_override("separation", 0)
	button.get_node("Button").pressed.connect(open_multiplayer.bind(%LevelInfo))
	var second: Button = %OnlinePlay.duplicate(0)
	second.unique_name_in_owner = false
	second.name = "Multiplayer"
	# There is no space for a third word.
	second.text = ""
	second.icon = preload("res://Assets/Sprites/UI/Multiplayer.png")
	second.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	second.size_flags_horizontal = Control.SIZE_FILL
	second.tooltip_text = "MENU_MULTIPLAYER"
	put_beside(second, %OnlinePlay, %ViewOnLSS)
	second.mouse_entered.connect(second.grab_focus)
	second.mouse_exited.connect(second.release_focus)
	second.pressed.connect(open_multiplayer.bind(%LSSLevelInfo))

## Comes and goes with the button for playing alone.
func put_beside(button: Control, play: Control, next: Control) -> void:
	play.add_sibling(button)
	button.visible = play.visible
	play.visibility_changed.connect(func(): button.visible = play.visible)
	play.focus_neighbor_right = play.get_path_to(button)
	button.focus_neighbor_left = button.get_path_to(play)
	button.focus_neighbor_right = button.get_path_to(next)
	next.focus_neighbor_left = next.get_path_to(play)

func open_multiplayer(from: Node) -> void:
	if multiplayer_menu.visible:
		return
	multiplayer_from = from
	from.set_process(false)
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	if OnlinePlay.in_room():
		choose_for_room()
	elif LocalMultiplayer.last_game.is_empty():
		multiplayer_menu.open()
	else:
		multiplayer_menu.open_again()

func multiplayer_closed() -> void:
	# The press that closed the menu shouldn't also leave the level.
	await get_tree().process_frame
	if multiplayer_from == %LevelInfo:
		%LevelInfo.reopen()
	else:
		%LSSLevelInfo.reset_process()
		%OnlinePlay.grab_focus()

## Both pages load their level and then ask for the characters.
func play_together() -> void:
	if multiplayer_from == %LevelInfo:
		%LevelInfo.level_selected()
	else:
		%LSSLevelInfo.play_level()

func choose_for_room(over_wifi := false) -> void:
	choosing_for_room = true
	TitleScreen.room_over_wifi = over_wifi
	play_together()

## The level is loaded. Goes to the room with it, if that's what it is for.
func went_to_room() -> bool:
	if choosing_for_room:
		if not OnlinePlay.in_room() or OnlinePlay.may_pick():
			OnlinePlay.chosen_level = OnlinePlay.packed_level(LevelEditor.level_file)
		TitleScreen.open_room = true
		Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")
	return choosing_for_room

## Plays a level that came from the room.
static func play_shared(level: Dictionary) -> void:
	Settings.file.visuals.resource_packs.erase(Global.custom_pack)
	Global.custom_pack = ""
	Global.current_custom_campaign = ""
	start_over()
	LevelEditor.level_file = level.file
	LevelEditor.level_name = str(level.file.Info.get("Name", ""))
	LevelEditor.level_author = str(level.file.Info.get("Author", ""))
	go_to_level()

static func go_to_level() -> void:
	Global.current_game_mode = Global.GameMode.CUSTOM_LEVEL
	LevelEditor.load_play = true
	LevelTransition.level_to_transition_to = "res://Scenes/Levels/LevelEditor.tscn"
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

## Someone got to the end of a level.
static func finish_level() -> void:
	if not LocalMultiplayer.finish_turn():
		leave_level()

## Back to where the level was picked. In an online room, that's where the others are.
static func leave_level() -> void:
	Global.transition_to_scene("res://Scenes/Levels/%s.tscn" % ("TitleScreen" if OnlinePlay.in_room() else "CustomLevelMenu"))

func _process(delta: float) -> void:
	if ($CharacterSelect.visible):
		$CharacterSelect.grab_focus()
	if ($LSSCharacterSelect.visible):
		$LSSCharacterSelect.grab_focus()

func clear_saved_stuff() -> void:
	last_played_container = null
	%LSSLevelInfo.saved_stuff.clear()
	saved_search_values = [-1, -1, -1]
	%LSSBrowser.number_of_pages = -1

func _exit_tree() -> void:
	Global.get_node("GameHUD").show()

func new_level() -> void:
	LevelEditor.load_play = false
	LevelEditor.level_name = LevelEditor.set_stack_level_name("UNNAMED LEVEL")
	LevelEditor.level_author = "PLAYER"
	LevelEditor.level_desc = ""
	LevelEditor.difficulty = 0
	LevelEditor.level_file = LevelEditor.BLANK_FILE.duplicate(true)
	
	Global.current_game_mode = Global.GameMode.LEVEL_EDITOR
	Global.transition_to_scene("res://Scenes/Levels/LevelEditor.tscn")

func back_to_title_screen() -> void:
	clear_saved_stuff()
	Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")

func edit_level() -> void:
	clear_saved_stuff()
	LevelEditor.load_play = false
	LevelEditor.current_layer = 0
	
	Global.current_game_mode = Global.GameMode.LEVEL_EDITOR
	Global.transition_to_scene("res://Scenes/Levels/LevelEditor.tscn")
	
	NewLevelBuilder.load_level(LevelEditor.level_file)

func play_level() -> void:
	if not went_to_room():
		$CharacterSelect.open()

func online_play() -> void:
	lss_level_played()
	if not went_to_room():
		$LSSCharacterSelect.open()

func start_level() -> void:
	if Global.transitioning_scene:
		return
	# In a room, the others come along.
	if OnlinePlay.in_room() and OnlinePlay.may_pick():
		OnlinePlay.chosen_level = OnlinePlay.packed_level(LevelEditor.level_file)
		OnlinePlay.pick_level(OnlinePlay.chosen_level)
	go_to_level()

func lss_level_played() -> void:
	last_played_container = %LSSLevelInfo.container_to_play.duplicate()
	level_id = %LSSLevelInfo.container_to_play.level_id
	page_number_save = %LSSBrowser.page_number
	saved_search_values[0] = %LSSBrowser.page_number
	saved_search_values[1] = %LSSBrowser.filter
	saved_search_values[2] = %LSSBrowser.order

func delete_level() -> void:
	DirAccess.remove_absolute(current_level_file)
	if %AutosaveTime.visible:
		go_back_to_autosaves()
		%AutosavesList.refresh()
	else:
		go_back_to_list()
		%LevelList.refresh()
		if %LevelList.containers.is_empty() == false:
			%LevelList.containers[0].grab_focus()
		else:
			$BG/Border/Levels/VBoxContainer/LevelList/TopBit/Button.grab_focus()

func go_back_to_list() -> void:
	$BG/Border/Levels/VBoxContainer/LevelList.show()
	%LevelInfo.hide()

func go_back_to_autosaves() -> void:
	%LevelInfo.close()
	%AutosavesList.open()

func open_lss_browser() -> void:
	$BG/Border/Levels/VBoxContainer/LevelList.hide()
	%LSSBrowser.open()

func show_lss_level_info(container: OnlineLevelContainer) -> void:
	for i in ["level_name", "level_author", "level_theme", "level_id", "thumbnail_url"]:
		%SelectedOnlineLevel.set(i, container.get(i))
	%SelectedOnlineLevel.setup_visuals()
	LevelEditor.level_name = container.level_name
	LevelEditor.level_author = container.level_author
	%LSSDescription.text = "Fetching Description..."
	$BG/Border/Levels/VBoxContainer/LSSBrowser.hide()
	%LSSLevelInfo.show()
	await get_tree().physics_frame
	%Download.grab_focus()
