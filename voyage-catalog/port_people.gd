extends RefCounted

# Town identity follows the actual harbour, even when its streets borrow a map.
const Overseas := preload("res://overseas_registry.gd")
const TOWNS := {
	"sakai": "japan", "nagasaki": "japan",
	"port_122": "chumash",
	"port_130": "ming", "port_131": "japan", "port_132": "joseon",
	"port_133": "visayas", "port_134": "maluku", "port_135": "ming",
	"port_136": "ming", "port_137": "ming", "port_138": "ryukyu",
	"port_139": "joseon", "port_140": "ming", "port_141": "england",
	"port_142": "france", "port_143": "luzon", "port_144": "swahili",
	"port_145": "maghreb",
}
# The market uses the port's own broker for both the 16px counter actor
# and the dialogue portrait. Keep this separate from the room's art template.
const MARKET_HOSTS := {
	"port_94": [16, "street_scribe"], "port_95": [17, "street_broker"],
	"port_96": [18, "street_shipowner"], "port_97": [16, "street_scribe"],
	"sakai": [19, "sakai_innkeeper"], "nagasaki": [7, "nagasaki_clerk"],
	"port_130": [17, "street_broker"], "port_131": [7, "nagasaki_clerk"],
	"port_132": [7, "street_gat"], "port_135": [16, "street_scribe"],
	"port_136": [17, "street_broker"], "port_137": [16, "street_scribe"],
	"port_138": [18, "street_shipowner"], "port_139": [7, "street_gat"],
	"port_140": [17, "street_broker"],
}
# Regional innkeepers. Assign stable faces by port, independent of borrowed rooms.
const TAVERN_HOSTS := {
	"port_94": 8, "port_95": 2, "port_96": 0, "port_97": 1,
	"sakai": 6, "nagasaki": 7, "port_130": 0, "port_131": 6,
	"port_132": 3, "port_135": 1, "port_136": 2, "port_137": 1,
	"port_138": 5, "port_139": 4, "port_140": 0,
}
const PROFILES := {
	"ming": ["#ebad76", "#ad6546", "#252433", "#375667", "cap"],
	"japan": ["#edb987", "#aa6345", "#242433", "#39485f", "knot"],
	"joseon": ["#e9b17e", "#ab694c", "#282934", "#596956", "hat"],
	"ryukyu": ["#e5ab79", "#a06548", "#292735", "#8a4838", "band"],
	"visayas": ["#ce905e", "#874b34", "#29232a", "#994538", "wrap"],
	"maluku": ["#bb865e", "#704537", "#2a2329", "#7d563b", "woven"],
	"luzon": ["#d6976e", "#8c5539", "#2a2329", "#496858", "wrap"],
	"england": ["#efbf98", "#ac755a", "#4a3031", "#3d5966", "beret"],
	"france": ["#efbb94", "#ad7156", "#483133", "#674858", "beret"],
	"swahili": ["#a77052", "#654138", "#26242b", "#627a69", "kofia"],
	"maghreb": ["#d4a274", "#925a47", "#35272b", "#8a6146", "turban"],
	"chumash": ["#c98b66", "#86513e", "#2b252b", "#846248", "band"],
	"abbot": ["#e3ae7e", "#a7664a", "#30272b", "#a45729", "shaven"],
}

static var _portraits: Dictionary[String, Texture2D] = {}
static var _sheet: Dictionary[String, Texture2D] = {}
static var _temple: Texture2D


static func family(town: String) -> String:
	return TOWNS.get(town, "")


static func has_temple(port_id: int) -> bool:
	var model := Overseas.model(port_id)
	return model >= 94 and model <= 99


# Each entry points to a 40 by 48 portrait in the same bank. Resolve
# the town, never the interior template, before choosing a counter attendant.
const DESK_FACES := {
	"ming": {"banker":0, "shipwright":1, "guard":2, "palace_attendant":3, "monarch":3,
		"innkeeper":9, "innkeeper_woman":9, "harbormaster":10, "outfitter":11, "guild_elder":3, "house_steward":0},
	"japan": {"banker":4, "shipwright":5, "guard":6, "palace_attendant":7, "monarch":7,
		"innkeeper":13, "innkeeper_woman":13, "harbormaster":14, "outfitter":14, "guild_elder":4, "house_steward":14},
	"joseon": {"banker":12, "guild_elder":12, "harbormaster":12, "innkeeper":9, "shipwright":1, "outfitter":11},
	"ryukyu": {"banker":0, "guild_elder":15, "harbormaster":15, "innkeeper":9, "shipwright":1, "outfitter":11},
}


