extends Node
class_name HudBridge

## Connects the portolan sailing HUD to a live voyage.
##
## The HUD is a self-contained CanvasLayer with demo values; this bridge is the
## only place that knows how to read the game model and how to drive the sea
## view, so the HUD asset stays replaceable and the model stays testable
## headlessly.

signal chart_requested
signal dock_requested
signal sea_commands_requested(page: String)

const COMMAND_PAGES := {"crew": "rations", "lookout": "lookout", "measure": "survey"}

const Portraits := preload("res://character_portraits.gd")

const SUPPLY_SCALE := 10
const WIND_NORTH := -PI / 2.0
const MINIMAP_SAMPLES := Vector2i(108, 54)
const NEAR_CELLS := 128          # window width of the near view, in chart cells
const NEAR_SAMPLES := Vector2i(96, 54)
const NEAR_REFRESH := 6          # rebuild the near view after this many cells
const SEAMAP_SEA := Color("#3b648c")
const SEAMAP_LAND := Color("#c8b27c")

var hud: SailingHUD
var sea: Control
var game
var minimap_zoom := true         # true = near view, false = whole world
var _canal_mask := -1
var _seamap: ImageTexture
var _nearmap: ImageTexture
var _nearmap_center := Vector2(-1e9, -1e9)
var _blink := 0.0
var _wind_report_pending := false


func bind(hud_node: SailingHUD, sea_node: Control, model) -> bool:
	if hud_node == null or sea_node == null or model == null:
		return false
	hud = hud_node
	sea = sea_node
	game = model
	if not hud.sail_level_changed.is_connected(_on_sail_level):
		hud.sail_level_changed.connect(_on_sail_level)
	if sea.has_signal("sail_level_changed") and not sea.is_connected("sail_level_changed", _on_sea_sail_level):
		sea.connect("sail_level_changed", _on_sea_sail_level)
	if not hud.command_pressed.is_connected(_on_command):
		hud.command_pressed.connect(_on_command)
	if "minimap_provider" in hud:
		hud.minimap_provider = _draw_minimap
	if hud.has_signal("minimap_tapped") and not hud.minimap_tapped.is_connected(toggle_minimap_zoom):
		hud.minimap_tapped.connect(toggle_minimap_zoom)
	hud.set_captain_portrait(captain_portrait())
	hud.set_sail_level(int(sea.sail_level), false)
	_wind_report_pending = true
	push_status()
	return true


func _process(_delta: float) -> void:
	if game == null:
		return
	if not is_instance_valid(hud) or not is_instance_valid(sea):
		queue_free()
		return
	push_status()


func _on_sail_level(level: int) -> void:
	if is_instance_valid(sea):
		sea.sail_level = level


func _on_sea_sail_level(level: int) -> void:
	if is_instance_valid(hud):
		hud.set_sail_level(level, false)
		push_status()


func _on_command(cmd_id: String) -> void:
	if hud == null:
		return
	if COMMAND_PAGES.has(cmd_id) and not sea_commands_requested.get_connections().is_empty():
		sea_commands_requested.emit(COMMAND_PAGES[cmd_id])
		return
	match cmd_id:
		"lookout":
			hud.show_log_message(_lookout_text())
		"measure":
			hud.show_log_message(_position_text())
		"crew":
			hud.show_log_message(_crew_text())
		"chart":
			chart_requested.emit()
		"dock":
			dock_requested.emit()


func push_status() -> void:
	if hud == null or game == null:
		return
	var days := maxi(1, int(game._sea_days) - int(game._departure_day) + 1)
	hud.update_voyage_status(game.calendar_text(), days, _barrels("food"), _barrels("water"),
		int(game._fleet_crew_count()), _hull_percent())
	var heading: Vector2 = sea.ship_heading() if sea.has_method("ship_heading") else Vector2.UP
	var knots: int = sea.current_knots() if sea.has_method("current_knots") else 0
	var chart: Rect2 = sea.chart_bounds() if sea.has_method("chart_bounds") else Rect2(0, 0, 1, 1)
	var ship: Vector2 = sea.ship_position() if sea.has_method("ship_position") else Vector2.ZERO
	hud.update_navigation(heading.angle(), float(knots), _latitude(ship, chart),
		_longitude(ship, chart), (ship - chart.position) / chart.size)
	var weather = game.sailing_weather
	var force := int(weather.strength)
	hud.set_wind(WIND_NORTH + float(weather.direction) * PI / 4.0, force)
	if _wind_report_pending and int(weather.period) >= 0:
		_wind_report_pending = false
		if not hud.log_banner.visible:
			hud.show_wind_report(force)


func _barrels(kind: String) -> float:
	return float(game.fleet_supply(kind)) / SUPPLY_SCALE


