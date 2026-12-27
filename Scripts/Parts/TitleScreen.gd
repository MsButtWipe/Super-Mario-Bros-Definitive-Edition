class_name TitleScreen
extends Level

var selected_index := 0

var active := true
static var title_first_load = true
## Opens the online menu right away, after a custom level was chosen for it.
static var open_room := false

@onready var cursor = %Cursor

static var last_theme := "Overworld"
var last_campaign := "SMB1"
var has_achievements_to_unlock := false
@export var active_options: TitleScreenOptions = null

var account_button := AccountButton.new()
var account_menu := AccountMenu.new()
var import_menu := ImportMenu.new()
var gamebanana_menu := GameBananaMenu.new()
var update_menu := UpdateMenu.new()
var profile_menu: FormMenu = preload("res://Scripts/UI/ProfileMenu.gd").new()
var profile_entry: Label = null
var update_entry: Label = null
var multiplayer_menu := MultiplayerMenu.new()
var online_menu := OnlineMenu.new()
var ranked_entry: Label = null
var portal_menu: FormMenu = preload("res://Scripts/UI/PortalMenu.gd").new()
var playing_online := false
## The save is being picked for several players on this device.
var playing_local := false
## The save is being picked from the online room, so that's where to go back to.
var picking_save := false

var shown_look := []

var star_offset_x := 0
var star_offset_y := 0

func _enter_tree() -> void:
	Battle.leave()
	Race.leave()
	Global.current_room_type = room_type
	check_for_unlocked_achievements()
	Global.debugged_in = false
	var campaign_before: String = Global.current_campaign
	Global.set_game(Settings.file.game.campaign)
	if (Global.current_campaign in Global.CAMPAIGNS) == false:
		Global.current_campaign = "SMB1"
	if Global.current_campaign != campaign_before:
		forget_looks()
	# Someone else's save was only borrowed.
	SaveManager.saves_progress = true
	Global.in_title_screen = true
	Global.current_game_mode = Global.GameMode.NONE
	last_campaign = Global.game_id()
	title_first_load = false

func _ready() -> void:
	setup_stars()
	%DevBuildWarning.visible = Global.is_snapshot
	Global.level_theme_changed.connect(setup_stars)
	DiscoLevel.in_disco_level = false
	get_tree().paused = false
	AudioManager.stop_all_music()
	AudioManager.stop_music_override(AudioManager.MUSIC_OVERRIDES.NONE, true)
	Global.reset_values()
	Global.second_quest = false
	SpeedrunHandler.timer = 0
	SpeedrunHandler.timer_active = false
	SpeedrunHandler.show_timer = false
	SpeedrunHandler.ghost_active = false
	SpeedrunHandler.ghost_enabled = false
	Global.player_ghost.apply_data()
	get_tree().call_group("PlayerGhosts", "delete")
	Global.current_level = null
	if OnlinePlay.in_room() and not Global.in_custom_campaign():
		# What was played there wasn't always this save.
		SaveManager.apply_save(SaveManager.load_save(Global.current_campaign))
	Global.world_num = clamp(Global.world_num, 1, get_world_count())
	update_title()
	setup_account()
	setup_updates()
	setup_profiles()
	setup_multiplayer()
	setup_battle()
	setup_race()
	setup_portals()
	TouchMenuLayout.add_to_title(self)
	if OnlinePlay.in_room():
		OnlinePlay.back_in_lobby()
	if OnlinePlay.in_room() or open_room:
		open_room = false
		%Options1.active = false
		open_lobby()

## Pictures and sounds that belong to another game.
func forget_looks() -> void:
	ResourceSetter.cache.clear()
	ResourceSetterNew.clear_cache()
	ResourceGetter.cache.clear()

func setup_multiplayer() -> void:
	LocalMultiplayer.stop()
	LocalMultiplayer.last_game = {}
	multiplayer_menu.local_comes_later = true
	multiplayer_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(multiplayer_menu)
	multiplayer_menu.closed.connect(%Options1.open)
	multiplayer_menu.solo_chosen.connect(choose_save.bind(false))
	multiplayer_menu.local_chosen.connect(choose_save.bind(true))
	multiplayer_menu.ready_to_play.connect(open_multiplayer_story)
	online_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(online_menu)
	multiplayer_menu.online_chosen.connect(open_lobby)
	online_menu.closed.connect(lobby_closed)
	online_menu.ready_to_play.connect(open_online_story)
	online_menu.save_wanted.connect(pick_save)
	online_menu.joining_in.connect(join_online_game)
	online_menu.level_wanted.connect(Global.transition_to_scene.bind("res://Scenes/Levels/CustomLevelMenu.tscn"))
	$CanvasLayer/AllNightNippon/WorldSelect.cancelled.disconnect(%Options1.open)
	$CanvasLayer/AllNightNippon/WorldSelect.cancelled.connect(disco_levels_closed)

