extends Node
## Reads what the start needs beside a small moving picture. Without it, the window stood still for several seconds.
## It starts before the rest of the game, so it must not name any other script of it.

## Autoloads that are scenes can't be read under their own name before their turn, so this reads what they are made of.
const STARTING := ["res://Scenes/Prefabs/Global.tscn", "res://Scenes/Prefabs/Autoload/Settings.tscn", "res://Scenes/Prefabs/Autoload/AudioManager.tscn"]
const TITLE := "res://Scenes/Levels/TitleScreen.tscn"
const LONGEST := 30000

var icon: Texture2D = null
var kept: Array[Resource] = []
var layer: CanvasLayer = null
var picture: Node2D = null

func _init() -> void:
	# Other systems draw differently while they start, or show a picture of their own.
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		return
	icon = load("res://icon.png")
	var paths := parts()
	for path in paths:
		ResourceLoader.load_threaded_request(path)
	show_until_read(paths)
	for path in paths:
		kept.append(ResourceLoader.load_threaded_get(path))

func parts() -> Array[String]:
	var paths: Array[String] = [TITLE]
	for scene: String in STARTING:
		for part in ResourceLoader.get_dependencies(scene):
			var path: String = part.get_slice("::", 2) if part.contains("::") else part
			if ResourceLoader.exists(path) and not paths.has(path):
				paths.append(path)
	return paths

## The game doesn't run yet at this point, so this draws right to the window.
func show_until_read(paths: Array[String]) -> void:
	var viewport := RenderingServer.viewport_create()
	var canvas := RenderingServer.canvas_create()
	var item := RenderingServer.canvas_item_create()
	RenderingServer.viewport_attach_canvas(viewport, canvas)
	RenderingServer.canvas_item_set_parent(item, canvas)
	RenderingServer.viewport_set_active(viewport, true)
	var stop := Time.get_ticks_msec() + LONGEST
	while Time.get_ticks_msec() < stop and paths.any(is_reading):
		var size := DisplayServer.window_get_size()
		if size.x > 0 and size.y > 0:
			RenderingServer.viewport_set_size(viewport, size.x, size.y)
			RenderingServer.viewport_attach_to_screen(viewport, Rect2(Vector2.ZERO, size), DisplayServer.MAIN_WINDOW_ID)
			draw_on(item, size)
			RenderingServer.force_draw()
		DisplayServer.process_events()
		OS.delay_msec(8)
	RenderingServer.free_rid(item)
	RenderingServer.free_rid(canvas)
	RenderingServer.free_rid(viewport)

func is_reading(path: String) -> bool:
	return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS

## The game's icon, as in the very first picture, and three dots that hop.
func draw_on(item: RID, size: Vector2) -> void:
	var unit := minf(size.x / 256.0, size.y / 240.0)
	var middle := size / 2.0
	RenderingServer.canvas_item_clear(item)
	RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	RenderingServer.canvas_item_add_rect(item, Rect2(Vector2.ZERO, size), Color.BLACK)
	RenderingServer.canvas_item_add_texture_rect(item, Rect2(middle - Vector2(32, 32) * unit, Vector2(64, 64) * unit), icon.get_rid())
	for i in 3:
		var hop := maxf(0.0, sin(Time.get_ticks_msec() / 160.0 - i * 0.9)) * 6.0
		RenderingServer.canvas_item_add_rect(item, Rect2(middle + Vector2(-14 + i * 12, 48 - roundf(hop)) * unit, Vector2(4, 4) * unit), Color.WHITE)

## The same picture stays until the title screen is there.
func _ready() -> void:
	if icon == null:
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = CanvasLayer.new()
	layer.layer = 128
	picture = Node2D.new()
	layer.add_child(picture)
	add_child(layer)

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	# The very first start has something to read.
	if (scene != null and scene.name != &"Disclaimer") or get_node("/root/Settings").get("is_first_start"):
		layer.queue_free()
		kept.clear()
		icon = null
		set_process(false)
		return
	draw_on(picture.get_canvas_item(), picture.get_viewport_rect().size)
