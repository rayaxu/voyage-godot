extends RefCounted

const Harbors = preload("res://md_harbors.gd")

const TEXT = preload("res://data/ali_dialogue.json")
const STORY_MAP = preload("res://data/ali_story_map.json")
const StoryPlayer = preload("res://story_player.gd")
const CREDITORS := {1:1,3:2,8:4,2:8}
enum { REPAIRS, SUBSCRIPTIONS, FIRST_SAIL, REPAY, FIRST_AUDIENCE, RUMORS, JOAO,
	DECOY, LETTER, SAFA, THIRTY_ALLIES, BANK_ASSIGNMENT, VENICE_PIER, DUCHESS,
	LISBON_PIER, JAPAN, REPAY_VENICE, SECOND_AUDIENCE, FAMILY, BASRA, HOUSE,
	QUOTE, RAISE_FUNDS, HOMECOMING, COMPLETE }
var stage := REPAIRS
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
const BANK_RECEIPT_PAGES := [2,11]
var bank_receipts := 0
var funding := 0
var debts := 0
var pietro_invested := false
var lodging_gift := false
var noble_rank := 0
var royal_notice := false
var royal_errand := false
var port_notice := false
var rumor_flags := 0
var quotation := 0
var joao_talked := false
var encounter_ticks := 0
var letter_ready := false
var safa_found := false
var heard_sakai_clue := false
var player_names := ["阿里", "维赞"]

func is_complete() -> bool:return stage == COMPLETE

func enter(port: int,slot: int,g) -> void:
	if not scene.is_empty() or is_complete():return
	var key := ""
	var fame: int=g.economy.trade_fame
	if stage < RUMORS and port == 2 and slot == 5 and noble_rank == 0 and royal_notice:
		if not royal_errand:key="royal_request"
		elif g.merchant_stock(34)>=10:key="rank"
	if stage < RUMORS and key.is_empty() and port != 2 and slot == 3 and fame >= 500 and not royal_notice and noble_rank == 0:
		key="notice"
	if not key.is_empty():
		_open(key,port,slot)
		return
	match stage:
		REPAIRS:
			if port==2:key={1:"before_yard_tavern",2:"repairs",4:"before_yard_inn",8:"before_yard_bank"}.get(slot,"")
		SUBSCRIPTIONS:
			if port==2:
				if slot==8 and not funding&4:key="bank"
				if slot==1 and not funding&1:key="tavern"
				if slot==3:
					if not funding&2:key="office"
					elif funding!=7:key="office_advice"
					elif g.sailors==0:key="office_crew"
				if slot==2 and funding==7:key="ship"
				if slot==4 and not lodging_gift:key="lodging"
		FIRST_SAIL:
			# JP scenario 5, 0xeb9a2: repeated on re-entry before departure.
			if port==2 and slot==1:key="tavern_advice"
			# JP 137-139 still play after hiring 14 sailors, before the first sail.
			if port==2 and slot==3:key="office_crew"
		REPAY:
			# Scenario 5, $EC1A5. Both lines repeat when revisiting the inn.
			if port==2 and slot==4 and noble_rank==0:key="repay_inn"
			if port==2 and CREDITORS.has(slot) and (debts & int(CREDITORS[slot]))==0:
				# JP always greets the borrower. Insufficient cash skips
				# the payment choice and leads straight to the extension.
				var enough:bool=g.balance >= (20000 if slot in [3,8] else 10000)
				key=("repay_" if enough else "short_")+{1:"tavern",2:"yard",3:"pier",8:"bank"}[slot]
		FIRST_AUDIENCE: if port==2 and slot==5 and noble_rank>0:key="first_sultan"
		RUMORS:
			if port==2 and slot==3 and not rumor_flags&2:key="war_rumor"
			elif g.balance>=1000000 and not rumor_flags&1:key="wealth"
		JOAO:
			if port==2 and slot==1 and not joao_talked:key="joao"
			if port==2 and slot==3 and joao_talked:key="decoy_pier"
		LETTER: if port==2 and slot==1:key="letter" if letter_ready else "no_letter"
		SAFA:
			if port==76 and slot==1:key="safa_revisit" if safa_found else "safa"
			if port==2 and slot==1:key="safa_home" if safa_found else "safa_reminder"
		THIRTY_ALLIES:
			if slot==3 and not port_notice and g.country_id==2 and g.economy.allied_port_count(2)>=30:key="thirty"
			if port==2 and slot==8 and port_notice:key="transfer"
		BANK_ASSIGNMENT: if port==13 and slot==8:key="assignment" if pietro_invested else "assignment_no_loan"
		VENICE_PIER: if port==13 and slot==3:key="venice_departure"
		DUCHESS: if port==0 and slot==7:key="duchess"
		LISBON_PIER: if port==0 and slot==3:key="sakai" if pietro_invested else "sakai_no_loan"
		JAPAN:
			if port==98 and slot==1:key="pietro" if pietro_invested else "pietro_no_loan"
			if port==99 and slot==1:key="nagasaki_tip"
			if port in [98,99] and slot==3:
				key="japan_search"
				if heard_sakai_clue:key="sakai_pier" if port==98 else "nagasaki_pier"
			if port==13 and slot==8:key="collection_reminder"
		REPAY_VENICE:
			if port==13 and slot==8:key="return_funds" if g.balance>=400000 else "collection_short"
			if port in [98,99] and slot==3:key="return_reminder"
		SECOND_AUDIENCE:
			if slot==3 and not port_notice and g.country_id==2 and g.economy.allied_port_count(2)>=50:key="fifty"
			if port==2 and slot==5 and noble_rank>0:key="second_sultan"
		FAMILY:
			if slot==3 and port!=2 and not port_notice and fame>=40000:key="fame_notice"
			if slot==1 and port not in [2,76] and port_notice and int(g.economy.port_state(port).owner)==2:key="family"
			if slot==1 and port==76:key="safa_revisit"
		BASRA: if port==76 and slot==1:key="basra"
		HOUSE: if port==2 and slot==1:key="house"
		QUOTE: if port==13 and slot==8:
			quotation=mini(10000,floori(g.balance/10000.0)+500)
			key="quote"
		RAISE_FUNDS: if port==13 and slot==8:key="offer_payment" if g.balance>=quotation*10000 else "short_funds"
		HOMECOMING: if port==2 and slot==1:key="ending"
	if key!="":_open(key,port,slot)