## The number that makes the logo the one of Super Mario Bros. 35.
var battle_logo := Sprite2D.new()

func setup_battle() -> void:
	battle_logo.texture = preload("res://Assets/Sprites/UI/Title35.png")
	battle_logo.position = Vector2(58, -30)
	$Logo.add_child(battle_logo)
	battle_logo.visible = Global.current_campaign == Battle.CAMPAIGN
	Battle.menu.closed.connect(battle_closed)

var portal_logo := Sprite2D.new()

func setup_portals() -> void:
	portal_logo.texture = preload("res://Assets/Sprites/UI/TitleMari0.png")
	portal_logo.position = Vector2(-1, 0)
	$Logo.add_child(portal_logo)
	portal_logo.visible = Global.portal_game
	portal_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(portal_menu)
	portal_menu.closed.connect(portals_closed)
	setup_ways()

func open_portals() -> void:
	%Options2.show()
	active_options = %Options2
	portal_menu.open()

func portals_closed() -> void:
	%Options2.open()

# --- The ways to play a game ---

var portal_stories := TitleScreenOptions.new()
## Which way of mari0 the story is being chosen for.
var chosen_way := ""

const STORY_NAMES := {"MARI0": "CAMPAIGN_SMB1", "MARI0LL": "PORTAL_LOST_LEVELS", "MARI0S": "PORTAL_SPECIAL"}

## mari0 has one more than the others, so the entries are told apart by their names and not by their places.
func setup_ways() -> void:
	var ways: TitleScreenOptions = %Options2
	var chambers: Label = ways.get_node("Story").duplicate()
	chambers.name = "Chambers"
	chambers.text = "PORTAL_CHAMBERS"
	ways.get_node("Story").add_sibling(chambers)
	# In place of what the scene connects.
	for number in range(1, 6):
		for connection in ways.get_signal_connection_list("option_%d_selected" % number):
			connection.signal.disconnect(connection.callable)
		ways.connect("option_%d_selected" % number, way_chosen)
	ways.closed.disconnect(%Options1.open)
	ways.closed.connect(ways_closed)
	for menu: Array in [[$CanvasLayer/ChallengeOptions, "closed"], [$CanvasLayer/MarathonMode/MarathonSelect, "cancelled"]]:
		menu[0].disconnect(menu[1], ways.open)
		menu[0].connect(menu[1], back_to_ways)
	for more: Array in [["Play", "MENU_ONLINE_PLAY"], ["Ranked", "MENU_RANKED"]]:
		var entry: Label = ways.get_node("Story").duplicate()
		entry.name = more[0]
		entry.text = more[1]
		ways.get_node("Story").add_sibling(entry)
	setup_portal_stories(ways)
	setup_ranked()
	arrange_ways()

## The levels of All Night Nippon that are played for a rank. Alone, they are one of the challenges.
func setup_ranked() -> void:
	var challenges: TitleScreenOptions = $CanvasLayer/ChallengeOptions
	ranked_entry = challenges.options[1].duplicate()
	ranked_entry.name = "Ranked"
	ranked_entry.text = "MENU_RANKED"
	challenges.options[1].add_sibling(ranked_entry)
	challenges.option_3_selected.connect(open_disco_levels)
	arrange_challenges()

func arrange_challenges() -> void:
	var challenges: TitleScreenOptions = $CanvasLayer/ChallengeOptions
	var is_there: bool = Global.current_campaign == "SMBANN"
	if is_there == challenges.options.has(ranked_entry) and is_there == ranked_entry.visible:
		return
	ranked_entry.visible = is_there
	challenges.options.erase(ranked_entry)
	challenges.selected_index = 0
	if is_there:
		challenges.options.append(ranked_entry)
	for layout in find_children("*", "", false, false):
		if layout is TouchMenuLayout:
			layout.start_over()

