extends RefCounted

const LINES = preload("res://data/otto_dialogue.json")
## 开篇场景与 story_zh 消息编号的对应表（已逐条核对的部分）；没有的场景仍用 LINES。
const OPENING_MAP = preload("res://data/otto_opening_map.json")
const StoryPlayer = preload("res://story_player.gd")
var player_names := ["奥托", "斯宾诺拉"]
const Battle = preload("res://naval_battle.gd")
const Duel = preload("res://joao_yard_duel.gd")
const MATTHEW_STATS := {"strength":70,"fencing":10,"family":2,"weapon":20,"armor":20}
const Harbors = preload("res://md_harbors.gd")
enum { AUDIENCE, YARD, PIER, MATTHEW, SCOUT, SEVILLE, STEAL, LAUNCH, PURSUER,
	FIRST_BATTLE, FIVE_THOUSAND, GHOST, MARKET, MEETING, INTELLIGENCE, REPORT,
	ROYAL_ORDER, GUILD, ARMADA_ONE, ARMADA_TWO, INTERCESSION, THIRTY_THOUSAND,
	CHALLENGE, APPOINTMENT, LAST_BATTLE, HOMECOMING, COMPLETE }
var stage := AUDIENCE
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
var target := Vector2(-1,-1)
var battle
var duel: Duel
var due := -1
var meeting_port := -1
var offer_paid := false
var challenged := false
var informed := false
var caribbean_tip_known := false
var promise_warnings := 0
var promise_penalty := false
var english := true

func is_complete() -> bool: return stage == COMPLETE
func _open(key: String,port := -1,slot := -1) -> void:
	scene = key
	page = 0
	scene_port = port
	scene_slot = slot

func enter(port: int, slot: int, g) -> void:
	if not scene.is_empty() or battle != null or duel != null:return
	var key := ""
	var tick: int = g._bank_elapsed_days * 48 + g.seville_tick
	match stage:
		AUDIENCE: if port == 29 and slot == 5:key = "commission"
		YARD: if port == 29 and slot == 2:key = "simpleton"
		PIER: if port == 29 and slot == 3:key = "pier"
		MATTHEW: if port == 29 and slot == 1:key = "matthew"
		SEVILLE: if port == 1 and slot == 1:key = "seville"
		STEAL: if port == 1 and slot == 3:key = "bacchus"
		PURSUER: if slot not in [5,7]:key = "pursuer"
		FIVE_THOUSAND: if port == 29 and slot == 1 and g.piracy_fame >= 5000:key = "ghost_story"
		GHOST, MARKET:
			if slot == 3 and stage == GHOST:
				key = "ghost"
			elif slot == 0:
				key = "market"
				meeting_port = port
				due = tick - tick % 2 + 4
		MEETING:
			if port == meeting_port and slot == 1:
				if tick < due:key = "meeting_early"
				else:key = "meeting" if tick < due+4 else "missed"
			elif port == meeting_port and slot == 4 and tick < due+4:
				key = "meeting_inn"
		INTELLIGENCE:
			if english and g.piracy_fame >= 20000 and slot == 3:stage = REPORT
			elif english and port == 29 and slot == 1 and g.piracy_fame >= 15000 and not informed:key = "offer_intro"
		REPORT:
			if english and slot == 3 and g.piracy_fame >= 30000:key = "royal_order"
		ROYAL_ORDER: if port == 29 and slot == 5:key = "audience"
		GUILD: if port == 29 and slot == 6:key = "guild"
		ARMADA_ONE: if slot == 3:key = "nantes_reminder"
		ARMADA_TWO:
			if slot == 3 and caribbean_tip_known:
				key = "offshore_reminder" if port == 48 else "domingo_reminder"
			elif slot != 3 and port != 48 and port >= 42 and port <= 56 and not caribbean_tip_known:
				key = "caribbean_tip"
		INTERCESSION: if slot == 3:key = "amazon_reminder"
		THIRTY_THOUSAND: if english and slot == 3 and g.piracy_fame >= 30000:
			stage=CHALLENGE
			target=Vector2(-1,-1)
		CHALLENGE:
			if slot == 1 and port < 42 and port not in [0,1,2,8,29,33]:key = "challenge"
		APPOINTMENT:
			if challenged:key = "deployment"
			elif port == 29 and slot == 5:key = "reprimand"
			elif port == 1 and slot == 7:key = "retry_challenge"
			elif port == 1 and slot == 2:key = "find_commander"
		HOMECOMING: if port == 29 and slot == 5:key = "ending"
	if key != "":_open(key,port,slot)

