extends Control
## What is shown during a race: how far everyone is, my place, and the seconds before it starts.

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const TOP := 36.0
const EDGE := 20.0
const NOTE_TIME := 2.5
const DARK := Color(0, 0, 0, 0.55)
const GOLD := Color("ffd23c")

var count := ""
var note := ""
var note_until := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func show_note(text: String) -> void:
	note = text
	note_until = Time.get_ticks_msec() + int(NOTE_TIME * 1000)

func write(text: String, at: Vector2, colour := Color.WHITE, width := -1.0, alignment := HORIZONTAL_ALIGNMENT_LEFT, larger := 1) -> void:
	text = text.to_upper()
	# The font only has one size, so larger letters are drawn enlarged.
	draw_set_transform(at, 0, Vector2.ONE * larger)
	draw_string(FONT, Vector2(1, 13), text, alignment, width / larger, 8, Color.BLACK)
	draw_string(FONT, Vector2(0, 12), text, alignment, width / larger, 8, colour)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if Race.racers.is_empty():
		return
	var track := Rect2(EDGE, TOP, size.x - EDGE * 2, 3)
	draw_rect(track.grow(1), DARK)
	draw_rect(track, Color(1, 1, 1, 0.5))
	draw_rect(Rect2(track.end.x, TOP - 5, 1, 8), Color.WHITE)
	draw_colored_polygon(PackedVector2Array([Vector2(track.end.x, TOP - 5), Vector2(track.end.x - 5, TOP - 3), Vector2(track.end.x, TOP - 1)]), Color("38c838"))
	var places: Array = Race.order()
	places.reverse()
	for i: int in places:
		var racer: Dictionary = Race.racers[i]
		if racer.gone:
			continue
		var is_mine: bool = not racer.bot and (Race.shared or i == Race.me)
		var at := track.position + Vector2(track.size.x * racer.progress, 1.5)
		var icon: Texture2D = Battle.hud.picture("res://Assets/Sprites/Players/%s/Small.json" % Player.CHARACTERS[racer.look])
		if icon != null:
			var used := part_of(icon)
			var tall := 11.0 if is_mine else 8.0
			var body := Vector2(used.size.x / used.size.y * tall, tall)
			draw_texture_rect_region(icon, Rect2((at - Vector2(body.x / 2, body.y - 3)).round(), body), used, Color.WHITE if is_mine else Color(1, 1, 1, 0.75))
		draw_rect(Rect2((at + Vector2(-2, 3)).round(), Vector2(4, 2)), Race.colour_of(i).lightened(0.2))
	if Race.started and not Race.shared and Race.me >= 0 and not Race.menu.visible:
		write("%d/%d" % [Race.place_of(Race.me), Race.racers.size()], Vector2(EDGE, TOP + 5), GOLD)
	if Race.last_call != INF and Race.last_call < 11 and Race.racers[Race.me].finish < 0:
		write(str(ceili(Race.last_call)), Vector2(0, size.y / 2 - 60), Color("ff5038"), size.x, HORIZONTAL_ALIGNMENT_CENTER, 2)
	if count != "":
		write(count, Vector2(0, size.y / 2 - 50), GOLD, size.x, HORIZONTAL_ALIGNMENT_CENTER, 4)
	if Time.get_ticks_msec() < note_until and note != "":
		write(note, Vector2(6, TOP + 14), Color.WHITE, size.x - 12, HORIZONTAL_ALIGNMENT_CENTER)

var used_parts: Dictionary[Texture2D, Rect2] = {}

func part_of(texture: Texture2D) -> Rect2:
	if not used_parts.has(texture):
		used_parts[texture] = Rect2(texture.get_image().get_used_rect())
	return used_parts[texture]