## A list that looks like the others.
func setup_portal_stories(ways: TitleScreenOptions) -> void:
	portal_stories.name = "PortalStories"
	for property in ["custom_minimum_size", "anchor_left", "anchor_top", "anchor_right", "anchor_bottom", "offset_left", "offset_top", "offset_right",
			"offset_bottom", "grow_horizontal", "grow_vertical", "size_flags_horizontal", "size_flags_vertical", "alignment"]:
		portal_stories.set(property, ways.get(property))
	portal_stories.add_theme_constant_override("separation", 0)
	portal_stories.hide()
	ways.add_sibling(portal_stories)
	portal_stories.title_screen_parent = self
	for id: String in STORY_NAMES:
		var entry: Label = ways.get_node("Story").duplicate()
		entry.name = id
		entry.text = STORY_NAMES[id]
		portal_stories.add_child(entry)
		portal_stories.options.append(entry)
	portal_stories.add_child(ways.get_node("Buffer").duplicate())
	for number in range(1, 4):
		portal_stories.connect("option_%d_selected" % number, portal_story_chosen)
	portal_stories.closed.connect(portal_stories_closed)

var arranged := false

func arrange_ways() -> void:
	var ways: TitleScreenOptions = %Options2
	var together := playing_local or playing_online
	var wanted := ["Story", "Challenges", "Marathon", "Race"]
	if Global.current_campaign == Battle.CAMPAIGN:
		wanted = ["Play"]
	elif Global.current_campaign == "SMBANN" and together:
		wanted = ["Story", "Ranked"]
	elif Global.portal_game:
		wanted = ["Story", "Chambers", "Challenges", "Marathon", "Race"]
		# The rest is only for one player, and races between several start elsewhere.
		if together:
			wanted = ["Story", "Chambers"]
	var entries: Array[Label] = []
	for entry in ways.get_children():
		if entry is Label:
			entry.visible = str(entry.name) in wanted
			if entry.visible:
				entries.append(entry)
	if entries == ways.options and arranged:
		return
	arranged = true
	ways.options = entries
	ways.selected_index = 0
	var layouts := find_children("*", "", false, false).filter(func(node): return node is TouchMenuLayout)
	for layout: TouchMenuLayout in layouts:
		layout.put_back()
	fit_below_logo(ways)
	center_alone(ways, ways.get_node("Play"))
	for layout: TouchMenuLayout in layouts:
		layout.start_over()

## Three entries fit between the logo and the ground as they are, more have to sit closer together.
func fit_below_logo(menu: TitleScreenOptions) -> void:
	var rows := menu.get_children().filter(func(child): return child is Label and child.visible).size()
	menu.add_theme_constant_override("separation", 0 if rows < 4 else -4 if rows == 4 else -6)
	# Keeps the last one off the ground.
	menu.get_node("Buffer").custom_minimum_size.y = 16 if rows < 4 else 20

## The only entry stands in the middle, between the logo and the ground.
func center_alone(menu: TitleScreenOptions, entry: Label) -> void:
	var alone := entry.visible
	entry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if alone else Control.SIZE_SHRINK_BEGIN
	menu.offset_left = -178.0 if alone else -36.0
	menu.offset_right = 178.0 if alone else 320.0
	if alone:
		menu.get_node("Buffer").custom_minimum_size.y = 30

func open_ways() -> void:
	arrange_ways()
	%Options1.close()
	%Options2.open()

func way_chosen() -> void:
	var ways: TitleScreenOptions = %Options2
	var way := str(ways.options[ways.selected_index].name)
	match way:
		"Race": open_race()
		"Play": open_battle()
		"Ranked": open_disco_levels()
		"Chambers": open_portals()
		_:
			if Global.portal_game:
				ask_portal_story(way)
			else:
				open_way(way)

func open_way(way: String) -> void:
	match way:
		"Story": open_story_menu()
		"Challenges":
			%Options2.close()
			arrange_challenges()
			$CanvasLayer/ChallengeOptions.open()
		"Marathon": $CanvasLayer/MarathonMode/MarathonSelect.open()

## Out of the menus that are behind an entry.
func back_to_ways() -> void:
	if Global.portal_game:
		ask_portal_story(chosen_way)
	else:
		%Options2.open()

func ways_closed() -> void:
	if playing_local or playing_online:
		leave_multiplayer_story()
	else:
		%Options1.open()

## The levels of which game to take the portal gun to.
func ask_portal_story(way: String) -> void:
	chosen_way = way
	%Options1.close()
	%Options2.close()
	portal_stories.selected_index = maxi(STORY_NAMES.keys().find(Global.game_id()), 0)
	portal_stories.open()

func portal_story_chosen() -> void:
	var id := str(portal_stories.options[portal_stories.selected_index].name)
	if id != Global.game_id():
		Global.freeze_screen()
		forget_looks()
		Global.set_game(id)
		last_campaign = id
		Settings.file.game.campaign = id
		Settings.save_settings()
		await update_title()
		Global.get_node("Transition").hide()
		for i in 2:
			await get_tree().process_frame
		Global.close_freeze()
	SpeedrunHandler.load_best_times()
	# That one opens in front of these.
	if chosen_way != "Marathon":
		portal_stories.close()
	open_way(chosen_way)

