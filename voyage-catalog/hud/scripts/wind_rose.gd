extends Control
## North is fixed on the chart. The vermilion point indicates where the wind blows.
const INK := Color("#392519")
const BRASS := Color("#ac7536")
const LIGHT := Color("#ffe8a1")
const PAPER := Color("#e5ca8c")
const TEAL := Color("#305653")

var needle := Node2D.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	needle.name = "WindNeedle"
	needle.draw.connect(_draw_needle)
	add_child(needle)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	needle.position = size * 0.5
	needle.scale = Vector2.ONE * minf(size.x, size.y) / 60.0
	queue_redraw()


func set_wind(angle: float, active: bool) -> void:
	needle.visible = active
	needle.rotation = angle


func _draw() -> void:
	draw_set_transform(size * 0.5, 0, needle.scale)
	# Recessed brass bezel, worn lit edge and two engraved chapter rings.
	for band in [[30, INK], [29, BRASS], [27, INK], [26, LIGHT], [25, PAPER]]:
		draw_circle(Vector2.ZERO, band[0], band[1], true, -1, true)
	draw_arc(Vector2.ZERO, 28.5, PI, TAU - 0.5, 40, LIGHT, 1.2, true)
	draw_arc(Vector2.ZERO, 28.5, 0.0, 2.4, 32, Color("#754521"), 1.3, true)
	for i in 32:
		var ray := Vector2.UP.rotated(i * TAU / 32)
		draw_line(ray * (21 if i % 4 == 0 else 23), ray * 25, INK, 1.0, true)
		if i % 8 == 4:
			draw_circle(ray * 28, 1.2, LIGHT)
	draw_arc(Vector2.ZERO, 20.5, 0, TAU, 64, BRASS, 1.0, true)
	# Split each point along its ridge, like the ink wash on a portolan chart.
	for i in 8:
		var axis := Vector2.UP.rotated(i * PI / 4.0)
		var tip := axis * (20 if i % 2 == 0 else 15)
		var base := axis * 4.0
		var edge := axis.orthogonal() * 3.5
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, base + edge, tip]), TEAL if i % 2 == 0 else BRASS)
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, base - edge, tip]), LIGHT)
		draw_polyline(PackedVector2Array([base - edge, tip, base + edge]), INK, 0.9, true)
	draw_colored_polygon(PackedVector2Array([Vector2(0,-29), Vector2(3,-23), Vector2(0,-21), Vector2(-3,-23)]), Color("#872916"))
	draw_circle(Vector2.ZERO, 3.5, INK)
	draw_circle(Vector2.ZERO, 2.5, LIGHT)


func _draw_needle() -> void:
	# Zero radians points east, as in the HUD's chart coordinates.
	var point := Vector2(24, 0)
	var tail := Vector2(-15, 0)
	var width := Vector2(0, 4.5)
	needle.draw_colored_polygon(PackedVector2Array([tail, -width, point, width]), Color("#fff2c7"))
	needle.draw_colored_polygon(PackedVector2Array([-width, point, width]), Color("#c32b18"))
	needle.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, point, width]), Color("#871e12"))
	needle.draw_polyline(PackedVector2Array([tail, -width, point, width, tail]), INK, 1.25, true)
	needle.draw_circle(Vector2.ZERO, 4, INK, true, -1, true)
	needle.draw_circle(Vector2.ZERO, 2.8, BRASS)
	needle.draw_circle(Vector2(-0.5, -0.5), 1.6, LIGHT)
