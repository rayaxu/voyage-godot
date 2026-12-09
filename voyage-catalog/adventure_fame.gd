extends RefCounted

# Japanese MD E040F0DA port records at $0D6D30. The initial sighted flag
# is bit 4 of $FF4822 + port ID * 10 in João's first-departure state.
const PORTS = preload("res://data/adventure_ports.json")
const VILLAGES = preload("res://data/adventure_villages.json")
const STARTS = preload("res://data/md_starting_discoveries.json")
const SeaObservation = preload("res://sea_observation.gd")
# $025DD2 and $051B64 guarantee discovery within two tiles on both axes.
# The ROM also rolls for more distant sightings based on crew intuition.
const DISCOVERY_REACH := 2.0
const FAME_MAX := 50000
const ENTERTAIN_FOOD := 20
const HOSPITALITY_GAIN := 5
const HOSPITALITY_MAX := 9999
const FIRST_VILLAGE_ID := 130
const EMPTY_VILLAGE := -1
# Low two patron commission bits in the five retail collector records at FF1580.
const COLLECTORS := {0:0,34:1,18:1,9:2,27:0}

var japan_unlocked := false
var changan_locked := false
var village_id := EMPTY_VILLAGE
var hospitality := 0
var _discovered: Dictionary = {}
var _findings: Dictionary = {}
var _reported: Dictionary = {}
var _sites: Array = PORTS.data + VILLAGES.data
var _layout := ""
var _inactive: Dictionary = {}


func findings_count() -> int:
	return _findings.size()


func has_finding(id: int) -> bool:
	return _findings.has(id)

func set_initial_layout(profile: String, active := PackedByteArray()) -> bool:
	if not profile.is_empty() and not STARTS.data.has(profile): return false
	_layout = profile
	_inactive = _inactive_villages(profile, active)
	return true


static func _inactive_villages(profile: String, active: PackedByteArray) -> Dictionary:
	var inactive := {}
	if active.size() == VILLAGES.data.size():
		for row in active.size():
			if active[row] == 0: inactive[FIRST_VILLAGE_ID + row] = true
	elif not profile.is_empty():
		for id in STARTS.data[profile].unavailable_villages: inactive[int(id)] = true
	return inactive


func site_locked(site: Dictionary) -> bool:
	return _site_locked(site, _layout, _inactive)


func _site_locked(site: Dictionary, profile: String, inactive: Dictionary) -> bool:
	if int(site.id) >= FIRST_VILLAGE_ID and not profile.is_empty(): return inactive.has(int(site.id))
	if int(site.id) == 97 and changan_locked: return true
	return site.locked and not (japan_unlocked and int(site.id) in [98, 99])


func scan(position: Vector2, lookout := 2, intuition := 0, roll := 200) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var tried_distance := false
	for site: Dictionary in _sites:
		var site_id := int(site.id)
		if site.known or site_locked(site) or _discovered.has(site_id):
			continue
		var target := Vector2(site.x, site.y)
		var close := SeaObservation.on_watch(position, target, int(DISCOVERY_REACH))
		if not close and not tried_distance and SeaObservation.on_watch(position, target, lookout):
			# $05194A checks that a distant site is also within the original sea viewport.
			var dx := absf(wrapf(target.x - position.x, -1080.0, 1080.0))
			var dy := absf(target.y - position.y)
			if dx < 16.0 and dy < 15.0:
				tried_distance = true
				close = roll < intuition
		if close:
			_discovered[site_id] = true
			found.append(site.duplicate())
	return found


func has_sighted(id: int) -> bool:
	return _discovered.has(id)


func total() -> int:
	var fame := 0
	for site_id: int in _discovered:
		fame += int(_sites[site_id].fame)
	for site_id: int in _reported:
		fame += _report_fame(int(_sites[site_id].importance))
	return mini(fame, FAME_MAX)


func enter_village(site_id: int) -> bool:
	if village_id != EMPTY_VILLAGE or site_id < FIRST_VILLAGE_ID or not _discovered.has(site_id):
		return false
	village_id = site_id
	hospitality = 0
	return true


func leave_village() -> void:
	village_id = EMPTY_VILLAGE
	hospitality = 0


# $054BE2 charges two barrels and improves hospitality for the current visit.
func entertain(food_tenths: int) -> int:
	if village_id == EMPTY_VILLAGE or food_tenths < ENTERTAIN_FOOD:
		return 0
	hospitality = mini(hospitality + HOSPITALITY_GAIN, HOSPITALITY_MAX)
	return ENTERTAIN_FOOD


