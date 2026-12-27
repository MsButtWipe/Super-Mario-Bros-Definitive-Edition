extends Control
## What is shown of everyone else during a battle: a small box for each of them, whom my enemies go to, the item to buy,
## and at the bottom who is still there and which enemies are on their way.

const FONT := preload("res://Resources/ThemedResources/FontMain.tres")
const MINI_SPRITE := preload("res://Resources/SpriteFrames/Player/Mario/Small.tres")
const GREY := preload("res://Resources/BattleGrey.gdshader")
const BOX := 6.0
const BOX_STEP := 7.0
const BOXES_TOP := 33.0
const ROW_TOP := 43.0
const BAR := 16.0
const ITEM_BOX := Vector2(18, 18)
const TOUCH_REACH := 9.0
const NOTE_TIME := 2.0
const ICONS_SHOWN := 14
const GOLD := Color("ffd23c")
const DARK := Color(0, 0, 0, 0.55)
const ITEM_PICTURES := {"Mushroom": "SuperMushroom", "Flower": "FireFlower", "Star": "StarMan"}

var pictures: Dictionary[String, Texture2D] = {}
var used: Dictionary[Texture2D, Rect2] = {}
var character := PlayerSprite.new()
var enemies := Control.new()
var bonus := ""
var bonus_until := 0
var note := ""
var note_until := 0
## The last enemies that left for someone else: [kind, when]
var sent: Array[Array] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	enemies.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	enemies.mouse_filter = Control.MOUSE_FILTER_IGNORE
	enemies.material = ShaderMaterial.new()
	enemies.material.shader = GREY
	enemies.draw.connect(draw_enemies)
	add_child(enemies)
	var setter := ResourceSetterNew.new()
	setter.use_cache = false
	character.add_child(setter)
	character.resource_setter = setter
	character.force_power_state = "0"
	character.sprite_frames = MINI_SPRITE
	character.animation = &"Move"
	add_child(character)
	hide()

func _process(_delta: float) -> void:
	if not visible:
		return
	character.position = Vector2(14, size.y - 3)
	character.visible = Battle.i_am_alive
	queue_redraw()
	enemies.queue_redraw()

func show_bonus(text: String) -> void:
	bonus = text
	bonus_until = Time.get_ticks_msec() + 900

func show_note(text: String) -> void:
	note = text
	note_until = Time.get_ticks_msec() + int(NOTE_TIME * 1000)

func show_sent(kind: int) -> void:
	sent.append([kind, Time.get_ticks_msec()])

# --- Where everything is ---

## Everyone but me, in one row.
func box_of(slot: int) -> Rect2:
	var index := slot if slot < Battle.me else slot - 1
	var left := roundf((size.x - BOX_STEP * (Battle.PLACES - 1)) / 2)
	return Rect2(left + index * BOX_STEP, BOXES_TOP, BOX, BOX)

func item_box() -> Rect2:
	return Rect2(Vector2(roundf(size.x / 2 - ITEM_BOX.x / 2), ROW_TOP), ITEM_BOX)

func aim_box() -> Rect2:
	return Rect2(6, ROW_TOP, item_box().position.x - 12, 18)

## The box of someone (a number), "item", "aim" or null.
func part_at(point: Vector2) -> Variant:
	if item_box().grow_individual(8, 6, 8, 12).has_point(point):
		return "item"
	if aim_box().has_point(point):
		return "aim"
	if Battle.shows_everyone() or absf(point.y - BOXES_TOP - BOX / 2) > TOUCH_REACH:
		return null
	var nearest: Variant = null
	for slot in Battle.PLACES:
		if slot != Battle.me and Battle.slots[slot].alive:
			var distance := absf(box_of(slot).get_center().x - point.x)
			if distance < TOUCH_REACH and (nearest == null or distance < absf(box_of(nearest).get_center().x - point.x)):
				nearest = slot
	return nearest

# --- Pictures ---