static func portrait(town: String, role: String, abbot := false) -> Texture2D:
	if not abbot and role == "tavern_keeper" and TAVERN_HOSTS.has(town):
		return _tavern_keeper(TAVERN_HOSTS[town])
	if not abbot and role == "market_master" and MARKET_HOSTS.has(town):
		return load("res://art/portraits_npc/resident_%02d.png" % MARKET_HOSTS[town][0]) as Texture2D
	if abbot:
		return _desk_face(8)
	var culture := "ming" if town in ["port_94","port_95","port_96","port_97"] else family(town)
	var desk: Dictionary = DESK_FACES.get(culture, {})
	if desk.has(role):
		# A shop and a house can use the very same original 40x48 cell.
		# Retain that artwork but distinguish their speaking jobs for HD.
		var distinguish := role=="house_steward" or (culture=="japan" and role in ["outfitter","banker"]) or (culture in ["joseon","ryukyu"] and role in ["harbormaster","banker"])
		return _desk_face(desk[role], town+":"+role if distinguish else "")
	if family(town).is_empty():
		return null
	var key := town + ":" + role
	if not _portraits.has(key):
		_portraits[key] = ImageTexture.create_from_image(_draw_portrait(culture, key, role))
		_portraits[key].set_meta("hd_villager",key)
	return _portraits[key]


static func _desk_face(index: int, station := "") -> Texture2D:
	var key := "counter:%d:" % index + station
	if not _portraits.has(key):
		var sheet := preload("res://art/portraits_npc/east_counters.png").get_image()
		@warning_ignore("integer_division")
		var row := index / 4
		var col := index % 4
		var cell := sheet.get_size() / 4
		var face := sheet.get_region(Rect2i(Vector2i(col,row) * cell + Vector2i(2,2),cell - Vector2i(4,4)))
		face.resize(40,48,Image.INTERPOLATE_LANCZOS)
		_portraits[key] = ImageTexture.create_from_image(face)
		if station.is_empty():_portraits[key].set_meta("hd_subject","desk/%02d"%index)
		else:_portraits[key].set_meta("hd_villager",station)
	return _portraits[key]


static func _tavern_keeper(index: int) -> Texture2D:
	var key := "tavern_keeper:%d" % index
	if not _portraits.has(key):
		var sheet := load("res://art/portraits_npc/east_taverns.png") as Texture2D
		var source := sheet.get_image()
		var col := index % 3
		var row := index / 3
		var x := [0,384,764,1145]
		var y := [0,454,915,1374]
		var rect := Rect2i(x[col]+2, y[row]+2, x[col+1]-x[col]-4, y[row+1]-y[row]-4)
		var face := source.get_region(rect)
		face.resize(40, 48, Image.INTERPOLATE_LANCZOS)
		_portraits[key] = ImageTexture.create_from_image(face)
		_portraits[key].set_meta("hd_subject","tavern/%02d"%index)
	return _portraits[key]


# Reuse the port's sixteen-pixel residents at the counter too. Distinguish
# the keeper on the back row from the server on the near side of the bar.
const ROOM_CAST := {
	"ming": {
		"cellarman":"street_scribe", "tavern_keeper":"street_broker", "server":"street_hostess", "sailor":"street_shipowner",
		"innkeeper":"street_scribe", "guild_elder":"street_broker", "banker":"street_scribe",
		"guard":"street_shipowner", "palace_attendant":"street_scribe", "monarch":"magistrate",
		"shipwright":"street_wright", "harbormaster":"street_scribe", "outfitter":"street_broker"
	},
	"japan": {
		"cellarman":"street_wright", "tavern_keeper":"sakai_shipwright", "server":"sakai_innkeeper", "sailor":"nagasaki_clerk",
		"innkeeper":"sakai_innkeeper", "guild_elder":"sakai_shipwright", "banker":"nagasaki_clerk",
		"guard":"nagasaki_clerk", "palace_attendant":"sakai_shipwright", "monarch":"magistrate",
		"shipwright":"sakai_shipwright", "harbormaster":"nagasaki_clerk", "outfitter":"sakai_innkeeper"
	},
	"joseon": {
		"cellarman":"street_scribe", "tavern_keeper":"street_gat", "server":"street_hostess", "sailor":"street_wright",
		"shipwright":"street_wright", "innkeeper":"street_hostess", "guild_elder":"street_gat",
		"harbormaster":"street_gat"
	},
	"ryukyu": {
		"cellarman":"street_broker", "tavern_keeper":"street_shipowner", "server":"street_island", "sailor":"street_wright",
		"shipwright":"street_wright", "innkeeper":"street_island", "guild_elder":"street_shipowner",
		"harbormaster":"street_wright"
	},
}


