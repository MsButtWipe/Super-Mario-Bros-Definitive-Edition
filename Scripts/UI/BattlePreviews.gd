extends Control
## Small pictures of what the others are doing in Super Mario Bros. 35: one of them in the upper right corner, or everyone
## around the level, like in the original game. They are drawn from the maps of the levels, so only a few numbers are sent.

const LevelMaps := preload("res://Scripts/Parts/LevelMaps.gd")
const ONE_SIZE := Vector2(64, 52)
## Above the level, when the window is taller than wide.
const ROWS_ABOVE := 5
const COLUMNS_ABOVE := 7
const TEXT := 10.0
const NEXT_AFTER := 10.0
const MOURN := 1.5
const BACK := Color("181828")

## The slots as they are shown, which move smoothly: {map, at}
var shown: Dictionary[int, Dictionary] = {}
var one := -1
var one_for := 0.0
var used: Dictionary[Texture2D, Rect2] = {}
var skies: Dictionary[Texture2D, Color] = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _process(delta: float) -> void:
	visible = Battle.hud.visible and Battle.previews() != Battle.Previews.NONE and not Battle.slots.is_empty()
	if not visible:
		one = -1
		return
	if Battle.previews() == Battle.Previews.ONE:
		choose_one(delta)
	for i in Battle.slots.size():
		glide(i, delta)
	queue_redraw()

## Someone else after a while, or once this one is out.
func choose_one(delta: float) -> void:
	one_for -= delta
	if one >= 0 and one < Battle.slots.size() and one != Battle.me and one_for > 0.0:
		if not Battle.slots[one].alive:
			one_for = minf(one_for, MOURN)
		return
	var choices: Array = Battle.others(Battle.me)
	if choices.size() > 1:
		choices.erase(one)
	one = choices.pick_random() if not choices.is_empty() else -1
	one_for = NEXT_AFTER

func glide(slot: int, delta: float) -> void:
	var now: Dictionary = Battle.slots[slot]
	var at := Vector2(now.x, now.y) * Battle.SPOT
	if not shown.has(slot) or shown[slot].map != now.map or shown[slot].at.distance_to(at) > 400:
		shown[slot] = {"map": now.map, "at": at}
	else:
		shown[slot].at = shown[slot].at.lerp(at, 1.0 - exp(-5.0 * delta))

# --- Where they are ---

## The picture of a slot, without what is written below it. Empty when it isn't shown.
func area_of(slot: int) -> Rect2:
	if slot == Battle.me:
		return Rect2()
	var middle: Rect2 = Battle.middle()
	if Battle.previews() == Battle.Previews.ONE:
		return Rect2(middle.position + Vector2(middle.size.x - ONE_SIZE.x - 6, Battle.hud.ROW_TOP + 1), ONE_SIZE) if slot == one else Rect2()
	var index := slot if slot < Battle.me else slot - 1
	if middle.position.x < 40:
		var cell := Vector2(size.x / COLUMNS_ABOVE, middle.position.y / ROWS_ABOVE)
		return Rect2((Vector2(index % COLUMNS_ABOVE, index / COLUMNS_ABOVE) * cell).round() + Vector2(1, 1), (cell - Vector2(2, TEXT + 1)).floor())
	# Three columns on each side.
	var half := ceili((Battle.PLACES - 1) / 2.0)
	var place := index % half
	var room := Vector2(middle.position.x / 3, size.y / 6)
	var picture := Vector2(minf(room.x - 2, 48), minf(room.y - TEXT - 2, 60)).floor()
	var left := 0.0 if index < half else middle.end.x
	return Rect2((Vector2(left, 0) + Vector2(place % 3, place / 3) * room + Vector2((room.x - picture.x) / 2, 1)).round(), picture)

func slot_at(point: Vector2) -> int:
	if visible:
		for slot in Battle.slots.size():
			var area := area_of(slot)
			if area.has_area() and Battle.slots[slot].alive and Rect2(area.position, area.size + Vector2(0, TEXT)).has_point(point):
				return slot
	return -1

# --- Drawing ---

