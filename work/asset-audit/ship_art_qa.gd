extends SceneTree
## Ship plate coverage for the 25 hull types.
##
##   godot --headless --path voyage-catalog --script ../work/asset-audit/ship_art_qa.gd

const ShipArt = preload("res://ship_art.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	_check(ShipArt.MODELS.size() == 25, "table lists 25 hull types")
	_check(ShipArt.missing().is_empty(), "every hull type has a plate (missing: %s)" % str(ShipArt.missing()))

	for index in ShipArt.MODELS.size():
		var model: String = ShipArt.MODELS[index]
		var plate := ShipArt.plate(model)
		_check(plate != null, "%s loads" % model)
		if plate != null:
			_check(plate.get_width() >= 256, "%s is at least 256px wide (%d)" % [model, plate.get_width()])

	_check(ShipArt.plate_at(0) != null, "index access works")
	_check(ShipArt.plate_at(99) == null, "out-of-range index returns null")
	_check(ShipArt.plate("nope") == null, "unknown model returns null")
	_check(ShipArt.model_index("md_ship_10") == 10, "model index matches the ROM order")

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
