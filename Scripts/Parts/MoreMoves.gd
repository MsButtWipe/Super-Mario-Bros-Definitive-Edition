extends RefCounted
## The moves from Super Mario World Definitive Edition that can be turned on in the Gameplay settings.
## The ground pound itself is a state of the player, States/Player/GroundPound.gd, and ExtraControls has their buttons.

const PORTAL_GUN := "res://Scripts/Parts/PortalGun.gd"
## Lower than a normal jump, as in Super Mario World.
const SPIN_HEIGHT := 0.9
const SPIN_LOOKS := ["Idle", "FaceForward", "Idle", "FaceForward"]
const SPIN_LOOK_TIME := 50
## Spikes, teeth and stone that a spin jump bounces off without getting hurt.
const SPIKY := ["Spiny", "SpikeTop", "PiranhaPlant", "FirePiranhaPlant", "StaticPiranhaPlant", "StaticFirePiranhaPlant", "Muncher", "Thwomp", "Pokey", "SideStepper"]

# --- Who may do what ---

## Races, challenges and marathons are about being fair.
static func is_allowed(option: String) -> bool:
	return Settings.file.gameplay.get(option, 0) != 0 and not SpeedrunHandler.simulating_inputs \
		and Global.current_game_mode in [Global.GameMode.NONE, Global.GameMode.CAMPAIGN, Global.GameMode.LEVEL_EDITOR, Global.GameMode.CUSTOM_LEVEL]

static func has_portals() -> bool:
	if Global.portal_game and not SpeedrunHandler.simulating_inputs and (Global.portal_chamber > 0 or Global.current_game_mode in [Global.GameMode.CAMPAIGN,
			Global.GameMode.CHALLENGE, Global.GameMode.BOO_RACE, Global.GameMode.MARATHON, Global.GameMode.MARATHON_PRACTICE, Global.GameMode.RACE]):
		return true
	return is_allowed("portal_gun") and LocalMultiplayer.mode != LocalMultiplayer.Mode.VS

## Called at the start of each step of every player.
static func update(player: CharacterBody2D) -> void:
	if has_portals() and not player.is_dead and not player.has_node("PortalGun"):
		var gun: Node2D = load(PORTAL_GUN).new()
		gun.name = "PortalGun"
		player.add_child(gun)
	if not player.spinning:
		return
	if player.is_dead or player.in_water or player.flight_meter > 0 or player.state_machine.state.name != "Normal":
		player.spinning = false
	elif player.is_actually_on_floor() and player.actual_velocity_y() >= 0:
		if break_bricks(player):
			player.velocity.y = -player.physics_params("BOUNCE_SPEED") * 0.75 * signf(player.gravity_vector.y)
		else:
			player.spinning = false

# --- Spin jump ---

static func wants_spin(player: CharacterBody2D) -> bool:
	return is_allowed("spin_jump") and Global.player_action_just_pressed("spin_jump", player.player_id) and not player.spring_bouncing \
		and not player.in_water and player.flight_meter <= 0

static func spin_jump(player: CharacterBody2D) -> void:
	player.jump()
	# In a low tunnel there is no room to stand up and spin.
	if player.crouching and player.test_move(player.global_transform, Vector2.UP * 14 * player.gravity_vector.y):
		return
	player.crouching = false
	player.velocity.y *= SPIN_HEIGHT
	player.spinning = true
	AudioManager.kill_sfx(player.physics_params("JUMP_SFX", player.COSMETIC_PARAMETERS))
	AudioManager.play_sfx("shell_spin", player.global_position)

## Holding either button makes a jump higher.
static func holds_jump(player: CharacterBody2D) -> bool:
	return Global.player_action_pressed("jump", player.player_id) or (player.spinning and Global.player_action_pressed("spin_jump", player.player_id))

## Characters have no pictures for spinning, unless a mod brings some, so they turn around with what they have.
static func show_spin(player: CharacterBody2D) -> void:
	if player.sprite.sprite_frames.has_animation("SpinJump"):
		player.play_animation("SpinJump")
		return
	var look := (Time.get_ticks_msec() / SPIN_LOOK_TIME) % SPIN_LOOKS.size()
	var side: int = player.direction if look < 2 else -player.direction
	player.sprite.scale.x = side * player.gravity_vector.y
	player.play_animation(SPIN_LOOKS[look] if player.sprite.sprite_frames.has_animation(SPIN_LOOKS[look]) else "Idle")

# --- What gets hit ---

static func blocks_below(player: CharacterBody2D) -> Array:
	var found := []
	for i in player.get_slide_collision_count():
		var collision := player.get_slide_collision(i)
		var block := collision.get_collider()
		if block is Block and not block is NoteBlock and not block in found and collision.get_normal().dot(player.up_direction) > 0.7:
			found.append(block)
	return found

## Whether any brick below the player broke.
static func break_bricks(player: CharacterBody2D) -> bool:
	if not player.physics_params("CAN_BREAK_BRICKS"):
		return false
	var bricks := blocks_below(player).filter(func(block): return block is BrickBlock and block.item == null)
	for brick in bricks:
		brick.player_block_hit.emit(player)
	return not bricks.is_empty()

## A spin jump or ground pound landed on something. Returns whether that is all that should happen.
static func hit_enemy(player: CharacterBody2D, detection: Node) -> bool:
	var pounding: bool = player.state_machine.state.name == "GroundPound"
	var enemy := detection.owner
	if not (player.spinning or pounding) or not enemy is Enemy or not detection is EnemyPlayerDetection:
		return false
	if not pounding and enemy.scene_file_path.get_file().get_basename() in SPIKY:
		AudioManager.play_sfx("bump", player.global_position)
		player.enemy_bounce_off(false)
		return true
	# Shells get kicked, and whoever takes more than one hit gets stomped as always.
	var takes_more: bool = "can_kick" in enemy or "health" in enemy or enemy.get("hit_count") not in [null, 1]
	var stomp: Array = detection.player_stomped_on.get_connections()
	if takes_more or stomp.is_empty() or stomp.any(func(connection): return connection.callable.get_method() == "damage_player"):
		return false
	if not detection.invincible_player_hit.get_connections().any(func(connection): return connection.callable.get_method() == "die_from_object"):
		return false
	detection.invincible_player_hit.emit(player)
	AudioManager.play_sfx("enemy_stomp", player.global_position)
	if pounding:
		player.add_stomp_combo(false)
	else:
		player.enemy_bounce_off(true, false)
	return true