func portal_stories_closed() -> void:
	# Against each other there is only the story.
	if (playing_local or playing_online) and LocalMultiplayer.mode != LocalMultiplayer.Mode.COOP:
		leave_multiplayer_story()
	else:
		%Options2.open()

## The fourth way to play, next to Story, Challenges and Marathon.
func setup_race() -> void:
	var entry: Label = %Options2.options[2].duplicate()
	entry.name = "Race"
	entry.text = "MENU_RACE"
	%Options2.options[2].add_sibling(entry)
	%Options2.options.append(entry)
	%Options2.option_4_selected.connect(open_race)
	multiplayer_menu.race_chosen.connect(open_race)
	online_menu.race_wanted.connect(open_race)
	Race.called.connect(race_called)
	Race.menu.closed.connect(race_closed)
	Race.menu.visibility_changed.connect(race_menu_shown)

func open_race() -> void:
	show_first_menu()
	Race.menu.open()

var was_elsewhere := false

## Another player's race covers whatever is open here.
func race_called() -> void:
	was_elsewhere = OnlinePlay.in_room() and not online_menu.visible and not Race.menu.visible
	online_menu.hide()
	show_first_menu()

## Nothing behind it hears the buttons.
func race_menu_shown() -> void:
	$CanvasLayer.process_mode = Node.PROCESS_MODE_DISABLED if Race.menu.visible else Node.PROCESS_MODE_INHERIT

func race_closed() -> void:
	if was_elsewhere:
		# Some other menu is still open here.
		Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")
	elif OnlinePlay.in_room():
		open_lobby()
	elif playing_local:
		LocalMultiplayer.stop()
		multiplayer_menu.open_modes()
	else:
		open_ways()

func open_battle() -> void:
	show_first_menu()
	Battle.menu.open()

func battle_closed() -> void:
	open_ways()

func open_disco_levels() -> void:
	Global.current_game_mode = Global.GameMode.DISCO
	Global.second_quest = false
	show_first_menu()
	$CanvasLayer/AllNightNippon/WorldSelect.open()

func disco_levels_closed() -> void:
	Global.current_game_mode = Global.GameMode.NONE
	if playing_online or playing_local:
		open_ways()
	else:
		%Options1.hide()
		$CanvasLayer/ChallengeOptions.open()

func open_lobby() -> void:
	if OnlinePlay.hosting:
		OnlinePlay.tell_rules()
	# The room lets everyone choose a character, also their own ones.
	$CanvasLayer/StoryMode/ContinueUnbeatenGame/CharacterSelect.get_custom_characters()
	online_menu.open()

## Its entries stay in view behind the other menus.
func show_first_menu() -> void:
	%Options2.close()
	%Options1.show()
	active_options = %Options1

func lobby_closed() -> void:
	if not OnlinePlay.in_room():
		OnlinePlay.chosen_level = {}
	show_first_menu()
	if OnlinePlay.in_room():
		%Options1.open()
	else:
		multiplayer_menu.open()

## The first entry. In a room, everything goes on from there.
func play_chosen() -> void:
	if OnlinePlay.in_room():
		open_lobby()
	else:
		multiplayer_menu.open()

func choose_save(for_several: bool) -> void:
	LocalMultiplayer.stop()
	playing_local = for_several
	# Level packs are for one player.
	%CampaignSelect.with_packs = not for_several
	$CanvasLayer/SaveSlotSelect.open()

func pick_save() -> void:
	OnlinePlay.chosen_level = {}
	picking_save = true
	playing_local = false
	%CampaignSelect.with_packs = true
	show_first_menu()
	$CanvasLayer/SaveSlotSelect.open()

func save_slot_cancelled() -> void:
	if picking_save:
		picking_save = false
		open_lobby()
	else:
		multiplayer_menu.open()

func open_online_story() -> void:
	if not OnlinePlay.chosen_level.is_empty():
		if OnlinePlay.pick_level(OnlinePlay.chosen_level):
			CustomLevelMenu.play_shared(OnlinePlay.chosen_level)
		else:
			open_lobby()
		return
	# These have no story to continue.
	if Global.in_custom_campaign():
		pick_save()
		return
	if Global.current_campaign == Battle.CAMPAIGN:
		Battle.begin()
		if not OnlinePlay.hosting:
			open_lobby()
		return
	playing_online = true
	%Options1.close()
	open_multiplayer_story()

