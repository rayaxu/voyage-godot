extends RefCounted

const Harbors = preload("res://md_harbors.gd")
const TEXT = preload("res://data/catalina_dialogue.json")
const STORY_MAP = preload("res://data/catalina_story_map.json")
const StoryPlayer = preload("res://story_player.gd")
const PORTS = preload("res://data/adventure_ports.json")
const FLAGSHIP_NAMING_PAGE := 16
const DEFAULT_FLAGSHIP := "反叛号"

# Advances on the last page. Port method, passage, and battle gates are checked
# against the original Japanese save pairs in catalina-opening-qa/CAMPAIGN-QA.md.
enum { YARD, ORDERS, RUMOR, REFUSAL, DEFECTION, SEIZURE, BRIEFING, WARRANT,
	CHASE_ONE, CHASE_TWO, JOAO_RUMOR, JOAO_TAVERN, INVESTIGATE, FIRST_LEAD,
	FIRST_PASSAGE, SECOND_LEAD, SECOND_PASSAGE, THIRD_LEAD, SHIPYARD, EXIT_AFTER_JOAO,
	PEROT_INTRO, PEROT_TAVERN, PEROT_TIP, PEROT_AFTER, LISBON_TAVERN, LISBON_INN,
	CEUTA, ALEXANDRIA, PEROT_FIGHT, FIFTEEN_THOUSAND, CAPTIVE, MASSAWA, MASSAWA_OFFICE,
	MASSAWA_CITY, OTTOMANS, AKSUM, THIRTY_THOUSAND, FOREIGN_INN, LISBON_MANOR,
	SOUTH_SEARCH, RUDOLF, COUNCIL, ALLIES, MARTINEZ, COMPLETE }
const SCENES := ["yard","orders","rumor","refusal","defection","seizure","briefing","warrant",
	"chase_one","chase_two","joao_rumor","joao_tavern","investigate","first_lead",
	"first_passage","second_lead","second_passage","third_lead","shipyard","exit_after_joao",
	"perot_intro","perot_tavern","perot_tip","perot_after","lisbon_tavern","lisbon_inn",
	"ceuta","alexandria","perot_fight","fifteen_thousand","captive","massawa","massawa_office",
	"massawa_city","ottomans","aksum","thirty_thousand","foreign_inn","lisbon_manor",
	"south_search","rudolf","council","allies","martinez"]
var stage := YARD
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
var mission_berth := -1
var tip_port := -1
var clue_port := -1
var chosen_ship := DEFAULT_FLAGSHIP
var player_names := ["卡特琳娜", "艾兰茨"]
var seed := randi()
var due_tick := -1
var investigation_step := 0
var inherited_saber := false
var manor_reward_received := false
var battle
var duel
var captured: Array = []
var target := Vector2(-1,-1)
var pursuit_ticks := 0
var pursuit_course

func pursue(player:Vector2, ticks:int) -> void:
	if stage != PEROT_FIGHT or target.x < 0 or ticks <= 0 or battle != null or not scene.is_empty():return
	pursuit_ticks += ticks
	var steps := floori(pursuit_ticks/4.0)
	pursuit_ticks %= 4
	if steps == 0:return
	if pursuit_course == null:pursuit_course=preload("res://sea_pursuit.gd").new()
	target = Vector2(pursuit_course.advance(Vector2i(target),Vector2i(player.floor()),steps))

func is_complete() -> bool: return stage == COMPLETE
func _roll(bound: int) -> int:
	seed = (seed * 0x5D588B65 + 1) & 0xffffffff
	return ((seed >> 8) & 32767) % bound
func _open(port := -1, slot := -1) -> void:
	scene = SCENES[stage]
	scene_port = port
	scene_slot = slot
	page = 0

