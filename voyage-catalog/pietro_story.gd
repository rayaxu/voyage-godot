extends RefCounted

const Harbors = preload("res://md_harbors.gd")

# The harbor and price boundaries are checked in pietro-research/README.md.
enum { CREDITORS, CAMILO, SPONSOR, LISBON_OFFICE, MEDAL_OFFER, FIND_MEDAL,
	STAFF_COMMISSION, STAFF_DEPARTURE, ARABIAN_RUMOR, FORTUNE_TELLER, GUARDIAN,
	FIND_STAFF, ZIPANG_MESSAGE, JAPAN, RESCUE, HOME, COMPLETE }
const PORTS = preload("res://data/adventure_ports.json")
const TEXT = preload("res://data/pietro_dialogue.json")
const STORY_MAP = preload("res://data/pietro_story_map.json")
const StoryPlayer = preload("res://story_player.gd")
const MEDAL_MAP := "黄金徽章藏宝图"
const STAFF_MAP := "圣者之杖藏宝图"
const MEDAL := "黄金徽章"
const STAFF := "圣者之杖"
const MEDAL_SITE := Vector2i(1068,860)
const STAFF_SITE := Vector2i(876,760)
const SCENES := {
	"debt_bank": CAMILO, "debt_church": CAMILO, "debt_inn": CAMILO,
	"debt": CREDITORS, "camilo": CAMILO, "sponsor": SPONSOR, "sponsor_reminder": SPONSOR, "first_departure": LISBON_OFFICE,
	"sale": MEDAL_OFFER, "price": MEDAL_OFFER, "discount": MEDAL_OFFER, "full_price": MEDAL_OFFER,
	"full_price_origin": FIND_MEDAL, "discount_origin": FIND_MEDAL, "medal": FIND_MEDAL, "commission": STAFF_COMMISSION, "staff_departure": STAFF_DEPARTURE,
	"rumor": ARABIAN_RUMOR, "fortune": FORTUNE_TELLER, "guardian": GUARDIAN,
	"delivery": FIND_STAFF, "ali": ZIPANG_MESSAGE, "first_japan": JAPAN, "ernst": JAPAN,
	"rescue": RESCUE, "ending": HOME, "diary": HOME}
var stage := CREDITORS
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
var fortune_port := -1
var first_tavern := -1
var guardian_port := -1
var rescue_port := -1
var japan_flags := 0
var sponsor_reminded := false
var seed := randi()
var player_names := ["皮耶特罗", "康迪"]

func is_complete() -> bool:
	return stage == COMPLETE

func _roll(limit: int) -> int:
	seed = (seed * 0x5D588B65 + 1) & 0xffffffff
	return ((seed >> 8) & 32767) % limit

