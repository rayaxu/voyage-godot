extends RefCounted

const Outfitter = preload("res://outfitter.gd")
const INSTRUMENTS := [20, 21, 22]
const SPYGLASS := "望远镜"
const MINIMUM_REACH := 2


static func reach(lookouts: int, spyglass: bool) -> int:
	# Japanese MD $030F34 and $0519B6.
	return maxi(MINIMUM_REACH, mini(12, lookouts) * (2 if spyglass else 1))


static func on_watch(position: Vector2, target: Vector2, radius: int) -> bool:
	var x := absf(wrapf(floorf(target.x) - floorf(position.x), -1080.0, 1080.0))
	var y := absf(floorf(target.y) - floorf(position.y))
	return x <= radius and y <= radius


static func instruments(inventory: Array[String]) -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	for id in INSTRUMENTS:
		var item := Outfitter.item(id)
		if str(item.name) in inventory:
			available.append(item)
	return available


@warning_ignore("integer_division")
static func bearing(position: Vector2, precision: int) -> String:
	assert(precision in [1, 2, 5])
	var dy := floori(position.y) - 641
	var dx := posmod(floori(position.x) - 179 + 1080, 2160) - 1080
	var latitude := (absi(dy) + int(dy >= 0)) * 5 / 36 / precision * precision
	var longitude := absi(dx) / 6 / precision * precision
	return "%s%d°　%s%d°" % ["南纬" if dy >= 0 else "北纬", latitude,
		"西经" if dx < 0 else "东经", longitude]
