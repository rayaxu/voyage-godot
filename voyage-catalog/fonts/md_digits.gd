extends RefCounted
# JP status tiles 1C..2F (two rows per digit) are the default font.
# Numeric readouts use 40..49 and 4D with palette e/f, including the
# original slash. Mixed text keeps the regular CJK font as fallback.
const LIGHT := preload("res://fonts/md_compact.tres")
const HIGH := preload("res://fonts/md_green.tres")

static func readout(label: Label, pixels := 12, high := false) -> void:
	label.add_theme_font_override("font", HIGH if high else LIGHT)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_font_size_override("font_size", pixels)
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
