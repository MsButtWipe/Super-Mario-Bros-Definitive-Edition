class_name LongLabel
extends Label
## A row of a menu. When it is chosen and its text doesn't fit, the text moves along so that all of it can be read.

const WAIT := 1.2
const LETTERS_PER_SECOND := 6.0

var full := ""
var shown := ""
var time := 0.0

func _process(delta: float) -> void:
	# Menus write the text as usual, so anything that this didn't write itself is new.
	if text != shown:
		full = text
		shown = text
		time = 0.0
	if not full.begins_with("►") or not is_visible_in_tree():
		return
	var rest := full.substr(1)
	var hidden := 0
	while hidden < rest.length() and width_of("►" + rest.substr(hidden)) > size.x:
		hidden += 1
	if hidden == 0:
		return
	time = fmod(time + delta, WAIT * 2 + hidden / LETTERS_PER_SECOND)
	shown = "►" + rest.substr(clampi(int((time - WAIT) * LETTERS_PER_SECOND), 0, hidden))
	text = shown

func width_of(line: String) -> float:
	return get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
