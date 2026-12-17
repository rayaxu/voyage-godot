extends AcceptDialog

const Chart = preload("res://cartography.gd")
const Terrain = preload("res://lisbon_terrain.gd")

func open_chart(chart: Chart, canal_mask := 0) -> void:
	title = "测绘海图"
	ok_button_text = "收起海图"
	var box := VBoxContainer.new()
	add_child(box)
	var picture := TextureRect.new()
	var map := Image.create_empty(Chart.WIDTH * 4, Chart.HEIGHT * 4, false, Image.FORMAT_RGB8)
	var terrain := Terrain.new()
	terrain.sync_canals(canal_mask)
	for y in map.get_height():
		for x in map.get_width():
			var color := Color("#625641")
			if chart.known(x >> 2, y >> 2):
				var land := not terrain.raw_water(Vector2i(x * 6 + 3, y * 6 + 3))
				color = Color("#d8be87") if land else Color("#447782")
			map.set_pixel(x, y, color)
	for line: Array in terrain.canal_lines():
		for i in range(1, line.size()):
			var from: Vector2i = line[i - 1]
			var to: Vector2i = line[i]
			var direction := (to - from).sign()
			var point := from
			while true:
				var pixel := point / 6
				if chart.known(pixel.x >> 2, pixel.y >> 2):
					map.set_pixelv(pixel, Color("#447782"))
				if point == to:
					break
				point += direction
	picture.texture = ImageTexture.create_from_image(map)
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(320,160)
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(picture)
	var summary := Label.new()
	summary.text = "已绘海域　%d / %d　　本次可报告　%d" % [chart.surveyed, Chart.WORLD_CELLS, chart.pending]
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(summary)
	close_requested.connect(queue_free)
	confirmed.connect(queue_free)
	popup_centered_clamped(Vector2i(700,390), 0.92)
