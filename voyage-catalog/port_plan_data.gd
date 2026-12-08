extends RefCounted

const GRID := Vector2(18, 11)
const STYLES := ["fujian", "hakata", "joseon", "visayas", "maluku", "banda"]
const BUILDING_KINDS := ["pier", "market", "landmark", "inn", "warehouse", "workshop"]


static func validate(port: Dictionary, goods: Dictionary) -> String:
	if not port.has("layout") and not port.has("market"):
		return ""
	if port.get("trade_region") not in ["east_asia", "southeast_asia"]:
		return "港口缺少有效贸易区"
	var layout: Variant = port.get("layout")
	if not layout is Dictionary or layout.get("style") not in STYLES:
		return "港区缺少有效的建筑风格"
	if not layout.get("water") is String or layout.water.strip_edges().is_empty():
		return "港区缺少水域名称"
	var land := _points(layout.get("land"))
	if land.size() < 3 or Geometry2D.triangulate_polygon(land).is_empty():
		return "海岸线无法形成陆地"
	var paths: Variant = layout.get("paths")
	if not paths is Array:
		return "港区道路格式有误"
	for path in paths:
		if _points(path).size() < 2:
			return "港区道路必须至少有两个有效坐标"

	var buildings: Variant = layout.get("buildings")
	if not buildings is Array:
		return "港区缺少建筑"
	var occupied: Array[Rect2] = []
	var piers := 0
	var markets := 0
	for building in buildings:
		if not building is Dictionary or building.get("kind") not in BUILDING_KINDS:
			return "未知的港区建筑类型"
		for field in ["name", "description"]:
			if not building.get(field) is String or building[field].strip_edges().is_empty():
				return "港区建筑缺少 %s" % field
		var cells: Variant = building.get("rect")
		if not cells is Array or cells.size() != 4:
			return "%s缺少位置或大小" % building.name
		for value in cells:
			if not _whole_number(value):
				return "%s的建筑坐标必须为整数" % building.name
		var rect := building_rect(cells)
		if rect.size.x <= 0 or rect.size.y <= 0 or not Rect2(Vector2.ZERO, GRID).encloses(rect):
			return "%s超出港区范围" % building.name
		for existing in occupied:
			if existing.intersects(rect):
				return "%s和其他建筑重叠" % building.name
		occupied.append(rect)
		var shore_corners := _land_corners(rect, land)
		if building.kind == "pier":
			piers += 1
			if shore_corners == 0 or shore_corners == 4:
				return "%s必须横跨陆地和水域" % building.name
		elif shore_corners != 4:
			return "%s必须位于陆地上" % building.name
		if building.kind == "market":
			markets += 1
	if piers != 1 or markets != 1:
		return "港区应有一座码头和一座市场"

	var offers: Variant = port.get("market")
	if not offers is Array or offers.is_empty():
		return "港口市场缺少货品"
	var listed: Dictionary = {}
	for offer in offers:
		if not offer is Dictionary or not offer.get("good") is String or not goods.has(offer.good):
			return "港口市场关联了不存在的货品"
		if listed.has(offer.good):
			return "港口市场的货品重复 %s" % offer.good
		listed[offer.good] = true
		for field in ["stock", "price"]:
			var value: Variant = offer.get(field)
			if not _whole_number(value) or value < 1:
				return "市场的库存与价格必须为正整数"
	var imports: Variant = port.get("imports")
	if not imports is Array or imports.is_empty():
		return "港口市场缺少收购货品"
	for offer in imports:
		if not offer is Dictionary or not offer.get("good") is String or not goods.has(offer.good):
			return "收购表关联了不存在的货品"
		if listed.has(offer.good):
			return "港口市场的货品重复 %s" % offer.good
		listed[offer.good] = true
		for field in ["price", "floor_price", "full_price_units", "quota"]:
			var value: Variant = offer.get(field)
			if not _whole_number(value) or value < 1:
				return "收购数量与价格必须为正整数"
		if offer.floor_price >= offer.price or offer.full_price_units >= offer.quota:
			return "收购价应随数量降低，并且总量大于原价批次"
	return ""


static func building_rect(cells: Array) -> Rect2:
	return Rect2(cells[0], cells[1], cells[2], cells[3])


static func _points(input: Variant) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not input is Array:
		return points
	for pair in input:
		if not pair is Array or pair.size() != 2 or not _whole_number(pair[0]) or not _whole_number(pair[1]):
			return PackedVector2Array()
		if pair[0] < 0 or pair[1] < 0 or pair[0] > GRID.x or pair[1] > GRID.y:
			return PackedVector2Array()
		points.append(Vector2(pair[0], pair[1]))
	return points


static func _whole_number(value: Variant) -> bool:
	return (value is int or value is float) and value == int(value)


static func _land_corners(rect: Rect2, land: PackedVector2Array) -> int:
	var inner := rect.grow(-0.04)
	var count := 0
	for point in [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]:
		if Geometry2D.is_point_in_polygon(point, land):
			count += 1
	return count
