extends RefCounted

var rats := false
var scurvy := false
# Transient, per voyage. Loading an existing condition must not repeat the alarm.
var notice := ""


@warning_ignore("integer_division")
func advance_day(day: int, luck: int, navigation_level: int, cat: bool, roll: Callable) -> void:
	# $30FF6 increments the voyage byte before $30D98 checks both hazards.
	day &= 0xff
	if not rats and not cat and day > 30 and roll.call(2 + navigation_level / 5) == 0:
		rats = roll.call(105) > luck
	if not scurvy and day > 60:
		scurvy = roll.call(105) > luck


@warning_ignore("integer_division")
static func scurvy_losses(knowledge: int, variation: int) -> int:
	return (100 - clampi(knowledge,0,100)) / 5 + variation


func save_state() -> Dictionary:
	return {"rats": rats, "scurvy": scurvy}


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("rats") is bool or not data.get("scurvy") is bool:
		return false
	rats = data.rats
	scurvy = data.scurvy
	return true
