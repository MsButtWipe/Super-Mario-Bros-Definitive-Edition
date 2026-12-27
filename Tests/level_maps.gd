extends "res://Tests/custom_levels.gd"
## The small pictures of the levels, and the ways through them for computer racers.
## godot --headless --path . res://Tests/level_maps.tscn -- --online-here [--out=folder to look at them]

const LevelMaps := preload("res://Scripts/Parts/LevelMaps.gd")
const LEVELS := {"SMB1": [8, 4], "SMBLL": [13, 4], "SMBS": [8, 4], "SMBANN": [8, 4]}

func run(_part: String) -> void:
	var missing := []
	var odd := []
	var longest := 0.0
	for campaign: String in LEVELS:
		for world in range(1, LEVELS[campaign][0] + 1):
			for level in range(1, LEVELS[campaign][1] + 1):
				var name := "%s/World%d/%d-%d" % [campaign, world, world, level]
				if not LevelMaps.has_route(name):
					missing.append(name)
					continue
				var route := LevelMaps.route_of(name)
				longest = maxf(longest, route.time)
				if route.time < 7 or route.time > 90 or route.parts[0].scene != name or not route.parts.all(func(part): return LevelMaps.has_map(part.scene)):
					odd.append([name, route.time])
				# Nobody should ever be anywhere near that far away from the level.
				for step in 200:
					var spot := LevelMaps.place_on(route, route.time * step / 199.0)
					if not is_finite(spot.at.y) or absf(spot.at.y) > 700 or spot.at.x < -400:
						odd.append([name, step, spot.at])
						break
	check("every level has a way through it %s" % [missing], missing.is_empty())
	check("which makes sense, with the longest at %d seconds %s" % [longest, odd], odd.is_empty())
	for menu in [BooRaceMenu_levels("SMB1"), BooRaceMenu_levels("SMBLL"), BooRaceMenu_levels("SMBS")]:
		check("the races against Boo too", menu.all(func(path): return LevelMaps.has_route(LevelMaps.name_of(path)) and LevelMaps.has_map(LevelMaps.name_of(path))))
	var began := Time.get_ticks_msec()
	var picture := LevelMaps.picture_of("SMB1/World1/1-1")
	check("a picture takes %d ms and has more than sky in it" % (Time.get_ticks_msec() - began), picture != null and picture.get_height() == 60 and colours(picture) > 8)
	check("the start is on the ground", LevelMaps.place_on(LevelMaps.route_of("SMB1/World1/1-1"), 0.0).at == Vector2(-208, 0))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			for name in ["SMB1/World1/1-1", "SMB1/World1/1-2", "SMB1/World2/2-2", "SMB1/World5/5-4", "SMB1/World8/8-3", "SMBLL/World12/12-3", "SMBS/World4/4-4", "SMB1/YouVSBoo/Boo1-2"]:
				draw_way(name).save_png(arg.trim_prefix("--out=").path_join(name.replace("/", "_") + ".png"))

func BooRaceMenu_levels(campaign: String) -> Array:
	return load("res://Scripts/UI/BooRaceMenu.gd").levels[campaign]

func colours(picture: Texture2D) -> int:
	var seen := {}
	var image := picture.get_image()
	for x in image.get_width():
		for y in image.get_height():
			seen[image.get_pixel(x, y)] = true
	return seen.size()

func draw_way(name: String) -> Image:
	var route := LevelMaps.route_of(name)
	var image := LevelMaps.picture_of(route.parts[0].scene).get_image()
	var corner := LevelMaps.corner_of(route.parts[0].scene)
	for step in 3000:
		var spot := LevelMaps.place_on(route, route.time * step / 2999.0)
		if spot.part == 0:
			var at := Vector2i((spot.at - corner - Vector2(0, 8)) / LevelMaps.CELL * LevelMaps.SMALL)
			if Rect2i(Vector2i.ZERO, image.get_size()).has_point(at):
				image.set_pixelv(at, Color.RED)
	image.resize(image.get_width() * 2, image.get_height() * 2, Image.INTERPOLATE_NEAREST)
	return image