func enter(port: int, slot: int, g) -> void:
	if not scene.is_empty() or battle != null or duel != null: return
	if stage == FOREIGN_INN and port != 0 and slot in [0,1]:
		_open(port,slot)
		scene = "ali_directions"
		return
	if stage == AKSUM and port == 74 and slot != 7:
		_open(port,slot)
		scene = "aksum_directions"
		return
	if port == 74 and ((stage == MASSAWA and slot == 3) or (stage == MASSAWA_OFFICE and slot not in [3,7])):
		_open(port,slot)
		scene = "massawa_search" if stage == MASSAWA else "massawa_directions"
		return
	if stage in [FIFTEEN_THOUSAND,CAPTIVE] and port == 0 and slot in [1,7]:
		_open(port,slot)
		scene = "avoid_lisbon_manor" if slot == 7 else "avoid_lisbon_tavern"
		return
	if stage == PEROT_TIP and port == 0 and slot == 7:
		_open(port,slot)
		scene = "manor_greeting" if manor_reward_received else "manor_reward"
		return
	if stage==RUMOR and port==1 and slot==7:
		_open(port,slot)
		scene="encouragement" if inherited_saber else "saber"
		return
	var yes := false
	match stage:
		ORDERS, REFUSAL: yes = port == 1 and slot == 7
		RUMOR, DEFECTION: yes = port == 1 and slot == 1
		SEIZURE: yes = port == 1 and slot == 3
		WARRANT: yes = slot == 1 and g.piracy_fame >= 1
		JOAO_RUMOR: yes = slot == 0 and g.piracy_fame >= 1500
		JOAO_TAVERN: yes = slot == 1 and g.piracy_fame >= 2000
		INVESTIGATE:
			stage = FIRST_LEAD
			return
		FIRST_LEAD,SECOND_LEAD: yes = true
		THIRD_LEAD: yes = slot in [0,1]
		SHIPYARD:
			if port != clue_port: return
			# Older saves did not timestamp the sighting. Start their window on return.
			var now:int = g._bank_elapsed_days * 48 + g.seville_tick
			if due_tick < 0: due_tick = now
			var same_day := floori(now / 48.0) == floori(due_tick / 48.0)
			_open(port,slot)
			if same_day and slot == 2: return
			if not same_day:
				if slot == 3: scene = "pier_meeting"
				elif slot == 2: scene = "yard_cleanup"
				else: scene = "missed_yard"
			elif now - due_tick < 6: scene = "yard_scream"
			else: scene = "wrong_pier" if slot == 3 else "yard_reminder"
			return
		PEROT_INTRO: yes = slot != 1 and g.piracy_fame >= 8000
		PEROT_TAVERN: yes = slot == 1 and port == clue_port
		PEROT_TIP: yes = slot == 1 and port == tip_port
		PEROT_AFTER:
			match investigation_step:
				0: yes = port == tip_port and slot != 1
				1: yes = port == tip_port and slot == 1
				2: yes = port == tip_port and slot not in [0,5] and _roll(4) == 0
				3: yes = port == tip_port and slot == 0
				4: yes = port == tip_port and slot == 3
				5: yes = slot == 1
		LISBON_TAVERN: yes = port == 0 and slot == 1
		LISBON_INN:
			if port != 0:return
			_open(port,slot)
			if slot == 4:
				if investigation_step == 1: scene = "lucia_hour"
				if investigation_step >= 3: scene = "lucia_late"
			elif slot == 1:
				scene = "lucia_preparing" if investigation_step < 2 else "lucia_left"
			else:
				scene = ["lucia_wait_street","lucia_hour","lucia_due","lucia_delay"][mini(investigation_step,3)]
			if investigation_step == 0: due_tick = g._bank_elapsed_days * 48 + g.seville_tick + 5
			return
		CEUTA: yes = port == 26 and slot == (4 if investigation_step == 0 else 1)
		ALEXANDRIA: yes = port == 18 and slot == 0
		FIFTEEN_THOUSAND:
			if g.piracy_fame >= 15000: stage = CAPTIVE
			return
		MASSAWA: yes = port == 74 and slot != 3
		MASSAWA_OFFICE: yes = port == 74 and slot == 3
		MASSAWA_CITY: yes = port == 74
		AKSUM: yes = port == 74 and slot == 7
		FOREIGN_INN: yes = port != 0 and slot == 4
		LISBON_MANOR: yes = port == 0 and slot == 7
		SOUTH_SEARCH:
			if port < 42 or port > 56 or port == 46 or slot == 3:return
			var roll := _roll(10)
			if roll >= 8:
				_open(port,slot)
				scene = "south_no_lead"
				return
			yes = roll == 0
		RUDOLF: yes = port == clue_port and slot == 1
		COUNCIL: yes = port == clue_port and slot == 3
	if not yes: return
	if stage in [THIRD_LEAD,PEROT_INTRO,SOUTH_SEARCH]: clue_port = port
	if stage == THIRD_LEAD: due_tick = g._bank_elapsed_days * 48 + g.seville_tick
	if stage == PEROT_TAVERN: tip_port = 18 + _roll(4)
	_open(port,slot)

