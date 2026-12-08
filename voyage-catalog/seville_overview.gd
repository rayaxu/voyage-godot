extends Control

var map := preload("res://md_town_map.gd").new()


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	if not map.load_port("seville"):
		push_error("塞维利亚街区图块加载失败")
		map = null


func _draw() -> void:
	if map == null:
		return
	var scale_factor := minf(size.x, size.y) / map.WORLD_SIZE.x
	var extent := Vector2(map.WORLD_SIZE)
	draw_set_transform((size - extent * scale_factor) / 2, 0, Vector2.ONE * scale_factor)
	map.draw_on(self, Rect2(Vector2.ZERO, extent))
