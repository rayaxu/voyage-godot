extends RefCounted

const HARBORS = preload("res://data/md_harbors.json")
const COMMANDERS = preload("res://data/recruit_fleet_commanders.json")
const Outfitter = preload("res://outfitter.gd")
static var _ships: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/md_encounter_ship_types.json"))
const DUEL_WEAPONS := [15, 7, 13, 12, 14, 11]
const DUEL_ARMOR := [17, 18, 19, 19]

const FLAG_NAMES := ["葡萄牙", "西班牙", "奥斯曼", "英格兰", "意大利", "荷兰", "海盗"]


static func is_pirate(id: String) -> bool:
	if not id.begins_with("md-") or not id.trim_prefix("md-").is_valid_int():
		return false
	var slot := id.trim_prefix("md-").to_int()
	return slot >= 61 and slot <= 69


static func restore_prize_type(ship: Dictionary) -> void:
	if not str(ship.get("type", "")).is_empty(): return
	var parts := str(ship.get("id", "")).split("-")
	# A second capture of the same vessel receives a numeric suffix in the player's fleet.
	if parts.size() in [4, 5] and parts[-1].is_valid_int() and parts[-1].to_int() >= 2:
		if parts.size() == 5 or parts[2].is_valid_int():
			parts.remove_at(parts.size() - 1)
	if parts.size() not in [3, 4] or parts[0] != "md" or not parts[1].is_valid_int(): return
	var models: Array = _ships.fleets.get(str(parts[1].to_int()), [])
	if models.is_empty(): return
	var index := -1
	if parts.size() == 3 and parts[2].is_valid_int():
		index = parts[2].to_int()
	elif parts.size() == 4:
		if parts[2] == "0" and parts[3].begins_with("r") and parts[3].substr(1).is_valid_int():
			index = 0
		elif parts[2].begins_with("r") and parts[2].substr(1).is_valid_int() and parts[3].is_valid_int() and parts[3].to_int() >= 1:
			index = 0 if models.size() == 1 else 1 + (parts[3].to_int() - 1) % (models.size() - 1)
	if index >= 0 and index < models.size(): ship.type = models[index]


static func national_affiliation(id: String) -> int:
	if not id.begins_with("md-") or not id.trim_prefix("md-").is_valid_int():return -1
	var slot := id.trim_prefix("md-").to_int()
	if slot<0 or slot>=60:return -1
	@warning_ignore("integer_division")
	return slot/10


static func piracy_fame_for_level(level: int) -> int:
	return 200 + clampi(level, 0, 30) * clampi(level, 0, 15)


# $218FE reads an unsigned word, not the low byte. $21914 adds
# another 100 coins even when the fleet treasury is zero.
static func victory_gold(treasury: int) -> int:
	return (clampi(treasury, 0, 65535) + 1) * 100


static func can_take_loot(occupied: int, has_item: bool, enemy_flag: int = 0) -> bool:
	return has_item and occupied < 20 and (enemy_flag & 0x80) == 0


@warning_ignore("integer_division")
static func rebuild_models(nation: int, group: int, revenue: int, count: int, roll := Callable()) -> Array[String]:
	var choices: Array = _ships.rebuild[group][nation][clampi(revenue / 500, 0, 2)]
	var models: Array[String] = []
	for index in count:
		models.append(choices.pick_random() if roll.is_null() else choices[roll.call(choices.size())])
	return models


static func encounter_specs(model: String) -> Dictionary:
	return _ships.profiles.get(model, {})


@warning_ignore("integer_division")
static func duel_equipment(combat: int, navigation: int) -> Dictionary:
	# Japanese MD $22E0C chooses equipment before each duel.
	var tier := combat / 8 if combat < 24 else 3 + navigation % 3
	var weapon := Outfitter.item(DUEL_WEAPONS[tier])
	var armor := Outfitter.item(DUEL_ARMOR[mini(navigation, 24) / 8])
	return {"family": weapon.kind, "weapon": weapon.detail, "armor": armor.detail}


static func voyages() -> Array:
	var profiles: Array = []
	for commander: Dictionary in COMMANDERS.data:
		var slot := int(commander.fleet)
		var level := int(commander.combat)
		var id := "md-%02d" % slot
		var affiliation: String = FLAG_NAMES[int(commander.flags) & 15]
		var name := affiliation + "舰队"
		var ships: Array = []
		var models: Array = _ships.fleets[str(slot)]
		for index in models.size():
			var model: String = models[index]
			var stats: Dictionary = _ships.profiles[model]
			ships.append(stats.merged({"id": "%s-%d" % [id, index], "type": model, "ammo": stats.guns,
				"name": name + "旗舰" if index == 0 else "%d号舰" % (index + 1)}))
		profiles.append({"id": id, "name": name, "affiliation": affiliation, "world_slot": slot, "position": commander.position,
			"enemy": ships[0], "enemy_escorts": ships.slice(1), "objective": "flagship", "duel_variant": "generic",
			"duel_combat_level": level,
			"rebuild_home": HARBORS.data[int(commander.home)].berth,
			"rebuild_nation": slot / 10, "rebuild_group": 2 if slot % 10 <= 4 else (0 if slot % 10 <= 6 else 1),
			"navigation_level": int(commander.navigation),
			"admiral":{"level":int(commander.navigation),"skill":int(commander.abilities[1]),
				"courage":int(commander.abilities[4]),"leadership":int(commander.abilities[0]),
				"sword":int(commander.abilities[5]),"gunner":int(int(commander.skills)&4!=0),"combat":level},
			"duel_enemy": duel_equipment(level, int(commander.navigation)).merged(
				{"strength": int(commander.abilities[5]), "fencing": level}),
			"piracy_fame": piracy_fame_for_level(level),
			"gold": victory_gold(int(commander.treasury))})
	return profiles
