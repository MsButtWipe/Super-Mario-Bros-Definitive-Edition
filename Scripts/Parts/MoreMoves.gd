extends RefCounted
## The moves from Super Mario World Definitive Edition that can be turned on in the Moveset settings.
## The ground pound, the dive and sliding down a wall are states of the player in States/Player, and ExtraControls has their buttons.
## The Spin Jump and the Air Twirl were one move before 1.2.5.

const PORTAL_GUN := "res://Scripts/Parts/PortalGun.gd"
## Lower than a normal jump, as in Super Mario World.
const SPIN_HEIGHT := 0.9
## Crushing an enemy without holding a button hardly slows the fall, also as in Super Mario World.
const CRUSH_BOUNCE := 30.0
## Between the fireballs of a spin.
const SPIN_FIRE_TIME := 0.25
const POOF := 2
## In the air, the twirl holds the player up for a moment.
const TWIRL_TIME := 0.2
const TWIRL_PAUSE := 0.3
const TWIRL_FALL := 40.0
## The choice in the settings where the twirl shares the button of the Spin Jump.
const TWIRL_WITH_SPIN := 2
## Off a wall, and for how long the player can't steer back to it.
const KICK_SPEED := 150.0
const KICK_TIME := 0.15
## In steps, 60 of which are a second.
const COYOTE_TIME := 6
const JUMP_BUFFER := 10
const SPIN_LOOKS := ["Idle", "FaceForward", "Idle", "FaceForward"]
const SPIN_LOOK_TIME := 50
## Spikes, teeth and stone that a Spin Jump bounces off without getting hurt.
const SPIKY := ["Spiny", "SpikeTop", "PiranhaPlant", "FirePiranhaPlant", "StaticPiranhaPlant", "StaticFirePiranhaPlant", "Muncher", "Thwomp", "Pokey", "SideStepper"]

# --- Who may do what ---

## Races, challenges and marathons are about being fair.
static func is_allowed(option: String) -> bool:
	return Settings.file.gameplay.get(option, 0) != 0 and not is_fair_game()

static func is_fair_game() -> bool:
	return SpeedrunHandler.simulating_inputs or not Global.current_game_mode in [Global.GameMode.NONE, Global.GameMode.CAMPAIGN, Global.GameMode.LEVEL_EDITOR, Global.GameMode.CUSTOM_LEVEL]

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
	var step := player.get_physics_process_delta_time()
	player.kick_time = maxf(player.kick_time - step, 0)
	# On the way up there is nothing to hold up yet.
	if player.twirl_time <= 0 or player.actual_velocity_y() >= 0:
		player.twirl_time = maxf(player.twirl_time - step, -TWIRL_PAUSE)
	if player.is_actually_on_floor() and player.state_machine.state.name == "Normal":
		player.can_dive = true
		player.wall_kicked = false
		player.kick_time = 0.0
	if player.twirl_time > 0:
		if player.is_dead or player.in_water or player.flight_meter > 0 or player.is_actually_on_floor() or player.state_machine.state.name != "Normal":
			player.twirl_time = 0.0
		elif player.actual_velocity_y() > TWIRL_FALL:
			player.velocity.y = TWIRL_FALL * signf(player.gravity_vector.y)
	if not player.spinning:
		return
	if player.is_dead or player.in_water or player.flight_meter > 0 or player.state_machine.state.name != "Normal":
		player.spinning = false
	elif player.is_actually_on_floor() and player.actual_velocity_y() >= 0:
		player.spinning = false
	else:
		throw_while_spinning(player, step)

# --- Spin Jump and Air Twirl ---

static func wants_spin(player: CharacterBody2D) -> bool:
	return is_allowed("spin_jump") and Global.player_action_just_pressed("spin_jump", player.player_id) and is_free(player)

static func is_free(player: CharacterBody2D) -> bool:
	return not player.spring_bouncing and not player.in_water and player.flight_meter <= 0

static func spin_jump(player: CharacterBody2D) -> void:
	player.jump()
	# In a low tunnel there is no room to stand up and spin.
	if not has_room(player):
		return
	player.crouching = false
	player.velocity.y *= SPIN_HEIGHT
	player.spinning = true
	player.spin_fire = 0.0
	player.spin_side = player.direction
	AudioManager.kill_sfx(player.physics_params("JUMP_SFX", player.COSMETIC_PARAMETERS))
	AudioManager.play_sfx("shell_spin", player.global_position)

## Fire Mario throws to both sides in turn.
static func throw_while_spinning(player: CharacterBody2D, step: float) -> void:
	player.spin_fire -= step
	if player.spin_fire > 0 or player.power_state.state_name != "Fire" or player.physics_params("PROJ_TYPE", player.POWER_PARAMETERS) == "" or not player.can_fire_projectile():
		return
	player.spin_fire = SPIN_FIRE_TIME
	var facing: int = player.direction
	player.direction = player.spin_side
	player.throw_projectile()
	player.direction = facing
	player.spin_side = -player.spin_side

## Whether someone who crouches can stand up here.
static func has_room(player: CharacterBody2D) -> bool:
	return not player.crouching or not player.test_move(player.global_transform, Vector2.UP * 14 * player.gravity_vector.y)

## Either Jump once more in the air, or the Spin Jump button.
static func wants_twirl(player: CharacterBody2D) -> bool:
	if not is_allowed("air_twirl") or player.spinning or player.crouching or player.twirl_time > -TWIRL_PAUSE or not is_free(player):
		return false
	if Settings.file.gameplay.air_twirl == TWIRL_WITH_SPIN:
		return Global.player_action_just_pressed("spin_jump", player.player_id)
	return Global.player_action_just_pressed("jump", player.player_id) and not lands_soon(player)