## The first picture of something, as the chosen resource packs show it.
func picture(path: String) -> Texture2D:
	if not pictures.has(path):
		var sprite := AnimatedSprite2D.new()
		var setter := ResourceSetterNew.new()
		setter.use_cache = false
		setter.update_on_spawn = false
		setter.node_to_affect = sprite
		setter.property_name = "sprite_frames"
		sprite.add_child(setter)
		add_child(sprite)
		setter.json_path = path
		var found: Texture2D = null
		if sprite.sprite_frames != null:
			for animation in ["Walk", "Idle", "Swim", "default"]:
				if sprite.sprite_frames.has_animation(animation) and sprite.sprite_frames.get_frame_count(animation) > 0:
					found = sprite.sprite_frames.get_frame_texture(animation, 0)
					break
			if found == null:
				found = sprite.sprite_frames.get_frame_texture(sprite.sprite_frames.get_animation_names()[0], 0)
		pictures[path] = found
		sprite.queue_free()
	return pictures[path]

func enemy_picture(kind: int) -> Texture2D:
	var enemy: String = Battle.KINDS[kind]
	return picture("res://Assets/Sprites/Enemies/%s.json" % {"GreenKoopaParaTroopa": "GreenKoopaTroopa", "StaticPiranhaPlant": "PiranhaPlant"}.get(enemy, enemy))

## Only the upper part, as large as in the level, because a small one can't be recognised.
func draw_head(on: Control, texture: Texture2D, at: Vector2) -> void:
	if texture == null:
		return
	if not used.has(texture):
		used[texture] = Rect2(texture.get_image().get_used_rect())
	var part: Rect2 = used[texture]
	part.position.x += maxf(0, part.size.x - 16) / 2
	part.size = part.size.min(Vector2(16, BAR - 2))
	on.draw_texture_rect_region(texture, Rect2((at + Vector2((16 - part.size.x) / 2, BAR - 1 - part.size.y)).round(), part.size), part)

func draw_fitting(on: Control, texture: Texture2D, area: Rect2) -> void:
	if texture == null:
		return
	var scale_to_fit := minf(1.0, minf(area.size.x / texture.get_width(), area.size.y / texture.get_height()))
	var fitted := texture.get_size() * scale_to_fit
	on.draw_texture_rect(texture, Rect2((area.position + (area.size - fitted) / 2).round(), fitted), false)

