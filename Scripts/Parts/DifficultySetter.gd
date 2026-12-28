extends Node

func damage_style_changed(new_value := 0) -> void:
	Settings.file.difficulty.damage_style = new_value

func checkpoint_changed(new_value := 0) -> void:
	Settings.file.gameplay.checkpoint_style = new_value

func inf_lives_changed(new_value := 0) -> void:
	Settings.file.difficulty.inf_lives = new_value

func flag_lives_changed(new_value := 0) -> void:
	Settings.file.difficulty.flagpole_lives = new_value

func time_limit_changed(new_value := 0) -> void:
	Settings.file.difficulty.time_limit = new_value

func game_over_changed(new_value := 0) -> void:
	Settings.file.difficulty.game_over_behaviour = new_value

func backscroll_changed(new_value := 0) -> void:
	Settings.file.gameplay.back_scroll = new_value

func level_design_changed(new_value := 0) -> void:
	Settings.file.difficulty.level_design = new_value

func extra_checkpoints_changed(new_value := 0) -> void:
	Settings.file.difficulty.extra_checkpoints = new_value

func spiny_style_changed(new_value := 0) -> void:
	Settings.file.gameplay.spiny_style = new_value

func lakitu_style_changed(new_value := 0) -> void:
	Settings.file.gameplay.lakitu_style = new_value

func hammer_bro_style_changed(new_value := 0) -> void:
	Settings.file.gameplay.hammer_bro_style = new_value

func bowser_style_changed(new_value := 0) -> void:
	Settings.file.gameplay.bowser_style = new_value

func split_screen_changed(new_value := 0) -> void:
	Settings.file.gameplay.split_screen = new_value

func join_in_level_changed(new_value := 0) -> void:
	Settings.file.gameplay.join_in_level = new_value

func skip_cutscenes_changed(new_value := 0) -> void:
	Settings.file.gameplay.skip_cutscenes = new_value

func spin_jump_changed(new_value := 0) -> void:
	Settings.file.gameplay.spin_jump = new_value

func air_twirl_changed(new_value := 0) -> void:
	Settings.file.gameplay.air_twirl = new_value

func ground_pound_changed(new_value := 0) -> void:
	Settings.file.gameplay.ground_pound = new_value

func wall_jump_changed(new_value := 0) -> void:
	Settings.file.gameplay.wall_jump = new_value

func dive_changed(new_value := 0) -> void:
	Settings.file.gameplay.dive = new_value

func jump_buffer_changed(new_value := 0) -> void:
	Settings.file.gameplay.jump_buffer = new_value

func coyote_time_changed(new_value := 0) -> void:
	Settings.file.gameplay.coyote_time = new_value

func portal_gun_changed(new_value := 0) -> void:
	Settings.file.gameplay.portal_gun = new_value

func physics_style_changed(new_value := 0):
	Settings.file.gameplay.physics_style = new_value
	for player in get_tree().get_nodes_in_group("Players"):
		player.apply_character_physics()

func set_value(value_name := "", value := 0) -> void:
	{
		"damage_style": damage_style_changed,
		"checkpoint_style": checkpoint_changed,
		"inf_lives": inf_lives_changed,
		"flagpole_lives": flag_lives_changed,
		"game_over": game_over_changed,
		"game_over_behaviour": game_over_changed,
		"level_design": level_design_changed,
		"extra_checkpoints": extra_checkpoints_changed,
		"back_scroll": backscroll_changed,
		"physics_style": physics_style_changed,
		"split_screen": split_screen_changed,
		"join_in_level": join_in_level_changed,
		"skip_cutscenes": skip_cutscenes_changed,
		"spin_jump": spin_jump_changed,
		"air_twirl": air_twirl_changed,
		"ground_pound": ground_pound_changed,
		"wall_jump": wall_jump_changed,
		"dive": dive_changed,
		"jump_buffer": jump_buffer_changed,
		"coyote_time": coyote_time_changed,
		"portal_gun": portal_gun_changed
	}[value_name].call(value)