func departure(port: int) -> void:
	if not scene.is_empty(): return
	match stage:
		BRIEFING: _open()
		CHASE_ONE, CHASE_TWO:
			mission_berth = port
			target = Harbors.berth(port)
		EXIT_AFTER_JOAO:
			stage = PEROT_INTRO
		PEROT_FIGHT:
			if target.x < 0:target = Vector2(354,338)
		OTTOMANS: target = Vector2(458,548)
		ALLIES: target = Harbors.berth(clue_port)
		MARTINEZ: target = Vector2(1922,656)

func sea_day(continuous: int, fame: int) -> void:
	if not scene.is_empty(): return
	match stage:
		FIRST_PASSAGE,SECOND_PASSAGE: stage += 1
		THIRTY_THOUSAND:
			if continuous >= 5 and fame >= 30000: stage = FOREIGN_INN

func _text_key() -> String:
	if scene == "perot_after": return ["perot_search","perot_return","perot_found","perot_exchange","perot_office","perot_after"][investigation_step]
	if scene == "lisbon_inn" and investigation_step == 0: return "lucia_wait"
	if scene == "ceuta" and investigation_step == 1: return "ceuta_tavern"
	return scene

func text() -> String:
	if scene.is_empty(): return ""
	var key := _text_key()
	var span := StoryPlayer.page_span(STORY_MAP.data["scenes"], key, page)
	var names := {}
	if tip_port >= 0 and tip_port < PORTS.data.size():
		names["名称17"] = str(PORTS.data[tip_port].name)
	var aliases := {"法雷尔公爵夫人": "约翰的母亲", "马丁内斯侯爵": "马丁内斯"}
	match key:
		"chase_two":
			if page == 11: aliases["吉吉"] = "落水军官"
		"ali_directions":
			aliases["酒馆老板"] = "居民"
		"rudolf", "rudolf_rescue":
			aliases["海盗头目"] = "鲁道夫"
			aliases["海盗"] = "鲁道夫"
	var mapped := StoryPlayer.span_narrative("catalina", span, player_names[0], player_names[1],
		names, aliases, {}, STORY_MAP.data["inline_plates"])
	if not mapped.is_empty():
		if key == "seizure":
			if page == FLAGSHIP_NAMING_PAGE + 1:
				return mapped.replace("利贝利翁号", chosen_ship)
			if page == FLAGSHIP_NAMING_PAGE + 2:
				return mapped.replace("利贝利翁……\n是「反叛」的意思啊，", chosen_ship + "……")
		return mapped
	var fallback := StoryPlayer.legacy_narrative("catalina", TEXT.data[key][page],
		player_names[0], player_names[1])
	var tip_label := str(names["名称17"]) + "港" if names.has("名称17") else "附近港口"
	return fallback.replace("{tip}港", tip_label).replace("{ship}", chosen_ship)

func script_message_id() -> String:
	var span := StoryPlayer.page_span(STORY_MAP.data["scenes"], _text_key(), page)
	return "" if span.is_empty() else "%04d" % int(span[0])

