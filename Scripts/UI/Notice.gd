class_name Notice
extends CanvasLayer
## A short message that comes down from the top of the screen and leaves by itself, also while the game is paused.
## Several messages wait for each other.

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const PANEL := preload("res://Resources/UI/Panel.tres")
const WIDTH := 220.0
const STAYS := 4.0

static var waiting: Array[String] = []
static var current: Notice = null

var label := Label.new()

static func show_text(text: String) -> void:
	waiting.append(text)
	if not is_instance_valid(current):
		current = Notice.new()
		Global.add_child.call_deferred(current)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 127
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PANEL)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -WIDTH / 2
	panel.offset_right = WIDTH / 2
	add_child(panel)
	label.add_theme_font_override("font", FONT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	while not waiting.is_empty():
		label.text = waiting.pop_front().to_upper()
		panel.position.y = -100
		await get_tree().process_frame
		await get_tree().process_frame
		panel.size.y = 0
		var hidden_at := -panel.size.y - 4
		panel.position.y = hidden_at
		AudioManager.play_global_sfx("coin")
		var way := create_tween().set_ignore_time_scale().set_trans(Tween.TRANS_SINE)
		way.tween_property(panel, "position:y", 4.0, 0.25)
		way.tween_interval(STAYS)
		way.tween_property(panel, "position:y", hidden_at, 0.25)
		await way.finished
	current = null
	queue_free()
