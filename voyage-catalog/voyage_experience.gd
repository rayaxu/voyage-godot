extends RefCounted

const START := {
	"joao": [1, 1, 0, 0], "catalina": [8, 10, 190, 170], "otto": [10, 12, 140, 210],
	"ernst": [11, 1, 120, 0], "pietro": [4, 1, 110, 0], "ali": [1, 1, 0, 0],
}
const MAX_LEVEL := 100

var navigation := 1
var combat := 1
var navigation_xp := 0
var combat_xp := 0


func _init(captain := "joao") -> void:
	var initial: Array = START[captain]
	navigation = initial[0]
	combat = initial[1]
	navigation_xp = initial[2]
	combat_xp = initial[3]


func arrive(days: int) -> void:
	var passage := clampi(days, 0, 70)
	var next := _advance(navigation, navigation_xp + 2 * passage * passage)
	navigation = next.x
	navigation_xp = next.y


func gain_combat(points: int) -> void:
	var next := _advance(combat, combat_xp + points)
	combat = next.x
	combat_xp = next.y

func remaining_experience() -> Vector2i:
	return Vector2i(_threshold(navigation) - navigation_xp, _threshold(combat) - combat_xp)


func _advance(level: int, xp: int) -> Vector2i:
	while level < MAX_LEVEL and xp >= _threshold(level):
		xp -= _threshold(level)
		level += 1
	return Vector2i(level, xp if level < MAX_LEVEL else 0)


func _threshold(level: int) -> int:
	var rated := mini(level, 18)
	return 30 * rated * rated


func save_state() -> Dictionary:
	return {"navigation": navigation, "combat": combat, "navigation_xp": navigation_xp, "combat_xp": combat_xp}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for field in ["navigation", "combat", "navigation_xp", "combat_xp"]:
		var value: Variant = data.get(field)
		if not (value is int or value is float) or not is_finite(value) or value != floor(value):
			return false
		var low := 0 if field.ends_with("_xp") else 1
		if value < low or value > (65535 if low == 0 else MAX_LEVEL):
			return false
		set(field, int(value))
	return true
