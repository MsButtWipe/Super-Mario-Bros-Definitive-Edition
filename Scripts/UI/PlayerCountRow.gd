extends Control
## The "How many players?" cards in a row that goes around: the first few are in view, the others are off to the right,
## and after the last one comes the first one again. It moves only as far as it takes to show the chosen one.

const GAP := 8.0
const ARROW_WIDTH := 10.0
const GLIDE := 14.0

signal hovered(index: int)
signal stepped(direction: int)

var cards: Array[Control] = []
var spots: Array[float] = []
var total := 0.0
var chosen := 0
## Where the row is, and where it glides to. Neither stays within the length of the row, so that it can go around.
var scroll := 0.0
var goal := 0.0
var window := Control.new()
var arrows: Array[Label] = []
var drag_from := INF

func _init(width: float) -> void:
	custom_minimum_size = Vector2(width, 62)
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.position.x = ARROW_WIDTH
	window.size = Vector2(width - ARROW_WIDTH * 2, 62)
	add_child(window)

func add_arrow(label: Label, text: String, direction: int) -> void:
	label.text = text
	label.position = Vector2(0 if direction < 0 else custom_minimum_size.x - 8, 26)
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			label.accept_event()
			stepped.emit(direction))
	arrows.append(label)
	add_child(label)

func add_card(card: Control) -> void:
	var index := cards.size()
	spots.append(total)
	total += card.custom_minimum_size.x + GAP
	card.size = card.custom_minimum_size
	card.gui_input.connect(card_input.bind(index))
	cards.append(card)
	window.add_child(card)
	place()

func width_of(index: int) -> float:
	return cards[index].custom_minimum_size.x

## Scrolls the shorter way around, or not at all if the card is in view already.
func choose(index: int, at_once := false) -> void:
	chosen = index
	var left := wrapf(spots[index] - goal, 0.0, total)
	var room := window.size.x - width_of(index)
	if left > room:
		var forward := left - room
		var back := total - left
		goal += forward if forward <= back else -back
	if at_once:
		scroll = goal
	place()

func is_gliding() -> bool:
	return absf(goal - scroll) > 0.5

func _process(delta: float) -> void:
	if scroll == goal:
		return
	scroll = lerpf(scroll, goal, 1.0 - exp(-GLIDE * delta)) if is_gliding() else goal
	place()

func place() -> void:
	for i in cards.size():
		var at := wrapf(spots[i] - scroll, 0.0, total)
		# One that leaves on the left is still partly there.
		if at + width_of(i) > total:
			at -= total
		cards[i].position.x = roundf(at)

func in_view(index: int) -> bool:
	var at := wrapf(spots[index] - goal, 0.0, total)
	return at + width_of(index) <= window.size.x + 0.5

func card_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseMotion:
		# Cards that slide under a still mouse, or that are cut off, aren't meant.
		if event.relative != Vector2.ZERO and not is_gliding() and in_view(index):
			hovered.emit(index)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]:
		stepped.emit(-1)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
		stepped.emit(1)