func actions() -> Array[Dictionary]:
	if duel != null:
		var choices: Array[Dictionary] = []
		var cards: Array = duel.snapshot().cards
		for i in cards.size():choices.append({"id":"campaign_card_%d"%i,"label":"%s %d"%[cards[i].action,cards[i].value]})
		return choices
	if not captured.is_empty():
		var options: Array[Dictionary] = [{"id":"campaign_decline","label":"放弃收编"}]
		for i in captured.size(): options.append({"id":"campaign_capture_%d"%i,"label":"收编%s（第%d艘）"%[captured[i].name,i+1]})
		return options
	if battle != null:
		if battle.snapshot().result.is_empty(): return battle.actions()
		return [{"id":"campaign_settle","label":"确认海战结算"}]
	if scene.is_empty(): return []
	return [{"id":"campaign_next","label":"继续"}]

func advance(action_id: String, g, ship_name_input := "") -> String:
	if duel != null:
		if not action_id.begins_with("campaign_card_"):return ""
		duel.choose(action_id.get_slice("_",2).to_int())
		if not duel.snapshot().result.is_empty():
			var won:bool = duel.snapshot().result == "win"
			duel=null
			_open(clue_port,1)
			scene="rudolf_won" if won else "rudolf_rescue"
		return ""
	if not captured.is_empty():
		if action_id == "campaign_decline":
			captured.clear()
		elif action_id.begins_with("campaign_capture_"):
			var selection := action_id.trim_prefix("campaign_capture_")
			var index := selection.to_int()
			if selection == str(index) and index >= 0 and index < captured.size():
				if g.receive_prize(captured[index], ship_name_input):
					captured.clear()
		return ""
	if scene.is_empty(): return ""
	page += 1
	if scene == "manor_reward" and page == 6 and not manor_reward_received:
		g.credit_cash(1000)
		manor_reward_received = true
	if page < TEXT.data[_text_key()].size(): return ""
	var effect := _text_key()
	if scene in ["first_intercept","second_intercept","perot_intercept","ottoman_intercept","martinez_intercept"]:
		_start_battle(g)
		scene=""
		page=0
		return effect
	elif scene=="saber":
		inherited_saber=true
		g.inventory.append(g.Outfitter.item(15).name)
	elif scene in ["lucia_hour","lucia_preparing","lucia_left","lucia_wait_street","lucia_due","lucia_delay"]:
		investigation_step = mini(4, investigation_step + 1)
	elif scene in ["encouragement","yard_cleanup","missed_yard","yard_scream","wrong_pier","yard_reminder","manor_reward","manor_greeting","avoid_lisbon_manor","avoid_lisbon_tavern","massawa_search","massawa_directions","aksum_directions","ali_directions"]:pass
	elif scene == "south_no_lead":pass
	elif scene in ["rudolf_won","rudolf_rescue"]:stage=COUNCIL
	elif stage == RUDOLF:
		duel=preload("res://joao_yard_duel.gd").new(-1,g.captain_duel_attributes().merged({"equipped_weapon":g.equipped_weapon}),"rudolf")
	elif (stage == PEROT_AFTER and investigation_step < 5) or (stage in [LISBON_INN,CEUTA] and investigation_step == 0):
		investigation_step += 1
	else:
		stage += 1
		investigation_step = 0
	scene = ""
	page = 0
	scene_port = -1
	scene_slot = -1
	target = Vector2(-1,-1)
	return effect

func mission_name() -> String:
	match stage:
		CHASE_ONE,CHASE_TWO,ALLIES: return "西班牙舰队"
		PEROT_FIGHT: return "佩罗的舰队"
		OTTOMANS: return "锡南的舰队"
		MARTINEZ: return "马丁内斯舰队"
	return ""

