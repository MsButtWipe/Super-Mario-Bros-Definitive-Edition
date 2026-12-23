extends CanvasLayer
## Arrows at the edge of the picture that point to players who are outside of it, on this device or online.
## With a split screen, each view that belongs to other players has its own.
## Without a class_name, because small updates can't add those.

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const FONT_SIZE := 8
## The empty space around the letters of this font.
const FONT_EDGE := Vector2(4, 3)
## How far outside someone has to be.
const SLACK := 6.0
const EDGE := 7.0
## The score is at the top of the screen.
const BELOW_SCORE := 46.0
const ROW := 12.0
const ARROW := 5.0

var board := Control.new()

func _init() -> void:
	name = "OffCameraMarkers"
	# Above the modifiers, which can turn the picture around, so that names stay readable.
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.draw.connect(draw_markers)
	add_child(board)

func _process(_delta: float) -> void:
	visible = is_wanted()
	if visible:
		board.queue_redraw()

func is_wanted() -> bool:
	return (LocalMultiplayer.together() or not OnlinePlay.players.is_empty()) and OnlinePlay.in_level() \
		and not get_tree().paused and not Global.transitioning_scene and not LocalMultiplayer.level_over

## Everyone who is outside of a picture: {at, way, text, colour, area}, with the arrow's place and where it points.
func markers() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var whole := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for player in OnlinePlay.players.values():
		if is_instance_valid(player.stand_in) and player.stand_in.is_inside_tree():
			point_to(found, player.stand_in.get_global_transform_with_canvas().origin, whole, player.stand_in.label.text, player.stand_in.label.modulate)
	if not LocalMultiplayer.together():
		return found
	var split: CanvasLayer = LocalMultiplayer.split if LocalMultiplayer.is_split() else null
	for player in LocalMultiplayer.living_players():
		if not player.is_visible_in_tree():
			continue
		var text := str(player.player_id + 1)
		var colour: Color = LocalMultiplayer.COLOURS[player.player_id].lightened(0.35)
		if split == null or split.blend.visible or split.groups.size() < 2:
			point_to(found, LocalMultiplayer.seen_at(player), whole, text, colour)
			continue
		for view in split.groups.size():
			point_to(found, split.seen_in(view, player.global_position), split.places[view], text, colour)
	return found

func point_to(found: Array[Dictionary], feet: Vector2, view: Rect2, text: String, colour: Color) -> void:
	var place := feet - Vector2(0, 8)
	if view.grow(SLACK).has_point(place):
		return
	var room := view.grow(-EDGE)
	if view.position.y == 0.0:
		room = room.grow_side(SIDE_TOP, EDGE - BELOW_SCORE)
	var at := place.clamp(room.position, room.end)
	# Only the sides that they are really outside of count, or everyone near the top would seem to be above.
	var way := Vector2(float(place.x > view.end.x) - float(place.x < view.position.x), float(place.y > view.end.y) - float(place.y < view.position.y))
	if way == Vector2.ZERO:
		way = (place - view.get_center()).sign()
		way = Vector2(way.x, 0) if absf(place.x - view.get_center().x) / view.size.x > absf(place.y - view.get_center().y) / view.size.y else Vector2(0, way.y)
	if Modifiers.mirrored():
		way.x = -way.x
	if Modifiers.upside_down():
		way.y = -way.y
	at = Modifiers.seen_at(at)
	var middle := at.y > Modifiers.seen_at(view.get_center()).y
	var marker := {"way": way, "text": text, "colour": colour, "view": view}
	var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x - FONT_EDGE.x * 2
	while true:
		marker.at = at
		# The name is on the inside of the arrow.
		var left := at.x - ARROW - 3 - width if way.x > 0 else at.x + ARROW + 3 if way.x < 0 else at.x - width / 2
		var top := at.y - 4 if way.x != 0 else at.y - ARROW - 11 if way.y > 0 else at.y + ARROW + 3
		marker.area = Rect2(left - 1, top - 1, width + 2, 10)
		if not found.any(func(other): return other.view == view and other.area.merge(Rect2(other.at, Vector2.ZERO).grow(ARROW)).intersects(marker.area.merge(Rect2(at, Vector2.ZERO).grow(ARROW)))):
			break
		at.y += -ROW if middle else ROW
	found.append(marker)

func draw_markers() -> void:
	for marker in markers():
		var way: Vector2 = marker.way.normalized()
		var side := way.orthogonal()
		var tip: Vector2 = marker.at + way * ARROW
		var back: Vector2 = marker.at - way * (ARROW - 1)
		board.draw_colored_polygon([tip + way * 2, back + side * (ARROW + 2) - way, back - side * (ARROW + 2) - way], Color.BLACK)
		board.draw_colored_polygon([tip, back + side * ARROW, back - side * ARROW], marker.colour)
		board.draw_rect(marker.area, Color(0, 0, 0, 0.6))
		board.draw_string(FONT, marker.area.position + Vector2(1, 1 + FONT.get_ascent(FONT_SIZE)) - FONT_EDGE, marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, marker.colour)