# $0549C8 uses the protagonist's stats and the low byte of hospitality.
@warning_ignore("integer_division")
func explore(sailors: int, luck := 90, intuition := 85, strength := 82, battle_level := 1) -> Dictionary:
	if village_id == EMPTY_VILLAGE or sailors <= 0:
		return {"status": "no_crew"}
	var site: Dictionary = _sites[village_id]
	if _findings.has(village_id):
		return {"status": "already_found", "finding": site.finding}
	var search := luck * 3 / 20 + intuition * 7 / 20 + (hospitality & 0xff)
	if (search & 0xff) <= int(site.importance):
		return {"status": "need_hospitality"}
	_findings[village_id] = true
	if site.kind == 1 or site.kind == 5:
		var casualty_rate := village_loss_rate(strength,battle_level)
		return {"status":"found","finding":site.finding,"crew_lost":sailors * casualty_rate / 100,"casualty_rate":casualty_rate}
	return {"status": "found", "finding": site.finding, "crew_lost": 0}


@warning_ignore("integer_division")
static func village_loss_rate(strength: int,level: int) -> int:
	var base := strength / 2
	return (100 - clampi(base + base * level / 25,1,100)) / 2


func pending_reports() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for site: Dictionary in VILLAGES.data:
		var site_id := int(site.id)
		if _findings.has(site_id) and not _reported.has(site_id):
			result.append({"id": site_id, "finding": site.finding})
	return result


# $04C43C pays the signed collector's rate. This route uses Bordeaux.
func report(site_id: int, patron := 27) -> Dictionary:
	if not COLLECTORS.has(patron) or not _findings.has(site_id) or _reported.has(site_id):
		return {}
	var site: Dictionary = _sites[site_id]
	var importance := int(site.importance)
	var awarded_fame := mini(FAME_MAX - total(), _report_fame(importance))
	_reported[site_id] = true
	return {
		"id": site_id,
		"finding": site.finding,
		"fame": awarded_fame,
		"gold": (5 - int(COLLECTORS[patron])) * 50 * importance * (4 if importance == 100 else 1),
	}


func _report_fame(importance: int) -> int:
	return 1500 if importance == 100 else importance * 8


func export_state() -> Dictionary:
	return {
		"layout": _layout,
		"sightings": _ordered_ids(_discovered),
		"findings": _ordered_ids(_findings),
		"reports": _ordered_ids(_reported),
		"village": village_id,
		"hospitality": hospitality,
	}


func _ordered_ids(ids: Dictionary) -> Array[int]:
	var result: Array[int] = []
	result.assign(ids.keys())
	result.sort()
	return result


func restore_state(saved: Variant, active := PackedByteArray()) -> bool:
	if saved is Array:
		saved = {"sightings": saved}
	if saved is not Dictionary:
		return false
	var layout: Variant = saved.get("layout","")
	if not layout is String or (not layout.is_empty() and not STARTS.data.has(layout)): return false
	var inactive := _inactive_villages(layout, active)
	var eligible := {}
	for site: Dictionary in _sites:
		if not site.known and not _site_locked(site, layout, inactive):
			eligible[int(site.id)] = true
	var sightings: Variant = _read_ids(saved.get("sightings"), eligible)
	if sightings == null:
		return false
	var villages := {}
	for site_id: int in sightings:
		if site_id >= FIRST_VILLAGE_ID:
			villages[site_id] = true
	var findings: Variant = _read_ids(saved.get("findings", []), villages)
	if findings == null:
		return false
	var reports: Variant = _read_ids(saved.get("reports", []), findings)
	if reports == null:
		return false
	var saved_village: Variant = saved.get("village", EMPTY_VILLAGE)
	var saved_hospitality: Variant = saved.get("hospitality", 0)
	if not _is_integer(saved_village) or not _is_integer(saved_hospitality):
		return false
	if saved_village != EMPTY_VILLAGE and not villages.has(int(saved_village)):
		return false
	if saved_hospitality < 0 or saved_hospitality > HOSPITALITY_MAX:
		return false
	if saved_village == EMPTY_VILLAGE and saved_hospitality != 0:
		return false
	_layout = layout
	_inactive = inactive
	_discovered = sightings
	_findings = findings
	_reported = reports
	village_id = int(saved_village)
	hospitality = int(saved_hospitality)
	return true


func _read_ids(values: Variant, eligible: Dictionary) -> Variant:
	if values is not Array or values.size() > eligible.size():
		return null
	var result := {}
	for id: Variant in values:
		if not _is_integer(id) or id < 0 or id >= _sites.size():
			return null
		var site_id := int(id)
		if not eligible.has(site_id) or result.has(site_id):
			return null
		result[site_id] = true
	return result


func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value)