@warning_ignore("integer_division")
func _hull_percent() -> int:
	var maximum := int(game._flagship_hull_max())
	if maximum <= 0:
		return 0
	return int(round(100.0 * float(game._flagship_hull()) / float(maximum)))


## Chart cell to degrees. The near-sea chart is a local crop, so this is a
## display mapping kept consistent with the minimap rather than a claim about
## the original's coordinates.
@warning_ignore("integer_division")
func _latitude(ship: Vector2, chart: Rect2) -> int:
	if chart.size.y <= 0.0:
		return 0
	return clampi(int(round(90.0 - 180.0 * (ship.y - chart.position.y) / chart.size.y)), -90, 90)


@warning_ignore("integer_division")
func _longitude(ship: Vector2, chart: Rect2) -> int:
	if chart.size.x <= 0.0:
		return 0
	return clampi(int(round(-180.0 + 360.0 * (ship.x - chart.position.x) / chart.size.x)), -180, 180)


func _position_text() -> String:
	var chart: Rect2 = sea.chart_bounds() if sea.has_method("chart_bounds") else Rect2(0, 0, 1, 1)
	var ship: Vector2 = sea.ship_position() if sea.has_method("ship_position") else Vector2.ZERO
	var north := "N" if _latitude(ship, chart) >= 0 else "S"
	var east := "E" if _longitude(ship, chart) >= 0 else "W"
	return "星盘测量：%s%02d° %s%02d°　海图 %d,%d" % [north, absi(_latitude(ship, chart)),
		east, absi(_longitude(ship, chart)), int(ship.x), int(ship.y)]


func _lookout_text() -> String:
	var parts: PackedStringArray = []
	if sea.has_method("watch_contacts"):
		for contact: Dictionary in sea.watch_contacts():
			parts.append(str(contact.get("name", "船影")))
	if sea.has_method("watch_land"):
		for name: String in sea.watch_land():
			parts.append(name)
	if parts.is_empty():
		return "瞭望手：视野内没有船影或陆影。"
	return "瞭望手：" + "、".join(parts)


func _crew_text() -> String:
	var text := str(game.fleet_roster_text())
	return text if not text.is_empty() else "大副报告：舰上一切正常。"


## The status bar portrait: the 40x48 bust from art/story that the story scenes
## already use for this captain, falling back to the captain plate.
func captain_portrait() -> Texture2D:
	if game == null:
		return null
	var texture: Texture2D = Portraits.for_person(str(game.captain_name), str(game.captain_id))
	if texture != null:
		return texture
	var profiles := load("res://captain_profiles.gd")
	return profiles.portrait(str(game.captain_id))


## World seamap used by the HUD mini-map: one pixel per MINIMAP_SAMPLES cell,
## sampled from the same terrain the sea view renders, so the coast on the
## parchment matches the coast under the ship.
func _refresh_canal_maps() -> void:
	if game == null:
		return
	var mask: int = game.canal_mask()
	if _canal_mask != mask:
		_canal_mask = mask
		_seamap = null
		canvas_invalidate()


func minimap_texture() -> ImageTexture:
	_refresh_canal_maps()
	if _seamap != null:
		return _seamap
	if not is_instance_valid(sea) or not sea.has_method("terrain_is_water"):
		return null
	var world: Vector2i = sea.terrain_size()
	if world.x <= 0 or world.y <= 0:
		return null
	var image := Image.create_empty(MINIMAP_SAMPLES.x, MINIMAP_SAMPLES.y, false,
		Image.FORMAT_RGBA8)
	for y in MINIMAP_SAMPLES.y:
		for x in MINIMAP_SAMPLES.x:
			var cell := Vector2i(int(float(x) * world.x / MINIMAP_SAMPLES.x),
				int(float(y) * world.y / MINIMAP_SAMPLES.y))
			image.set_pixel(x, y, SEAMAP_SEA if sea.terrain_is_water(cell) else SEAMAP_LAND)
	if sea.has_method("terrain_canal_lines"):
		for line: Array in sea.terrain_canal_lines():
			for point: Vector2i in line:
				var pixel := Vector2i(Vector2(point) * Vector2(MINIMAP_SAMPLES) / Vector2(world))
				image.set_pixelv(pixel, SEAMAP_SEA)
	_seamap = ImageTexture.create_from_image(image)
	return _seamap


