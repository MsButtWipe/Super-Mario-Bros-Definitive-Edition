extends CanvasLayer
## Gives the players on one device their own views of the level. LocalMultiplayer adds one to each level.
## STATIC is always split: halves for two players, quarters for three or four, and smaller parts for up to eight.
## DYNAMIC shares one picture while everyone is close. Two groups that move apart get a dividing line that turns with
## the direction between them, and the picture never jumps, because the views only drift apart as far as they have to.
## More players who are all in different places get parts of their own there too.
## The game itself keeps running with the one camera it always had, which these views cover.
## Without a class_name, because small updates can't add those.

enum { NONE, DYNAMIC, STATIC }

const SHADER := preload("res://Scenes/Parts/SplitScreen.gdshader")
const SHADOWS := preload("res://Scripts/Parts/DropShadowRenderer.gd")
const LINE := 2.0
## Below this shape, two views next to each other would be too narrow to play in.
const WIDE := 1.6
## How large the picture is with one view above the other.
const STACKED_SCALE := 0.75
## How much of the picture everyone may take up before it splits.
const TOGETHER := Vector2(0.5, 0.5)
## Players this close share a view when someone else is far away. The larger one ends it.
const GROUP_NEAR := Vector2(70, 90)
const GROUP_FAR := Vector2(96, 110)
const LOOK_AHEAD := 0.05
const GLIDE := 600.0
## A lost player's view stays for this long before it moves to the others.
const MOURN := 1.5
const LEFT_EDGE := -256.0
const BOTTOM_EDGE := 32.0
const EDGE := 7.0
## The drawing layers of each view's own background, and of the usual one. Drop shadows leave out the first twenty.
const OWN_LAYER := 10
const USUAL_LAYER := 18
## Below this many pixels across, a view is too narrow, so there are more rows instead.
const NARROW := 160.0

var level: Node
## The views are on the screen, so everyone can go where they want.
var active := false
## One for each player: {sub, camera, rect}
var views: Array[Dictionary] = []
var usual: Array[CanvasItem] = []
var panel: ColorRect
var blend: ColorRect
var lines: Array[ColorRect] = []
## Where each player's view looks from: x follows the player, and y only goes along with higher or lower ground.
var spots: Array[Vector2] = []
var lost_for: Array[float] = []
## The players of each view that is in use, as numbers.
var groups: Array = []
## Where each view in use is on the screen, and how large its picture is.
var places: Array[Rect2] = []
var zoom := 1.0
var changed_render := false

func _init() -> void:
	name = "SplitScreen"
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100

func _ready() -> void:
	level = get_parent()
	panel = make_rect(Color.BLACK)
	blend = make_rect(Color.WHITE)
	blend.material = ShaderMaterial.new()
	blend.material.shader = SHADER
	for i in 4:
		lines.append(make_rect(Color.BLACK))
	hide()