## Plays along with the save that someone else in the room picked.
func join_online_game() -> void:
	var game := OnlinePlay.game_now()
	while Global.transitioning_scene:
		await get_tree().process_frame
	if game.c == OnlinePlay.CUSTOM:
		CustomLevelMenu.play_shared(OnlinePlay.shared_level)
		return
	if Global.game_id() != game.c:
		forget_looks()
	Settings.file.visuals.resource_packs.erase(Global.custom_pack)
	Global.custom_pack = ""
	Global.current_custom_campaign = ""
	Global.set_game(game.c)
	Global.current_game_mode = Global.GameMode.DISCO if game.get("d", false) else Global.GameMode.CAMPAIGN
	Global.clear_saved_values()
	Global.second_quest = game.q
	Global.world_num = game.w
	Global.level_num = game.l
	Global.lives = game.n
	Global.coins = game.o
	Global.score = game.s
	SaveManager.saves_progress = false
	enter_level()

func open_multiplayer_story() -> void:
	if Global.current_campaign == "SMBANN":
		open_ways()
		return
	if Global.portal_game:
		# The chambers are solved together, not against each other.
		if LocalMultiplayer.mode == LocalMultiplayer.Mode.COOP:
			open_ways()
		else:
			ask_portal_story("Story")
		return
	open_story_menu()

func open_story_menu() -> void:
	%Options1.close()
	%Options2.close()
	get_highscore()
	%StoryOptions.open()

func setup_account() -> void:
	GameBanana.needs_reload = false
	# These are always there, invisibly covering the screen, so let the mouse through.
	for cover: Control in [$CanvasLayer/QuitDialog, %AchievementUnlock]:
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for part: Control in cover.find_children("*", "Control", true, false):
			part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Extras.add_child(account_button)
	%Extras.move_child(account_button, %Extras.options.back().get_index() + 1)
	%Extras.options.append(account_button)
	%Extras.option_3_selected.connect(account_menu.open)
	account_button.pressed.connect(account_button_clicked)
	account_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(account_menu)
	account_menu.closed.connect(%Extras.open)
	import_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(import_menu)
	account_menu.devices_chosen.connect(import_menu.open)
	import_menu.closed.connect(account_menu.open)
	var entry: Label = %Extras.options[0].duplicate()
	entry.name = "GameBanana"
	entry.text = "GameBanana"
	account_button.add_sibling(entry)
	%Extras.options.append(entry)
	%Extras.option_4_selected.connect(gamebanana_menu.open)
	gamebanana_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(gamebanana_menu)
	gamebanana_menu.closed.connect(%Extras.open)
	SaveManager.slot_changed.connect(slot_changed)
	AccountManager.changed.connect(show_notices)
	show_notices()
	AccountManager.sync()
	ImportTransfer.keep_up()

func setup_updates() -> void:
	update_entry = %Extras.options[0].duplicate()
	update_entry.name = "Updates"
	%Extras.options.back().add_sibling(update_entry)
	%Extras.options.append(update_entry)
	fit_below_logo(%Extras)
	%Extras.option_5_selected.connect(update_menu.open)
	update_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(update_menu)
	update_menu.closed.connect(%Extras.open)
	Updater.changed.connect(show_notices)
	show_notices()
	Updater.check()
	get_tree().create_timer(2).timeout.connect(GamePatch.works)

## Below Extras: whose profile this is.
func setup_profiles() -> void:
	profile_entry = %Options1.options[0].duplicate()
	profile_entry.name = "Profile"
	%Options1.options.back().add_sibling(profile_entry)
	%Options1.options.append(profile_entry)
	fit_below_logo(%Options1)
	%Options1.option_4_selected.connect(profile_menu.open)
	profile_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	$CanvasLayer.add_child(profile_menu)
	profile_menu.closed.connect(profile_menu_closed)
	show_notices()

func profile_menu_closed() -> void:
	show_notices()
	%Options1.open()

func account_button_clicked() -> void:
	if %Extras.active:
		%Extras.selected_index = %Extras.options.find(account_button)
		%Extras.option_selected()

## The language can be changed while this menu is behind the settings.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		show_notices()

## Points the way to the Account entry when it needs a decision, and to Updates when there is one.
func show_notices() -> void:
	var update := Updater.is_available()
	$"CanvasLayer/Options1/Quit Game".text = tr("MENU_EXTRAS") + (" !" if update or not AccountManager.conflict.is_empty() else "")
	if update_entry != null:
		update_entry.text = tr("UPDATE_TITLE") + (" !" if update else "")
	if profile_entry != null:
		profile_entry.text = tr("PROFILE_ENTRY").replace("{NAME}", SaveManager.profile_name().left(preload("res://Scripts/UI/ProfileMenu.gd").NAME_LENGTH))