## Near view: the water within NEAR_CELLS of the ship, resampled whenever the
## ship moves more than NEAR_REFRESH cells. At world scale a cell is a quarter of
## a pixel, so steering needs this view; tapping the mini-map swaps back.
func nearmap_texture() -> ImageTexture:
	_refresh_canal_maps()
	if not is_instance_valid(sea) or not sea.has_method("terrain_is_water"):
		return null
	var ship: Vector2 = sea.ship_position()
	if _nearmap != null and ship.distance_to(_nearmap_center) < float(NEAR_REFRESH):
		return _nearmap
	_nearmap_center = ship
	var world: Vector2i = sea.terrain_size()
	var origin := Vector2i(int(ship.x) - NEAR_CELLS / 2, int(ship.y) - NEAR_CELLS / 3)
	var image := Image.create_empty(NEAR_SAMPLES.x, NEAR_SAMPLES.y, false, Image.FORMAT_RGBA8)
	for y in NEAR_SAMPLES.y:
		for x in NEAR_SAMPLES.x:
			var cell := origin + Vector2i(x * NEAR_CELLS / NEAR_SAMPLES.x,
				y * NEAR_CELLS / NEAR_SAMPLES.y)
			cell.x = posmod(cell.x, maxi(world.x, 1))
			image.set_pixel(x, y, SEAMAP_SEA if sea.terrain_is_water(cell) else SEAMAP_LAND)
	_nearmap = ImageTexture.create_from_image(image)
	return _nearmap


func toggle_minimap_zoom() -> void:
	minimap_zoom = not minimap_zoom
	canvas_invalidate()


## Drops the cached near view so the next draw rebuilds it (mode change, storm).
func canvas_invalidate() -> void:
	_nearmap = null
	_nearmap_center = Vector2(-1e9, -1e9)


func _draw_minimap(canvas: Control) -> void:
	var size := canvas.size
	if size.x < 2.0 or size.y < 2.0:
		return
	canvas.draw_rect(Rect2(Vector2.ZERO, size), SEAMAP_SEA)
	var world: Vector2i = sea.terrain_size()
	var texture := nearmap_texture() if minimap_zoom else minimap_texture()
	if texture != null:
		canvas.draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
	# Portolan rhumb lines.
	var ink := Color(0.94, 0.89, 0.75, 0.22)
	canvas.draw_line(Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5), ink, 1.0)
	canvas.draw_line(Vector2(size.x * 0.5, 0), Vector2(size.x * 0.5, size.y), ink, 1.0)
	if world.x <= 0 or world.y <= 0:
		return
	var ship: Vector2 = sea.ship_position()
	if minimap_zoom:
		var origin := Vector2(ship.x - float(NEAR_CELLS) / 2.0, ship.y - float(NEAR_CELLS) / 3.0)
		for port: Vector2 in _port_points():
			var offset := Vector2(fposmod(port.x - origin.x, float(world.x)), port.y - origin.y)
			if offset.x > float(NEAR_CELLS) or offset.y < 0.0 or offset.y > float(NEAR_CELLS) * NEAR_SAMPLES.y / NEAR_SAMPLES.x:
				continue
			canvas.draw_rect(Rect2(Vector2(offset.x / NEAR_CELLS * size.x,
				offset.y / (NEAR_CELLS * NEAR_SAMPLES.y / NEAR_SAMPLES.x) * size.y) - Vector2(1, 1),
				Vector2(3, 3)), Color("#e8c850"))
		# In the near view the ship always sits at the same spot.
		var here := Vector2(size.x * 0.5, size.y * 0.3333)
		if int(Time.get_ticks_msec() / 420) % 2 == 0:
			canvas.draw_rect(Rect2(here - Vector2(2, 2), Vector2(4, 4)), Color("#a63228"))
			canvas.draw_rect(Rect2(here - Vector2(1, 1), Vector2(2, 2)), Color("#f8f3e2"))
		return
	for port: Vector2 in _port_points():
		if port.y < 0.0 or port.y >= float(world.y):
			continue
		var norm := Vector2(fposmod(port.x, float(world.x)) / float(world.x), port.y / float(world.y))
		canvas.draw_rect(Rect2(Vector2(norm.x * size.x, norm.y * size.y) - Vector2(1, 1),
			Vector2(3, 3)), Color("#e8c850"))
	# Ship marker, in world coordinates so it travels across the seamap.
	var norm_ship := Vector2(fposmod(ship.x, float(world.x)) / float(world.x),
		clampf(ship.y / float(world.y), 0.0, 1.0))
	var point := Vector2(norm_ship.x * size.x, norm_ship.y * size.y)
	if int(Time.get_ticks_msec() / 420) % 2 == 0:
		canvas.draw_rect(Rect2(point - Vector2(2, 2), Vector2(4, 4)), Color("#a63228"))
		canvas.draw_rect(Rect2(point - Vector2(1, 1), Vector2(2, 2)), Color("#f8f3e2"))


func _port_points() -> Array[Vector2]:
	if is_instance_valid(sea) and sea.has_method("port_points"):
		return sea.port_points()
	return []