static func sprite_id(town: String, role: String) -> String:
	if role == "market_master" and MARKET_HOSTS.has(town):
		return MARKET_HOSTS[town][1]
	var culture: String = family(town)
	var cast: Dictionary = ROOM_CAST.get(culture,{})
	if cast.has(role):
		return cast[role]
	return "local:" + town + ":" + role if not culture.is_empty() else ""


static func sprite_sheet(id: String) -> Texture2D:
	if not _sheet.has(id):
		var parts := id.split(":")
		var culture := "abbot" if id == "abbot" else family(parts[1])
		var role := "abbot" if id == "abbot" else parts[2]
		_sheet[id] = ImageTexture.create_from_image(_draw_sprites(culture, id.trim_prefix("local:"), role))
	return _sheet[id]


static func temple_backdrop(source: Texture2D) -> Texture2D:
	if _temple != null:
		return _temple
	var art := source.get_image().duplicate() as Image
	art.convert(Image.FORMAT_RGBA8)
	var wood := Color("#6a3625")
	var red := Color("#a75239")
	var gold := Color("#d9ac57")
	var deep := Color("#3d292d")
	for window: Vector2i in [Vector2i(80, 16), Vector2i(144, 16), Vector2i(32, 48), Vector2i(192, 48)]:
		var x := window.x
		var y := window.y
		_rect(art, x - 7, y - 8, 14, 17, wood)
		_rect(art, x - 5, y - 6, 10, 13, Color("#d3ad71"))
		for slat in [-3, 0, 3]:
			_rect(art, x + slat, y - 6, 1, 13, red)
		_rect(art, x - 5, y, 10, 1, red)

	# Lay a Buddhist altar panel and incense vessels over the shared floor plan.
	_rect(art, 98, 8, 28, 24, wood)
	_rect(art, 100, 9, 24, 22, gold)
	_rect(art, 101, 10, 22, 20, deep)
	_poly(art, [112,11, 118,14, 120,21, 117,25, 107,25, 104,21, 106,14], Color("#81442d"))
	_rect(art, 111, 13, 3, 2, gold)
	_rect(art, 110, 15, 5, 4, gold)
	_poly(art, [110,18, 114,18, 117,22, 119,24, 117,26, 107,26, 105,24, 107,22], gold)
	_rect(art, 109, 23, 7, 1, red)
	_rect(art, 105, 27, 14, 2, red)
	for x in [95, 127]:
		_rect(art, x - 6, 44, 13, 12, Color("#a58575"))
		_rect(art, x - 1, 45, 1, 5, wood)
		_rect(art, x + 1, 43, 1, 7, wood)
		_rect(art, x - 4, 49, 9, 3, deep)
		_rect(art, x - 3, 52, 7, 2, gold)
	_rect(art, 99, 57, 26, 10, deep)
	_rect(art, 100, 57, 24, 3, gold)
	_rect(art, 101, 61, 22, 5, red)
	_rect(art, 104, 66, 16, 1, gold)
	_temple = ImageTexture.create_from_image(art)
	return _temple


