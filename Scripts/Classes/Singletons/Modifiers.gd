extends Node
## Cheats and changes to the rules, chosen in the pause menu. Each game has them once all of its levels are done.
## They only work in the story and in custom levels: races, challenges and marathons are about being fair.

## This script may not name the classes of the player and the enemies, or scripts that use them. They need it to load themselves.

signal changed

const GROUPS := {
	"POWERS": ["lives", "invincible", "star", "power", "wings", "hammer", "rapid", "pits", "one_hit"],
	"PLAYER": ["run", "jump", "air_jumps", "gravity", "auto_run", "ice", "reversed", "walls"],
	"LEVEL": ["speed", "time", "coins", "frozen"],
	"PICTURE": ["flip", "colours", "effect", "dark", "invisible", "rainbow"],
}
## What can be chosen for each. Those that aren't listed are only off or on. The first one is the normal game.
const CHOICES := {
	"power": ["OFF", "SMALL", "BIG", "FIRE", "SUPERBALL"],
	"run": ["NORMAL", "SLOW", "FAST", "VERY_FAST"],
	"jump": ["NORMAL", "LOW", "HIGH", "VERY_HIGH"],
	"air_jumps": ["OFF", "1", "2", "ENDLESS"],
	"gravity": ["NORMAL", "MOON", "HEAVY"],
	"speed": ["100%", "50%", "75%", "125%", "150%", "200%", "300%"],
	"time": ["NORMAL", "STOPPED", "FAST"],
	"coins": ["1", "2", "5", "10"],
	"flip": ["OFF", "MIRRORED", "UPSIDE_DOWN", "BOTH"],
	"colours": ["NORMAL", "GREY", "GREEN", "SEPIA", "INVERTED"],
	"effect": ["OFF", "WAVES", "PIXELS", "TV"],
	"dark": ["OFF", "DIM", "DARK"],
	"invisible": ["OFF", "PLAYER", "ENEMIES", "BOTH"],
}
const POWERS := ["", "Small", "Big", "Fire", "Superball"]
const SPEEDS := [1.0, 0.5, 0.75, 1.25, 1.5, 2.0, 3.0]
const RUNS := [1.0, 0.6, 1.5, 2.0]
const JUMPS := [1.0, 0.75, 1.25, 1.6]
const GRAVITIES := [1.0, 0.6, 1.5]
const AIR_JUMPS := [0, 1, 2, 1 << 30]
const COINS := [1, 2, 5, 10]
const WORLDS := {"SMB1": 8, "SMBLL": 13, "SMBS": 8, "SMBANN": 8, "SMB35": 8, "MARI0": 8, "MARI0LL": 13, "MARI0S": 8}
const TICKS := 60
## LocalMultiplayer.Mode.VS
const RACE := 3
## Enough to get out of any hole.
const PIT_JUMP := 480.0
const RAPID_FRAMES := 6

## Whether anything was used since this game began. Its score then doesn't count as a high score.
var used := false
## In a level where they count. Worked out once for every step of the game.
var working := false
var finished_games: Dictionary[String, bool] = {}
var overlay := ColorRect.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Before the players, so that they never see an old state.
	process_physics_priority = -100
	# This has to lie above the level and below the numbers at the top. Both are on layer 1, where the first child is lowest.
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	overlay.material = ShaderMaterial.new()
	overlay.material.shader = preload("res://Resources/Modifiers.gdshader")
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.hide()
	layer.add_child(overlay)
	SaveManager.slot_changed.connect(func(): finished_games.clear())
	SaveManager.progress_saved.connect(look_for_finished_game)

# --- Who may use them ---

## Whether every level of a game was played and the last one beaten.
func is_finished(campaign: String) -> bool:
	if not finished_games.has(campaign):
		var path: String = SaveManager.save_path(campaign)
		finished_games[campaign] = FileAccess.file_exists(path) and is_complete(campaign, JSONParser.parse_to_dict(path))
	return finished_games[campaign]

static func is_complete(campaign: String, save: Dictionary) -> bool:
	if not save.get("GameWin", false):
		return false
	var levels: int = WORLDS[campaign] * 4
	var visited := str(save.get("LevelsVisited", ""))
	return visited.length() >= levels and not visited.left(levels).contains("0")

