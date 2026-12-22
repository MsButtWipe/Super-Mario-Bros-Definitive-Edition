class_name OnlineChat
extends CanvasLayer
## The last few chat messages in the corner of a level, and the box for typing one.

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const SHOWN_FOR := 8.0
const MOST_LINES := 5

var lines := VBoxContainer.new()
var typing := OnlineChatBox.new()

func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	lines.alignment = BoxContainer.ALIGNMENT_BEGIN
	lines.offset_top = 44
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 1)
	add_child(lines)
	typing.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(typing)

func _process(_delta: float) -> void:
	lines.visible = OnlinePlay.in_level()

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
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	typing.open()
