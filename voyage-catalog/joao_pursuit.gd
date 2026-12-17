extends RefCounted

const Dialogue := preload("res://joao_dialogue.gd")

const Duel = preload("res://joao_yard_duel.gd")
const FAME_REQUIRED := 8000
const TAVERN := 1
const PIER := 3
const FIRST_PURSUIT_PORTS := ["lisbon", "bordeaux", "madeira"]
const SECOND_PURSUIT_PORT := "lisbon"
const THIRD_PURSUIT_PORTS := ["lisbon", "bordeaux", "madeira", "seville"]
const WARNING := [
	"洛克　提督，咱们这样磨蹭真的好吗？那个姑娘还在这座港口呢。",
	"约翰　没事，放心吧。",
]
const LINES := {
	"rumor": [
		"酒馆老板　喂，你就是那个有名的航海家约翰吧？",
		"约翰　有不有名我不知道，不过我就是约翰。",
		"酒馆老板　那你可得当心。",
		"酒馆老板　那个专袭葡萄牙人的红发女海盗，刚才还在四处打听你的下落。",
		"洛克　这可不妙。咱们赶紧离开这个港口吧！",
	],
	"warning": WARNING,
	"ambush": [
		WARNING[0],
		WARNING[1],
		"卡特琳娜　哦？那可说不准。",
		"洛克　糟了，我一时大意，竟让她找上门来了。",
		"卡特琳娜　到跟你做个了断的时候了。我要替哥哥和恋人报仇！",
		"洛克　提督，这里交给我。请您快回船上！",
	],
	"reunion": [
		"约翰　洛克不会有事吧？",
		"恩里科　放心吧，那可是洛克。",
		"洛克　呼，那姑娘可真像只山猫！",
		"恩里科　我说吧，他没事。",
		"洛克　哪叫没事？我差点就没命了！",
		"约翰　那卡特琳娜呢？",
		"洛克　她怎么也不肯老实下来。我拿绳子捆住她、堵上嘴，塞进交易所的仓库了。",
		"约翰　嗯，干得漂亮。",
		"洛克　先别说这个了，咱们赶紧离开这个港口吧！",
	],
	"second_rumor": [
		"酒馆老板　喂，你莫非就是约翰？",
		"约翰　对，是我。找我有事吗？",
		"酒馆老板　那个叫卡特琳娜的女海盗，怎么跟你结下仇了？",
		"约翰　这个嘛，谁知道呢。",
		"酒馆老板　她刚才在我这儿闹得挺凶，嚷着非杀了你不可。",
		"洛克　这下麻烦了。",
	],
	"second_warning": [
		"洛克　提督，咱们赶紧出港吧。我可应付不来卡特琳娜那姑娘。",
		"约翰　这么大一座港城，哪有那么容易被她找到。",
	],
	"second_ambush": [
		"洛克　提督，咱们赶紧出港吧。我可应付不来卡特琳娜那姑娘。",
		"约翰　这么大一座港城，哪有那么容易被她找到。",
		"卡特琳娜　找到你了，约翰。",
		"洛克　唉，还是让她找到了。",
		"卡特琳娜　今天我一定要跟你做个了断！",
		"洛克　提督，这回也交给我。您快回船上吧！",
	],
	"second_reunion": [
		"约翰　洛克不会有事吧？",
		"恩里科　应该没事吧，他也不是头一回了。",
		"洛克　呼，那姑娘可真够难缠。",
		"约翰　洛克，你没事吧？",
		"洛克　每次都这样，我差点又没命了。",
		"约翰　那卡特琳娜呢？",
		"洛克　她挣得太厉害，我就把她装进谷物袋，扎紧袋口，滚进交易所的仓库了。",
		"恩里科　嗯，这手段可够厉害的。",
		"洛克　咱们赶紧离开这儿吧。再这样下去，她恨我都要胜过恨提督了。",
	],
	"third_pier": [
		"港务员　喂，你就是约翰吧？",
		"约翰　对，是我。莫非是那个叫卡特琳娜的女海盗的事？",
		"港务员　对啊。你既然认识她，就想想办法吧。",
		"约翰　你这么说，我也没办法啊。",
		"港务员　那姑娘肯定在打什么主意。",
		"洛克　不过，我倒有点同情那姑娘了。",
	],
	"third_departure": [
		"卡特琳娜　约翰，这回你可别想逃。",
		"卡特琳娜　我要让你和那个讨厌的老头一起葬身海底！",
		"约翰　好啊，我也早就厌倦了东躲西藏。就如你所愿，做个了断吧！",
		"洛克　提督，您还真是当海盗的料啊。",
		"洛克　敌方提督向您发起了单挑。",
	],
	"catalina_win": [
		"洛克　我们打倒对手了！",
		"航海日志　敌方旗舰降下旗帜，表示投降。约翰击败了西班牙舰队。",
		"洛克　我们缴获了100枚金币。",
		"洛克　我们俘获了十艘敌船。",
		"洛克　要把拉·雷亚尔号编入舰队吗？",
	],
	"catalina_loss": [
		"航海日志　约翰的航海日志到此中断。他波澜起伏的一生就此落幕。",
		"航海日志　约翰在海战中落败身亡。旗舰的残骸被冲上岸，但从此再也没有人见过约翰。",
	],
	"catalina_aftermath": [
		"卡特琳娜　约翰，今天算你赢了。但这份屈辱，我早晚会讨回来。",
		"洛克　唉，那姑娘这回是真火了。",
	],
	"catalina_rematch": [
		"洛克　敌方提督向您发起了单挑。",
	],
}

