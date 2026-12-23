class_name OnlineChat
extends CanvasLayer
## The last few chat messages in a corner of the screen, the box for typing one, and a button for the mouse.

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const SHOWN_FOR := 8.0
const MOST_LINES := 5
## Fewer fit below the menus.
const MOST_IN_MENUS := 3
## Longer ones go over the whole width, in more lines.
const SHORT := 28
const BUTTON_SIZE := Vector2(16, 14)
## How long the button stays after the mouse was used.
const BUTTON_TIME := 3.0

var lines := VBoxContainer.new()
var typing := OnlineChatBox.new()
var button := Control.new()

func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 1)
	add_child(lines)
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	button.offset_left = -BUTTON_SIZE.x - 4
	button.offset_top = -BUTTON_SIZE.y - 4
	button.offset_right = -4
	button.offset_bottom = -4
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.draw.connect(draw_button)
	button.hide()
	add_child(button)
	typing.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(typing)

func _process(_delta: float) -> void:
	# Below the score in a level, and at the bottom behind menus, where the title is out of the way.
	var playing := OnlinePlay.in_level() and not get_tree().paused
	lines.alignment = BoxContainer.ALIGNMENT_BEGIN if playing else BoxContainer.ALIGNMENT_END
	lines.offset_top = 44 if playing else 6
	for i in lines.get_child_count():
		lines.get_child(i).visible = playing or i >= lines.get_child_count() - MOST_IN_MENUS
	button.visible = OnlinePlay.can_chat() and not TouchControls.visible and MousePlay.idle < BUTTON_TIME \
		and Settings.file.mouse.menus == 1 and Global.current_game_mode != Global.GameMode.LEVEL_EDITOR

func has_button_at(point: Vector2) -> bool:
	return button.visible and button.get_global_rect().has_point(point)

func draw_button() -> void:
	button.draw_rect(Rect2(Vector2.ZERO, BUTTON_SIZE), Color(0, 0, 0, 0.7))
	button.draw_rect(Rect2(Vector2.ZERO, BUTTON_SIZE), Color.WHITE, false, 1)
	button.draw_rect(Rect2(3, 3, 10, 6), Color.WHITE)
	button.draw_colored_polygon([Vector2(5, 9), Vector2(9, 9), Vector2(5, 12)], Color.WHITE)

func clear() -> void:
	for line in lines.get_children():
		line.queue_free()

func add_notice(text: String) -> void:
	add_line(text, Color("ffe27a"))

func add_message(player: String, text: String, colour: Color) -> void:
	add_line("%s: %s" % [player, text], colour)
	AudioManager.play_global_sfx("menu_move")

func add_line(text: String, colour: Color) -> void:
	var line := Label.new()
	line.add_theme_font_override("font", FONT)
	line.add_theme_color_override("font_shadow_color", Color.BLACK)
	line.text = text.to_upper()
	line.modulate = colour
	if text.length() > SHORT:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var behind := StyleBoxFlat.new()
	behind.bg_color = Color(0, 0, 0, 0.6)
	behind.content_margin_left = 2
	behind.content_margin_right = 2
	line.add_theme_stylebox_override("normal", behind)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(line)
	while lines.get_child_count() > MOST_LINES:
		var oldest := lines.get_child(0)
		lines.remove_child(oldest)
		oldest.queue_free()
	var fade := line.create_tween()
	fade.tween_interval(SHOWN_FOR)
	fade.tween_property(line, "modulate:a", 0.0, 0.5)
	fade.tween_callback(line.queue_free)

func start_typing() -> void:
	if OnlinePlay.can_chat():
		typing.open()