## Another slot was chosen, or this one was replaced by the account's progress.
func slot_changed() -> void:
	# Stars earned elsewhere aren't new here, so they shouldn't be announced.
	AchievementMenu.unlocked_achievements = Global.achievements
	setup_stars()
	update_title()

## What the pictures of this screen depend on.
func look() -> Array:
	return [Global.game_id(), Global.world_num, Global.level_theme, Global.theme_time, Global.player_characters.duplicate(),
		Settings.file.visuals.resource_packs.duplicate(), hash(ResourceSetterNew.pack_configs)]

func update_title() -> void:
	battle_logo.visible = Global.current_campaign == Battle.CAMPAIGN
	portal_logo.visible = Global.portal_game
	SaveManager.apply_save(SaveManager.load_save(Global.current_campaign))
	level_id = Global.level_num - 1
	world_id = Global.world_num
	if shown_look == look():
		return
	# Most of the pictures belong to menus that aren't open.
	Global.hidden_ones_later = true
	update_theme()
	Global.hidden_ones_later = false
	shown_look = look()
	await get_tree().physics_frame
	$LevelBG.time_of_day = ["Day", "Night"].find(Global.theme_time)
	$LevelBG.update_visuals()

func play_bgm() -> void:
	if has_achievements_to_unlock:
		await get_tree().create_timer(3, false).timeout
		has_achievements_to_unlock = false
	if Settings.file.audio.menu_bgm == 1:
		await get_tree().physics_frame
		if not $BGM.is_playing():
			$BGM.play()

## Without the "Definitive" sign, the other one hangs where the middle of both was: half of the lower sign's 40 pixels further down.
func show_subtitle(shown: bool) -> void:
	$Logo/Logo2.visible = shown
	$Logo.position.y = -120.0 if shown else -100.0

func _process(_delta: float) -> void:
	Global.can_time_tick = false
	show_subtitle(Settings.file.visuals.subtitle != 0)
	# A mod that finished in the background only shows up in the lists after loading this screen again.
	if GameBanana.needs_reload and GameBanana.busy_mod == 0 and %Options1.active and not Global.transitioning_scene:
		GameBanana.needs_reload = false
		Global.transition_to_scene("res://Scenes/Levels/TitleScreen.tscn")
	AccountManager.can_replace_progress = %Options1.active or %Extras.active or account_menu.visible
	var entry := active_options.options[active_options.selected_index]
	cursor.global_position = entry.global_position + Vector2(-10 if entry.size.y > 20 else -8, roundf(entry.size.y / 2) - 4)
	$BGM.stream_paused = Settings.file.audio.menu_bgm == 0
	if $BGM.is_playing() == false and Settings.file.audio.menu_bgm == 1 and has_achievements_to_unlock == false:
		$BGM.play()

func save_slot_selected() -> void:
	setup_stars()
	await update_title()
	%CampaignSelect.open()

func campaign_selected() -> void:
	var for_room := picking_save
	picking_save = false
	if not for_room:
		$CanvasLayer/Options1.close()
	if last_campaign != Global.game_id():
		last_campaign = Global.game_id()
		await update_title()
	if for_room:
		open_lobby()
		return
	if playing_local:
		show_first_menu()
		multiplayer_menu.open_modes()
		return
	open_ways()

func open_story_options() -> void:
	if Global.game_beaten:
		%QuestSelect.open()
		await %QuestSelect.selected
	$CanvasLayer/StoryMode/StoryOptions.selected_index = 1
	%Options2.close()
	$CanvasLayer/StoryMode/StoryOptions/HighScore.text = "Top- " + str(Global.high_score).pad_zeros(6)
	$CanvasLayer/Options1.close()
	$CanvasLayer/StoryMode/StoryOptions.open()

func continue_story() -> void:
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	if Global.game_beaten or Global.debug_mode:
		go_back_to_first_level()
		$CanvasLayer/StoryMode/QuestSelect.open()
	else:
		$CanvasLayer/StoryMode/NoBeatenCharSelect.open()

func custom_campaign_continue_selected() -> void:
	SaveManager.apply_save(SaveManager.load_save(Global.current_custom_campaign))
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	$CanvasLayer/StoryMode/CustomCampaign2/WorldSelect.custom_campaign_json = Global.custom_campaign_jsons[Global.current_custom_campaign]
	$CanvasLayer/StoryMode/CustomCampaign2/LevelSelect.custom_campaign_json = Global.custom_campaign_jsons[Global.current_custom_campaign]
	if Global.game_beaten or Global.debug_mode or Global.custom_campaign_jsons[Global.current_custom_campaign].get("force_level_select", false):
		$CanvasLayer/StoryMode/CustomCampaign2/WorldSelect.open()
	else:
		$CanvasLayer/StoryMode/CustomCampaign2/CharSelect.open()