func enter(port: int, slot: int, game) -> void:
	if not scene.is_empty(): return
	if port == 0 and slot == 7 and stage >= MEDAL_OFFER and stage <= RESCUE and game.collector_contract and game.collector_port != 0:
		_open("renew_sponsor",port,slot)
		return
	var cue := ""
	match stage:
		CREDITORS:
			if port == 8 and slot in [1,3]: cue = "debt"
		CAMILO:
			if port == 8: cue = {1:"camilo", 4:"debt_inn", 8:"debt_bank", 10:"debt_church"}.get(slot,"")
		SPONSOR:
			if port == 8 and slot == 3 and not sponsor_reminded: cue = "sponsor_reminder"
			if port == 0 and slot == 7: cue = "sponsor"
		LISBON_OFFICE:
			if port == 0 and slot == 3: cue = "first_departure"
		MEDAL_OFFER:
			if port >= 42 and port < 100 and slot == 1 and game.balance >= 10000:
				cue = "sale" if game.inventory.size() < 20 else "full_bag"
		FIND_MEDAL:
			if slot == 3 and game.inventory.has(MEDAL): cue = "medal"
		STAFF_COMMISSION:
			if port == 0 and slot == 7 and game.collector_port == 0 and game.adventure_fame >= 10000: cue = "commission"
		STAFF_DEPARTURE:
			if port == 0 and slot == 3: cue = "staff_departure"
		ARABIAN_RUMOR:
			if port >= 72 and port <= 80 and slot == 1:
				first_tavern = port
				fortune_port = 18 + _roll(3)
				cue = "rumor"
		FORTUNE_TELLER:
			if port == fortune_port and slot == 11:
				guardian_port = 75 + _roll(6)
				while guardian_port == first_tavern: guardian_port = 75 + _roll(6)
				cue = "fortune"
		GUARDIAN:
			if port == guardian_port and slot == 1: cue = "guardian" if game.inventory.size() < 20 else "full_bag"
		FIND_STAFF:
			if port == 74 and slot == 1 and game.inventory.has(STAFF): cue = "delivery"
		ZIPANG_MESSAGE:
			if slot == 3 and game.adventure_fame >= 40000: cue = "ali"
		JAPAN:
			if slot == 3 and port in [98,99]:
				var bit := 1 << (port - 98)
				if not (japan_flags & bit): cue = "first_japan" if japan_flags == 0 else "ernst"
		RESCUE:
			if port == rescue_port and slot == 3: cue = "rescue" 
		HOME:
			if port == 0 and slot == 7: cue = "ending"
	if not cue.is_empty(): _open(cue, port, slot)

func _open(cue: String, port: int, slot: int) -> void:
	scene = cue
	scene_port = port
	scene_slot = slot
	page = 0

func text() -> String:
	if scene.is_empty(): return ""
	var port := -1
	var slot_name := "名称19"
	var legacy_token := ""
	match scene:
		"rumor", "guardian":
			port = fortune_port
			legacy_token = "{fortune}港"
		"fortune":
			port = guardian_port
			legacy_token = "{guardian}港"
		"rescue":
			port = rescue_port if rescue_port >= 0 else scene_port
			slot_name = "名称1"
			legacy_token = "{rescue}港"
	var names := {}
	if port >= 0 and port < PORTS.data.size():
		names[slot_name] = str(PORTS.data[port].name)
	# 救起的老人要到 0276 才表明身份。
	var aliases := {"法布里斯": "老人"} if scene == "rescue" and page < 8 else {}
	var mapped := StoryPlayer.span_narrative("pietro", _message_span(), player_names[0],
		player_names[1], names, aliases)
	if not mapped.is_empty():
		return mapped
	var fallback := StoryPlayer.legacy_narrative("pietro", TEXT.data[scene][page],
		player_names[0], player_names[1])
	if not legacy_token.is_empty():
		var port_label := str(names[slot_name]) + "港" if names.has(slot_name) else "附近港口"
		fallback = fallback.replace(legacy_token, port_label)
	return fallback


func _message_span() -> Array:
	# 0206 属于守杖人的分支。买图分支共用页号，仍由卡米洛提醒。
	if scene == "full_bag" and stage != GUARDIAN:
		return []
	return StoryPlayer.page_span(STORY_MAP.data["scenes"], scene, page)


func script_message_id() -> String:
	var span := _message_span()
	return "" if span.is_empty() else "%04d" % int(span[0])

func actions() -> Array[Dictionary]:
	if scene == "sponsor_question":
		return [{"id":"sponsor_listen","label":"听马尔科说明"},{"id":"sponsor_skip","label":"已经明白了"}]
	if scene == "price":
		return [{"id":"pay_2000","label":"付 2,000 金币"},{"id":"haggle","label":"这个价太贵了"}]
	if scene.is_empty(): return []
	return [{"id":"pietro_next","label":"继续"}]

