extends RefCounted

# Japanese MD E040F0DA port records at $0D6D30. The initial sighted flag
# is bit 4 of $FF4822 + port ID * 10 in João's first-departure state.
static var PORTS := preload("res://overseas_registry.gd").ports
const Expedition := preload("res://expedition_catalog.gd")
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
var sighting_revision := 0
var _discovered: Dictionary = {}
var _findings: Dictionary = {}
var _reported: Dictionary = {}
var overseas_enabled:=false
static var _villages: Array = VILLAGES.data + Expedition.villages
var _sites: Array = PORTS.data.slice(0,FIRST_VILLAGE_ID) + VILLAGES.data + PORTS.data.slice(FIRST_VILLAGE_ID) + Expedition.villages

static func village_exists(id: int) -> bool:
	return (id >= FIRST_VILLAGE_ID and id < FIRST_VILLAGE_ID + VILLAGES.data.size()) or Expedition.VILLAGE_ROWS.has(id)


static func village_data(id: int) -> Dictionary:
	if Expedition.VILLAGE_ROWS.has(id):
		return Expedition.villages[id - Expedition.JUBAO_SETTLEMENT]
	return VILLAGES.data[id - FIRST_VILLAGE_ID] if village_exists(id) else {}


static func village_records() -> Array:
	return _villages


func site_record(id: int) -> Dictionary:
	return village_data(id) if village_exists(id) else _sites[id]


func port_seen(id:int) -> bool:
	return has_sighted(id+VILLAGES.data.size() if id>=FIRST_VILLAGE_ID else id)

func _key(site:Dictionary) -> int:
	return int(site.id)+(VILLAGES.data.size() if site.get("expansion",false) else 0)

var _layout := ""
var _inactive: Dictionary = {}


func findings_count() -> int:
	return _findings.size()


func has_finding(id: int) -> bool:
	return _findings.has(id)


func report_known(id: int) -> bool:
	if id in [Expedition.AMAZON_ORIGINAL, Expedition.AMAZON_SETTLEMENT]:
		return _reported.has(Expedition.AMAZON_ORIGINAL) or _reported.has(Expedition.AMAZON_SETTLEMENT)
	return _reported.has(id)


func finding_known(id: int) -> bool:
	if id in [Expedition.AMAZON_ORIGINAL, Expedition.AMAZON_SETTLEMENT]:
		return _findings.has(Expedition.AMAZON_ORIGINAL) or _findings.has(Expedition.AMAZON_SETTLEMENT)
	return has_finding(id)

func set_initial_layout(profile: String, active := PackedByteArray()) -> bool:
	if not profile.is_empty() and not STARTS.data.has(profile): return false
	_layout = profile
	_inactive = _inactive_villages(profile, active)
	sighting_revision += 1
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
	if site.get("expedition_village", false):
		return int(site.id) == Expedition.JUBAO_SETTLEMENT and not overseas_enabled
	if site.get("expansion",false):return not overseas_enabled
	if int(site.id) >= FIRST_VILLAGE_ID and not profile.is_empty(): return inactive.has(int(site.id))
	if int(site.id) == 97 and changan_locked: return true
	return site.locked and not (japan_unlocked and int(site.id) in [98, 99])


func scan(position: Vector2, lookout := 2, intuition := 0, roll := 200) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var tried_distance := false
	for site: Dictionary in _sites:
		var site_id := _key(site)
		if site.known or site_locked(site) or _discovered.has(site_id):
			continue
		var target := Vector2(site.berth[0],site.berth[1]) if site.get("expansion",false) else Vector2(site.x,site.y)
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
			sighting_revision += 1
			found.append(site.duplicate())
	return found


func visible_landmarks() -> Dictionary:
	var visible := {}
	var start: Array = STARTS.data[_layout].ports if STARTS.data.has(_layout) else []
	for site: Dictionary in _sites:
		var id := _key(site)
		if not site_locked(site) and (site.known or id in start or has_sighted(id)):
			visible[Vector2i(site.x, site.y)] = true
	return visible


func has_sighted(id: int) -> bool:
	return _discovered.has(id)


func total() -> int:
	var fame := 0
	for site_id: int in _discovered:
		fame += int(site_record(site_id).fame)
	for site_id: int in _reported:
		fame += _report_fame(int(site_record(site_id).importance))
	return mini(fame, FAME_MAX)


func enter_village(site_id: int) -> bool:
	if village_id != EMPTY_VILLAGE or not village_exists(site_id) or not _discovered.has(site_id) or site_locked(village_data(site_id)):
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


# MD JP $54A30: byte addition wraps, and a tie does not discover the site.
@warning_ignore("integer_division")
static func can_find(luck: int, intuition: int, welcome: int, importance: int) -> bool:
	var search := luck * 3 / 20 + intuition * 7 / 20 + (welcome & 0xff)
	return (search & 0xff) > importance


@warning_ignore("integer_division")
func explore(sailors: int, luck := 90, intuition := 85, strength := 82, battle_level := 1) -> Dictionary:
	if village_id == EMPTY_VILLAGE or sailors <= 0:
		return {"status": "no_crew"}
	var site := village_data(village_id)
	if finding_known(village_id):
		return {"status": "already_found", "finding": site.finding}
	if not can_find(luck, intuition, hospitality, int(site.importance)):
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
	for site: Dictionary in village_records():
		var site_id := _key(site)
		if _findings.has(site_id) and not _reported.has(site_id) and not _inactive.has(site_id):
			result.append({"id": site_id, "finding": site.finding})
	return result


# $04C43C pays the signed collector's rate. This route uses Bordeaux.
func report(site_id: int, patron := 27) -> Dictionary:
	var receipt := report_quote(site_id,patron)
	if not receipt.is_empty(): _reported[site_id] = true
	return receipt


func report_quote(site_id: int, patron := 27) -> Dictionary:
	if not COLLECTORS.has(patron) or not _findings.has(site_id) or _reported.has(site_id) or _inactive.has(site_id):
		return {}
	var site := village_data(site_id)
	var importance := int(site.importance)
	var receipt := reward(COLLECTORS[patron],importance,total())
	receipt.merge({"id":site_id,"finding":site.finding})
	return receipt


static func reward(rate:int, importance:int, current_fame:int) -> Dictionary:
	return {"gold": (5-(rate&3))*50*importance*(4 if importance==100 else 1),
		"fame": mini(FAME_MAX-current_fame,_report_fame(importance))}


static func _report_fame(importance: int) -> int:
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
			eligible[_key(site)] = true
	var sightings: Variant = _read_ids(saved.get("sightings"), eligible)
	if sightings == null:
		return false
	var villages := {}
	for site_id: int in sightings:
		if village_exists(site_id):
			villages[site_id] = true
	var findings: Variant = _read_ids(saved.get("findings", []), villages)
	if findings == null or (findings.has(Expedition.AMAZON_ORIGINAL) and findings.has(Expedition.AMAZON_SETTLEMENT)):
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
	sighting_revision += 1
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
		if not _is_integer(id) or id < 0:
			return null
		var site_id := int(id)
		if not eligible.has(site_id) or result.has(site_id):
			return null
		result[site_id] = true
	return result


func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value)
