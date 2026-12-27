extends EntityGenerator

@export_range(1, 8, 1) var wind_force := 4
@export_enum("Right" , "Left") var wind_direction := 0

static var warmed_up := false

func _ready() -> void:
	warm_up()
	await get_tree().create_timer(0.1, false).timeout
	get_parent().move_child(self, 0)

## The graphics card prepares the leaves when they are drawn for the first time, and that took a third of a second in
## the middle of the level. Now it happens while the level is still hidden, with leaves nobody can see.
func warm_up() -> void:
	if warmed_up:
		return
	warmed_up = true
	var leaves := GPUParticles2D.new()
	leaves.texture = $CanvasLayer/Left/Particles.texture
	leaves.material = $CanvasLayer/Left/Particles.material
	leaves.process_material = $CanvasLayer/Left/Particles.process_material
	leaves.amount = 1
	leaves.position = Vector2(32, 32)
	leaves.self_modulate.a = 0.01
	leaves.process_mode = Node.PROCESS_MODE_ALWAYS
	$CanvasLayer.add_child(leaves)
	await get_tree().create_timer(1.0).timeout
	leaves.queue_free()

func _physics_process(delta: float) -> void:
	[$CanvasLayer/Left, $CanvasLayer/Right][wind_direction].show()
	for i in [$CanvasLayer/Left/Particles, $CanvasLayer/Right/Particles]:
		i.emitting = active
		i.speed_scale = float(wind_force) / 4
		if i.amount != wind_force * 16:
			i.amount = wind_force * 16
	if active:
		for i: Player in get_tree().get_nodes_in_group("Players"):
			if i.spring_bouncing == false and i.is_on_wall() == false and i.state_machine.state.name in ["Normal", "Dive"]:
				i.simulated_velocity.x = wind_force * [1, -1][wind_direction]
				i.global_position.x += ((wind_force * 10) * [1, -1][wind_direction]) * delta
		if $SFX.is_playing() == false:
			$SFX.play()
	else:
		$SFX.stop()

func activate() -> void:
	if not active:
		active = true

func deactivate_all_generators() -> void:
	for i in get_tree().get_nodes_in_group("EntityGenerators"):
		i.active = false
		
