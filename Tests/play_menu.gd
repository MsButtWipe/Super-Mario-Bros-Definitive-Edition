extends "res://Tests/custom_levels.gd"
## Play with Solo, Local and Online, from the first menu to a level, and the looks of closed menus.
## godot --headless --path . res://Tests/play_menu.tscn -- --online-here --part=19

func title() -> TitleScreen:
	return scene() as TitleScreen

func part_of(path: String) -> Node:
	return title().get_node("CanvasLayer/" + path)

func to_title() -> void:
	await go("res://Scenes/Levels/TitleScreen.tscn")
	await wait(0.4)

## Slot, then campaign.
func choose_game() -> void:
	await wait(0.3)
	check("it asks for the save", part_of("SaveSlotSelect").visible)
	await press("ui_accept")
	await wait(0.4)
	check("and the game", part_of("CampaignSelect").visible)
	await press("ui_accept")
	await wait(0.4)

func run(_part: String) -> void:
	await looks()
	MultiplayerMenu.last_place = MultiplayerMenu.SOLO
	await to_title()
	var menu := title().multiplayer_menu
	await press("ui_accept")
	await wait(0.2)
	check("Play has Solo at the top", menu.visible and menu.selected_index == 0 and menu.rows[0].text.ends_with(tr("MENU_MULTIPLAYER_SOLO")))
	await press("ui_accept")
	await choose_game()
	check("Solo has the three ways to play", part_of("Options2").active and title().get_node("%Options2").options.size() == 3)
	await press("ui_accept")
	await wait(0.3)
	check("Story asks for a new game or the save", title().get_node("%StoryOptions").active)
	await press("ui_back")
	await wait(0.3)
	check("Back leads to the three ways", part_of("Options2").active)
	await press("ui_back")
	await wait(0.3)
	check("and to the first menu", title().get_node("%Options1").active)

	await press("ui_accept")
	await wait(0.2)
	await press("ui_accept")
	await wait(0.3)
	await press("ui_back")
	await wait(0.3)
	check("leaving the saves leads back to Solo, Local and Online", menu.visible and menu.choosing_place and not part_of("SaveSlotSelect").visible)
	await press("ui_down")
	await press("ui_accept")
	await wait(0.2)
	check("Local asks how many players", menu.visible and menu.choosing_count and menu.cards.map(func(card): return card.characters.size()) == [2, 3, 4, 5, 6, 7, 8])
	check("with the larger groups off to the right", menu.card_row.in_view(0) and menu.card_row.in_view(2) and not menu.card_row.in_view(3))
	await press("ui_right")
	await press("ui_right")
	check("left and right choose the number", menu.player_count == 4 and menu.cards[2].light.visible and not menu.cards[0].light.visible)
	for count in [5, 6, 7, 8]:
		await press("ui_right")
		check("%d slides into view" % count, menu.player_count == count and menu.card_row.in_view(menu.selected_index))
	await press("ui_right")
	check("after eight comes two again", menu.player_count == 2 and menu.selected_index == 0 and menu.card_row.in_view(0))
	await press("ui_left")
	check("and the other way around", menu.player_count == 8 and menu.card_row.in_view(6))
	await press("ui_right")
	await press("ui_right")
	await press("ui_down")
	check("Back is below", menu.selected_index == 7 and menu.rows[7].text.ends_with(tr("MENU_ACCOUNT_BACK")))
	await press("ui_up")
	check("and up leads to the same number again", menu.selected_index == 1 and menu.player_count == 3)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	menu.cards[0].gui_input.emit(click)
	await wait(0.1)
	check("clicking a group chooses it", menu.player_count == 2 and not menu.visible)
	check("only the game's own campaigns are for several players", not title().get_node("%CampaignSelect").with_packs)
	await choose_game()
	check("Local then asks how to play together", menu.visible and not menu.choosing_place)
	await press("ui_back")
	await wait(0.2)
	check("Back leads to the number of players", menu.choosing_count and menu.selected_index == 0)
	await press("ui_back")
	await wait(0.2)
	check("then to the first choice, with Local still selected", menu.choosing_place and menu.selected_index == MultiplayerMenu.LOCAL)
	await press("ui_accept")
	await wait(0.2)
	await press("ui_right")
	await press("ui_accept")
	await choose_game()
	menu.selected_index = 1
	menu.show_joining()
	check("there is a place for each of the three", menu.rows.size() == 5)
	menu.join("keys")
	menu.join("keys2")
	menu.start()
	check("which all have to be taken", menu.visible and not menu.can_select(3))
	menu.join("pad0")
	menu.join("pad1")
	check("and no more", menu.devices.size() == 3 and menu.can_select(3))
	menu.start()
	await wait(0.4)
	check("three go on to the story", title().get_node("%StoryOptions").active and LocalMultiplayer.player_count() == 3)
	await press("ui_back")
	await wait(0.3)
	check("Back leads to how to play together, with one player", menu.visible and not menu.choosing_place and LocalMultiplayer.player_count() == 1)
	await press("ui_back")
	await wait(0.2)
	await press("ui_back")
	await wait(0.2)
	await press("ui_down")
	await press("ui_accept")
	await wait(0.2)
	var online := title().online_menu
	check("Online has Code and Wi-Fi next to each other", online.visible and online.page == "ways"
		and online.rows.map(func(row): return row.text) == ["MENU_ONLINE_CODE", "MENU_MULTIPLAYER_WIFI", "MENU_ACCOUNT_BACK"])
	await press("ui_accept")
	await wait(0.2)
	check("Code hosts or joins", online.page == "start" and online.row_index("MENU_ONLINE_JOIN") > 0)
	online.go_to("join")
	await wait(0.1)
	await press("ui_back")
	await wait(0.1)
	check("Back goes one step at a time", online.page == "start")
	await press("ui_back")
	await wait(0.1)
	await press("ui_down")
	await press("ui_accept")
	await wait(0.2)
	check("Wi-Fi shows the games", online.page == "wifi")
	await press("ui_back")
	await wait(0.1)
	check("with Wi-Fi still selected afterwards", online.page == "ways" and online.selected_index == 1)
	await press("ui_back")
	await wait(0.2)
	check("and back to Solo, Local and Online", not online.visible and menu.visible)
	await press("ui_back")
	await wait(0.3)
	check("and to the start", title().get_node("%Options1").active and not menu.visible)

	OnlinePlay.host("Me", PORT)
	await press("ui_accept")
	await wait(0.2)
	check("in a room, Play leads to the room", online.visible and online.page == "room" and not menu.visible)
	OnlinePlay.leave()
	await wait(0.2)