func advance(id: String) -> String:
	if scene == "sponsor_question" and id == "sponsor_listen":
		_open("sponsor_explain",scene_port,scene_slot)
		return ""
	if scene == "sponsor_question" and id == "sponsor_skip":
		id = "pietro_next"
	if scene == "price":
		if id not in ["pay_2000","haggle"]: return ""
		_open("discount" if id == "haggle" else "full_price",scene_port,scene_slot)
		return ""
	if scene.is_empty() or id != "pietro_next": return ""
	page += 1
	if page < TEXT.data[scene].size(): return ""
	var done := scene
	var port := scene_port
	var slot := scene_slot
	scene = ""
	page = 0
	scene_port = -1
	scene_slot = -1
	match done:
		"full_bag": return ""
		"sponsor_reminder": sponsor_reminded = true
		"sale": _open("price",port,slot)
		"discount","full_price":
			stage = FIND_MEDAL
			_open(done + "_origin",port,slot)
		"renew_sponsor": _open("sponsor_question",port,slot)
		"sponsor_question","sponsor_explain","debt_bank","debt_church","debt_inn","discount_origin","full_price_origin": pass
		"ending": _open("diary",port,slot)
		"first_japan": japan_flags |= 1 << (port - 98)
		"ernst":
			japan_flags |= 1 << (port - 98)
			rescue_port = 42 + _roll(15)
			while rescue_port == 46: rescue_port = 42 + _roll(15)
			stage = RESCUE
		_: stage += 1
	return done

func save_state() -> Dictionary:
	return {"stage":stage,"scene":scene,"page":page,"port":scene_port,"slot":scene_slot,
		"fortune":fortune_port,"tavern":first_tavern,"guardian":guardian_port,"rescue":rescue_port,
		"japan":japan_flags,"seed":seed,"sponsor_split":true,"sponsor_reminded":sponsor_reminded}

func restore(data: Variant) -> bool:
	if not data is Dictionary: return false
	for k in ["stage","page","port","slot","fortune","tavern","guardian","rescue","japan","seed"]:
		var n: Variant = data.get(k)
		if not (n is int or n is float) or not is_finite(n) or n != floor(n): return false
	var s: Variant = data.get("scene")
	if not s is String or data.stage < 0 or data.stage > COMPLETE or data.seed < 0 or data.seed > 0xffffffff: return false
	if data.japan < 0 or data.japan > 3 or (data.stage >= RESCUE and data.japan != 3): return false
	if data.rescue != -1 and (data.rescue < 42 or data.rescue > 56 or data.rescue == 46): return false
	if data.stage >= RESCUE and data.rescue == -1: return false
	if data.fortune != -1 and (data.fortune < 18 or data.fortune > 20): return false
	if data.guardian != -1 and (data.guardian < 75 or data.guardian > 80 or data.guardian == data.tavern): return false
	if data.tavern != -1 and (data.tavern < 72 or data.tavern > 80): return false
	var saved_page:=int(data.page)
	if s=="sponsor" and not data.has("sponsor_split") and saved_page>13:saved_page+=1
	if s.is_empty():
		if data.page != 0 or data.port != -1 or data.slot != -1: return false
	else:
		if not TEXT.data.has(s) or data.page < 0 or saved_page >= TEXT.data[s].size() or data.port < 0 or not Harbors.valid_story_port(data.port) or data.slot < 0 or data.slot > 11: return false
		if s in ["renew_sponsor","sponsor_question","sponsor_explain"]:
			if data.stage < MEDAL_OFFER or data.stage > RESCUE or int(data.port)!=0 or int(data.slot)!=7:return false
		elif s == "full_bag":
			if data.stage not in [MEDAL_OFFER,GUARDIAN]: return false
		elif SCENES.get(s,-1) != int(data.stage): return false
	if not data.get("sponsor_reminded",false) is bool: return false
	if s == "sponsor_reminder" and (data.port != 8 or data.slot != 3 or data.get("sponsor_reminded",false)): return false
	sponsor_reminded = data.get("sponsor_reminded",false)
	stage = int(data.stage)
	scene = s
	page = saved_page
	scene_port = int(data.port)
	scene_slot = int(data.slot)
	fortune_port = int(data.fortune)
	first_tavern = int(data.tavern)
	guardian_port = int(data.guardian)
	rescue_port = int(data.rescue)
	japan_flags = int(data.japan)
	seed = int(data.seed)
	return true