func departure(port: int,g) -> void:
	if not scene.is_empty():return
	match stage:
		SCOUT:_open("scout")
		LAUNCH:_open("launch")
		FIRST_BATTLE:target = Harbors.berth(port)
		LAST_BATTLE:
			if g._bank_elapsed_days >= due:target = Vector2(170,312)

func sea_day(_continuous: int,_fame: int,g) -> void:
	if stage == LAST_BATTLE and g._bank_elapsed_days >= due and target.x < 0:target = Vector2(170,312)

func text() -> String:
	if not scene.is_empty() and _has_opening_map():
		var mapped := _opening_text()
		if not mapped.is_empty():
			return mapped
	return LINES.data[scene][page] if not scene.is_empty() else ""


## 这个场景是否已接进 story_zh 的消息编号。
func _has_opening_map() -> bool:
	return (OPENING_MAP.data.get("scenes", {}) as Dictionary).has(scene)


## 把当前页对应的消息区间拼成一行「说话人　台词」。
func _opening_text() -> String:
	var pages: Array = (OPENING_MAP.data["scenes"] as Dictionary).get(scene, [])
	if page < 0 or page >= pages.size():
		return ""
	var span: Array = pages[page]
	var first := StoryPlayer.record("otto", "%04d" % int(span[0]),
		str(player_names[0]), str(player_names[1]))
	if first.is_empty():
		return ""
	var speaker := str(first["speaker"])
	var bodies: Array[String] = []
	for id in range(int(span[0]), int(span[1]) + 1):
		var entry := StoryPlayer.record("otto", "%04d" % id,
			str(player_names[0]), str(player_names[1]))
		if entry.is_empty() or bool(entry["name_only"]):
			continue
		bodies.append(str(entry["text"]))
	if bodies.is_empty():
		return speaker
	return "%s　%s" % [speaker, " / ".join(bodies)]


## 当前页对应的消息编号（没有接进映射表就返回空串）。
func script_message_id() -> String:
	if not _has_opening_map():
		return ""
	var pages: Array = (OPENING_MAP.data["scenes"] as Dictionary).get(scene, [])
	if page < 0 or page >= pages.size():
		return ""
	return "%04d" % int((pages[page] as Array)[0])

func actions(cash:int) -> Array[Dictionary]:
	if duel!=null:
		var options:Array[Dictionary]=[]
		var cards:Array=duel.snapshot().cards
		for index in cards.size():
			options.append({"id":"otto_card_%d"%index,"label":"%s %d"%[cards[index].action,cards[index].value]})
		return options
	if battle != null:
		if battle.snapshot().result.is_empty():return battle.actions()
		return [{"id":"otto_settle","label":"确认海战结算"}]
	if scene.is_empty():return []
	if page == LINES.data[scene].size()-1:
		match scene:
			"offer_intro":
				if cash >= 10000:return [{"id":"otto_yes","label":"听听消息"},{"id":"otto_no","label":"不听消息"}]
			"offer":return [{"id":"otto_pay","label":"支付一万金币"},{"id":"otto_bargain","label":"还价"},{"id":"otto_no","label":"谢绝消息"}]
			"challenge":return [{"id":"otto_yes","label":"接受约战"},{"id":"otto_no","label":"婉拒约战"}]
	return [{"id":"otto_next","label":"继续"}]