## What every picture of this screen shows.
func pictures() -> Dictionary:
	var all := {}
	for node: Node in scene().find_children("*", "ResourceSetterNew", true, false):
		if node.mode in [ResourceSetterNew.ResourceMode.TEXTURE, ResourceSetterNew.ResourceMode.SPRITE_FRAMES] and not node.is_variable and node.node_to_affect != null:
			var shown: Variant = node.node_to_affect.get(node.property_name)
			var picture: Texture2D = shown.get_frame_texture(shown.get_animation_names()[0], 0) if shown is SpriteFrames and shown.get_frame_count(shown.get_animation_names()[0]) > 0 else shown as Texture2D
			all[node] = [picture.atlas.resource_path, picture.region] if picture is AtlasTexture and picture.atlas != null else [picture.resource_path if picture != null else ""]
	return all

func arrive(world: int) -> int:
	SaveManager.write_save_to_file(SaveManager.load_save("SMB1").merged({"World": world}, true), SaveManager.save_path("SMB1"))
	var start := Time.get_ticks_usec()
	SaveManager.reload_slot()
	return Time.get_ticks_usec() - start

func looks() -> void:
	await to_title()
	arrive(5)
	await until(func(): return Global.waiting_looks.is_empty())
	check("the closed menus come after a while", Global.waiting_looks.is_empty() and Global.theme_time == "Night")
	var later := pictures()
	Global.update_theme()
	check("with the same pictures as all at once", later == pictures() and later.size() > 100)
	var changed := arrive(1)
	check("a save of another world only changes what is seen at first", not Global.waiting_looks.is_empty() and Global.theme_time == "Day")
	var menu: Control = part_of("SaveSlotSelect")
	menu.show()
	await get_tree().process_frame
	await get_tree().process_frame
	check("a menu that opens is changed at once", not Global.waiting_looks.has(menu.get_instance_id()))
	menu.hide()
	await until(func(): return Global.waiting_looks.is_empty())
	var same := arrive(1)
	check("a save with the same looks changes no pictures", Global.waiting_looks.is_empty())
	var start := Time.get_ticks_usec()
	Global.update_theme()
	print("TOOK all at once %.1f ms, another world %.1f ms, the same looks %.1f ms" % [(Time.get_ticks_usec() - start) / 1000.0, changed / 1000.0, same / 1000.0])
