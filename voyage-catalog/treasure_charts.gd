extends RefCounted

const Terrain = preload("res://lisbon_terrain.gd")
const Outfitter = preload("res://outfitter.gd")
const Records = preload("res://data/native_shore.json")
const Villages = preload("res://data/adventure_villages.json")
const FIRST := 80
const LAST := 89
const SIZE := Vector2i(30,26)
const APPRAISAL_PRICE := 20000
const SHORE_ROWS := 98


static func native_layout(seed: int) -> Dictionary:
	# $3B390 first opens 50 of the same 98 shore rows the ten map records use.
	var active := PackedByteArray()
	active.resize(SHORE_ROWS)
	var count := 0
	while count < 50:
		seed = _next_seed(seed)
		var row := ((seed >> 16) & 0x7fff) % SHORE_ROWS
		if active[row] != 0: continue
		active[row] = 1
		count += 1
	var charts: Array[int] = []
	while charts.size() < 10:
		seed = _next_seed(seed)
		var row := ((seed >> 16) & 0x7fff) % SHORE_ROWS
		if active[row] == 0 and row not in charts: charts.append(row)
	return {"active":active,"charts":charts,"state":seed}


static func _next_seed(seed: int) -> int:
	return (seed * 0x41c64e6d + 0x3039) & 0xffffffff


static func site_at_row(row: int) -> Vector2i:
	var data: Dictionary = Villages.data[row]
	return Vector2i(data.x,data.y)


static func held(inventory: Array[String]) -> Array[String]:
	var maps: Array[String] = []
	for id in range(FIRST,LAST+1):
		var label := str(Outfitter.item(id).name)
		if label in inventory: maps.append(label)
	return maps


static func first_held(inventory: Array[String]) -> String:
	for item in inventory:
		if chart_id(item)>=FIRST: return item
	return ""


static func first_royal_treasure(captain: String, excavated: Array[int]) -> int:
	for candidate in Records.data[captain].royal_order:
		if int(candidate) not in excavated: return int(candidate)
	return -1


static func treasure_site(captain: String, item: int) -> Vector2i:
	var data: Dictionary = Records.data.get(captain,{})
	var point: Array = data.get("sites",{}).get(str(item),[])
	return Vector2i(point[0],point[1]) if point.size()==2 else Vector2i(-1,-1)


static func chart_id(chart: String) -> int:
	var item := Outfitter.identify(chart)
	var id := int(item.get("id",-1))
	return id if id>=FIRST and id<=LAST else -1


static func viewport_origin(site: Vector2i) -> Vector2i:
	return (site - Vector2i(15,14)).clamp(Vector2i.ZERO,Vector2i(2136,1056))


static func selector(maps: Array[String], selected: Callable) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(220,mini(maps.size(),4)*42)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for chart in maps:
		var button := Button.new()
		button.text = "查看" + chart
		button.custom_minimum_size.y = 38
		button.pressed.connect(selected.bind(chart))
		list.add_child(button)
	return scroll


@warning_ignore("integer_division")
static func picture(site: Vector2i) -> TextureRect:
	var top := viewport_origin(site)
	var pixel_size := SIZE * Terrain.TILE_PX
	var image := Image.create_empty(pixel_size.x,pixel_size.y,false,Image.FORMAT_RGB8)
	var indices := Terrain.WORLD_IMAGE.get_data()
	for y in SIZE.y:
		for x in SIZE.x:
			var tile := top + Vector2i(x,y)
			var index := (clampi(tile.y,0,Terrain.WORLD.y-1)*Terrain.WORLD.x+posmod(tile.x,Terrain.WORLD.x))*3
			var id := indices[index+1]
			var palette := indices[index+2]
			var src := Vector2i(id % 16,palette*16+id/16)*Terrain.TILE_PX
			image.blit_rect(Terrain.ATLAS_IMAGE,Rect2i(src,Vector2i.ONE*Terrain.TILE_PX),Vector2i(x,y)*Terrain.TILE_PX)
	var marker := (site-top)*Terrain.TILE_PX+Vector2i(4,4)
	image.fill_rect(Rect2i(marker-Vector2i(6,2),Vector2i(13,5)),Color("#35191a"))
	image.fill_rect(Rect2i(marker-Vector2i(2,6),Vector2i(5,13)),Color("#35191a"))
	image.fill_rect(Rect2i(marker-Vector2i(5,0),Vector2i(11,1)),Color("#ffd881"))
	image.fill_rect(Rect2i(marker-Vector2i(0,5),Vector2i(1,11)),Color("#ffd881"))
	var viewport := TextureRect.new()
	viewport.name = "TreasureChartPicture"
	viewport.texture = ImageTexture.create_from_image(image)
	viewport.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	viewport.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	viewport.set_meta("site",site)
	return viewport