func _draw() -> void:
	if Battle.slots.is_empty():
		return
	if Battle.shows_everyone():
		var middle: Rect2 = Battle.middle()
		if middle.position.x < 40:
			draw_rect(Rect2(0, 0, size.x, middle.position.y), BACK)
			draw_rect(Rect2(0, middle.end.y, size.x, size.y - middle.end.y), BACK)
		else:
			draw_rect(Rect2(0, 0, middle.position.x, size.y), BACK)
			draw_rect(Rect2(middle.end.x, 0, size.x - middle.end.x, size.y), BACK)
			draw_rect(Rect2(middle.position.x, 0, middle.size.x, middle.position.y), BACK)
			draw_rect(Rect2(middle.position.x, middle.end.y, middle.size.x, size.y - middle.end.y), BACK)
	for slot in Battle.slots.size():
		var area := area_of(slot)
		if area.has_area():
			draw_slot(slot, area)

func draw_slot(slot: int, area: Rect2) -> void:
	var info: Dictionary = Battle.slots[slot]
	var faded := Color.WHITE if info.alive else Color(0.35, 0.35, 0.35)
	var colour: Color = Battle.hud.colour_of(info) if info.alive else Color("585858")
	draw_rect(area.grow(1), colour)
	draw_rect(area, Color.BLACK)
	draw_level(slot, area, faded)
	if info.alive and slot == Battle.slots[Battle.me].aim and Battle.i_am_alive:
		draw_rect(area.grow(0.5), Color.WHITE if fmod(Battle.match_time, 0.6) < 0.4 else Battle.hud.GOLD, false, 1)
	if info.alive and info.aim == Battle.me:
		draw_rect(Rect2(area.position + Vector2(0, area.size.y - 2), Vector2(area.size.x, 2)), Color("f83800"))
	if not info.alive:
		write("%d" % info.place if info.place > 0 else "KO", area.position + Vector2(0, area.size.y / 2 - 8), area.size.x, Color.WHITE)
	var below := area.position + Vector2(0, area.size.y - 2)
	if Battle.previews() == Battle.Previews.ONE:
		write(Battle.name_of(slot), below, area.size.x, Color.WHITE if info.bot else Battle.hud.GOLD)
	elif info.alive:
		write(str(ceili(info.time)), below, area.size.x, colour.lightened(0.3) if info.bot else Color.WHITE)

func write(text: String, at: Vector2, width: float, colour: Color) -> void:
	text = text.to_upper()
	draw_string(Battle.hud.FONT, at + Vector2(1, 13), text, HORIZONTAL_ALIGNMENT_CENTER, width, 8, Color.BLACK)
	draw_string(Battle.hud.FONT, at + Vector2(0, 12), text, HORIZONTAL_ALIGNMENT_CENTER, width, 8, colour)

## The part of the level around someone. Half as large when there is little room.
func draw_level(slot: int, area: Rect2, faded: Color) -> void:
	if not shown.has(slot) or shown[slot].map < 0:
		return
	var scene: String = LevelMaps.names()[shown[slot].map]
	var level := LevelMaps.picture_of(scene)
	if level == null:
		return
	if not skies.has(level):
		skies[level] = level.get_image().get_pixel(0, 0)
	draw_rect(area, skies[level] * faded)
	var larger := 1.0 if area.size.x >= 60 else 0.5
	var look := area.size / larger
	var feet: Vector2 = (shown[slot].at - LevelMaps.corner_of(scene)) / LevelMaps.CELL * LevelMaps.SMALL
	var room := (level.get_size() - look).max(Vector2.ZERO)
	var from := (feet - look * Vector2(0.45, 0.65)).clamp(Vector2.ZERO, room).floor()
	var part := Rect2(from, look.min(level.get_size()))
	# Low levels stand at the bottom.
	var top := area.position + Vector2(0, area.size.y - part.size.y * larger)
	draw_texture_rect_region(level, Rect2(top, part.size * larger), part, faded)
	var who: Texture2D = Battle.hud.picture("res://Assets/Sprites/Players/%s/Small.json" % Player.CHARACTERS[Battle.slots[slot].look])
	if who == null:
		return
	if not used.has(who):
		used[who] = Rect2(who.get_image().get_used_rect())
	# A little larger than the level, or nobody would find it.
	var tall := LevelMaps.SMALL * larger * (1.5 if larger == 1.0 else 2.5)
	var body := Vector2(used[who].size.x / used[who].size.y * tall, tall)
	var place := Rect2(top + (feet - from) * larger - Vector2(body.x / 2, body.y), body)
	place.position = place.position.clamp(area.position, area.end - body)
	draw_texture_rect_region(who, place, used[who], faded)
