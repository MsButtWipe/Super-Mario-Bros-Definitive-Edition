extends Control

var selected_index := 0

signal selected
signal custom_selected
signal cancelled
var active := false

@export var campaign_icons: Array[Texture] = []

var old_campaign := ""

@export var campaign := ["SMB1", "SMBLL", "SMBS", "SMBANN", "SMB35", "MARI0", "Custom"]

var campaign_jsons := {}

## Where Super Mario Bros. 35, mari0 and Custom Levels are in the list. The level packs follow.
const BATTLE := 4
const PORTALS := 5
const CUSTOM := 6
const ICONS := preload("res://Assets/Sprites/UI/CampaignIcons.png")
const ICON_WIDTH := 68

static var custom_pack := ""

## Whether the level packs behind Custom Levels can be chosen too.
var with_packs := true

func _ready() -> void:
	update()
	Global.level_theme_changed.connect(update)
	get_starting_position()
	handle_visuals()
	get_level_packs()

func update() -> void:
	for icon in campaign_icons:
		if icon is AtlasTexture:
			icon.atlas = ResourceSetter.get_resource(ICONS, null, false, false)
	# Resource packs made for older versions have two pictures less.
	var is_older: bool = campaign_icons[CUSTOM].atlas.get_width() < ICONS.get_width()
	if is_older:
		campaign_icons[BATTLE].atlas = ICONS
		campaign_icons[PORTALS].atlas = ICONS
	campaign_icons[CUSTOM].region.position.x = ICON_WIDTH * (CUSTOM - 2 * int(is_older))

func _process(_delta: float) -> void:
	if active:
		handle_input()
		handle_visuals()

func get_level_packs() -> void:
	Global.custom_campaigns.clear()
	
	var packs_path = Global.config_path.path_join("level_packs")
	for i in DirAccess.get_directories_at(packs_path):
		var json = JSONParser.parse_to_dict(packs_path.path_join(i + "/pack_info.json"))
		if json.is_empty():
			continue
		if (!json.has("number_of_worlds") || (json.has("number_of_worlds") && json["number_of_worlds"] == 0)):
			Global.log_error("Couldn't load level pack: \"%s\". Missing number of worlds." % i)
			continue
		else:
			Level.WORLD_COUNTS[i] = json.number_of_worlds
		if (!json.has("levels_per_world") || (json.has("levels_per_world") && json["levels_per_world"].is_empty())):
			Global.log_error("Couldn't load level pack: \"%s\". Missing levels per world." % i)
			continue
		if (!json.has("levels") || (json.has("levels") && json["levels"].is_empty())):
			Global.log_error("Couldn't load level pack: \"%s\". There are no levels listed." % i)
			continue

		Global.custom_campaign_jsons[i] = json
		Global.custom_campaigns.append(i)
		campaign.append(i)
		# A pack without a picture gets the one of Custom Levels.
		var icon_path: String = packs_path.path_join(i).path_join("icon.png")
		var icon := Image.load_from_file(icon_path) if FileAccess.file_exists(icon_path) else null
		campaign_icons.append(ImageTexture.create_from_image(icon) if icon != null else campaign_icons[CUSTOM])
		var title: Label = %Custom.duplicate()
		var pack_name = "???" if !json.has("name") else json["name"]
		var pack_author = "UNKNOWN" if !json.has("author") else json["author"]
		title.text = pack_name + "\n" + tr("GAMEBANANA_BY") + " " + pack_author
		if (json.has("text_colour")):
			title.add_theme_color_override("font_shadow_color", Color(json.text_colour))
		if (!(json.has("name") || json.has("author") || json.has("text_colour"))):
			# DawnLR: Those are essentials to have, the rest are just for information, so the level pack can proceed from here with a warning.
			Global.log_warning("There is missing information for level pack: \"%s\" " % i)
		%CampaignNames.add_child(title)

func handle_visuals() -> void:
	%Left.texture = campaign_icons[next_to(selected_index, -1)]
	%Right.texture = campaign_icons[next_to(selected_index, 1)]
	%Middle.texture = campaign_icons[selected_index]
	%BarLabel.text = generate_text()
	for i in %CampaignNames.get_child_count():
		%CampaignNames.get_child(i).visible = selected_index == i

func generate_text() -> String:
	var string := ""
	string += "◄"
	for i in range(choices()).filter(can_choose):
		if i == selected_index:
			string += "┼"
		else:
			string += "-"
	string += "►"
	return string

