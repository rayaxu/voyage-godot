extends SceneTree

## Headless check of the touch-HUD wiring: the portolan HUD must read the live
## voyage (date, stores, crew, hull, wind, position) and drive the sea view
## (sail level, command buttons) without any demo values left over.

const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Bridge := preload("res://hud_bridge.gd")
const HUDScece := preload("res://hud/scenes/SailingHUD.tscn")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	_run()


func _run() -> void:
	var game := Game.new()
	game.location = "sea"
	game._sailors = 20
	game._sea_days = 12
	game._departure_day = 5
	check(game.configure_campaign_flagship("coastal_caravel"), "flagship configured")
	game._set_ship_supply(0, "food", 240)
	game._set_ship_supply(0, "water", 179)
	game.sailing_weather.direction = 2
	game.sailing_weather.strength = 5

	var sea := Sea.new()
	sea.voyage_model = game
	root.add_child(sea)

	var hud := HUDScece.instantiate() as SailingHUD
	root.add_child(hud)
	var bridge := Bridge.new()
	root.add_child(bridge)
	await process_frame
	check(bridge.bind(hud, sea, game), "bridge binds HUD, sea and model")
	var portrait := hud.portrait_tex.texture
	check(portrait != null, "status bar shows a captain portrait")
	var expected_portrait := bridge.captain_portrait()
	check(portrait == expected_portrait, "portrait is the captain's own plate, not the demo face")
	check(hud.portrait_tex.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"portrait keeps the pixel look")
	# Switching captain must swap the plate, not keep the previous face.
	var joao_portrait := hud.portrait_tex.texture
	game.captain_id = "catalina"
	hud.set_captain_portrait(bridge.captain_portrait())
	check(hud.portrait_tex.texture != null and hud.portrait_tex.texture != joao_portrait,
		"switching captain swaps the portrait")
	game.captain_id = "joao"
	hud.set_captain_portrait(bridge.captain_portrait())
	check(hud.portrait_tex.texture == joao_portrait, "switching back restores the first portrait")
	check(hud.sail_level_changed.is_connected(bridge._on_sail_level), "sail signal connected")
	check(hud.command_pressed.is_connected(bridge._on_command), "command signal connected")

	# sail level: HUD buttons must reach the sea view and change real speed
	hud.set_sail_level(2, true)
	var full_knots := sea.current_knots()
	hud.set_sail_level(1, true)
	check(sea.sail_level == 1, "half sail reaches the sea view")
	check(sea.current_knots() < full_knots, "half sail is slower than full sail (%d < %d)"
		% [sea.current_knots(), full_knots])
	hud.set_sail_level(0, true)
	check(sea.sail_level == 0 and sea.current_knots() == 0, "anchored reports zero knots")
	hud.set_sail_level(2, true)

	# status bar mirrors the model
	bridge.push_status()
	check(hud.date_label.text == game.calendar_text(), "date label mirrors the calendar")
	check(hud.days_label.text == "第8日", "departure counts as day one (%s)" % hud.days_label.text)
	check(hud.food_label.text == "24", "food shown in barrels (%s)" % hud.food_label.text)
	check(hud.water_label.text == "17.9", "water shown in barrels (%s)" % hud.water_label.text)
	check(hud.crew_label.text == str(game._fleet_crew_count()), "crew label")
	check(hud.hull_label.text == "100", "hull shown as percent (%s)" % hud.hull_label.text)
	check(hud.wind_label.text == "风力 5", "wind force label (%s)" % hud.wind_label.text)

	for direction in 8:
		hud.set_wind(0.0, 0)
		check(not hud.wind_rose.needle.visible, "no wind hides the needle")
		game.sailing_weather.direction = direction
		bridge.push_status()
		var expected_axis := Vector2.UP.rotated(direction * PI / 4.0)
		check(hud.wind_rose.needle.visible and Vector2.RIGHT.rotated(hud.wind_rose.needle.rotation).is_equal_approx(expected_axis),
				"wind rose points downwind for direction %d" % direction)
	game.sailing_weather.direction = 2
	bridge.push_status()

	var chart := sea.chart_bounds()
	var ship := sea.ship_position()
	var expected := (ship - chart.position) / chart.size
	check(hud._ship_minimap_norm.is_equal_approx(expected.clamp(Vector2(0.08, 0.08),
		Vector2(0.92, 0.92))), "minimap marker follows the ship")
	check(hud.minimap_provider.is_valid(), "HUD mini-map uses the project seamap")
	var seamap := bridge.minimap_texture()
	check(seamap != null, "seamap texture built from the terrain")
	if seamap != null:
		var image := seamap.get_image()
		check(image.get_width() == 108 and image.get_height() == 54,
			"seamap sampled at 108x54 (%dx%d)" % [image.get_width(), image.get_height()])
		var land := 0
		var water := 0
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x, y).is_equal_approx(Color("#c8b27c")):
					land += 1
				else:
					water += 1
		check(land > 0 and water > 0, "seamap carries both coast and open sea (%d/%d)"
			% [land, water])
	check(sea.port_points().size() >= 4, "port markers come from the chart")
	var near := bridge.nearmap_texture()
	check(near != null, "near view built around the ship")
	if near != null:
		var near_image := near.get_image()
		check(near_image.get_width() == 96 and near_image.get_height() == 54,
			"near view sampled at 96x54 (%dx%d)" % [near_image.get_width(), near_image.get_height()])
	check(bridge.minimap_zoom, "mini-map starts in the near view")
	hud.minimap_tapped.emit()
	check(not bridge.minimap_zoom, "tapping the mini-map switches to the world view")
	hud.minimap_tapped.emit()
	check(bridge.minimap_zoom, "tapping again returns to the near view")
	# Cache: moving the ship a few cells must rebuild the near view, standing still must not.
	var cached := bridge.nearmap_texture()
	var again := bridge.nearmap_texture()
	check(cached == again, "near view is cached while the ship stands still")

	# commands
	hud.command_pressed.emit("measure")
	check(hud.log_label.text.contains("星盘"), "measure writes a position line")
	hud.command_pressed.emit("lookout")
	check(hud.log_label.text.contains("瞭望手"), "lookout writes a report")
	hud.command_pressed.emit("crew")
	check(not hud.log_label.text.is_empty(), "crew writes a report")
	var seen := {"chart": false, "dock": false}
	bridge.chart_requested.connect(func() -> void: seen.chart = true)
	bridge.dock_requested.connect(func() -> void: seen.dock = true)
	hud.command_pressed.emit("chart")
	hud.command_pressed.emit("dock")
	check(seen.chart, "chart command relayed to the view")
	check(seen.dock, "dock command relayed to the view")

	# the log banner still behaves like the original HUD
	hud.show_log_message("测试", 0.01)
	check(hud.log_banner.visible and hud.log_label.text == "测试", "log banner shows a message")
	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
