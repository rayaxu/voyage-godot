extends Control

signal continued

var portrait := TextureRect.new()
var speaker := Label.new()
var line := Label.new()
var next := Button.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 16
	panel.offset_right = -16
	panel.offset_top = -152
	panel.offset_bottom = -12
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("#f2e3b9")
	paper.border_color = Color("#ab823b")
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		paper.set_content_margin(side, 12)
	panel.add_theme_stylebox_override("panel", paper)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	portrait.custom_minimum_size = Vector2(80, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(portrait)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	speaker.add_theme_color_override("font_color", Color("#63441e"))
	speaker.add_theme_font_size_override("font_size", 20)
	column.add_child(speaker)
	line.add_theme_color_override("font_color", Color("#182b31"))
	line.add_theme_font_size_override("font_size", 22)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(line)
	next.text = "继续"
	next.custom_minimum_size = Vector2(84, 48)
	next.size_flags_vertical = Control.SIZE_SHRINK_END
	next.pressed.connect(func(): continued.emit())
	row.add_child(next)
	next.grab_focus()


func show_page(person: String, art: String, words: String, officer: Dictionary = {}) -> void:
	var portraits := preload("res://character_portraits.gd")
	if officer.is_empty():
		portrait.texture = portraits.story_art(art) if not art.is_empty() else portraits.for_person(person)
	else:
		portrait.texture = portraits.for_officer(officer)
	portrait.visible = portrait.texture != null
	speaker.text = person
	line.text = words