# Scenario 0, EB 00 00 02 before both attacks. $55D8E uses the high
# bits of the next story RNG value, then reduces modulo 2 ($6D4DE).
var encounter_seed := randi()

func _ambush_roll() -> bool:
	encounter_seed = (encounter_seed * 0x5D588B65 + 1) & 0xffffffff
	return ((encounter_seed >> 8) & 1) == 0


var stage := 0
var scene := ""
var page := 0
var rumor_port := ""
var duel: Duel
var tactical_score := 100
var sailed_since_second_reunion := false


func depart(crown_complete: bool) -> void:
	if crown_complete and stage == 0:
		stage = 1
	if stage == 5:
		stage = 6
		rumor_port = ""
	elif stage == 9:
		stage = 10
		rumor_port = ""
	elif stage == 11:
		scene = "third_departure"


func enter(port: String, slot: int, tick: int, fame: int, is_open: bool, sea_days: int = 0) -> bool:
	if not is_open or not scene.is_empty():
		return false
	match stage:
		1:
			if fame >= FAME_REQUIRED and (port in FIRST_PURSUIT_PORTS or port == "seville"):
				stage = 2
		2:
			if port in FIRST_PURSUIT_PORTS and slot == TAVERN and (tick < 8 or tick >= 16):
				scene = "rumor"
				rumor_port = port
		3:
			if port == rumor_port and slot != PIER:
				scene = "ambush" if _ambush_roll() else "warning"
		4:
			if port == rumor_port and slot == PIER:
				scene = "reunion"
		6:
			if port == SECOND_PURSUIT_PORT and slot == TAVERN and (tick < 8 or tick >= 16):
				scene = "second_rumor"
				rumor_port = port
		7:
			if port == rumor_port and port == "lisbon" and slot != PIER:
				scene = "second_ambush" if _ambush_roll() else "second_warning"
		8:
			if port == rumor_port and slot == PIER:
				scene = "second_reunion"
		10:
			if port in THIRD_PURSUIT_PORTS and slot == PIER and (sailed_since_second_reunion or sea_days >= 1):
				scene = "third_pier"
				rumor_port = port
	return not scene.is_empty()


func text(player_names: Array = Dialogue.DEFAULT_NAMES) -> String:
	if not LINES.has(scene):
		return ""
	return Dialogue.text("pursuit", scene, page, LINES[scene][page], player_names)


func script_message_id() -> String:
	return Dialogue.message_id("pursuit", scene, page)


func actions() -> Array[Dictionary]:
	if in_duel():
		var cards: Array[Dictionary] = duel.snapshot().cards
		var choices: Array[Dictionary] = []
		for index in cards.size():
			choices.append({"id": "card_%d" % index, "label": "%s %d" % [cards[index].action, cards[index].value]})
		return choices
	if stage == 16 and scene.is_empty():
		return [{"id": "maneuver", "label": "机动，与敌舰拉开距离"}]
	if scene == "catalina_win" and page == LINES[scene].size() - 1:
		return [
			{"id": "take_prize", "label": "编入舰队"},
			{"id": "leave_prize", "label": "放弃俘获船"},
		]
	if scene.is_empty():
		return []
	return [{"id": "pursuit_next", "label": "继续"}]


func in_duel() -> bool:
	return stage == 12 and duel != null


func is_sea_scene() -> bool:
	return scene in ["third_departure", "catalina_win", "catalina_loss", "catalina_aftermath"] or in_duel() or stage == 16


func advance(action: String, weapon: String = "", armor := 0, attributes: Dictionary = {}) -> String:
	if stage == 16 and scene.is_empty() and action == "maneuver":
		scene = "catalina_rematch"
		return ""
	if in_duel():
		if action not in ["card_0", "card_1", "card_2", "card_3", "card_4", "card_5"]:
			return ""
		duel.choose(int(action.get_slice("_", 1)))
		var snapshot := duel.snapshot()
		var result: String = snapshot.result
		if result.is_empty():
			return ""
		duel = null
		if result == "draw":
			stage = 16
			tactical_score = snapshot.joao_score
			return ""
		stage = 13
		scene = "catalina_win" if result == "win" else "catalina_loss"
		return "catalina_gold" if result == "win" else ""
	if scene == "catalina_win" and page == LINES[scene].size() - 1:
		if action not in ["take_prize", "leave_prize"]:
			return ""
		scene = "catalina_aftermath"
		page = 0
		return ""
	if scene.is_empty() or action != "pursuit_next":
		return ""
	page += 1
	if page < LINES[scene].size():
		return ""
	var completed := scene
	scene = ""
	page = 0
	if completed == "rumor":
		stage = 3
		return "exterior"
	if completed == "ambush":
		stage = 4
		return "exterior"
	if completed == "reunion":
		stage = 5
	if completed == "second_rumor":
		stage = 7
		return "exterior"
	if completed == "second_ambush":
		stage = 8
		return "exterior"
	if completed == "second_reunion":
		stage = 9
	if completed == "third_pier":
		stage = 11
	if completed == "third_departure":
		return _start_catalina_duel(weapon, armor, 100, attributes)
	if completed == "catalina_rematch":
		return _start_catalina_duel(weapon, armor, tactical_score, attributes)
	if completed == "catalina_loss":
		stage = 15
		rumor_port = ""
		return "catalina_loss"
	if completed == "catalina_aftermath":
		stage = 14
		rumor_port = ""
	return ""