## Levels made by players belong to no game, so finishing any game is enough for them.
func can_use() -> bool:
	if get_node("/root/LocalMultiplayer").mode == RACE:
		return false
	match Global.current_game_mode:
		Global.GameMode.CAMPAIGN:
			if not Global.in_custom_campaign():
				return Global.CAMPAIGNS.has(Global.game_id()) and is_finished(Global.game_id())
		Global.GameMode.CUSTOM_LEVEL: pass
		_: return false
	return Global.CAMPAIGNS.any(is_finished)

func look_for_finished_game() -> void:
	var campaign: String = Global.game_id()
	if not Global.CAMPAIGNS.has(campaign) or Global.in_custom_campaign():
		return
	var before: bool = finished_games.get(campaign, true)
	finished_games.erase(campaign)
	if is_finished(campaign) and not before:
		Notice.show_text(tr("MODIFIERS_UNLOCKED"))

# --- What is chosen ---

func choices(key: String) -> Array:
	return CHOICES.get(key, ["OFF", "ON"])

func chosen(key: String) -> int:
	return clampi(int(Settings.file.modifiers.get(key, 0)), 0, choices(key).size() - 1)

func choose(key: String, choice: int) -> void:
	Settings.file.modifiers[key] = wrapi(choice, 0, choices(key).size())
	Settings.save_settings()
	changed.emit()

func turn_all_off() -> void:
	for key in Settings.file.modifiers:
		Settings.file.modifiers[key] = 0
	Settings.save_settings()
	changed.emit()

func count_on() -> int:
	return Settings.file.modifiers.keys().filter(func(key: String): return chosen(key) != 0).size()

## What counts right now: 0 is the normal game.
func value(key: String) -> int:
	return chosen(key) if working else 0

func is_on(key: String) -> bool:
	return value(key) != 0

## Also counts between two levels.
func has_infinite_lives() -> bool:
	return Settings.file.difficulty.inf_lives != 0 or (chosen("lives") != 0 and can_use())

func is_cheating() -> bool:
	return count_on() > 0 and can_use()

# --- Every step ---

func _physics_process(_delta: float) -> void:
	working = is_instance_valid(Global.current_level) and not Global.in_title_screen and can_use()
	if working and count_on() > 0:
		used = true
	update_speed()
	update_enemies()

## More or fewer steps each second, that each stay exactly as long as always. The physics then work out the same.
func update_speed() -> void:
	var speed: float = SPEEDS[value("speed")] if not get_tree().paused else 1.0
	var ticks := roundi(TICKS * speed)
	if Engine.physics_ticks_per_second != ticks:
		Engine.physics_ticks_per_second = ticks
		Engine.time_scale = speed

func update_enemies() -> void:
	var frozen := is_on("frozen")
	var unseen := value("invisible") in [2, 3]
	if not frozen and not unseen and not get_tree().has_group("ModifiedEnemies"):
		return
	for enemy in get_tree().get_nodes_in_group("Enemies"):
		# Fireballs and other things in the air belong to the group too, and shells have to keep sliding.
		if not "ignore_flag_die" in enemy or "is_friendly" in enemy:
			continue
		if frozen and not "can_kick" in enemy and not enemy.has_meta("frozen"):
			enemy.set_meta("frozen", [enemy.is_physics_processing(), enemy.is_processing()])
			enemy.set_physics_process(false)
			enemy.set_process(false)
			enemy.add_to_group("ModifiedEnemies")
		elif not frozen and enemy.has_meta("frozen"):
			enemy.set_physics_process(enemy.get_meta("frozen")[0])
			enemy.set_process(enemy.get_meta("frozen")[1])
			enemy.remove_meta("frozen")
		if unseen:
			enemy.modulate.a = 0.0
			enemy.add_to_group("ModifiedEnemies")
		elif enemy.is_in_group("ModifiedEnemies"):
			enemy.modulate.a = 1.0
		if not frozen and not unseen:
			enemy.remove_from_group("ModifiedEnemies")