func _open(key: String,port := -1,slot := -1) -> void:
	scene=key
	scene_port=port
	scene_slot=slot
	page=0

func departure() -> void:
	if not scene.is_empty():return
	# On the JP cartridge the first sortie hands control directly
	# to the helm. Keep the old page handler for saves on that page.
	if stage==FIRST_SAIL:stage=REPAY
	elif stage==RUMORS and rumor_flags&1:stage=JOAO
	elif stage==DECOY:encounter_ticks=0

func sea_time(ticks: int,days: int) -> void:
	if not scene.is_empty():return
	if stage==DECOY:
		encounter_ticks=mini(encounter_ticks+ticks,4)
		if encounter_ticks>=4:_open("decoy")
	elif stage==LETTER and days>0:letter_ready=true

func text(allied_ports := -1) -> String:
	if scene.is_empty():return ""
	var numbers := {"数值21": quotation}
	if allied_ports >= 0:
		numbers["数值3"] = allied_ports
		numbers["数值16"] = allied_ports
	var aliases := {"法雷尔公爵夫人": "公爵夫人"}
	match scene:
		"notice": aliases["拉迪诺"] = "职员"
		"rumor": aliases["交易所主人"] = "水手"
		"war_rumor": aliases["交易所主人"] = "萨利姆"
		"family": aliases["酒馆老板"] = "酒客"
		"fame_notice": aliases["酒馆老板"] = "港口居民"
	var mapped := StoryPlayer.span_narrative("ali", _message_span(), player_names[0], player_names[1],
		{}, aliases, numbers)
	if not mapped.is_empty():
		return mapped
	var fallback := StoryPlayer.legacy_narrative("ali", TEXT.data[scene][page],
		player_names[0], player_names[1])
	return fallback.replace("{bars}", str(quotation)).replace(" {allies} 座",
		"" if allied_ports < 0 else " %d 座" % allied_ports)

func _message_span() -> Array:
	return StoryPlayer.page_span(STORY_MAP.data["scenes"], scene, page)

func script_message_id() -> String:
	var span := _message_span()
	return "" if span.is_empty() else "%04d" % int(span[0])

func actions() -> Array[Dictionary]:
	if scene.is_empty():return []
	if page==TEXT.data[scene].size()-1:
		if scene=="lodging":return [{"id":"ali_yes","label":"接受五百金币"},{"id":"ali_no","label":"谢绝赠金"}]
		if scene.begins_with("repay_"):
			return [{"id":"ali_yes","label":"偿还欠款"},{"id":"ali_no","label":"暂缓偿还"}]
		if scene in ["assignment","assignment_no_loan"]:
			return [{"id":"ali_yes","label":"答应代收借款"},{"id":"ali_no","label":"谢绝委托"}]
		if scene in ["offer_payment","offer_immediate_payment"]:
			return [{"id":"ali_yes","label":"同意付款"},{"id":"ali_no","label":"暂不付款"}]
		if scene=="investment":
			return [{"id":"ali_yes","label":"投资一万金币"},{"id":"ali_no","label":"谢绝投资"}]
	return [{"id":"ali_next","label":"继续"}]