func engage(g,position: Vector2) -> bool:
	if scene != "" or battle != null or target.x < 0 or position.distance_to(target) > 2.5: return false
	if stage == ALLIES:
		_open()
		return true
	if stage not in [CHASE_ONE,CHASE_TWO,PEROT_FIGHT,OTTOMANS,MARTINEZ]:return false
	_open()
	scene={CHASE_ONE:"first_intercept",CHASE_TWO:"second_intercept",PEROT_FIGHT:"perot_intercept",OTTOMANS:"ottoman_intercept",MARTINEZ:"martinez_intercept"}[stage]
	return true

func _start_battle(g) -> void:
	var flag: Dictionary=g.campaign_flagship_profile()
	var escorts: Array=g.campaign_escort_profiles()
	var enemy_escorts: Array = []
	if stage == MARTINEZ:
		for i in 6:
			enemy_escorts.append({"id":"martinez-prize-%d"%i,"name":"威尼斯桨帆船","hull":60,"crew":160,"guns":40,"ammo":15})
	var enemy := {"id":"catalina-story-flagship","name":mission_name(),"crew":320 if stage == MARTINEZ else 120,"guns":50,"ammo":50,"hull":100}
	if stage == PEROT_FIGHT:
		# Ten active ship records from fleet 60 at the start of the Japanese encounter.
		var crews := [100,100,100,100,180,180,80,180,180,180]
		for index in crews.size():
			var guns := 70 if crews[index] == 180 else 30
			var ship := {"id":"perot-%d"%index,"name":"佩罗旗舰" if index==0 else "佩罗舰队%d号船"%(index+1),
				"crew":crews[index],"hull":80 if crews[index]==180 else 50,"guns":guns,"ammo":guns}
			if index == 0: enemy = ship
			else: enemy_escorts.append(ship)
	var rival := "hayreddin" if stage == MARTINEZ else "generic"
	var experience := {"duel_combat_level": 32, "settlement_power": 610} if stage == MARTINEZ else \
		{"duel_combat_level": 18, "settlement_power": 650} if stage == PEROT_FIGHT else {}
	battle = preload("res://naval_battle.gd").new({"mode":"fleet","player":flag,"player_escorts":escorts,"enemy":enemy,"enemy_escorts":enemy_escorts,
		"objective":"flagship","gold":3600 if stage == MARTINEZ else 0,"start_clock":g.seville_tick,"sunset_enabled":true,
		"sunset_clock":43,"clock_per_turn":1,"duel_variant":rival,"equipped_weapon":g.equipped_weapon,
		"duel_attributes":{"strength":92,"fencing":10,"armor":g.duel_armor()}}.merged(experience))

func finish_battle(g) -> bool:
	if battle == null:return false
	var result: Dictionary = battle.claim_settlement()
	if result.is_empty():return false
	battle = null
	g.apply_campaign_ship_damage(result)
	if result.result == "loss":return true
	if stage in [MARTINEZ,PEROT_FIGHT] and result.result == "win" and g.fleet_prizes.size()<9:
		captured=result.captured_ships.duplicate(true)
	var passed: bool = stage in [CHASE_ONE,CHASE_TWO,OTTOMANS] or result.result == "win"
	if passed:
		g.credit_cash(int(result.gold))
		if stage==OTTOMANS:
			stage=AKSUM
			target=Vector2(-1,-1)
		else:_open()
	return true

func ordinary_win() -> void:
	if stage == CAPTIVE and scene.is_empty(): _open()

func save_state() -> Dictionary:
	return {"stage":stage,"scene":scene,"page":page,"scene_port":scene_port,"slot":scene_slot,
		"berth":mission_berth,"tip":tip_port,"clue":clue_port,"ship":chosen_ship,"seed":seed,"inherited_saber":inherited_saber,
		"pursuit_ticks":pursuit_ticks,"manor_reward_received":manor_reward_received,"duel":duel.save_state() if duel != null else {}, "captured":captured.duplicate(true),"step":investigation_step,"due":due_tick,"target":[target.x,target.y],"battle":battle.save_state() if battle != null else {}}

