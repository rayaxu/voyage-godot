extends RefCounted

const Dialogue := preload("res://joao_dialogue.gd")

const Duel = preload("res://joao_yard_duel.gd")
const TEXT = preload("res://data/joao_crown_story.json")
const STAGES := ["before_yard", "rescued", "identified", "defeated", "acquitted", "rewarded", "complete"]
# Each active scene belongs to one progression stage and one interior.
const SCENES := {
	"yard": [0, "bordeaux_shipyard"], "first_duel": [0, "bordeaux_shipyard"], "yard_win": [0, "bordeaux_shipyard"], "yard_loss": [0, "bordeaux_shipyard"], "rescue": [0, "bordeaux_shipyard"],
	"reveal": [1, "pier_abroad"], "guard": [2, "palace"], "home": [2, "home"], "second_duel": [2, "home"],
	"home_win": [2, "home"], "home_loss": [2, "home"], "to_court": [2, "home"], "trial": [3, "palace"],
	"reward": [4, "home"], "retire": [4, "home"], "continue_sailing": [4, "home"], "reward_end": [4, "home"],
	"farewell": [5, "pier"],
}

var stage := 0
var scene := ""
var page := 0
var duel: Duel

func in_duel() -> bool:
	return scene in ["first_duel", "second_duel"]

func room_key(location: String, slot: int) -> String:
	if location in ["bordeaux_room","madeira_room"]:
		if slot == 2: return "bordeaux_shipyard"
		if slot == 3: return "pier_abroad"
	return location

func enter(room: String, seen: bool, is_open: bool) -> void:
	if not seen or not is_open or not scene.is_empty(): return
	match stage:
		0:
			if room == "bordeaux_shipyard": scene = "yard"
		1:
			if room == "pier_abroad": scene = "reveal"
		2:
			if room == "palace": scene = "guard"
			elif room == "home": scene = "home"
		3:
			if room == "palace": scene = "trial"
		4:
			if room == "home": scene = "reward"
		5:
			if room == "pier": scene = "farewell"

func text(player_names: Array = Dialogue.DEFAULT_NAMES) -> String:
	if not TEXT.data.has(scene):
		return ""
	return Dialogue.text("crown", scene, page, TEXT.data[scene][page], player_names)


func script_message_id() -> String:
	return Dialogue.message_id("crown", scene, page)

func actions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if in_duel():
		for index in 6:
			result.append({"id": "card_%d" % index, "label": "出牌"})
	elif scene == "reward" and page == TEXT.data.reward.size()-1:
		result.append({"id": "stay", "label": "是，留下协助父亲"})
		result.append({"id": "sail_on", "label": "不，继续航海"})
	elif not scene.is_empty():
		result.append({"id": "crown_next", "label": "继续"})
	return result

# Opening handles shared inventory, harbor and street transitions.
func advance(action: String, weapon: String, armor := 0, attributes: Dictionary = {}) -> String:
	if in_duel():
		var index := action.trim_prefix("card_").to_int()
		if not duel.choose(index): return ""
		var outcome: String = duel.snapshot().result
		if not outcome.is_empty():
			scene = ("yard_" if scene == "first_duel" else "home_") + outcome
			duel = null
		return ""
	if action == "stay" or action == "sail_on":
		scene = "retire" if action == "stay" else "continue_sailing"
		page = 0
		return ""
	page += 1
	if page < TEXT.data[scene].size():
		if scene == "continue_sailing" and page == 3: return "sword"
		return ""
	page = 0
	match scene:
		"yard", "home":
			scene = "first_duel" if scene == "yard" else "second_duel"
			duel = Duel.new(-1, attributes.merged({"equipped_weapon": weapon, "armor": armor}, true))
		"yard_win", "yard_loss": scene = "rescue"
		"rescue":
			stage = 1
			scene = ""
			return "bordeaux_exterior"
		"reveal":
			stage = 2
			scene = ""
		"guard":
			scene = ""
			return "lisbon_exterior"
		"home_win", "home_loss": scene = "to_court"
		"to_court":
			stage = 3
			scene = ""
			return "lisbon_exterior"
		"trial":
			stage = 4
			scene = ""
			return "lisbon_exterior"
		"retire", "continue_sailing": scene = "reward_end"
		"reward_end":
			stage = 5
			scene = ""
			return "lisbon_exterior"
		"farewell":
			stage = 6
			scene = ""
	return ""

func save_state() -> Dictionary:
	var record := {"stage": stage, "scene": scene, "page": page}
	if duel != null: record["duel"] = duel.save_state()
	return record

func restore(data: Variant, room: String, tavern_seen: bool) -> bool:
	if not data is Dictionary: return false
	var progress: Variant = data.get("stage", 0)
	var index: Variant = data.get("page", 0)
	var active: Variant = data.get("scene", "")
	if not _whole(progress, STAGES.size()-1) or not _whole(index, 100) or not active is String: return false
	if not tavern_seen and (progress != 0 or active != ""): return false
	var restored_duel: Duel
	if active != "":
		if not SCENES.has(active) or SCENES[active][0] != progress or SCENES[active][1] != room: return false
		if active in ["first_duel","second_duel"]:
			if index != 0 or not data.get("duel") is Dictionary: return false
			restored_duel = Duel.new(0)
			if not restored_duel.restore_state(data.duel) or restored_duel.snapshot().result != "": return false
		elif index >= TEXT.data[active].size(): return false
	elif index != 0: return false
	if restored_duel == null and data.has("duel"): return false
	stage = int(progress)
	page = int(index)
	scene = active
	duel = restored_duel
	return true

func _whole(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= maximum and value == int(value)