## So close to the ground, Jump is meant for the next jump.
static func lands_soon(player: CharacterBody2D) -> bool:
	return player.actual_velocity_y() > 0 and player.test_move(player.global_transform, player.velocity * Vector2.DOWN * jump_buffer(player) / 60.0)

static func twirl(player: CharacterBody2D) -> void:
	player.twirl_time = TWIRL_TIME
	player.wall_kicked = false
	AudioManager.play_sfx("shell_spin", player.global_position)

# --- Dive and wall jump ---

static func can_dive(player: CharacterBody2D) -> bool:
	return player != null and is_allowed("dive") and player.can_dive and not player.spring_bouncing and not player.in_water and player.flight_meter <= 0

static func wants_dive(player: CharacterBody2D) -> bool:
	return can_dive(player) and Global.player_action_just_pressed("dive", player.player_id)

## Down in the air, or the button on the screen, which leaves Down free there.
static func wants_pound(player: CharacterBody2D) -> bool:
	return is_allowed("ground_pound") and (Global.player_action_just_pressed("ground_pound", player.player_id)
		or (Global.player_action_just_pressed("move_down", player.player_id) and not TouchControls.is_only_down(player.player_id)))

static func wants_slide(player: CharacterBody2D) -> bool:
	return is_allowed("wall_jump") and player.input_direction != 0 and player.actual_velocity_y() > 0 and player.kick_time <= 0 and not player.crouching \
		and not player.spinning and player.twirl_time <= 0 and not player.spring_bouncing and wall_beside(player) == player.input_direction

## Which side a wall that holds is on, or 0. The edges of the picture and other characters are none.
static func wall_beside(player: CharacterBody2D) -> int:
	for i in player.get_slide_collision_count():
		var collision := player.get_slide_collision(i)
		var wall := collision.get_collider()
		if absf(collision.get_normal().x) < 0.9 or wall is CharacterBody2D or not wall is Node or wall.get_parent().name == "CameraCenterJoint":
			continue
		return -int(signf(collision.get_normal().x))
	return 0

# --- Easier jumps ---

## For how many steps a jump that was pressed too early is remembered.
static func jump_buffer(player: CharacterBody2D) -> int:
	var usual: int = player.physics_params("JUMP_BUFFER")
	if is_fair_game():
		return usual
	return [0, usual, maxi(usual, JUMP_BUFFER)][clampi(int(Settings.file.gameplay.get("jump_buffer", 1)), 0, 2)]

## Holding either button makes a jump higher.
static func holds_jump(player: CharacterBody2D) -> bool:
	return Global.player_action_pressed("jump", player.player_id) or (player.spinning and Global.player_action_pressed("spin_jump", player.player_id))

## Characters from mods may have no pictures for the twirl, so they turn around with what they have.
static func show_spin(player: CharacterBody2D) -> void:
	for picture: String in ["AirTwirl", "SpinJump"]:
		if player.sprite.sprite_frames.has_animation(picture):
			player.play_animation(picture)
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

## The dive goes through whoever a stomp would beat, from any side. Returns whether that is all that should happen.
static func dive_into(player: CharacterBody2D, detection: Node) -> bool:
	var enemy := detection.owner
	if player.state_machine.state.name != "Dive" or not enemy is Enemy or enemy.scene_file_path.get_file().get_basename() in SPIKY:
		return false
	var hurts: Array = detection.player_stomped_on.get_connections()
	if hurts.is_empty() or hurts.any(func(connection): return connection.callable.get_method() == "damage_player"):
		return false
	if hit_enemy(player, detection):
		return true
	# Shells and those who take more than one hit get stomped, which ends the dive.
	player.state_machine.transition_to("Normal")
	detection.player_stomped_on.emit(player)
	return true

## A Spin Jump, ground pound or dive landed on something. Returns whether that is all that should happen.
static func hit_enemy(player: CharacterBody2D, detection: Node) -> bool:
	var pounding: bool = player.state_machine.state.name == "GroundPound"
	var enemy := detection.owner
	var diving: bool = player.state_machine.state.name == "Dive"
	if not (player.spinning or pounding or diving) or not enemy is Enemy or not detection is EnemyPlayerDetection:
		return false
	if player.spinning and enemy.scene_file_path.get_file().get_basename() in SPIKY:
		AudioManager.play_sfx("bump", player.global_position)
		player.enemy_bounce_off(false)
		return true
	# Shells get kicked, unless a Spin Jump crushes them, and whoever takes more than one hit gets stomped as always.
	var takes_more: bool = ("can_kick" in enemy and not player.spinning) or "health" in enemy or enemy.get("hit_count") not in [null, 1]
	var stomp: Array = detection.player_stomped_on.get_connections()
	if takes_more or stomp.is_empty() or stomp.any(func(connection): return connection.callable.get_method() == "damage_player"):
		return false
	if not detection.invincible_player_hit.get_connections().any(func(connection): return connection.callable.get_method() == "die_from_object"):
		return false
	# Nothing is left of whoever gets crushed but smoke.
	if player.spinning and enemy.get_node_or_null("GibSpawner") is GibSpawner:
		enemy.get_node("GibSpawner").gib_type = POOF
	detection.invincible_player_hit.emit(player)
	AudioManager.play_sfx("enemy_stomp", player.global_position)
	if pounding or diving:
		player.add_stomp_combo(false)
	elif holds_jump(player):
		player.enemy_bounce_off(true, false)
	else:
		player.add_stomp_combo(false)
		player.jump_cancelled = true
		player.velocity.y = -CRUSH_BOUNCE * signf(player.gravity_vector.y)
	return true
