class_name OnlineChatBox
extends FormMenu
## Types one chat message, from anywhere. This player's own game waits meanwhile, and so does any menu underneath.

## True from opening the box until the press that closed it is over. Other menus don't listen meanwhile.
var busy := false
## The box itself is looking at the buttons right now.
var listening := false
## This box paused the game, so it also has to go on again.
var holding := false
var focused: Control = null

func open() -> void:
	busy = true
	values.clear()
	# Otherwise a controller would also move through the menu underneath.
	focused = get_tree().root.gui_get_focus_owner()
	get_tree().root.gui_release_focus()
	super()
	start_editing("text")
	hold_game()

## A level can also start while the box is open.
func hold_game() -> void:
	var tree := get_tree()
	if tree.paused or Global.transitioning_scene or not Global.can_pause or not is_instance_valid(Global.current_level) \
			or Global.in_title_screen or Global.current_game_mode == Global.GameMode.LEVEL_EDITOR:
		return
	holding = true
	tree.paused = true
	Global.game_paused = true

func _process(delta: float) -> void:
	if not visible:
		return
	hold_game()
	listening = true
	super(delta)
	listening = false

func close() -> void:
	if not visible:
		return
	super()
	TouchControls.hide_for_menu(not MenuMouse.open_menus(MenuMouse.PANELS).is_empty())
	# The button that closed the box shouldn't also make the player jump, or choose something.
	await get_tree().create_timer(0.1).timeout
	busy = false
	if is_instance_valid(focused) and focused.is_visible_in_tree():
		focused.grab_focus()
	focused = null
	if holding:
		holding = false
		Global.game_paused = false
		get_tree().paused = false

func home_page() -> String:
	return "chat"

func build_page() -> void:
	title.text = tr("MENU_ONLINE_CHAT")
	add_field("text", "MENU_ONLINE_SAY")

func length_of(_field: String) -> int:
	return 100

func finish_editing() -> void:
	OnlinePlay.say(values.get("text", ""))
	close()

func leave_field() -> void:
	close()

func escape_field() -> void:
	close()