static func _draw_portrait(culture: String, key: String, role: String) -> Image:
	var profile: Array = PROFILES[culture]
	var skin := Color(profile[0])
	var shade := Color(profile[1])
	var hair := Color(profile[2])
	var cloth := _cloth(profile, key)
	var cap: String = profile[4]
	var ink := Color("#2e2428")
	var highlight := skin.lightened(0.22)
	var trim := Color("#d8be94")
	var art := Image.create_empty(40, 48, false, Image.FORMAT_RGBA8)
	var detail := posmod(key.hash(), 5)
	var woman := role in ["server", "innkeeper_woman"]
	art.fill(Color("#403035").lerp(cloth, 0.28))
	_poly(art, [0,48, 0,43, 5,39, 13,37, 17,34, 27,33, 31,37, 39,40, 40,48], ink)
	_poly(art, [1,48, 3,43, 16,37, 26,35, 30,38, 38,42, 40,48], cloth)
	_poly(art, [13,37, 18,34, 27,34, 29,38, 20,48, 15,42], shade)
	_poly(art, [14,38, 16,37, 21,43, 28,36, 31,38, 24,48, 20,48], trim if cap != "shaven" else Color("#e99f51"))
	_poly(art, [11,11, 15,6, 23,4, 31,7, 34,12, 35,22, 33,26, 31,32, 25,38, 19,37, 14,34, 11,28, 9,24, 9,16], ink)
	_poly(art, [12,12, 17,8, 25,7, 31,10, 33,16, 31,23, 32,25, 29,31, 24,36, 19,36, 15,33, 13,28, 10,24, 10,17], shade)
	_poly(art, [13,13, 17,9, 26,8, 31,12, 31,20, 28,24, 30,27, 27,31, 23,34, 17,33, 16,29, 12,25, 11,18], skin)
	_poly(art, [15,13, 18,10, 25,10, 25,13, 20,14, 16,17, 13,17], highlight)
	_poly(art, [31,21, 34,20, 34,24, 33,27, 30,28, 30,25], skin)
	_rect(art, 32, 23, 1, 2, shade)
	_rect(art, 13, 19, 5, 1, hair)
	_rect(art, 22, 18, 6, 1, hair)
	_rect(art, 13, 21, 5, 1, ink)
	_rect(art, 22, 20, 6, 1, ink)
	_rect(art, 14, 22, 2, 1, highlight)
	_rect(art, 24, 21, 2, 1, highlight)
	_poly(art, [19,21, 21,23, 19,26, 22,26, 22,27, 17,27], shade)
	_rect(art, 18, 30, 6, 1, shade.darkened(0.45))
	_rect(art, 20, 32, 3, 1, highlight)
	if cap == "shaven":
		_rect(art, 13, 16, 5, 1, shade)
		_rect(art, 16, 28, 1, 2, shade)
		_rect(art, 26, 26, 2, 1, shade)
		return art

	_poly(art, [10,10, 14,6, 21,5, 29,6, 33,10, 34,19, 31,22, 30,16, 27,12, 21,13, 14,13, 11,17, 10,22, 9,19], hair)
	match cap:
		"cap":
			_poly(art, [9,13, 9,10, 13,9, 14,5, 26,4, 30,6, 31,10, 35,12, 34,15, 10,15], ink)
			_poly(art, [11,12, 15,11, 16,6, 25,5, 28,7, 30,12, 33,13, 32,14, 11,14], cloth.darkened(0.33))
		"hat":
			_rect(art, 7, 12, 30, 2, hair)
			_poly(art, [13,12, 17,4, 26,4, 30,12], ink)
			_rect(art, 17, 10, 11, 1, cloth.lightened(0.25))
		"knot":
			_poly(art, [18,9, 20,4, 25,3, 29,5, 25,9], hair)
			_rect(art, 21, 6, 5, 1, cloth.lightened(0.3))
		"band", "wrap", "woven", "kofia", "turban", "beret":
			var band := cloth.lightened(0.23) if cap not in ["kofia", "turban"] else trim
			if cap in ["wrap", "woven", "kofia", "turban", "beret"]:
				_poly(art, [8,13, 10,8, 15,5, 28,5, 34,8, 36,13, 33,16, 10,15], band.darkened(0.24))
				_poly(art, [11,10, 15,6, 28,6, 33,9, 33,11, 20,9], band)
			var slant := 13 if cap == "turban" else 12
			_poly(art, [10,12, 20,slant, 34,11, 33,14, 20,15, 10,15], band)
			if cap in ["woven", "kofia", "band"]:
				for x in range(12, 33, 4):
					_rect(art, x, 13, 2, 1, trim if cap != "kofia" else shade)

	if woman:
		_poly(art, [31,23, 34,23, 35,32, 38,39, 29,37, 29,34], hair)
		_rect(art, 32, 26, 2, 2, trim)
	elif detail in [0, 2, 4] and role not in ["townsfolk", "patron"]:
		_poly(art, [15,29, 17,28, 20,28, 21,29, 24,28, 27,29, 27,31, 22,30, 16,31], hair)
		if detail == 4:
			_poly(art, [17,34, 20,33, 23,34, 26,32, 25,38, 22,40, 19,37], hair)
	return art