func check_for_warpless() -> void:
	SpeedrunHandler.is_warp_run = false
	SpeedrunHandler.ghost_enabled = false
	if SpeedrunHandler.WARP_LEVELS[Global.current_campaign].has(str(Global.world_num) + "-" + str(Global.level_num)):
		%SpeedrunTypeSelectLevel.open()
	elif (SpeedrunHandler.best_level_any_times.get(str(Global.world_num) + "-" + str(Global.level_num), -1) > -1 or SpeedrunHandler.best_level_warpless_times[Global.world_num - 1][Global.level_num - 1] > -1):
		$CanvasLayer/MarathonMode/HasRan/GhostSelect.open()
	else: $CanvasLayer/MarathonMode/CharacterSelectLevel.open()

func check_for_ghost() -> void:
	SpeedrunHandler.ghost_enabled = false
	if SpeedrunHandler.is_warp_run and SpeedrunHandler.best_level_any_times.get(str(Global.world_num) + "-" + str(Global.level_num), -1) > -1:
		$CanvasLayer/MarathonMode/HasRan/GhostSelect.open()
	elif SpeedrunHandler.best_level_warpless_times[Global.world_num - 1][Global.level_num - 1] > -1 and SpeedrunHandler.is_warp_run == false:
		$CanvasLayer/MarathonMode/HasRan/GhostSelect.open()
	else:
		$CanvasLayer/MarathonMode/HasWarp/CharacterSelect.open()

func get_highscore() -> void:
	%HighScore.text = "TOP- " + str(Global.high_score).pad_zeros(6)
	if Global.world_num == 1 and Global.level_num == 1 and Global.score <= 0:
		%StoryOptions.selected_index = 0
	else:
		%StoryOptions.selected_index = 1

func clear_stats() -> void:
	Global.clear_saved_values()

func clear_custom_save() -> void:
	Global.world_num = 1
	Global.level_num = 1
	Global.custom_level_idx = 0
	Global.clear_saved_values()
	Global.reset_values()

func go_back_to_first_level() -> void:
	Global.world_num = 1
	Global.level_num = 1
	LevelTransition.level_to_transition_to = Level.get_scene_string(Global.world_num, Global.level_num)

func start_game() -> void:
	if OnlinePlay.in_room() and Global.current_game_mode in [Global.GameMode.CAMPAIGN, Global.GameMode.DISCO] and not Global.in_custom_campaign():
		if not OnlinePlay.may_pick():
			# The host changed their mind meanwhile.
			update_title()
			show_first_menu()
			open_lobby()
			return
		OnlinePlay.pick_game(OnlinePlay.my_game())
	enter_level()

func enter_level() -> void:
	PipeCutscene.seen_cutscene = false
	first_load = true
	Global.reset_values()
	LevelEditor.sub_areas = [null, null, null, null, null]
	if Global.in_custom_campaign() == false:
		LevelTransition.level_to_transition_to = Level.get_scene_string(Global.world_num, Global.level_num)
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

func start_full_run() -> void:
	Global.second_quest = false
	Global.current_game_mode = Global.GameMode.MARATHON
	SpeedrunHandler.timer = 0
	if SpeedrunHandler.is_warp_run:
		SpeedrunHandler.best_time = SpeedrunHandler.marathon_best_any_time
	else:
		SpeedrunHandler.best_time = SpeedrunHandler.marathon_best_warpless_time
	SpeedrunHandler.show_timer = true
	SpeedrunHandler.timer_active = false
	Global.clear_saved_values()
	Global.reset_values()
	Global.world_num = 1
	Global.level_num = 1
	LevelTransition.level_to_transition_to = Level.get_scene_string(Global.world_num, Global.level_num)
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

func open_custom_campaign() -> void:
	picking_save = false
	$CanvasLayer/StoryMode/CustomCampaign.open()
	$CanvasLayer/StoryMode/CustomCampaign/HighScore.text = "TOP- " + str(Global.high_score).pad_zeros(6)
	if (Global.score <= 0) == false:
		$CanvasLayer/StoryMode/CustomCampaign.selected_index = 0
	else:
		$CanvasLayer/StoryMode/CustomCampaign.selected_index = 1


