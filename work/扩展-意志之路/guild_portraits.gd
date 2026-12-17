extends RefCounted
# Dedicated expansion atlas. No story, officer or generated face indices are overwritten.
static var _atlas: Image
static var _cache := {}
static func get_face(officer: Dictionary) -> Texture2D:
	var slot := int(officer.get("portrait_slot",-1))
	if slot < 0 or slot >= 28:
		return null
	if _cache.has(slot):
		return _cache[slot]
	if _atlas == null:
		_atlas=Image.load_from_file("res://商会头像.png")
	if _atlas == null or _atlas.get_size()!=Vector2i(200,288):
		return null
	var region := Rect2i(40*(slot%5),48*(slot/5),40,48)
	_cache[slot]=ImageTexture.create_from_image(_atlas.get_region(region))
	return _cache[slot]