func _start_catalina_duel(weapon: String, armor: int, score: int = 100, attributes: Dictionary = {}) -> String:
	stage = 12
	duel = Duel.new(-1, attributes.merged({"equipped_weapon": weapon, "armor": armor}, true), "catalina", score)
	tactical_score = 100
	return "catalina_duel"


func save_state() -> Dictionary:
	var state := {"encounter_seed": encounter_seed, "stage": stage, "scene": scene, "page": page, "rumor_port": rumor_port}
	if duel != null:
		state["duel"] = duel.save_state()
	if stage == 10 and sailed_since_second_reunion:
		state["sailed_since_second_reunion"] = true
	if stage == 16:
		state["tactical_score"] = tactical_score
	return state


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var candidate_stage: Variant = data.get("stage")
	var candidate_scene: Variant = data.get("scene")
	var candidate_page: Variant = data.get("page")
	var candidate_port: Variant = data.get("rumor_port")
	if not _is_integer(candidate_stage) or candidate_stage < 0 or candidate_stage > 16:
		return false
	if not candidate_scene is String or not _is_integer(candidate_page) or not candidate_port is String:
		return false
	if candidate_scene.is_empty():
		if candidate_page != 0:
			return false
	elif not LINES.has(candidate_scene) or candidate_page < 0 or candidate_page >= LINES[candidate_scene].size():
		return false
	if candidate_scene == "rumor" and candidate_stage != 2:
		return false
	if candidate_scene in ["warning", "ambush"] and candidate_stage != 3:
		return false
	if candidate_scene == "reunion" and candidate_stage != 4:
		return false
	if candidate_scene == "second_rumor" and candidate_stage != 6:
		return false
	if candidate_scene in ["second_ambush", "second_warning"] and candidate_stage != 7:
		return false
	if candidate_scene == "second_reunion" and candidate_stage != 8:
		return false
	if candidate_scene == "third_pier" and candidate_stage != 10:
		return false
	if candidate_scene == "third_departure" and candidate_stage != 11:
		return false
	if (candidate_scene in ["catalina_win", "catalina_loss", "catalina_aftermath"]) != (candidate_stage == 13):
		return false
	if candidate_scene == "catalina_rematch" and candidate_stage != 16:
		return false
	var has_rumor_port: bool = int(candidate_stage) in [3, 4, 5, 7, 8, 9, 11, 12, 13, 16] or candidate_scene in ["rumor", "second_rumor", "third_pier"]
	if candidate_port.is_empty() == has_rumor_port:
		return false
	if has_rumor_port:
		if candidate_stage <= 5 and candidate_port not in FIRST_PURSUIT_PORTS:
			return false
		if candidate_stage in [6, 7, 8, 9] and candidate_port != SECOND_PURSUIT_PORT:
			return false
		if candidate_stage >= 10 and candidate_port not in THIRD_PURSUIT_PORTS:
			return false
	var candidate_duel: Duel
	if candidate_stage == 12:
		var duel_state: Variant = data.get("duel")
		if not duel_state is Dictionary:
			return false
		candidate_duel = Duel.new(0, {}, "catalina")
		if not candidate_duel.restore_state(duel_state) or not candidate_duel.snapshot().result.is_empty():
			return false
	elif data.has("duel"):
		return false
	var candidate_tactical_score: Variant = data.get("tactical_score", 100)
	if candidate_stage == 16:
		if not data.has("tactical_score") or not _is_integer(candidate_tactical_score) or candidate_tactical_score <= 0 or candidate_tactical_score >= 200:
			return false
	elif data.has("tactical_score"):
		return false
	var sailed: Variant = data.get("sailed_since_second_reunion",false)
	if not sailed is bool or (sailed and candidate_stage != 10): return false
	var saved_seed: Variant = data.get("encounter_seed", encounter_seed)
	if not _is_integer(saved_seed) or saved_seed < 0 or saved_seed > 0xffffffff: return false
	encounter_seed = int(saved_seed)
	sailed_since_second_reunion = sailed
	stage = int(candidate_stage)
	scene = candidate_scene
	page = int(candidate_page)
	rumor_port = candidate_port
	duel = candidate_duel
	tactical_score = int(candidate_tactical_score)
	return true


func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))