func advance(action: String,g) -> String:
	if scene.is_empty():return ""
	# JP msg 73 already sees the tavern advance.
	if scene=="tavern" and page>=8 and not funding&1:
		g.credit_cash(1000)
		funding|=1
	if scene=="bank":
		while bank_receipts < BANK_RECEIPT_PAGES.size() and page >= BANK_RECEIPT_PAGES[bank_receipts]:
			g.credit_cash(1000)
			bank_receipts+=1
	page+=1
	if page<TEXT.data[scene].size():return ""
	var done:=scene
	scene=""
	page=0
	var slot:=scene_slot
	var port:=scene_port
	scene_port=-1
	scene_slot=-1
	match done:
		"before_yard_tavern","before_yard_bank","before_yard_inn","office_advice","office_crew","tavern_advice":pass
		"repairs":stage=SUBSCRIPTIONS
		"lodging":
			if action=="ali_yes":g.credit_cash(500)
			elif "猫" not in g.inventory:g.inventory.append("猫")
			lodging_gift=true
			_open("lodging_accept" if action=="ali_yes" else "lodging_decline",port,slot)
		"lodging_accept","lodging_decline":pass
		"bank","tavern","office":
			if done=="bank":bank_receipts=0
			elif done=="office":g.credit_cash(1000)
			funding |= int(CREDITORS[slot])
		"ship":stage=FIRST_SAIL
		"first_sail":stage=REPAY
		"short_tavern","short_yard","short_pier","short_bank":
			_open("wait_"+done.trim_prefix("short_"),port,slot)
		"repay_tavern","repay_yard","repay_pier","repay_bank":
			if action=="ali_yes":
				g.balance-=10000
				debts |= int(CREDITORS[slot])
				g.economy.grant_trade_fame(500)
				if done=="repay_pier":_open("investment",port,slot)
				else:
					_open("paid_"+done.trim_prefix("repay_"),port,slot)
					if debts==15:stage=FIRST_AUDIENCE
			else:_open("wait_"+done.trim_prefix("repay_"),port,slot)
		"investment":
			if action=="ali_yes" and g.balance>=10000:
				g.balance-=10000
				g.economy.grant_trade_fame(500)
				pietro_invested=true
			_open("invested_yes" if pietro_invested else "invested_no",port,slot)
			if debts==15:stage=FIRST_AUDIENCE
		"repay_inn","paid_tavern","paid_yard","paid_bank","wait_bank","wait_tavern","wait_pier","wait_yard","invested_yes","invested_no":pass
		"notice":royal_notice=true
		"royal_request":royal_errand=true
		"rank":
			g.take_goods(34,10)
			noble_rank=1
			royal_errand=false
		"first_sultan":
			if "奥斯曼免税证" not in g.inventory:g.inventory.append("奥斯曼免税证")
			g.credit_cash(500000)
			stage=RUMORS
		"war_rumor":
			rumor_flags |= 2
			if g.balance>=1000000:rumor_flags |= 1
		"wealth":rumor_flags |= 1
		"joao":joao_talked=true
		"decoy_pier":stage=DECOY
		"no_letter","safa_revisit","safa_reminder","short_funds":pass
		"nagasaki_tip":heard_sakai_clue=true
		"japan_search","sakai_pier","nagasaki_pier","collection_short","collection_reminder","return_reminder":pass
		"decoy":stage=LETTER
		"letter":stage=SAFA
		"safa":
			safa_found=true
			g.economy.grant_trade_fame(1000)
		"safa_home":stage=THIRTY_ALLIES
		"thirty","fifty","fame_notice":port_notice=true
		"transfer":
			stage=BANK_ASSIGNMENT
			port_notice=false
		"duchess":
			g.credit_cash(100000)
			stage=LISBON_PIER
		"pietro","pietro_no_loan":
			g.credit_cash(2100000 if pietro_invested else 400000)
			g.economy.grant_trade_fame(1000 if pietro_invested else 500)
			stage=REPAY_VENICE
		"assignment","assignment_no_loan":
			_open("accept_assignment" if action=="ali_yes" else "decline_assignment",port,slot)
		"accept_assignment":stage=VENICE_PIER
		"decline_assignment":
			stage=SECOND_AUDIENCE
			port_notice=false
		"return_funds":
			g.balance-=400000
			g.economy.grant_trade_fame(1000)
			stage=SECOND_AUDIENCE
		"second_sultan":
			g.credit_cash(1000000)
			g.economy.grant_trade_fame(1000)
			stage=FAMILY
			port_notice=false
		"quote":
			stage=RAISE_FUNDS
			_open("offer_immediate_payment" if g.balance>=quotation*10000 else "quote_firm",port,slot)
		"quote_firm":pass
		"offer_payment","offer_immediate_payment":
			if action=="ali_yes":_open("gift",port,slot)
		_:stage+=1
	return done

