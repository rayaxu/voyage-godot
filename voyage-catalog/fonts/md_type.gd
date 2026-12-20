extends RefCounted
## MD numeral tiles first, then ChillBitmap 16px v2.502 (unmodified
## font bytes, stored as a compressed Godot FontFile with no smoothing).
## https://github.com/Warren2060/ChillBitmap/releases/tag/v2.502
const TEXT := preload("res://fonts/md_numbers.tres")

static func apply(node: Control, pixels: int = 16) -> void:
	node.add_theme_font_override("font", TEXT)
	node.add_theme_font_size_override("font_size", pixels)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