func start_level_run() -> void:
	Global.second_quest = false
	Global.current_game_mode = Global.GameMode.MARATHON_PRACTICE
	SpeedrunHandler.timer = 0
	if SpeedrunHandler.is_warp_run:
		SpeedrunHandler.best_time = SpeedrunHandler.best_level_any_times.get(str(Global.world_num) + "-" + str(Global.level_num), -1)
	else:
		SpeedrunHandler.best_time = SpeedrunHandler.best_level_warpless_times[Global.world_num - 1][Global.level_num - 1]
	SpeedrunHandler.show_timer = true
	SpeedrunHandler.timer_active = false
	SpeedrunHandler.enable_recording = true
	Global.clear_saved_values()
	Global.reset_values()
	LevelTransition.level_to_transition_to = Level.get_scene_string(Global.world_num, Global.level_num)
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

func _exit_tree() -> void:
	Global.in_title_screen = false
	AccountManager.can_replace_progress = false

func challenge_hunt_selected() -> void:
	Global.second_quest = false
	Global.current_game_mode = Global.GameMode.CHALLENGE
	Global.reset_values()
	Global.clear_saved_values()
	Global.score = 0
	$CanvasLayer/ChallengeHunt/WorldSelect.open()

func challenge_hunt_start() -> void:
	Global.second_quest = false
	PipeCutscene.seen_cutscene = false
	first_load = true
	ChallengeModeHandler.red_coins = 0
	var value = int(ChallengeModeHandler.red_coins_collected[Global.world_num - 1][Global.level_num - 1])
	for i in [1, 2, 4, 8, 16]: # 5 bits (you can expand this as needed)
		if value & i:
			ChallengeModeHandler.red_coins += 1


	LevelTransition.level_to_transition_to = Level.get_scene_string(Global.world_num, Global.level_num)
	ChallengeModeHandler.current_run_red_coins_collected = 0
	Global.transition_to_scene("res://Scenes/Levels/LevelTransition.tscn")

func world_9_selected() -> void:
	Global.second_quest = false
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	Global.reset_values()
	Global.clear_saved_values()
	Global.world_num = 9
	Global.level_num = 1
	%ExtraWorldSelect.open()

func setup_stars() -> void:
	var idx := 0
	$Logo/Control/HFlowContainer.position = Vector2(96, 12) + Vector2(star_offset_x, star_offset_y)
	$Logo/Control/HFlowContainer.visible = Global.achievements.contains("1")
	for i in Global.achievements:
		$Logo/Control/HFlowContainer.get_child(idx).visible = (i == "1")
		idx += 1

func go_to_achievement_menu() -> void:
	Global.transition_to_scene("res://Scenes/Levels/AchievementMenu.tscn")

func go_to_boo_menu() -> void:
	Global.transition_to_scene("res://Scenes/Levels/BooRaceMenu.tscn")

func open_options() -> void:
	$CanvasLayer/SettingsMenu.open()
	active_options.active = false
	await $CanvasLayer/SettingsMenu.closed
	active_options.active = true

func quit_game() -> void:
	get_tree().quit()

func new_game_selected() -> void:
	Global.second_quest = false
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	if Global.game_beaten:
		%QuestSelect.open()
	else:
		$CanvasLayer/StoryMode/NewUnbeatenGame/NoBeatenCharSelect.open()

func continue_game() -> void:
	SaveManager.apply_save(SaveManager.load_save(Global.current_campaign))
	Global.current_game_mode = Global.GameMode.CAMPAIGN
	if Global.game_beaten or Global.debug_mode:
		$CanvasLayer/StoryMode/ContinueBeatenGame/WorldSelect.open()
	else:
		$CanvasLayer/StoryMode/ContinueUnbeatenGame/CharacterSelect.open()

func on_story_options_closed() -> void:
	if Global.portal_game:
		ask_portal_story("Story")
	elif playing_local or playing_online:
		leave_multiplayer_story()
	else:
		%Options2.open()

func leave_multiplayer_story() -> void:
	LocalMultiplayer.stop()
	if playing_online:
		playing_online = false
		show_first_menu()
		open_lobby()
		return
	if playing_local:
		show_first_menu()
		multiplayer_menu.open_modes()

func go_to_credits() -> void:
	CreditsLevel.go_to_title_screen = true
	Global.transition_to_scene("res://Scenes/Levels/Credits.tscn")
 
func check_for_unlocked_achievements() -> void:
	var new_achievements := []
	var idx := 0
	for i in Global.achievements:
		if AchievementMenu.unlocked_achievements[idx] != i and i == "1":
			new_achievements.append(idx)
		idx += 1
	if new_achievements.is_empty() == false:
		has_achievements_to_unlock = true
		%AchievementUnlock.show_popup(new_achievements)
	AchievementMenu.unlocked_achievements = Global.achievements
