extends SceneTree
## Battle-board sprites: 25 files, 32x32, transparent, one per hull type.
##
##   godot --headless --path voyage-catalog --script ../work/asset-audit/battle_ship_qa.gd

const ShipArt = preload("res://ship_art.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	_check(ShipArt.missing_battle().is_empty(), "all 25 hull types have a battle sprite (missing: %s)" % str(ShipArt.missing_battle()))
	for model: String in ShipArt.MODELS:
		var texture := ShipArt.battle_plate(model)
		_check(texture != null, "%s loads" % model)
		if texture == null:
			continue
		_check(texture.get_width() == 32 and texture.get_height() == 32,
			"%s is 32x32 (%dx%d)" % [model, texture.get_width(), texture.get_height()])
		var image := texture.get_image()
		_check(image != null and image.detect_alpha() != Image.ALPHA_NONE,
			"%s keeps an alpha channel" % model)
	_check(ShipArt.battle_plate("") == null, "empty model returns null")
	_check(ShipArt.battle_plate("nope") == null, "unknown model returns null")
	# the UI plate and the board sprite must not collide in the cache
	_check(ShipArt.plate("nao") != ShipArt.battle_plate("nao"), "big plate and board sprite differ")

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
