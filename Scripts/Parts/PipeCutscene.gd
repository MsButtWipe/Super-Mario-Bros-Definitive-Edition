class_name PipeCutscene
extends Level

static var seen_cutscene := false

## Whether to leave out the scenes where nobody plays. Runs against the clock keep them, so that times stay comparable.
static func skips_cutscenes() -> bool:
	if Global.current_game_mode in [Global.GameMode.BATTLE, Global.GameMode.RACE]:
		return true
	return Settings.file.gameplay.get("skip_cutscenes", 0) == 1 \
		and not Global.current_game_mode in [Global.GameMode.MARATHON, Global.GameMode.MARATHON_PRACTICE, Global.GameMode.BOO_RACE]

func _enter_tree() -> void:
	Global.current_room_type = room_type
	if is_inside_tree():
		update_theme()

func _ready() -> void:
	Global.current_level = null
	seen_cutscene = true
	first_load = true
	$Music.play()

func update_next_level_info() -> void:
	pass

func go_to_level() -> void:
	first_load = true
	Global.transition_to_scene(LevelTransition.level_to_transition_to)

func play_pipe_sfx() -> void:
	AudioManager.play_sfx("pipe", $Player1.global_position)