func open() -> void:
	old_campaign = Global.game_id()
	if Global.in_custom_campaign():
		old_campaign = Global.current_custom_campaign
	Global.current_game_mode = Global.GameMode.NONE
	get_starting_position()
	update()
	handle_visuals()
	show()
	await get_tree().process_frame
	active = true
	await selected
	hide()

func get_starting_position() -> void:
	if CustomLevelMenu.has_entered or selected_index == CUSTOM:
		selected_index = CUSTOM
	elif Global.in_custom_campaign():
		selected_index = campaign.find(Global.current_custom_campaign)
	else:
		selected_index = PORTALS if Global.portal_game else campaign.find(Global.game_id())
	if selected_index < 0 or selected_index >= choices() or not can_choose(selected_index):
		selected_index = 0

func choices() -> int:
	return campaign.size() if with_packs else mini(campaign.size(), CUSTOM + 1)

## The battle is not for several players on one device.
func can_choose(index: int) -> bool:
	return with_packs or index != BATTLE

func next_to(index: int, direction: int) -> int:
	index = wrapi(index + direction, 0, choices())
	return index if can_choose(index) else wrapi(index + direction, 0, choices())

func handle_input() -> void:
	if Global.multibind_action_just_pressed("ui_left"):
		selected_index = next_to(selected_index, -1)
		if Settings.file.audio.extra_sfx == 1:
			AudioManager.play_global_sfx("menu_move")
	if Global.multibind_action_just_pressed("ui_right"):
		selected_index = next_to(selected_index, 1)
		if Settings.file.audio.extra_sfx == 1:
			AudioManager.play_global_sfx("menu_move")
	Global.set_game(campaign[selected_index])
	if Global.multibind_action_just_pressed("ui_accept"):
		select()
	elif Global.multibind_action_just_pressed("ui_back"):
		close()
		Global.set_game(old_campaign)
		cancelled.emit()
		return

func select() -> void:
	CustomLevelMenu.has_entered = false
	Global.current_custom_campaign = ""
	var idx := 0
	for i in Settings.file.visuals.resource_packs:
		if i == Global.custom_pack:
			Settings.file.visuals.resource_packs.remove_at(idx)
		idx += 1
	if selected_index == CUSTOM:
		Global.set_game("SMB1")
		Global.transition_to_scene("res://Scenes/Levels/CustomLevelMenu.tscn")
		return
	elif selected_index > CUSTOM:
		Global.current_custom_campaign = campaign[selected_index]
	active = false
	Settings.file.game.campaign = Global.game_id()
	SaveManager.apply_save(SaveManager.load_save(campaign[selected_index]))
	if not Global.game_id() in ["SMBANN", "SMB35"] and Global.in_custom_campaign() == false:
		SpeedrunHandler.load_best_times()
	Settings.save_settings()
	var changed: bool = old_campaign != Global.game_id()
	if changed:
		Global.freeze_screen()
		ResourceSetter.cache.clear()
		ResourceSetterNew.clear_cache()
		ResourceGetter.cache.clear()
	if Global.in_custom_campaign():
		if Global.custom_campaign_jsons[Global.current_custom_campaign].has("resource_pack"):
			var pack = Global.custom_campaign_jsons[Global.current_custom_campaign].get("resource_pack", "")
			if pack == null:
				pack = ""
			Global.custom_pack = pack
		else:
			Global.custom_pack = ""
		Global.current_game_mode = Global.GameMode.CAMPAIGN
		if Global.custom_pack != "":
			if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(Global.config_path.path_join("resource_packs/" + Global.custom_pack))) == false:
				Global.log_error("Current campaign's resource pack was not found inside the resource packs folder.")
			else:
				Settings.file.visuals.resource_packs.push_front(Global.custom_pack)
		custom_selected.emit()
	else:
		Global.custom_pack = ""
		selected.emit()
	hide()
	if changed:
		# The title screen has already changed its look for the game's own campaigns.
		if Global.in_custom_campaign() or not old_campaign in Global.CAMPAIGNS:
			Global.update_theme()
		Global.get_node("Transition").hide()
		for i in 2:
			await get_tree().process_frame
		Global.close_freeze()
	if Global.in_custom_campaign():
		Global.current_campaign = "SMB1"

func close() -> void:
	CustomLevelMenu.has_entered = false
	active = false
	hide()