func save_state() -> Dictionary:
	return {"stage":stage,"scene":scene,"port":scene_port,"slot":scene_slot,"page":page,"bank_split":true,"bank_intro":true,"bank_receipts":bank_receipts,"funding":funding,"debts":debts,
		"pietro":pietro_invested,"lodging":lodging_gift,"rank":noble_rank,"notice":royal_notice,"errand":royal_errand,
		"port_notice":port_notice,"rumor_flags":rumor_flags,"quotation":quotation,"joao_talked":joao_talked,"encounter_ticks":encounter_ticks,
		"letter_ready":letter_ready,"safa_found":safa_found,"heard_sakai_clue":heard_sakai_clue}

func restore(d: Variant) -> bool:
	if not d is Dictionary:return false
	for key: String in ["stage","page","port","slot","funding","debts","rank","quotation"]:
		var n: Variant=d.get(key)
		if not (n is int or n is float) or not is_finite(n) or floor(n)!=n:return false
	for key: String in ["pietro","lodging","notice","errand","port_notice"]:
		if not d.get(key) is bool:return false
	if d.stage<0 or d.stage>COMPLETE or not Harbors.valid_story_port(d.port) or d.slot < -1 or d.slot>12 or d.funding<0 or d.funding>7 or d.debts<0 or d.debts>15 or d.rank<0 or d.rank>1 or d.quotation<0 or d.quotation>10000:return false
	if not d.get("scene") is String or d.page<0:return false
	var saved_scene:String=d.scene
	# Older saves can be on the extra confirmation after JP 0088.
	# The grant is still pending here. Resume at the last valid page.
	var saved_page:=int(d.page)
	if saved_scene=="bank" and saved_page>2 and not d.has("bank_split"):saved_page+=1
	if saved_scene=="office" and saved_page==9 and int(d.stage)==SUBSCRIPTIONS and not int(d.funding)&2:
		saved_page=8
	if saved_scene=="tavern_advice" and (d.stage!=FIRST_SAIL or d.funding!=7 or d.port!=2 or d.slot!=1):return false
	if saved_scene in ["office_advice","office_crew"]:
		if d.port!=2 or d.slot!=3 or not int(d.funding)&2:return false
		if saved_scene=="office_advice" and (d.stage!=SUBSCRIPTIONS or d.funding==7):return false
		if saved_scene=="office_crew" and (d.stage not in [SUBSCRIPTIONS,FIRST_SAIL] or d.funding!=7):return false
	if not d.pietro and saved_scene in ["pietro","assignment","sakai"]:saved_scene+="_no_loan"
	if saved_scene.is_empty():
		if d.page!=0 or d.port != -1 or d.slot != -1:return false
	elif not TEXT.data.has(saved_scene) or saved_page>=TEXT.data[saved_scene].size():return false
	var receipts:Variant=d.get("bank_receipts",0)
	if not (receipts is float or receipts is int) or receipts!=floor(receipts) or receipts<0 or receipts>2:return false
	if receipts>0 and (d.scene!="bank" or saved_page<=BANK_RECEIPT_PAGES[int(receipts)-1]):return false
	bank_receipts=int(receipts)
	stage=int(d.stage)
	scene=saved_scene
	page=2 if saved_scene=="short_funds" and not d.has("bank_intro") else saved_page
	scene_port=int(d.port)
	scene_slot=int(d.slot)
	funding=int(d.funding)
	debts=int(d.debts)
	noble_rank=int(d.rank)
	var flags: Variant=d.get("rumor_flags",0)
	if not (flags is int or flags is float) or flags!=floor(flags) or flags<0 or flags>3:return false
	rumor_flags=int(flags)
	for key in ["joao_talked","letter_ready","safa_found","heard_sakai_clue"]:
		if d.has(key) and not d[key] is bool:return false
	var ticks: Variant=d.get("encounter_ticks",0)
	if not (ticks is int or ticks is float) or ticks!=floor(ticks) or ticks<0 or ticks>4:return false
	encounter_ticks=int(ticks)
	joao_talked=d.get("joao_talked",stage>=DECOY)
	letter_ready=d.get("letter_ready",stage>=LETTER)
	safa_found=d.get("safa_found",stage>=THIRTY_ALLIES)
	heard_sakai_clue=d.get("heard_sakai_clue",false)
	quotation=int(d.quotation)
	pietro_invested=d.pietro
	lodging_gift=d.lodging
	royal_errand=d.errand
	royal_notice=d.notice
	port_notice=d.port_notice
	return true
