extends RefCounted
const Models=preload("res://hd/flotilla.gd")
const Regional = preload("res://regional_ships.gd")
## Ship plates for the 25 hull types.
##
## Files live in art/ships/<model id>.png and come from the DOS remake's HD
## redraws (see art/ships/SOURCE.md). Anything that needs a hull picture —
## battle view, shipyard list, fleet panel — should ask here instead of
## hard-coding a path.

const DIR := "res://art/ships/"
const BATTLE_DIR := "res://art/ships_battle/"
const MODELS := [
	"barcha", "hansa_cog", "md_ship_02", "md_ship_03", "md_ship_04",
	"caravela_latina", "md_ship_06", "brigantine", "nao", "carrack",
	"md_ship_10", "md_ship_11", "md_ship_12", "md_ship_13", "md_ship_14",
	"md_ship_15", "md_ship_16", "md_ship_17", "light_galley", "flanders_galley",
	"md_ship_20", "md_ship_21", "md_ship_22", "md_ship_23", "md_ship_24",
]

static var _cache := {}


static func plate(model: String) -> Texture2D:
	if Models.Art.on and Models.resolve(model)!="":return Models.plate(model)
	if model.is_empty():
		return null
	if _cache.has(model):
		return _cache[model]
	var path := DIR + Regional.art_id(model) + ".png"
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_cache[model] = texture
	return texture


# Original plates include the waterline and the waves at their actual
# palette index. Regional vessels keep their own illustrations.
static func register_plate(model: String, yard := false) -> Texture2D:
	if Models.Art.on and Models.resolve(model)!="":return Models.plate(model)
	if model in MODELS:
		return preload("res://md_counter_tiles.gd").texture(("ship_" if yard else "fleet_") + model)
	return plate(model)


static func plate_at(index: int) -> Texture2D:
	if index < 0 or index >= MODELS.size():
		return null
	return plate(MODELS[index])


## 32x32 top-down sprite used on the battle board (ship head up).
static func battle_plate(model: String) -> Texture2D:
	if Models.Art.on and Models.Art.REALISTIC_TACTICS and Models.resolve(model)!="":return Models.frame(model,8)
	if model.is_empty():
		return null
	var key := "b:" + model
	if _cache.has(key):
		return _cache[key]
	var path := BATTLE_DIR + Regional.art_id(model) + ".png"
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_cache[key] = texture
	return texture


## Every battle sprite that is missing on disk.
static func missing_battle() -> Array:
	var gaps := []
	for model: String in MODELS:
		if not ResourceLoader.exists(BATTLE_DIR + model + ".png"):
			gaps.append(model)
	return gaps


static func model_index(model: String) -> int:
	return MODELS.find(model)


## Every model that actually has a picture on disk, for audits.
static func missing() -> Array:
	var gaps := []
	for model: String in MODELS:
		if not ResourceLoader.exists(DIR + model + ".png"):
			gaps.append(model)
	return gaps


# Keep a handle only on the view, never on its gameplay model. F8 should not
# reload a menu, move focus, abandon an estimate, or discard the current bid.
static func bind_plate(node:TextureRect,model:String,yard:=false)->void:
	node.set_meta(&"plate_model",model)
	node.set_meta(&"plate_yard",yard)
	if not node.is_in_group(&"switchable_ship_plates"):node.add_to_group(&"switchable_ship_plates")
	refresh_plate(node)

static func refresh_plate(node:TextureRect)->void:
	node.texture=register_plate(node.get_meta(&"plate_model"),node.get_meta(&"plate_yard"))
	node.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if Models.Art.on else CanvasItem.TEXTURE_FILTER_NEAREST
