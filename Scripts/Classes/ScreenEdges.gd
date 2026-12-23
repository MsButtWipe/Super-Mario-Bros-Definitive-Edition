class_name ScreenEdges
extends SubViewport
## Lets the touch buttons use the whole screen when the game's picture is narrower. Nothing in the game itself can draw on
## the black bars, and phones can only show one picture per frame. So the game's picture, unchanged, and the buttons
## on top of it are put into one picture as large as the screen, and that is shown instead.

var active := false
## The whole screen, in the game's own units. The game's picture starts at 0, 0.
var area := Rect2()
var screen := RID()
var canvas := RID()
var picture := RID()
var buttons := RID()
var blend := CanvasItemMaterial.new()

func _init() -> void:
	name = "ScreenEdges"
	transparent_bg = true
	disable_3d = true
	gui_disable_input = true
	size_2d_override_stretch = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	# What is see-through in a picture was already darkened once.
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA

## Whether the screen has black bars, and how large it is in the game's units.
func measure(window: Window) -> bool:
	var to_screen := window.get_final_transform()
	var unit := to_screen.get_scale()
	if unit.x <= 0 or unit.y <= 0:
		return false
	area = Rect2(-to_screen.origin / unit, Vector2(window.size) / unit)
	var bars := area.size - window.get_visible_rect().size
	return bars.x > 2 or bars.y > 2

func start(window: Window) -> void:
	active = true
	screen = RenderingServer.viewport_create()
	canvas = RenderingServer.canvas_create()
	picture = RenderingServer.canvas_item_create()
	buttons = RenderingServer.canvas_item_create()
	RenderingServer.viewport_set_disable_3d(screen, true)
	RenderingServer.viewport_attach_canvas(screen, canvas)
	RenderingServer.viewport_set_update_mode(screen, RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	for item in [picture, buttons]:
		RenderingServer.canvas_item_set_parent(item, canvas)
		RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	RenderingServer.canvas_item_set_material(buttons, blend.get_rid())
	# Drawn after the game, or it would show the frame before.
	RenderingServer.viewport_set_parent_viewport(window.get_viewport_rid(), screen)
	RenderingServer.viewport_set_active(screen, true)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	RenderingServer.frame_pre_draw.connect(show_frame)

func stop(window: Window) -> void:
	active = false
	RenderingServer.frame_pre_draw.disconnect(show_frame)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	RenderingServer.viewport_set_parent_viewport(window.get_viewport_rid(), RID())
	for part in [picture, buttons, canvas, screen]:
		RenderingServer.free_rid(part)
	screen = RID()
	RenderingServer.viewport_attach_to_screen(window.get_viewport_rid(), place_of_game(window), DisplayServer.MAIN_WINDOW_ID)

func place_of_game(window: Window) -> Rect2:
	return window.get_final_transform() * Rect2(Vector2.ZERO, window.get_visible_rect().size)

## Follows every change of the window. The engine shows the game by itself again after each one, so that is taken back every time.
func show_frame() -> void:
	var window := get_tree().root
	var game := window.get_viewport_rid()
	var whole := Rect2(Vector2.ZERO, window.size)
	if whole.size.x < 2 or whole.size.y < 2:
		return
	RenderingServer.viewport_attach_to_screen(game, Rect2(), DisplayServer.INVALID_WINDOW_ID)
	RenderingServer.viewport_set_size(screen, window.size.x, window.size.y)
	RenderingServer.viewport_attach_to_screen(screen, whole, DisplayServer.MAIN_WINDOW_ID)
	RenderingServer.canvas_item_clear(picture)
	RenderingServer.canvas_item_add_rect(picture, whole, Color.BLACK)
	RenderingServer.canvas_item_add_texture_rect(picture, place_of_game(window), RenderingServer.viewport_get_texture(game))
	RenderingServer.canvas_item_clear(buttons)
	RenderingServer.canvas_item_add_texture_rect(buttons, whole, RenderingServer.viewport_get_texture(get_viewport_rid()))

## The buttons are as fine as the rest of the picture.
func fit(window: Window) -> void:
	var units := Vector2i(area.size.round())
	var wanted := Vector2i(window.size) if window.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS else units
	if size != wanted:
		size = wanted
	if size_2d_override != units:
		size_2d_override = units
