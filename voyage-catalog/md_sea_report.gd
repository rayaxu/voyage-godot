extends RefCounted
## MD sea messages use the lower edge and leave the ship and the flag visible.
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
const Type := preload("res://fonts/md_type.gd")
const Portraits := preload("res://character_portraits.gd")


static func pin_bottom(panel: Control) -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 18
	panel.offset_right = -18
	panel.offset_bottom = -12
	panel.offset_top = -12
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


static func officer(host, contents: VBoxContainer, text: String, lookout := false) -> HBoxContainer:
	var sheet := PanelContainer.new()
	sheet.name = "ShoreQuestion"
	sheet.add_theme_stylebox_override("panel", Paper.inset(24, 16))
	contents.add_child(sheet)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 18)
	sheet.add_child(strip)
	var game = host.game
	var mate: Dictionary = game.weather_reporter() if lookout else game.weather_officers().get("vice", {})
	var face: Texture2D
	if not mate.is_empty(): face = Portraits.for_officer(mate)
	if face == null and game.captain_id == "joao": face = Portraits.for_person("洛克", game.captain_id)
	if face == null: face = Portraits.for_person("水手", game.captain_id)
	if face == null: face = host.Profiles.portrait(game.captain_id)
	var art: TextureRect = host._menu_texture(face, Vector2(64, 78))
	art.name = "ShoreOfficer"
	strip.add_child(art)
	var line := Label.new()
	line.name = "Ask"
	line.text = text
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_color_override("font_color", Paper.INK)
	Type.apply(line)
	strip.add_child(line)
	return strip


static func advance(host, strip: HBoxContainer, command: Callable) -> Button:
	var next := Button.new()
	next.name = "Continue"
	next.set_meta("own_focus_style", true)
	next.text = "继续"
	next.tooltip_text = next.text
	next.custom_minimum_size = Vector2(48, 48)
	next.size_flags_vertical = Control.SIZE_SHRINK_END
	next.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal","hover","pressed","hover_pressed","focus"]:
		next.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for ink in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color","font_outline_color","font_shadow_color"]:
		next.add_theme_color_override(ink, Color.TRANSPARENT)
	next.draw.connect(func():
		var center := (next.size * 0.5).round()
		var shade := Paper.ACTIVE if next.has_focus() or next.is_hovered() else Paper.INK
		var triangle := PackedVector2Array([center+Vector2(-8,-4), center+Vector2(8,-4), center+Vector2(0,6)])
		next.draw_colored_polygon(triangle, shade)
	)
	host.music.bind_choice(next, false)
	next.pressed.connect(command)
	strip.add_child(next)
	next.grab_focus()
	return next


static func show_at_sea(host, key: String, text: String, ack: Callable, oil: bool) -> void:
	var body: VBoxContainer = host._open_port_popup("", Vector2.ZERO, key)
	host.sea.dialogue_paused = true
	host._port_popup.color = Color.TRANSPARENT
	var frame := body.get_parent() as PanelContainer
	var center := frame.get_parent()
	frame.reparent(host._port_popup, false)
	center.queue_free()
	pin_bottom(frame)
	var bottle: Button
	if oil:
		var bottles: int = host.game.inventory.count(host.Opening.Outfitter.STORM_OIL)
		if host.game.sailing_weather.storm and bottles > 0:
			var panel := PanelContainer.new()
			panel.add_theme_stylebox_override("panel", Paper.inset(20, 12))
			panel.size_flags_horizontal = Control.SIZE_SHRINK_END
			body.add_child(panel)
			bottle = host._menu_button(panel, "使用圣香油（余 %d 瓶）" % bottles, host._use_oil_in_storm)
			bottle.name = "CalmStorm"
	var strip := officer(host, body, text, key == "StormWarning")
	var next := advance(host, strip, ack)
	if bottle != null:
		next.focus_neighbor_top = next.get_path_to(bottle)
		bottle.focus_neighbor_bottom = bottle.get_path_to(next)
