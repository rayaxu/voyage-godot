extends Control

signal building_selected(index: int)

const PortPlanData = preload("res://port_plan_data.gd")

## Optional redraw assets. When art/port_plan/ground.png exists it replaces the
## procedural coast/road pass; per-kind icons do the same for buildings. Drop a
## file in and it is used, no code change.
const PLAN_ART_DIR := "res://art/port_plan/"
static var _plan_art_cache := {}


static func _plan_asset(name: String) -> Texture2D:
	if _plan_art_cache.has(name):
		return _plan_art_cache[name]
	var path := PLAN_ART_DIR + name
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_plan_art_cache[name] = texture
	return texture


static func _port_ground() -> Texture2D:
	return _plan_asset("ground.png")


static func _building_icon(kind: String) -> Texture2D:
	if kind.is_empty():
		return null
	return _plan_asset("building_" + kind + ".png")


const PALETTES := {
	"fujian": ["315962", "738363", "a19469", "393f41", "c68160", "decba3"],
	"hakata": ["365967", "82917b", "a49374", "4a515b", "ccb897", "e6d5b6"],
	"joseon": ["365d68", "829269", "a49c77", "34464c", "bc916a", "e3cfa3"],
	"visayas": ["386d73", "849463", "b4a576", "af8550", "d6a975", "eae3ad"],
	"maluku": ["355d67", "6b855e", "a89d71", "705443", "bd9065", "e6dda2"],
	"banda": ["38646a", "729169", "a2986e", "806047", "c7a478", "ebe0a9"],
}

var _layout: Dictionary = {}
var _land := PackedVector2Array()
var _markers: Array[Button] = []
var _selection: int = -1


func _ready() -> void:
	resized.connect(_arrange)


func display(layout: Dictionary) -> void:
	for marker in _markers:
		remove_child(marker)
		marker.queue_free()
	_markers.clear()
	_layout = layout
	_land = _points(layout.land)
	_selection = -1
	for i in layout.buildings.size():
		var building: Dictionary = layout.buildings[i]
		var marker := Button.new()
		marker.toggle_mode = true
		marker.tooltip_text = building.name
		marker.accessibility_name = building.name
		marker.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		marker.add_theme_stylebox_override("hover", _marker_style(Color(1, 1, 1, 0.16)))
		marker.add_theme_stylebox_override("pressed", _marker_style(Color(1, 0.83, 0.46, 0.23)))
		marker.add_theme_stylebox_override("hover_pressed", _marker_style(Color(1, 0.83, 0.46, 0.30)))
		marker.add_theme_stylebox_override("focus", _marker_style(Color(1, 1, 1, 0.20)))
		marker.pressed.connect(_select.bind(i))
		add_child(marker)
		_markers.append(marker)
	_arrange()


func _select(index: int) -> void:
	_selection = index
	for i in _markers.size():
		_markers[i].set_pressed_no_signal(i == index)
	queue_redraw()
	building_selected.emit(index)


func _arrange() -> void:
	var scale := _map_scale()
	if scale <= 0.0:
		return
	var origin := _map_origin(scale)
	for i in _markers.size():
		var rect := PortPlanData.building_rect(_layout.buildings[i].rect)
		_markers[i].position = origin + (rect.position + Vector2(0.035, 0.035)) * scale
		_markers[i].size = (rect.size - Vector2(0.07, 0.07)) * scale
	queue_redraw()


func _draw() -> void:
	if _layout.is_empty():
		return
	var scale := _map_scale()
	if scale <= 0.0:
		return
	var origin := _map_origin(scale)
	var palette: Array = PALETTES[_layout.style]
	var board := Rect2(origin, PortPlanData.GRID * scale)
	var ground := _port_ground()
	if ground != null:
		draw_texture_rect(ground, board, false)
	else:
		draw_rect(board, Color(palette[0]))
		for row in range(1, 11):
			for column in range(1, 18, 3):
				var wave := Vector2(column + 0.2 * (row % 3), row + 0.3)
				draw_line(origin + wave * scale, origin + (wave + Vector2(0.66, 0)) * scale, Color("90aba36b"), 1.0)
		var coast := _to_canvas(_land, origin, scale)
		draw_colored_polygon(coast, Color(palette[1]))
		coast.append(coast[0])
		draw_polyline(coast, Color(palette[2]).lightened(0.17), maxf(1.0, scale * 0.10), true)
		for row in range(11):
			for column in range(18):
				var point := Vector2(column + 0.23 + (row % 3) * 0.17, row + 0.43)
				if Geometry2D.is_point_in_polygon(point, _land):
					draw_line(origin + point * scale, origin + (point + Vector2(0.22, 0)) * scale, Color(palette[1]).darkened(0.08), 1.0)
		for path in _layout.paths:
			var road := _to_canvas(_points(path), origin, scale)
			draw_polyline(road, Color(palette[2]), maxf(2.0, scale * 0.24), true)
	for i in _layout.buildings.size():
		var building: Dictionary = _layout.buildings[i]
		var rect := PortPlanData.building_rect(building.rect)
		_draw_building(Rect2(origin + rect.position * scale, rect.size * scale), building, palette, i == _selection)
	draw_rect(board, Color("c3af7c"), false, 1.0)


