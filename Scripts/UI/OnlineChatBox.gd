class_name OnlineChatBox
extends FormMenu
## Types one chat message. This player's own game waits meanwhile.

func open() -> void:
	values.clear()
	get_tree().paused = true
	Global.game_paused = true
	super()
	start_editing("text")

func close() -> void:
	if not visible:
		return
	super()
	# The button that closed the box shouldn't also make the player jump.
	await get_tree().create_timer(0.1).timeout
	if not visible:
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