func advance(action_id: String,g) -> String:
	if scene.is_empty():return ""
	if scene=="launch" and page==5:
			g.credit_cash(10000)
	if page == 0 and scene in ["full_price","bargain"] and not offer_paid:
		g.balance -= 10000 if scene == "full_price" else 5000
		offer_paid=true
	page += 1
	if page < LINES.data[scene].size():return ""
	var effect := scene
	match scene:
		"matthew":
			var player:Dictionary=g.campaign_flagship_profile().duel_attributes
			player.equipped_weapon=g.equipped_weapon
			duel=Duel.new(-1,player,"matthew",100,MATTHEW_STATS)
		"matthew_win","matthew_loss","matthew_draw":
			_open("matthew_joins",29,1)
			return ""
		"matthew_joins":stage=SCOUT
		"market","meeting_early","meeting_inn":stage=MEETING
		"caribbean_tip":caribbean_tip_known=true
		"nantes_reminder","offshore_reminder","domingo_reminder","amazon_reminder":pass
		"offer_intro":
			if g.balance < 10000:_open("poor",29,1)
			elif action_id=="otto_yes":_open("offer",29,1)
			else:_open("declined_intro",29,1)
			return ""
		"offer":
			if g.balance < 10000:_open("poor",29,1)
			elif action_id == "otto_pay":_open("full_price",29,1)
			elif action_id == "otto_bargain":_open("bargain",29,1)
			else:_open("refused_price",29,1)
			return ""
		"full_price","bargain","poor","declined_intro","refused_price":
			informed=true
			stage=INTELLIGENCE
		"intelligence":stage = REPORT
		"victory":
			g.credit_piracy_fame(500)
			stage = FIVE_THOUSAND
		"armada_one":
			g.credit_piracy_fame(1000)
			target = Vector2(1894,542)
			stage = ARMADA_TWO
		"armada_two":
			g.credit_piracy_fame(1000)
			target = Vector2(1977,678)
			stage = INTERCESSION
		"spare":
			stage=THIRTY_THOUSAND
		"promise_warning":promise_warnings+=1
		"promise_penalty":promise_penalty=true
		"interrupted": # Earlier saves can resume inside the old retreat scene.
			stage=THIRTY_THOUSAND
			target=Vector2(-1,-1)
		"challenge_news":
			stage=CHALLENGE
			target=Vector2(-1,-1)
		"guild":
			stage=ARMADA_ONE
			target=Vector2(163,296)
		"challenge":
			challenged = action_id == "otto_yes"
			due = appointment_day(g) if challenged else -1
			_open("accepted_challenge" if challenged else "declined_challenge",scene_port,scene_slot)
			return ""
		"accepted_challenge","declined_challenge","reprimand","find_commander":
			stage=APPOINTMENT
		"retry_challenge":
			challenged=true
			due=appointment_day(g)
			stage=LAST_BATTLE
		"deployment":
			if not challenged:due = g._bank_elapsed_days
			stage=LAST_BATTLE
		"last_encounter":_start_battle(g)
		"last_victory":stage=HOMECOMING
		_:stage += 1
	scene=""
	page=0
	scene_port=-1
	scene_slot=-1
	return effect

func appointment_day(g) -> int:
	var start:Vector3i=g.calendar_date(g._bank_elapsed_days)
	var goal: int=start.x*360+start.y*30+start.z+30
	for offset in range(28,34):
		var date:Vector3i=g.calendar_date(g._bank_elapsed_days+offset)
		if date.x*360+date.y*30+date.z>=goal:return g._bank_elapsed_days+offset
	return g._bank_elapsed_days+30

func play_card(action_id:String) -> bool:
	var index:=action_id.trim_prefix("otto_card_")
	if duel==null or not action_id.begins_with("otto_card_") or not index.is_valid_int() or not duel.choose(index.to_int()):return false
	var result:String=duel.snapshot().result
	if not result.is_empty():
		duel=null
		_open("matthew_"+result,29,1)
	return true

func mission_name() -> String:
	match stage:
		FIRST_BATTLE:return "贝尔纳多·洛约拉的舰队"
		ARMADA_ONE,ARMADA_TWO,INTERCESSION,THIRTY_THOUSAND:return "西班牙无敌舰队"
		LAST_BATTLE:return "埃泽基尔的旗舰"
	return ""

func engage(g,position: Vector2) -> bool:
	if target.x < 0 or position.distance_to(target)>2.5 or scene!="" or battle!=null:return false
	if stage == INTERCESSION:
		_open("spare")
		return true
	if stage == THIRTY_THOUSAND:
		_open("promise_warning" if promise_warnings<4 else "promise_penalty")
		return true
	if stage not in [FIRST_BATTLE,ARMADA_ONE,ARMADA_TWO,LAST_BATTLE]:return false
	if stage == LAST_BATTLE:_open("last_encounter")
	else:_start_battle(g)
	return true

