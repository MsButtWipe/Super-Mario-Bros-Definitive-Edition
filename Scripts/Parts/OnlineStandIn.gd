class_name OnlineStandIn
extends Node2D
## Another online player, as seen in this level. Moves a moment behind what was received,
## so that the few updates each second look smooth.

const DELAY := 0.15
const JUMP_DISTANCE := 96.0
const SMOKE := preload("res://Scenes/Prefabs/Particles/SmokeParticle.tscn")
const FONT := preload("res://Resources/ThemedResources/FontMain.tres")

var sprite := PlayerSprite.new()
var label := Label.new()
var samples: Array[Dictionary] = []

func setup(player_name: String, colour: Color, state: Dictionary) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	z_index = -1
	var setter := ResourceSetterNew.new()
	sprite.add_child(setter)
	sprite.resource_setter = setter
	sprite.modulate.a = 0.75
	sprite.position.y = 1
	label.text = player_name.to_upper()
	label.modulate = colour
	label.add_theme_font_override("font", FONT)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.size = Vector2(160, 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sprite)
	add_child(label)
	look_like(state)
	add_sample(state)
	global_position_from(samples[0])

func add_sample(state: Dictionary) -> void:
	samples.append({"at": Time.get_ticks_msec() / 1000.0, "place": Vector2(float(state.get("x", 0)), float(state.get("y", 0))), "state": state})
	if samples.size() > 20:
		samples.pop_front()

func global_position_from(sample: Dictionary) -> void:
	position = sample.place

func _process(_delta: float) -> void:
	var time := Time.get_ticks_msec() / 1000.0 - DELAY
	while samples.size() > 1 and samples[1].at <= time:
		samples.pop_front()
	var from := samples[0]
	look_like(from.state)
	if samples.size() > 1 and from.place.distance_to(samples[1].place) < JUMP_DISTANCE:
		# After standing still the last update is old, so don't start moving from back then.
		var start := maxf(from.at, samples[1].at - 1.5 / OnlinePlay.SENDS_PER_SECOND)
		position = from.place.lerp(samples[1].place, clampf(inverse_lerp(start, samples[1].at, time), 0.0, 1.0))
	else:
		position = from.place

func look_like(state: Dictionary) -> void:
	var character := str(state.get("c", ""))
	# Someone else's own character isn't on this device.
	if not character in Player.CHARACTERS:
		character = "Mario"
	var power := str(clampi(int(state.get("s", 0)), 0, Player.POWER_STATES.size() - 1))
	if character != sprite.force_character or power != sprite.force_power_state:
		sprite.force_character = character
		sprite.force_power_state = power
		if sprite.is_node_ready():
			sprite.update()
			sprite.set_meta("wanted", &"")
	var animation := StringName(str(state.get("a", "Idle")))
	if sprite.sprite_frames != null and sprite.get_meta("wanted", &"") != animation:
		sprite.set_meta("wanted", animation)
		show_animation(animation)
	sprite.speed_scale = clampf(float(state.get("v", 1)), 0.0, 10.0)
	sprite.scale.x = -1.0 if int(state.get("f", 1)) < 0 else 1.0
	sprite.rotation_degrees = float(state.get("r", 0))
	label.position = Vector2(-80, -30 if power == "0" else -46)

func show_animation(animation: StringName) -> void:
	while not sprite.sprite_frames.has_animation(animation) and Player.ANIMATION_FALLBACKS.has(animation):
		animation = Player.ANIMATION_FALLBACKS[animation]
	if sprite.sprite_frames.has_animation(animation):
		sprite.play(animation)

func leave(with_smoke := false) -> void:
	if with_smoke and is_inside_tree():
		var smoke := SMOKE.instantiate()
		smoke.global_position = global_position - Vector2(0, 8)
		add_sibling(smoke)
		AudioManager.play_sfx("magic", global_position)
	queue_free()