func write(text: String, at: Vector2, colour := Color.WHITE, width := -1.0, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	text = text.to_upper()
	draw_string(FONT, at + Vector2(1, 13), text, alignment, width, 8, Color(0, 0, 0, colour.a))
	draw_string(FONT, at + Vector2(0, 12), text, alignment, width, 8, colour)

# --- Drawing ---

func _draw() -> void:
	if Battle.slots.is_empty():
		return
	if not Battle.shows_everyone():
		draw_boxes()
	draw_aim()
	draw_item()
	draw_bar()

func colour_of(slot: Dictionary) -> Color:
	if slot.time <= Battle.HURRY_TIME:
		return Color("f83800")
	if slot.time <= 35:
		return Color("f8b800")
	return Color("38c838")

func draw_boxes() -> void:
	var left := box_of(1 if Battle.me == 0 else 0).position.x
	draw_rect(Rect2(left - 2, BOXES_TOP - 2, BOX_STEP * (Battle.PLACES - 1) + 3, BOX + 4), DARK)
	var target: int = Battle.slots[Battle.me].aim
	for i in Battle.PLACES:
		if i == Battle.me:
			continue
		var slot: Dictionary = Battle.slots[i]
		var box := box_of(i)
		if not slot.alive:
			draw_rect(box.grow(-2), Color(1, 1, 1, 0.25))
			continue
		draw_rect(box, colour_of(slot))
		# Real players have a light heart, and those who send me something a dark one.
		if not slot.bot:
			draw_rect(box.grow(-2), Color.WHITE)
		if slot.aim == Battle.me:
			draw_rect(Rect2(box.position + Vector2(0, BOX), Vector2(BOX, 2)), Color("f83800"))
		if i == target and Battle.i_am_alive:
			draw_rect(box.grow(1), Color.WHITE if fmod(Battle.match_time, 0.6) < 0.4 else GOLD, false, 1)

func draw_aim() -> void:
	var area := aim_box()
	var someone: bool = Battle.aim_mode == Battle.Aim.SOMEONE
	write("►" + tr("BATTLE_AIM_SOMEONE" if someone else Battle.AIMS[Battle.aim_mode]), area.position, GOLD, area.size.x)
	var target: int = Battle.slots[Battle.me].aim
	if target != Battle.NOBODY:
		write(Battle.name_of(target), area.position + Vector2(8, 9), Color.WHITE, area.size.x - 8)

func draw_item() -> void:
	var box := item_box()
	var can_buy: bool = Global.coins >= Battle.ITEM_COST and Battle.rolling <= 0.0
	draw_rect(box, DARK)
	draw_rect(box, GOLD if can_buy or Battle.rolling > 0.0 else Color("9c9c9c"), false, 1)
	if Battle.rolling > 0.0:
		var shown: int = Battle.rolled if Battle.rolling < 0.4 else int(Battle.rolling * 12) % Battle.ITEMS.size()
		var item: String = Battle.ITEMS[shown]
		if item == "Pow":
			draw_rect(box.grow(-2), Color("2858e8"))
			write("P", box.position + Vector2(3, 4))
		else:
			draw_fitting(self, picture("res://Assets/Sprites/Items/%s.json" % ITEM_PICTURES[item]), box.grow(-1))
	else:
		write("?", box.position + Vector2(3, 5), Color.WHITE if can_buy else Color("9c9c9c"))
	# What it costs, written like the coins at the top.
	var price := Vector2(box.get_center().x - 17, box.end.y + 1)
	var coin := picture("res://Assets/Sprites/UI/CoinIcon.json")
	if coin != null:
		draw_texture(coin, price + Vector2.ONE, Color.BLACK)
		draw_texture(coin, price, Color.WHITE if can_buy or Battle.rolling > 0.0 else Color("9c9c9c"))
	write("*%d" % Battle.ITEM_COST, price + Vector2(8, 0), Color.WHITE if can_buy or Battle.rolling > 0.0 else Color("9c9c9c"))
	var now := Time.get_ticks_msec()
	if now < bonus_until:
		write(bonus, Vector2(item_box().end.x + 3, ROW_TOP), GOLD)
	if now < note_until:
		write(note, Vector2(6, ROW_TOP + (32 if Battle.previews() != Battle.Previews.ONE else 58)), Color.WHITE, size.x - 12, HORIZONTAL_ALIGNMENT_CENTER)

func draw_bar() -> void:
	var top := size.y - BAR
	draw_rect(Rect2(0, top, size.x, BAR), Color("f8a020"))
	draw_rect(Rect2(0, top + BAR * 0.55, size.x, BAR * 0.45), Color("e86c10"))
	draw_rect(Rect2(0, top, size.x, 1), Color("ffe89c"))
	write(Battle.left_text(), Vector2(26, top + 4))
	if Battle.kos > 0:
		write("KO %d" % Battle.kos, Vector2(74, top + 4), GOLD)

func draw_enemies() -> void:
	if Battle.slots.is_empty():
		return
	var top := size.y - BAR
	for i in mini(Battle.incoming.size(), ICONS_SHOWN):
		var at := Vector2(size.x - 18 - i * 17, top)
		if at.x < 110:
			break
		draw_head(enemies, enemy_picture(Battle.incoming[i][0]), at)
	# What I send flies up to whom it's for.
	var now := Time.get_ticks_msec()
	sent = sent.filter(func(one: Array): return now - one[1] < 400)
	var target: int = Battle.slots[Battle.me].aim
	if target != Battle.NOBODY:
		var seen: Rect2 = Battle.preview.area_of(target) if Battle.preview.visible else Rect2()
		var goes_to := seen.get_center() - position if seen.has_area() else box_of(target).get_center()
		for one in sent:
			var way: float = (now - one[1]) / 400.0
			var at := Vector2(size.x / 2, size.y * 0.55).lerp(goes_to, way)
			draw_fitting(enemies, enemy_picture(one[0]), Rect2(at - Vector2(6, 6), Vector2(12, 12)))