func _start_battle(g) -> void:
	var profile := {"mode":"fleet","objective":"flagship","player":g.campaign_flagship_profile(),"player_escorts":g.campaign_escort_profiles(),
		"enemy":{"name":mission_name(),"hull":100,"guns":60,"ammo":70,"crew":150},"duel_variant":"generic",
		"equipped_weapon":g.equipped_weapon,"duel_attributes":{"armor":g.duel_armor()},"duel_rules":{"player_defends_first":true,"draw_at_limit":true},
		"piracy_fame":1652 if stage == FIRST_BATTLE else 0}
	battle=Battle.new(profile)

func finish_battle(g) -> bool:
	if battle == null:return false
	var settlement: Dictionary = battle.claim_settlement()
	if settlement.is_empty():return false
	battle=null
	g.apply_campaign_ship_damage(settlement)
	if settlement.result=="win":
		g.credit_piracy_fame(settlement.piracy_fame)
		target=Vector2(-1,-1)
		_open({FIRST_BATTLE:"victory",ARMADA_ONE:"armada_one",ARMADA_TWO:"armada_two",LAST_BATTLE:"last_victory"}[stage])
	return true

func save_state() -> Dictionary:
	return {"stage":stage,"scene":scene,"page":page,"port":scene_port,"slot":scene_slot,"due":due,"meeting":meeting_port,"paid":offer_paid,"informed":informed,"caribbean_tip_known":caribbean_tip_known,
		"promise_warnings":promise_warnings,"promise_penalty":promise_penalty,
		"challenged":challenged,"english":english,"target":[target.x,target.y],"battle":battle.save_state() if battle!=null else {},
		"duel":duel.save_state() if duel!=null else {}}

func restore(d: Variant) -> bool:
	if not d is Dictionary:return false
	for key: String in ["stage","page","port","slot","meeting","due"]:
		var value: Variant = d.get(key)
		if not (value is float or value is int) or not is_finite(value) or value!=floor(value):return false
	if d.stage<0 or d.stage>COMPLETE or d.page<0 or d.port < -1 or d.port>=100 or d.slot < -1 or d.slot>12 or d.meeting < -1 or d.meeting>=100:return false
	if not d.get("scene") is String or (not d.scene.is_empty() and (not LINES.data.has(d.scene) or d.page>=LINES.data[d.scene].size())):return false
	if d.scene.is_empty() and (d.page!=0 or d.port != -1 or d.slot != -1):return false
	if not d.get("paid") is bool or not d.get("english") is bool or not d.get("challenged") is bool:return false
	var aim: Variant=d.get("target")
	if not aim is Array or aim.size()!=2:return false
	for v in aim:
		if not (v is float or v is int) or not is_finite(v):return false
	if not ((aim[0]==-1 and aim[1]==-1) or (aim[0]>=0 and aim[0]<2160 and aim[1]>=0 and aim[1]<1080)):return false
	if not d.get("battle") is Dictionary:return false
	var cards:Variant=d.get("duel",{})
	if not cards is Dictionary:return false
	duel=null
	if not cards.is_empty():
		if d.stage!=MATTHEW or not d.scene.is_empty():return false
		duel=Duel.new(0,{},"matthew",100,MATTHEW_STATS)
		if not duel.restore_state(cards) or not duel.snapshot().result.is_empty():return false
	battle=null
	if not d.battle.is_empty():
		if int(d.stage) not in [FIRST_BATTLE,ARMADA_ONE,ARMADA_TWO,LAST_BATTLE] or d.scene!="":return false
		battle=Battle.new()
		if not battle.restore_state(d.battle):return false
	stage=int(d.stage)
	page=int(d.page)
	scene=d.scene
	scene_port=int(d.port)
	scene_slot=int(d.slot)
	due=int(d.due)
	meeting_port=int(d.meeting)
	offer_paid=d.paid
	if not d.get("informed",false) is bool:return false
	informed=d.get("informed",false)
	if not d.get("caribbean_tip_known",false) is bool:return false
	caribbean_tip_known=d.get("caribbean_tip_known",false)
	var warnings:Variant=d.get("promise_warnings",0)
	if not (warnings is int or warnings is float) or warnings!=floor(warnings) or warnings<0 or warnings>4:return false
	if not d.get("promise_penalty",false) is bool:return false
	promise_warnings=int(warnings)
	promise_penalty=d.get("promise_penalty",false)
	challenged=d.challenged
	english=d.english
	target=Vector2(aim[0],aim[1])
	return true
