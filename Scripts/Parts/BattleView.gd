extends "res://Scripts/Parts/SplitScreen.gd"
## The level in the middle of a wide picture during Super Mario Bros. 35, so that everyone's previews fit on both sides.
## It works like a split screen with a single view.

const MIDDLE := Vector2(256, 240)

func _init() -> void:
	super()
	name = "BattleView"

func is_wanted() -> bool:
	if not Global.battle.shows_everyone() or Global.current_level != level or not level.is_node_ready() or DarknessEffect.current_effect != null:
		return false
	var handler := LocalMultiplayer.camera_handler()
	if handler == null or not handler.is_node_ready() or get_viewport().get_camera_2d() != handler.camera:
		return false
	return player_of(0) != null

## The size that the level is seen in, whatever the window is like.
func screen() -> Vector2:
	return MIDDLE

func update(delta: float) -> void:
	var whole := get_viewport().get_visible_rect().size
	var area: Rect2 = Global.battle.middle()
	groups = [[0]]
	zoom = 1.0
	places.assign([Rect2(area.position, MIDDLE)])
	watch(delta)
	panel.size = whole
	panel.show()
	blend.hide()
	for line in lines:
		line.hide()
	var view := views[0]
	view.sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if view.sub.size != Vector2i(MIDDLE):
		view.sub.size = Vector2i(MIDDLE)
	view.camera.global_position = limit(spots[0] + Vector2(MIDDLE.x * LOOK_AHEAD, 0), MIDDLE)
	if delta == 0.0:
		view.camera.reset_physics_interpolation()
	view.rect.position = places[0].position
	view.rect.size = MIDDLE
	view.rect.show()

## Someone who is lost stays in view, because nobody else is there.
func watch(delta: float) -> void:
	var player := player_of(0)
	if player != null and not player.is_dead:
		follow(0, delta)