func restore(data: Variant) -> bool:
	if not data is Dictionary:return false
	for key: String in ["stage","page","scene_port","slot","berth","tip","clue","seed","due"]:
		var value: Variant = data.get(key)
		if not (value is float or value is int) or not is_finite(value) or value != floor(value):return false
	if data.stage < 0 or data.stage > COMPLETE or data.seed < 0 or data.seed > 0xffffffff:return false
	if not data.get("scene") is String or not data.get("ship") is String or data.ship.strip_edges().is_empty() or data.ship.length()>24:return false
	for key: String in ["scene_port","berth","tip","clue"]:
		if data[key] < -1 or data[key] >= 100:return false
	if data.slot < -1 or data.slot > 12:return false
	var step: Variant = data.get("step",0)
	if not (step is int or step is float) or not is_finite(step) or step != floor(step):return false
	var max_step := 5 if int(data.stage) == PEROT_AFTER else (4 if int(data.stage) == LISBON_INN else (1 if int(data.stage)==CEUTA else 0))
	if step < 0 or step > max_step:return false
	investigation_step = int(step)
	scene = data.scene
	if not data.get("inherited_saber",false) is bool:return false
	inherited_saber=data.get("inherited_saber",false)
	if not data.get("manor_reward_received",false) is bool:return false
	manor_reward_received=data.get("manor_reward_received",false)
	if data.scene.is_empty():
		if data.page != 0 or data.scene_port != -1 or data.slot != -1:return false
	elif scene in ["saber","encouragement"]:
		if data.stage!=RUMOR or data.scene_port!=1 or data.slot!=7 or inherited_saber!=(scene=="encouragement") or data.page<0 or data.page>=TEXT.data[scene].size():return false
	elif scene in ["manor_reward","manor_greeting"]:
		if data.stage != PEROT_TIP or data.scene_port != 0 or data.slot != 7 or data.page < 0 or data.page >= TEXT.data[scene].size(): return false
		if manor_reward_received != (scene == "manor_greeting" or data.page >= 6): return false
	elif scene in ["lucia_hour","lucia_late","lucia_preparing","lucia_left","lucia_wait_street","lucia_due","lucia_delay"]:
		if data.stage != LISBON_INN or data.scene_port != 0 or data.page < 0 or data.page >= TEXT.data[scene].size(): return false
		if scene == "lucia_late" and (data.slot != 4 or step < 3):return false
	elif scene in ["first_intercept","second_intercept","perot_intercept","ottoman_intercept","martinez_intercept"]:
		var intercept_stages := {"first_intercept":CHASE_ONE,"second_intercept":CHASE_TWO,"perot_intercept":PEROT_FIGHT,"ottoman_intercept":OTTOMANS,"martinez_intercept":MARTINEZ}
		if data.stage!=intercept_stages[scene] or data.scene_port!=-1 or data.slot!=-1 or data.page<0 or data.page>=TEXT.data[scene].size():return false
	elif scene == "investigate":
		if data.stage != INVESTIGATE or data.page not in [0, 1]: return false
	elif scene == "fifteen_thousand":
		if data.stage != FIFTEEN_THOUSAND or data.page != 0:return false
	elif scene == "ottomans":
		if data.stage!=OTTOMANS or data.page!=0:return false
	elif scene=="thirty_thousand":
		if data.stage!=THIRTY_THOUSAND or data.page!=0:return false
	elif scene=="ali_directions":
		if data.stage!=FOREIGN_INN or data.scene_port==0 or int(data.slot) not in [0,1] or data.page<0 or data.page>=TEXT.data[scene].size():return false
	elif scene in ["rudolf_won","rudolf_rescue","south_no_lead"]:
		if data.stage!=(SOUTH_SEARCH if scene=="south_no_lead" else RUDOLF) or data.page<0 or data.page>=TEXT.data[scene].size():return false
		if scene!="south_no_lead" and (data.scene_port!=data.clue or data.slot!=1):return false
	elif scene == "aksum_directions":
		if data.stage!=AKSUM or data.scene_port!=74 or data.slot==7 or data.page<0 or data.page>=TEXT.data[scene].size():return false
	elif scene in ["massawa_search","massawa_directions"]:
		if data.stage != (MASSAWA if scene=="massawa_search" else MASSAWA_OFFICE) or data.scene_port != 74 or data.page < 0 or data.page >= TEXT.data[scene].size():return false
	elif scene in ["avoid_lisbon_manor","avoid_lisbon_tavern"]:
		if int(data.stage) not in [FIFTEEN_THOUSAND,CAPTIVE] or data.scene_port != 0 or data.slot != (7 if scene=="avoid_lisbon_manor" else 1) or data.page != 0:return false
	elif scene in ["pier_meeting","yard_cleanup","missed_yard","yard_scream","wrong_pier","yard_reminder"]:
		if data.stage != SHIPYARD or data.scene_port != data.clue or data.page < 0 or data.page >= TEXT.data[scene].size(): return false
		if scene in ["pier_meeting","wrong_pier"] and data.slot != 3: return false
		if scene == "yard_cleanup" and data.slot != 2: return false
	elif data.stage == COMPLETE or data.scene != SCENES[int(data.stage)] or not TEXT.data.has(data.scene) or data.page < 0 or data.page >= TEXT.data[_text_key()].size():return false
	var aim: Variant = data.get("target")
	if not aim is Array or aim.size()!=2:return false
	for coord in aim:
		if not (coord is float or coord is int) or not is_finite(coord): return false
	if not ((aim[0] == -1 and aim[1] == -1) or (aim[0]>=0 and aim[0]<2160 and aim[1]>=0 and aim[1]<1080)):return false
	if not data.get("battle") is Dictionary:return false
	if not data.battle.is_empty():
		if int(data.stage) not in [CHASE_ONE,CHASE_TWO,OTTOMANS,PEROT_FIGHT,MARTINEZ] or not data.scene.is_empty():return false
		battle=preload("res://naval_battle.gd").new()
		if not battle.restore_state(data.battle):return false
	var saved_duel: Variant=data.get("duel",{})
	if not saved_duel is Dictionary:return false
	if not saved_duel.is_empty():
		if int(data.stage)!=RUDOLF or not data.scene.is_empty():return false
		duel=preload("res://joao_yard_duel.gd").new(0,{},"rudolf")
		if not duel.restore_state(saved_duel) or not duel.snapshot().result.is_empty():return false
	var prizes: Variant=data.get("captured",[])
	if not prizes is Array or prizes.size()>10:return false
	var restored_prizes: Array[Dictionary] = []
	if not prizes.is_empty():
		if data.scene not in ["perot_fight","martinez"] or (data.scene=="martinez" and prizes.size()>7):return false
		for prize in prizes:
			var restored: Dictionary = preload("res://naval_battle.gd").restore_captured_ship(prize)
			if restored.is_empty():return false
			restored_prizes.append(restored)
	captured=restored_prizes
	stage=int(data.stage)
	scene=data.scene
	page=int(data.page)
	scene_port=int(data.scene_port)
	scene_slot=int(data.slot)
	if scene in ["investigate","fifteen_thousand","ottomans","thirty_thousand"]:
		# Earlier builds displayed placeholder dialogue for silent stage changes.
		stage = {"investigate":FIRST_LEAD,"fifteen_thousand":CAPTIVE,"ottomans":AKSUM,"thirty_thousand":FOREIGN_INN}[scene]
		scene = ""
		page = 0
		scene_port = -1
		scene_slot = -1
	mission_berth=int(data.berth)
	tip_port=int(data.tip)
	clue_port=int(data.clue)
	chosen_ship=data.ship
	seed=int(data.seed)
	due_tick=int(data.due)
	target=Vector2(aim[0],aim[1])
	if data.scene=="ottomans":target=Vector2(-1,-1)
	var remainder:Variant=data.get("pursuit_ticks",0)
	if not (remainder is int or remainder is float) or not is_finite(remainder) or remainder != floor(remainder) or remainder < 0 or remainder > 3:return false
	pursuit_ticks=int(remainder)
	pursuit_course=null
	return true
