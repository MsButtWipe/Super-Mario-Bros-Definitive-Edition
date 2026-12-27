extends Control

var selected_index := 0

@export var options: Array[Label]
@onready var cursor: TextureRect = $Control/Cursor

var active := false

@export var can_exit := true
@export var is_pause := true
## Whether the character and the modifiers can be changed here. Not in races, where the run depends on them.
@export var has_extras := false

const PlayersMenu := preload("res://Scripts/UI/PlayersMenu.gd")
const CHARACTER_SELECT := preload("res://Scenes/Prefabs/UI/CharacterSelect.tscn")

## The rows that aren't part of the scene, and what each one does.
var extras: Dictionary[Label, Callable] = {}
var players_row: Label = null
var modifiers_row: Label = null
var restart_row: Label = null
var character_select: Control = null
var modifiers_menu: ModifiersMenu = null
var players_menu: FormMenu = null
var big_buttons: TouchMenuLayout = null

signal option_1_selected
signal option_2_selected
signal option_3_selected
signal option_4_selected

signal closed

func _ready() -> void:
	if has_extras:
		restart_row = options[1]
		add_to_group("StoryPauses")
		add_extra("PAUSE_CHARACTER", open_character_select)
		players_row = add_extra("PAUSE_PLAYERS", open_players)
		modifiers_row = add_extra("PAUSE_MODIFIERS", open_modifiers)
	big_buttons = TouchMenuLayout.add_to_pause(self)

## Puts a row above the last one, which leaves the level.
func add_extra(text: String, action: Callable) -> Label:
	var row: Label = options[0].duplicate()
	row.text = text
	options.back().add_sibling(row)
	row.get_parent().move_child(row, options.back().get_index())
	options.insert(options.size() - 1, row)
	extras[row] = action
	return row

## The modifiers only have a row once the game's levels are all done.
func update_extras() -> void:
	var can_restart: bool = Global.current_game_mode != Global.GameMode.BATTLE
	if restart_row != null and can_restart != options.has(restart_row):
		restart_row.visible = can_restart
		options.erase(restart_row)
		if can_restart:
			options.insert(1, restart_row)
		if big_buttons != null:
			big_buttons.start_over()
	if modifiers_row == null:
		return
	modifiers_row.text = tr("PAUSE_MODIFIERS") + (" (%d)" % Modifiers.count_on() if Modifiers.count_on() > 0 else "")
	show_extra(modifiers_row, Modifiers.can_use(), options.size() - 1)
	show_extra(players_row, LocalMultiplayer.can_change_players(), options.find(players_row.get_parent().get_child(players_row.get_index() - 1)) + 1)

func show_extra(row: Label, shown: bool, place: int) -> void:
	if shown == row.visible and shown == options.has(row):
		return
	row.visible = shown
	options.erase(row)
	if shown:
		options.insert(mini(place, options.size() - 1), row)
	if big_buttons != null:
		big_buttons.start_over()

func _process(_delta: float) -> void:
	if active:
		handle_inputs()
	cursor.global_position.y = options[selected_index].global_position.y + roundf(options[selected_index].size.y / 2) - 4
	cursor.global_position.x = options[selected_index].global_position.x - 10

func handle_inputs() -> void:
	if Global.multibind_action_just_pressed("ui_down"):
		selected_index += 1
		if Settings.file.audio.extra_sfx == 1:
			AudioManager.play_global_sfx("menu_move")
	if Global.multibind_action_just_pressed("ui_up"):
		selected_index -= 1
		if Settings.file.audio.extra_sfx == 1:
			AudioManager.play_global_sfx("menu_move")
	selected_index = clamp(selected_index, 0, options.size() - 1)
	if Global.multibind_action_just_pressed("ui_accept"):
		option_selected()
	elif (Global.multibind_action_just_pressed("pause") or Global.multibind_action_just_pressed("ui_back")) and can_exit:
		close()

func option_selected() -> void:
	var row := options[selected_index]
	if extras.has(row):
		extras[row].call()
		return
	var own := options.filter(func(option: Label): return not extras.has(option))
	# The rows after the hidden one keep their numbers.
	var number := own.find(row) + 1 + int(restart_row != null and not options.has(restart_row) and row != options[0])
	emit_signal("option_" + str(number) + "_selected")

func open_settings() -> void:
	active = false
	$SettingsMenu.open()
	await $SettingsMenu.closed
	active = true

func open_character_select() -> void:
	if character_select == null:
		character_select = CHARACTER_SELECT.instantiate()
		character_select.process_mode = Node.PROCESS_MODE_ALWAYS
		character_select.hide()
		add_child(character_select)
	active = false
	var before: Array = Array(Global.player_characters).map(func(index): return int(index))
	character_select.open()
	await character_select.visibility_changed
	for player in get_tree().get_nodes_in_group("Players"):
		if player is Player and int(Global.player_characters[player.player_id]) != before[player.player_id]:
			player.change_character()
	# The press that chose the character shouldn't also press something here.
	await get_tree().process_frame
	active = true

func open_players() -> void:
	if players_menu == null:
		players_menu = PlayersMenu.new()
		players_menu.process_mode = Node.PROCESS_MODE_ALWAYS
		players_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(players_menu)
	active = false
	players_menu.open()
	await players_menu.closed
	await get_tree().process_frame
	active = true

func open_modifiers() -> void:
	if modifiers_menu == null:
		modifiers_menu = ModifiersMenu.new()
		modifiers_menu.process_mode = Node.PROCESS_MODE_ALWAYS
		modifiers_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(modifiers_menu)
	active = false
	modifiers_menu.open()
	await modifiers_menu.closed
	update_extras()
	await get_tree().process_frame
	active = true

func open() -> void:
	update_extras()
	if is_pause:
		Global.game_paused = true
		AudioManager.play_global_sfx("pause")
		get_tree().paused = true
	show()
	await get_tree().create_timer(0.1).timeout
	active = true

func close() -> void:
	active = false
	selected_index = 0
	hide()
	closed.emit()
	Global.game_paused = false
	get_tree().paused = false