func _process(_delta: float) -> void:
	var needed := working and (is_on("flip") or is_on("colours") or is_on("effect") or is_on("dark")) and is_instance_valid(Global.current_level)
	overlay.visible = needed
	if not needed:
		return
	var look: ShaderMaterial = overlay.material
	look.set_shader_parameter("mirrored", mirrored())
	look.set_shader_parameter("upside_down", upside_down())
	look.set_shader_parameter("colours", value("colours"))
	look.set_shader_parameter("effect", value("effect"))
	look.set_shader_parameter("dark", value("dark"))
	var size := get_viewport().get_visible_rect().size
	look.set_shader_parameter("size", size)
	var lights := PackedVector2Array()
	for player in get_tree().get_nodes_in_group("Players"):
		if player is CharacterBody2D and lights.size() < 8:
			# By its path, because naming it here would load the players before what they need.
			lights.append(get_node("/root/LocalMultiplayer").seen_at(player) - Vector2(0, 12))
	if lights.is_empty():
		return
	look.set_shader_parameter("light_count", lights.size())
	while lights.size() < 8:
		lights.append(lights[0])
	look.set_shader_parameter("lights", lights)

# --- For the player ---

## Called at the start of each step of every player.
func update_player(player: CharacterBody2D) -> void:
	var state: String = player.state_machine.state.name
	if is_on("walls") and state == "Normal":
		player.state_machine.transition_to("NoClip")
		player.set_meta("walls", true)
	elif not is_on("walls") and player.has_meta("walls"):
		player.remove_meta("walls")
		if state == "NoClip":
			player.state_machine.transition_to("Normal")
			player.can_hurt = true
	var unseen := value("invisible") in [1, 3]
	if unseen or player.has_meta("unseen"):
		player.sprite.self_modulate.a = 0.0 if unseen else 1.0
		if unseen:
			player.set_meta("unseen", true)
		else:
			player.remove_meta("unseen")
	if player.is_actually_on_floor():
		player.air_jumps = 0
	if player.is_dead or not state in ["Normal", "NoClip", "GroundPound", "Dive", "WallSlide"]:
		return
	keep_going(player, "star", "has_star", "star_meter", player.super_star)
	keep_going(player, "wings", "has_wings", "flight_meter", player.wing_get)
	keep_going(player, "hammer", "has_hammer", "hammer_meter", player.hammer_get)
	var power: String = POWERS[value("power")]
	if power != "" and player.power_state.state_name != power:
		player.power_state = player.get_node("PowerStates/" + power)
		Global.player_power_states[player.player_id] = str(player.power_state.get_index())
		player.handle_power_up_states(0)
		player.check_for_block()

## Starts something that normally runs out, and keeps it from doing so.
func keep_going(player: CharacterBody2D, key: String, has: String, meter: String, start: Callable) -> void:
	if is_on(key):
		if not player.get(has):
			start.call()
		player.set(meter, 10.0)
		player.set_meta(key, true)
	elif player.has_meta(key):
		player.remove_meta(key)
		player.set(meter, 0.0)

## A jump out of a hole, in place of losing a life.
func jump_out(player: CharacterBody2D) -> void:
	player.velocity.y = -PIT_JUMP * signf(player.gravity_vector.y)
	player.gravity = player.calculate_speed_param("JUMP_GRAVITY")
	# Letting go of the button doesn't make this one shorter.
	player.has_jumped = true
	player.jump_cancelled = true
	AudioManager.play_sfx("spring", player.global_position)

func can_jump_in_air(player: CharacterBody2D) -> bool:
	return player.air_jumps < AIR_JUMPS[value("air_jumps")]

func run_speed() -> float:
	return RUNS[value("run")]

func jump_speed() -> float:
	return JUMPS[value("jump")]

func gravity() -> float:
	return GRAVITIES[value("gravity")]

func coin_value() -> int:
	return COINS[value("coins")]

# --- The picture and the controls ---

func mirrored() -> bool:
	return value("flip") in [1, 3]

func upside_down() -> bool:
	return value("flip") in [2, 3]

## In a mirrored level, right is still right on the screen.
func swaps_sides() -> bool:
	return mirrored() != is_on("reversed")

func action_for(action: String) -> String:
	if working and swaps_sides():
		if action == "move_left":
			return "move_right"
		if action == "move_right":
			return "move_left"
	return action

## Where something in the level is seen, in the game's own pixels.
func seen_at(place: Vector2) -> Vector2:
	var size := get_viewport().get_visible_rect().size
	return Vector2(size.x - place.x if mirrored() else place.x, size.y - place.y if upside_down() else place.y)