static func _draw_sprites(culture: String, key: String, role: String) -> Image:
	var profile: Array = PROFILES[culture]
	var skin := Color(profile[0])
	var shade := Color(profile[1])
	var hair := Color(profile[2])
	var cloth := _cloth(profile, key)
	var cap: String = profile[4]
	var ink := Color("#332833")
	var art := Image.create_empty(16, 64, false, Image.FORMAT_RGBA8)
	for direction in 4:
		var y := direction * 16
		var profile_view := direction >= 2
		var face_x := 6 if direction == 2 else (7 if direction == 3 else 6)
		_rect(art, 4, y + 13, 3, 3, ink)
		_rect(art, 9, y + 13, 3, 3, ink)
		_rect(art, 3, y + 8, 10, 6, ink)
		_rect(art, 4, y + 8, 8, 5, cloth)
		_rect(art, 4, y + 9, 1, 3, cloth.lightened(0.28))
		_rect(art, 11, y + 9, 1, 3, cloth.darkened(0.27))
		if direction != 1:
			_rect(art, 5, y + 9, 1, 1, Color("#d3b58c"))
			_rect(art, 6, y + 10, 1, 1, Color("#d3b58c"))
			_rect(art, 7, y + 11, 1, 1, Color("#d3b58c"))
		_rect(art, 5, y + 2, 6, 6, ink)
		_rect(art, 6, y + 1, 4, 2, ink)
		_rect(art, face_x, y + 3, 4, 4, hair if direction == 1 and cap != "shaven" else skin)
		if cap != "shaven":
			_rect(art, 5, y + 2, 6, 2, hair)
			if cap in ["cap", "hat", "beret", "kofia", "turban", "wrap", "band", "woven"]:
				_rect(art, 5, y + 3, 6, 1, cloth.lightened(0.32))
			if cap in ["hat", "beret"]:
				_rect(art, 4, y + 3, 8, 1, hair)
			if cap == "knot":
				_rect(art, 7, y, 2, 2, hair)
		else:
			_rect(art, 6, y + 2, 4, 2, skin)
			_rect(art, 7, y + 2, 2, 1, skin.lightened(0.27))
		if direction != 1:
			_rect(art, face_x + (0 if direction == 2 else 2), y + 5, 1, 1, hair)
			if not profile_view:
				_rect(art, 6, y + 5, 1, 1, hair)
			_rect(art, face_x + 1, y + 6, 2, 1, shade)
		if role == "server":
			_rect(art, 10, y + 5, 1, 4, hair)
	return art


static func _cloth(profile: Array, key: String) -> Color:
	var cloth := Color(profile[3])
	if key == "abbot":
		return cloth
	return cloth.lerp(Color("#b59563"), float(posmod(key.hash(), 6)) * 0.095)


static func _rect(art: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	art.fill_rect(Rect2i(x, y, w, h), color)


static func _poly(art: Image, coords: Array, color: Color) -> void:
	var polygon := PackedVector2Array()
	var bounds := Rect2(Vector2(coords[0], coords[1]), Vector2.ZERO)
	for i in range(0, coords.size(), 2):
		var point := Vector2(coords[i], coords[i + 1])
		polygon.append(point)
		bounds = bounds.expand(point)
	for y in range(maxi(0, int(bounds.position.y)), mini(art.get_height(), ceili(bounds.end.y))):
		for x in range(maxi(0, int(bounds.position.x)), mini(art.get_width(), ceili(bounds.end.x))):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), polygon):
				art.set_pixel(x, y, color)