func _draw_building(cell: Rect2, building: Dictionary, palette: Array, selected: bool) -> void:
	var icon := _building_icon(str(building.get("kind", "")))
	if icon != null:
		draw_texture_rect(icon, cell, false)
		if selected:
			draw_rect(cell.grow(1.0), Color("ffe69c"), false, 2.0)
		return
	var roof := Color(palette[3])
	var wall := Color(palette[4])
	if building.kind == "pier":
		draw_rect(cell.grow(-1.0), Color("654b37"))
		var vertical := cell.size.y > cell.size.x
		var count := 6 if vertical else 9
		for i in range(1, count):
			var ratio := float(i) / count
			var across := Vector2(cell.size.x, 0) if vertical else Vector2(0, cell.size.y)
			var along := Vector2(0, cell.size.y) if vertical else Vector2(cell.size.x, 0)
			var start := cell.position + along * ratio
			draw_line(start, start + across, Color("a48154"), 1.0)
	elif building.kind == "market" and _layout.style == "visayas":
		draw_rect(cell.grow(-2.0), Color(palette[2]).lightened(0.10))
		for stall in [0.14, 0.69]:
			var stall_rect := Rect2(cell.position + cell.size * Vector2(stall, 0.16), cell.size * Vector2(0.17, 0.34))
			draw_rect(stall_rect, roof)
			draw_line(stall_rect.position, Vector2(stall_rect.end.x, stall_rect.position.y), wall, 2.0)
	elif building.kind == "workshop" and _layout.style in ["maluku", "banda"]:
		draw_rect(cell.grow(-2.0), Color(palette[2]).darkened(0.22))
		for rack in range(3):
			var y := cell.position.y + cell.size.y * (0.15 + rack * 0.16)
			draw_rect(Rect2(cell.position.x + cell.size.x * 0.15, y, cell.size.x * 0.70, cell.size.y * 0.10), wall)
	else:
		var x := cell.position.x
		var y := cell.position.y
		var w := cell.size.x
		var h := cell.size.y
		var raised: bool = _layout.style in ["visayas", "maluku", "banda"]
		var eaves := 0.30 if raised else 0.35
		var foot := 0.57 if raised else 0.65
		var house := Rect2(x + w * 0.12, y + h * eaves, w * 0.76, h * (foot - eaves))
		draw_rect(Rect2(x + w * 0.08, y + h * 0.23, w * 0.86, h * 0.48), Color("18232266"))
		draw_rect(house, wall)
		if raised:
			for post in [0.21, 0.47, 0.74]:
				draw_line(Vector2(x + w * post, house.end.y), Vector2(x + w * post, y + h * 0.72), roof.darkened(0.32), 2.0)
		elif _layout.style == "joseon":
			draw_rect(Rect2(x + w * 0.09, y + h * 0.60, w * 0.82, h * 0.09), Color("bcb3a0"))
		else:
			for beam in [0.26, 0.50, 0.74]:
				draw_line(Vector2(x + w * beam, y + h * 0.42), Vector2(x + w * beam, house.end.y), wall.darkened(0.27), 2.0)
		var ridge_y := y + h * (0.02 if raised else 0.11)
		var ridge_left := Vector2(x + w * 0.29, ridge_y)
		var ridge_right := Vector2(x + w * 0.71, ridge_y)
		var left_eave := Vector2(x + w * 0.04, y + h * 0.45)
		var right_eave := Vector2(x + w * 0.96, y + h * 0.45)
		var roof_points := PackedVector2Array([left_eave, ridge_left, ridge_right, right_eave])
		if _layout.style == "fujian" or _layout.style == "joseon":
			roof_points.insert(1, left_eave + Vector2(w * 0.10, -h * 0.06))
			roof_points.insert(4, right_eave + Vector2(-w * 0.10, -h * 0.06))
			left_eave.y -= h * 0.10
			right_eave.y -= h * 0.10
			roof_points[0] = left_eave
			roof_points[5] = right_eave
			roof_points.append(Vector2(x + w * 0.87, y + h * 0.47))
			roof_points.append(Vector2(x + w * 0.13, y + h * 0.47))
		draw_colored_polygon(roof_points, roof.lightened(0.10 if building.kind == "market" else 0.0))
		for band in [0.45, 0.75]:
			draw_line(ridge_left.lerp(left_eave, band), ridge_right.lerp(right_eave, band), roof.lightened(0.16), 1.0, true)
		draw_line(ridge_left, ridge_right, roof.lightened(0.31), 2.0, true)
	var font := get_theme_default_font()
	var font_size := clampi(int(_map_scale() * 0.48), 10, 14)
	var label := String(building.name)
	var label_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	while label_width > cell.size.x - 4 and font_size > 9:
		font_size -= 1
		label_width = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var label_pos := Vector2(cell.get_center().x - label_width * 0.5, cell.end.y - 4)
	draw_string_outline(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color("262926"))
	draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(palette[5]))
	if selected:
		draw_rect(cell.grow(-1.0), Color("f9dc95"), false, 1.0)


func _marker_style(fill: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_border_width_all(1)
	box.border_color = Color("f9dc95")
	return box


func _map_scale() -> float:
	return minf(size.x / PortPlanData.GRID.x, size.y / PortPlanData.GRID.y)


func _map_origin(scale: float) -> Vector2:
	return (size - PortPlanData.GRID * scale) * 0.5


func _points(raw: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for pair in raw:
		points.append(Vector2(pair[0], pair[1]))
	return points


func _to_canvas(points: PackedVector2Array, origin: Vector2, scale: float) -> PackedVector2Array:
	var positions := PackedVector2Array()
	for point in points:
		positions.append(origin + point * scale)
	return positions
