class_name MultiplayerPlace
extends Control
## Asks for Local or Online before the multiplayer modes, like Super Mario World Definitive Edition:
## two words side by side, the chosen one raised under an arrow.

signal local_chosen
signal closed

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const NAMES := ["MENU_MULTIPLAYER_LOCAL", "MENU_MULTIPLAYER_ONLINE", "MENU_ACCOUNT_BACK"]
const NOTES := ["MENU_MULTIPLAYER_LOCAL_NOTE", "MENU_MULTIPLAYER_ONLINE_NOTE", ""]
const COLOURS := [Color("9cdbff"), Color("3bff00"), Color.WHITE]
const LOCAL := 0
const ONLINE := 1
const BACK := 2
const BIG := 2.0
const WORDS_FROM_BOTTOM := 48.0 # leaves the logo uncovered
const RAISED := 6.0
const SLIDE_TIME := 0.35

var selected_index := LOCAL
var opened_on_frame := -1
var choosing := false
var slide := 0.0
var words: Array[Label] = []
var shade := ColorRect.new()
var arrow := Polygon2D.new()
var note: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.7)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	for i in NAMES.size():
		var word := make_label()
		word.scale = Vector2.ONE * (1.0 if i == BACK else BIG)
		word.mouse_filter = Control.MOUSE_FILTER_STOP
		word.mouse_entered.connect(select.bind(i))
		word.gui_input.connect(word_input.bind(i))
		words.append(word)
	note = make_label()
	arrow.polygon = PackedVector2Array([Vector2(-6, -8), Vector2(6, -8), Vector2(0, 0)])
	arrow.color = Color("ffd21e")
	add_child(arrow)
	hide()

func make_label() -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.uppercase = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func open() -> void:
	opened_on_frame = Engine.get_process_frames()
	choosing = false
	slide = 0.0
	show()
	refresh()
	place_words(1.0)

func select(index: int) -> void:
	if choosing or index == selected_index:
		return
	selected_index = index
	if Settings.file.audio.extra_sfx == 1:
		AudioManager.play_global_sfx("menu_move")
	refresh()

func refresh() -> void:
	note.modulate = Color("9c9c9c")
	note.text = NOTES[selected_index]
	for i in words.size():
		words[i].text = tr(NAMES[i])
		if i == BACK:
			words[i].text = ("►" if i == selected_index else " ") + words[i].text
		words[i].reset_size()
		words[i].modulate = COLOURS[i] if i == selected_index else COLOURS[i].darkened(0.35)

## Moves everything towards its place; `amount` 1 puts it there at once.
func place_words(amount: float) -> void:
	var middle := size.x / 2
	var top := size.y - WORDS_FROM_BOTTOM + (1.0 - ease(slide, 0.3)) * (WORDS_FROM_BOTTOM + RAISED + 16)
	var quarter := minf(size.x / 4, 72)
	for i in words.size():
		var word := words[i]
		var width := word.size.x * word.scale.x
		var target := Vector2(middle - width / 2, top + 34)
		if i != BACK:
			target = Vector2(middle + (-quarter if i == LOCAL else quarter) - width / 2, top - (RAISED if i == selected_index else 0.0))
		word.position = target if slide < 1.0 else word.position.lerp(target, amount)
	var chosen := words[selected_index]
	var point := chosen.position + Vector2(chosen.size.x * chosen.scale.x / 2, -2)
	arrow.visible = selected_index != BACK
	arrow.position = point if slide < 1.0 else arrow.position.lerp(point, amount)
	note.size.x = size.x
	note.position = Vector2(0, top + 21)
	shade.position = Vector2(0, top - RAISED - 13)
	shade.size = Vector2(size.x, WORDS_FROM_BOTTOM + RAISED + 13)

func _process(delta: float) -> void:
	if not visible:
		return
	slide = minf(slide + delta / SLIDE_TIME, 1.0)
	place_words(minf(delta * 20, 1.0))
	# The press that opened this page shouldn't also choose something.
	if choosing or Engine.get_process_frames() <= opened_on_frame + 1:
		return
	if Global.multibind_action_just_pressed("ui_back"):
		close()
	elif Global.multibind_action_just_pressed("ui_accept"):
		choose(selected_index)
	elif Global.multibind_action_just_pressed("ui_left"):
		select(LOCAL)
	elif Global.multibind_action_just_pressed("ui_right"):
		select(ONLINE)
	elif Global.multibind_action_just_pressed("ui_down"):
		select(BACK)
	elif Global.multibind_action_just_pressed("ui_up") and selected_index == BACK:
		select(LOCAL)

func choose(index: int) -> void:
	if choosing:
		return
	match index:
		BACK:
			close()
		ONLINE:
			AudioManager.play_global_sfx("bump")
			note.modulate = Color("ff7a6b")
		LOCAL:
			choosing = true
			AudioManager.play_global_sfx("correct")
			for i in 6:
				words[LOCAL].modulate.a = i % 2
				await get_tree().create_timer(0.06).timeout
			choosing = false
			hide()
			local_chosen.emit()

func close() -> void:
	hide()
	selected_index = LOCAL
	closed.emit()

func word_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		select(index)
		choose(index)