func make_rect(colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = colour
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect

func _exit_tree() -> void:
	stop()

static func style() -> int:
	var chosen := clampi(int(Settings.file.gameplay.get("split_screen", NONE)), NONE, STATIC)
	# Nobody could get ahead with one picture for everyone.
	return DYNAMIC if chosen == NONE and Global.current_game_mode == Global.GameMode.RACE else chosen

## Only while the level is really being played. Endings, doors to other cameras and dark rooms use the whole screen.
func is_wanted() -> bool:
	if style() == NONE or not LocalMultiplayer.together() or LocalMultiplayer.level_over or LocalMultiplayer.time_is_up:
		return false
	if Global.current_level != level or not level.is_node_ready() or DarknessEffect.current_effect != null:
		return false
	var handler := LocalMultiplayer.camera_handler()
	if handler == null or not handler.is_node_ready() or get_viewport().get_camera_2d() != handler.camera:
		return false
	return not LocalMultiplayer.living_players().is_empty()

func _physics_process(delta: float) -> void:
	var wanted := is_wanted()
	if wanted != active:
		if wanted:
			start()
		else:
			stop()
			return
	if active:
		if not get_tree().paused:
			keep_inside()
		update(delta if not get_tree().paused else 0.0)

# --- Starting and stopping ---

func start() -> void:
	active = true
	if views.is_empty():
		for id in LocalMultiplayer.player_count():
			views.append(make_view(id))
	spots.resize(views.size())
	lost_for.resize(views.size())
	for id in views.size():
		lost_for[id] = 0.0
		snap(id)
	groups.clear()
	show_usual(false)
	show()

func stop() -> void:
	var was_active := active
	active = false
	hide()
	for view in views:
		view.sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	show_usual(true)
	render_finely(false)
	if was_active and is_inside_tree() and not level.is_queued_for_deletion():
		var leader := LocalMultiplayer.leader()
		if leader != null and Global.current_level == level:
			LocalMultiplayer.focus_camera(leader)

## The background moves with the camera, so each view has its own, that the others don't see.
func make_view(id: int) -> Dictionary:
	var sub := SubViewport.new()
	sub.world_2d = get_viewport().world_2d
	sub.disable_3d = true
	sub.gui_disable_input = true
	sub.handle_input_locally = false
	sub.audio_listener_enable_2d = true
	sub.snap_2d_transforms_to_pixel = true
	sub.snap_2d_vertices_to_pixel = true
	sub.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sub.canvas_cull_mask = (0xFFFFFFFF & ~(0b111111111 << OWN_LAYER)) | 1 << OWN_LAYER + id
	sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var camera := Camera2D.new()
	sub.add_child(camera)
	for item in usual_items():
		var copy: CanvasItem = item.duplicate()
		copy.visibility_layer = 1 << OWN_LAYER + id
		for sound in copy.find_children("*", "AudioStreamPlayer", true, false):
			sound.volume_db = -80.0
		sub.add_child(copy)
	add_child(sub)
	var rect := TextureRect.new()
	rect.texture = sub.get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	move_child(rect, blend.get_index())
	return {"sub": sub, "camera": camera, "rect": rect}

func usual_items() -> Array[CanvasItem]:
	if usual.is_empty():
		var waiting: Array[Node] = level.get_children()
		while not waiting.is_empty():
			var node: Node = waiting.pop_back()
			if node is LevelBG or node.get_script() == SHADOWS:
				usual.append(node)
			elif not node is CanvasItem and node != self:
				waiting.append_array(node.get_children())
	return usual

func show_usual(all: bool) -> void:
	for item in usual:
		if is_instance_valid(item):
			item.visibility_layer = 1 if all else 1 << USUAL_LAYER
			# Nobody sees its picture of the level meanwhile, so it isn't drawn either.
			if item.get_script() == SHADOWS:
				item.get_node("SubViewportContainer/SubViewport").render_target_update_mode = SubViewport.UPDATE_ALWAYS if all else SubViewport.UPDATE_DISABLED
	if is_inside_tree():
		get_viewport().canvas_cull_mask = 0xFFFFFFFF & ~(0b11111111 << OWN_LAYER)

## Smaller pictures would lose pixels if the whole game was drawn as small as usual.
func render_finely(on: bool) -> void:
	if not is_inside_tree() or on == changed_render:
		return
	changed_render = on
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS if on or Settings.file.video.visuals != 0 else Window.CONTENT_SCALE_MODE_VIEWPORT

# --- Every step ---

func player_of(id: int) -> Player:
	for player in LocalMultiplayer.players_of(level):
		if player.player_id == id:
			return player
	return null

## Looks at a player at once, as after a door.
func snap(id: int) -> void:
	var player := player_of(id)
	if id < spots.size() and player != null:
		spots[id] = player.global_position - Vector2(0, 32)

## The edges of the screen don't hold anyone back here, so the edges of the level have to.
func keep_inside() -> void:
	var right := maxf(Player.camera_right_limit, LEFT_EDGE + screen().x) - EDGE
	for player in LocalMultiplayer.living_players():
		if not player.state_machine.state.name in ["Normal", "Dive", "WallSlide"]:
			continue
		var x := clampf(player.global_position.x, LEFT_EDGE + EDGE, right)
		if x != player.global_position.x:
			player.velocity.x = minf(player.velocity.x, 0.0) if player.global_position.x > x else maxf(player.velocity.x, 0.0)
			player.global_position.x = x

func screen() -> Vector2:
	return get_viewport().get_visible_rect().size

func update(delta: float) -> void:
	for id in views.size():
		follow(id, delta)
	var size := screen()
	var is_static := style() == STATIC
	var old_count := groups.size()
	groups = range(views.size()).map(func(id): return [id]) if is_static else group_players(size)
	var is_blended := not is_static and groups.size() < 3
	if is_blended:
		zoom = 1.0
		places.assign(groups.map(func(_group): return Rect2(Vector2.ZERO, size)))
	else:
		lay_out(size)
	# With more players it can switch at any time, which would be visible if this changed with it.
	render_finely(zoom < 1.0 or views.size() > 2)
	panel.size = size
	panel.visible = not is_blended
	var look := (size / zoom).round() if is_blended else (places[0].size / zoom).round()
	var spread := Rect2(spots[0], Vector2.ZERO)
	for spot in spots:
		spread = spread.expand(spot)
	var share := 1.0
	if is_blended:
		var room := size * TOGETHER
		share = minf(1.0, minf(room.x / maxf(spread.size.x, 1.0), room.y / maxf(spread.size.y, 1.0)))
	for i in views.size():
		var view := views[i]
		var used := i < groups.size()
		view.sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS if used else SubViewport.UPDATE_DISABLED
		view.rect.visible = used and not (is_blended and groups.size() == 2)
		if not used:
			continue
		if view.sub.size != Vector2i(look):
			view.sub.size = Vector2i(look)
		var spot := middle(groups[i])
		if is_blended:
			spot -= (spot - spread.get_center()) * share
			spot.x += size.x * LOOK_AHEAD
		else:
			spot.x += look.x * LOOK_AHEAD
		view.camera.global_position = limit(spot, look)
		if groups.size() != old_count or delta == 0.0:
			view.camera.reset_physics_interpolation()
		view.rect.position = places[i].position
		view.rect.size = places[i].size
	blend.visible = is_blended and groups.size() == 2
	if blend.visible:
		draw_line_between(size, share)
	for line in lines:
		line.visible = not is_blended
	if not is_blended:
		var parts := (size / places[0].size).round()
		for i in lines.size():
			var column := i + 1
			var row := i + 2 - int(parts.x)
			lines[i].visible = column < parts.x or row < parts.y
			if column < parts.x:
				lines[i].position = Vector2(size.x / parts.x * column - LINE / 2, 0)
				lines[i].size = Vector2(LINE, size.y)
			else:
				lines[i].position = Vector2(0, size.y / parts.y * row - LINE / 2)
				lines[i].size = Vector2(size.x, LINE)

func lay_out(size: Vector2) -> void:
	places.clear()
	if groups.size() == 2 and size.x >= size.y * WIDE:
		zoom = 1.0
		for i in 2:
			places.append(Rect2(size.x / 2 * i, 0, size.x / 2, size.y))
	elif groups.size() == 2:
		zoom = STACKED_SCALE
		for i in 2:
			places.append(Rect2(0, size.y / 2 * i, size.x, size.y / 2))
	else:
		var parts := parts_for(groups.size(), size)
		zoom = 1.0 / parts.y
		for i in groups.size():
			places.append(Rect2(size / Vector2(parts) * Vector2(i % parts.x, i / parts.x), size / Vector2(parts)))

## How many views fit next to and above each other.
func parts_for(count: int, size: Vector2) -> Vector2i:
	if count <= 4:
		return Vector2i(2, 2)
	for rows in [2, 3]:
		var columns := ceili(count / float(rows))
		if size.x / columns * rows >= NARROW:
			return Vector2i(columns, rows)
	return Vector2i(2, ceili(count / 2.0))

func follow(id: int, delta: float) -> void:
	var player := player_of(id)
	if player == null:
		return
	var is_lost := player.is_dead or not player.is_in_group("Players")
	lost_for[id] = lost_for[id] + delta if is_lost else 0.0
	if is_lost:
		if lost_for[id] < MOURN:
			return
		player = LocalMultiplayer.leader()
		if player == null:
			return
	var reach := (screen().y / zoom * (0.5 if style() == STATIC and views.size() == 2 and zoom < 1.0 else 1.0)) / 240.0
	var to := Vector2(player.global_position.x, spots[id].y)
	if player.global_position.y < to.y and player.is_on_floor():
		to.y = move_toward(to.y, player.global_position.y, 180.0 * delta)
	to.y = clampf(to.y, player.global_position.y - 32 * reach, player.global_position.y + 64 * reach)
	spots[id] = spots[id].move_toward(to, maxf(GLIDE * delta, spots[id].distance_to(to) * 0.15))

func middle(ids: Array) -> Vector2:
	var area := Rect2(spots[ids[0]], Vector2.ZERO)
	for id in ids:
		area = area.expand(spots[id])
	return area.get_center()

func fits(ids: Array, room: Vector2) -> bool:
	var area := Rect2(spots[ids[0]], Vector2.ZERO)
	for id in ids:
		area = area.expand(spots[id])
	return area.size.x <= room.x and area.size.y <= room.y

## One group while everyone fits, two if the players can be parted that way, or everyone alone. From left to right.
func group_players(size: Vector2) -> Array:
	var order := range(views.size())
	if fits(order, size * TOGETHER):
		return [order]
	if order.size() == 2:
		# Kept in the same order, so that jumping over someone doesn't swap the views.
		return [[0], [1]]
	order.sort_custom(func(a, b): return spots[a].x < spots[b].x)
	var room := GROUP_NEAR if groups.size() > 2 else GROUP_FAR
	var best := 0
	var best_gap := -1.0
	for cut in range(1, order.size()):
		var gap := spots[order[cut]].x - spots[order[cut - 1]].x
		if gap > best_gap and fits(order.slice(0, cut), room) and fits(order.slice(cut), room):
			best = cut
			best_gap = gap
	if best > 0:
		return [order.slice(0, best), order.slice(best)]
	return range(views.size()).map(func(id): return [id])

func limit(spot: Vector2, look: Vector2) -> Vector2:
	var right := maxf(Player.camera_right_limit, LEFT_EDGE + look.x)
	var top := minf(level.vertical_height, BOTTOM_EDGE - look.y)
	return Vector2(clampf(spot.x, LEFT_EDGE + look.x / 2, right - look.x / 2), clampf(spot.y, top + look.y / 2, BOTTOM_EDGE - look.y / 2))

func draw_line_between(size: Vector2, share: float) -> void:
	var seen := range(2).map(func(i): return middle(groups[i]) - views[i].camera.global_position + size / 2)
	var way: Vector2 = seen[1] - seen[0]
	# Every small jump would turn it otherwise.
	way.y *= 0.5
	if way.length() < 1.0:
		way = Vector2.RIGHT
	blend.size = size
	var look: ShaderMaterial = blend.material
	look.set_shader_parameter("first", views[0].sub.get_texture())
	look.set_shader_parameter("second", views[1].sub.get_texture())
	look.set_shader_parameter("size", size)
	look.set_shader_parameter("point", (seen[0] + seen[1]) / 2)
	look.set_shader_parameter("way", way.normalized())
	# Thin at first, so that it doesn't appear out of nowhere.
	look.set_shader_parameter("line", clampf((1.0 - share) * 8.0, 0.0, 1.0) * LINE / 2)

## Where something in the level is on the screen, in this player's view.
func seen_at(id: int, place: Vector2) -> Vector2:
	for i in groups.size():
		if id in groups[i]:
			return seen_in(i, place)
	return place

func seen_in(view: int, place: Vector2) -> Vector2:
	return places[view].position + (place - views[view].camera.global_position + Vector2(views[view].sub.size) / 2) * zoom
