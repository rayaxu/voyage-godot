extends "res://tests/captain_route_base.gd"

## --trade funds both thresholds with goods and quest payments instead
## of accruing interest at the inn. Both routes start a new game.
var commercial:= "--trade" in OS.get_cmdline_user_args()

func watch_ali()->bool:
	for i in 150:
		var a=g.ali
		stage_seen[a.stage]=true
		if a.scene.is_empty():
			await settle(2)
			return true
		var tag:String=a.scene+"_%02d"%a.page
		if i==0 or not script_points.has(a.scene):
			note("EVENT "+tag+" #"+str(a.stage)+" "+a.text().left(42))
		var cmd:String=a.actions()[0].id if a.scene!="lodging" or a.actions().size()<2 else "ali_no"
		script_points[a.scene]=true
		motion_log.store_line("%s\t%s\t%s\t%d\t%s\t%s"%[tag,a.script_message_id(),g.calendar_text(),g.current_port_id(),cmd,g.narrative_text().replace("\n"," ")])
		motion_log.flush()
		if "--debug" in options:print(tag," ",cmd," ",action_keys().slice(0,3))
		if not g.act(cmd):return fail("advance "+tag)
		pages+=1
	return fail("scene did not end")

func visit(slot:int,want:String)->bool:
	if g._open_facility_slot()==slot and g.ali.scene.is_empty():
		if not g.act("back") and not g.act("to_street"):return fail("leave "+want)
	if not await enter(slot):return false
	if g.ali.scene!=want:return fail("wanted "+want+" got "+g.ali.scene)
	if not await watch_ali():return false
	return checkpoint(want)

func main()->bool:
	if not await begin("ali"):return false
	if not await walk_intro():return false
	if not checkpoint("opening"):return false
	if not await watch_ali():return false
	for row in [[2,"repairs"],[4,"lodging"],[1,"tavern"],[3,"office"],[8,"bank"],[2,"ship"]]:
		if not await visit(row[0],row[1]):return false
	if not await visit(1,"tavern_advice"):return false
	if not g.hire_sailors(14):return fail("hire")
	note("CREW hired")
	if not await enter(8):return false
	if not g.bank_transaction("borrow",1000):return fail("bank")
	note("BORROW")
	if not await commerce(16,12):return false
	if not await visit(3,"office_crew"):return false
	if not await navigate(16):return false
	if not await commerce(-1,0):return false
	if not checkpoint("athens"):return false
	if commercial:return await first_earnings()
	if not await leg(18,16):return false
	if not await enter(8):return false
	if not g.bank_transaction("repay",-g.bank_account):return fail("repay")
	for lap in 12:
		if g.balance>35000:break
		for target in [21,18,16,18]:
			if not await leg(target):return false
	if not await finance(2900000):return false
	if not await refit():return false
	if not checkpoint("capital"):return false
	return await second()

func first_earnings()->bool:
	if not await leg(18,16):return false
	if not await enter(8):return false
	if not g.bank_transaction("repay",-g.bank_account):return fail("repay")
	for lap in 28:
		if g.balance>=92000:break
		for target in [21,18,16,18]:
			if not await leg(target):return false
	if not checkpoint("first_purse"):return false
	if not await refit():return false
	if not g.fleet_yard_service("flagship","layout",50,0):return fail("hold")
	if not checkpoint("cargo_deck"):return false
	return await caravans()

func caravans()->bool:
	if not await leg(16,44):return false
	if not await capital_route(1610000):return false
	if not await travel(18) or not await enter(2):return false
	if not checkpoint("capital"):return false
	return await second()

func capital_route(target:int)->bool:
	var origin=g.balance
	var begin_day=g._bank_elapsed_days
	for lap in 300:
		for dest in [2,16]:
			if g.balance>=target:
				note("MET "+str(target)+" gained "+str(g.balance-origin)+" in "+str(g._bank_elapsed_days-begin_day)+" days")
				return true
			if g.current_port_id()==dest:continue
			if not await enter(3):return false
			for item in ["water","food"]:
				var excess=g.discard_limit(item)-31
				if excess>0 and not g.discard_supply(item,excess):return fail("make space")
				if excess<0 and not g.resupply(item,-excess):return fail("take stores")
			if not await commerce(dest,35,4800,4500) or not await navigate(dest) or not await commerce(-1,0):return false
		if lap%10==0:
			note("MARKET "+str(lap)+" "+str(g.market_price(36,true))+" / "+str(g.market_price(37,false)))
			if not checkpoint("trade"+str(target)+"_"+str(lap)):return false
	return fail("target "+str(target))

func leg(dest:int,reserve:=14)->bool:
	if not await commerce(dest,reserve):return false
	if not await navigate(dest):return false
	return await commerce(-1,0)

func enter(slot:int)->bool:
	if not g.ali.scene.is_empty() and not await watch_ali():return false
	if not await super.enter(slot):return false
	if commercial and g.ali.scene=="repay_pier":return await watch_ali()
	if g.ali.scene in ["notice","short_tavern","short_yard","short_pier","short_bank","repay_inn","japan_search","sakai_pier","nagasaki_pier","return_reminder"]:
		return await watch_ali()
	return true

# Simulate repeated inn stays (including salary and bank settlement).
# This tests the purchase gate, not the time a trading player would take.
func finance(target:int)->bool:
	if not await enter(8):return false
	if g.balance>=target:return true
	var principal=g.balance-2500
	if principal<=2000 or not g.bank_transaction("deposit",principal):return fail("deposit")
	note("DEPOSIT "+str(g.bank_account))
	for day in 8500:
		if g.bank_account+g.balance>=target:break
		if not await enter(4):return false
		if not g.act("inn_stay"):return fail("inn")
		if day%365==0:
			note("YEAR "+g.calendar_text()+" bank "+str(g.bank_account))
			await process_frame
	if not await enter(8):return false
	if g.ali.scene=="short_funds" and not await watch_ali():return false
	if not g.bank_transaction("withdraw",g.bank_account):return fail("withdraw")
	note("WITHDRAW")
	return g.balance>=target or fail("financing short")

func refit()->bool:
	if not await enter(2):return false
	for id in ["fleet_yard_build_md_ship_11","fleet_yard_wait","fleet_yard_collect"]:
		if not g.act(id):return fail(id+" "+g.last_receipt)
	var new_id=g.fleet_prizes.back().id
	if not g.apply_shipyard_menu_action("shipyard_sell",{"vessel_id":"flagship","successor_id":new_id}):return fail("sell "+g.last_receipt)
	note("SHIP "+str(g.fleet_yard_roster()[0].type))
	if not await enter(1):return false
	if g.sailors<50 and not g.hire_sailors(50-g.sailors):return fail("crew change")
	if not await enter(2):return false
	note("REFIT")
	return true

func second()->bool:
	if not g.fleet_yard_service("flagship","figure",7):return fail("figure")
	for port in [15,16,11,10,9,7,3,12,6,4,26,27,28,30,31,41,36,34,37,40,39,38,35,32,30]:
		if not await treaty(port):return false
	if not checkpoint("bristol"):return false
	return await third()

func third()->bool:
	for day in 34:
		if int(g.economy.port_state(30).commerce)>=350:break
		if not await enter(4) or not g.act("inn_stay"):return fail("wait bristol")
	if not await enter(0):return false
	if not g.trade(34,true,10,0):return fail("tin "+str(g.economy.port_state(30)))
	note("TIN 10")
	for p in [27,26,5,17,2]:
		if p in [5,17]:
			if not await treaty(p):return false
		elif not await travel(p):return false
	for entry in [[1,"repay_tavern"],[8,"repay_bank"],[3,"repay_pier"],[2,"repay_yard"],[5,"royal_request"],[5,"rank"],[5,"first_sultan"],[3,"war_rumor"]]:
		if commercial and entry[1]=="repay_pier":continue
		if not await visit(entry[0],entry[1]):return false
	return await fourth()

func resume_helm()->bool:
	if g.ali.scene!="decoy":return fail("unexpected helm scene "+g.ali.scene)
	note("EVENT decoy")
	for turn in 100:
		host.sea.set_physics_process(false)
		if g.ali.scene.is_empty():
			await settle(2)
			return true
		var tag="decoy_%02d"%g.ali.page
		motion_log.store_line("%s\t%s\t%s\tsea\tali_next\t%s"%[tag,g.ali.script_message_id(),g.calendar_text(),g.ali.text().replace("\n"," ")])
		stage_seen[g.ali.stage]=true
		script_points.decoy=true
		pages+=1
		await snap(tag)
		host._act("ali_next")
		if not is_instance_valid(host.sea):return fail("missing helm")
		host.sea.set_physics_process(false)
		await settle()
	return fail("decoy")

func fourth()->bool:
	if not await treaty(23) or not await travel(2):return false
	if not await visit(1,"joao") or not await visit(3,"decoy_pier"):return false
	if not await treaty(24) or not await travel(2):return false
	if not await visit(1,"letter"):return false
	return await basra()

func basra()->bool:
	for p in [5,26,57,63,59,61,102,70,68,80,76]:
		if not await travel(p):return false
	if not await visit(1,"safa"):return false
	return await safahome()

func safahome()->bool:
	for p in [80,68,70,102,61,59,63,57,26,5,2]:
		if not await travel(p):return false
	for evt in [[1,"safa_home"],[3,"thirty"],[8,"transfer"]]:
		if not await visit(evt[0],evt[1]):return false
	if not await treaty(14) or not await treaty(13,65):return false
	if not await visit(8,"assignment") or not await visit(3,"venice_departure"):return false
	for p in [11,26,0]:
		if not await travel(p):return false
	if not await visit(7,"duchess") or not await visit(3,"sakai"):return false
	return await eastbound()

func eastbound()->bool:
	for p in [57,58,62,63,60,65,59,61,102,66,71,70,69,67,68,72,81,85,92,82,83,90,86,96,95,94,97,99]:
		if p==102:
			if not await travel(p):return false
		elif not await treaty(p):return false
		if p==61 or p==72 or p==86:
			if not checkpoint("eastbound"+str(p)):return false
	if not await visit(1,"nagasaki_tip"):return false
	return await sakai()

func sakai()->bool:
	if not await travel(98) or not await visit(1,"pietro"):return false
	return await westbound()

func westbound()->bool:
	note("WEST "+str(g.economy.trade_fame))
	for p in [99,94,95,86,90,83,82,92,85,68,70,102,61,59,63,57,26,11]:
		if not await travel(p):return false
	if not await treaty(13):return false
	if not await visit(8,"return_funds") or not await visit(3,"fifty"):return false
	if not await travel(2) or not await visit(5,"second_sultan"):return false
	note("FAME "+str(g.economy.trade_fame))
	return await reunion()

func reunion()->bool:
	if not await travel(16) or not await visit(3,"fame_notice") or not await visit(1,"family"):return false
	for p in [5,26,57,63,59,61,102,70,68,80,76]:
		if not await travel(p):return false
	if not await visit(1,"basra"):return false
	for p in [80,68,70,102,61,59,63,57,26,5,2]:
		if not await travel(p):return false
	if not await visit(1,"house") or not await travel(13):return false
	if not await visit(8,"quote") or not await visit(8,"short_funds"):return false
	return await payoff()

func payoff()->bool:
	var price=g.ali.quotation*10000
	note("PRICE "+str(price))
	if commercial:
		if not await travel(16) or not await capital_route(price+22000):return false
		if not await travel(13):return false
	elif not await finance(price+10000):return false
	if not await visit(8,"offer_payment"):return false
	return await on_stage()

func on_stage()->bool:
	if not await travel(2) or not await enter(1):return false
	if g.ali.scene!="ending":return fail("no wedding")
	stage_seen[g.ali.stage]=true
	host._render()
	await settle(4)
	for page in 14:
		var stage=host._live_stage
		if not is_instance_valid(stage) or g.ali.page!=page:return fail("wrong stage "+str(page))
		for frame in 320:
			if not stage.is_motion_busy():break
			for i in ["salim","safa","rustem"]:
				if not stage.has_actor(i):continue
				for j in ["ali","radia","salim","safa","rustem"]:
					if i==j or not stage.has_actor(j):continue
					if stage.actor_cell(i).distance_to(stage.actor_cell(j))<0.94:return fail("overlap "+i+" "+j)
			if page==6 and frame in [15,44,80]:await snap("exit_"+str(frame))
			await process_frame
		await settle(3)
		if stage.is_motion_busy() or not host._interior._story_text_lbl.is_visible_in_tree():return fail("hidden line "+str(page))
		for actor in ["salim","safa","rustem"]:
			if stage.has_actor(actor)!=(page<=5):return fail("wrong party "+str(page))
		if not stage.has_actor("ali") or not stage.has_actor("radia"):return fail("missing pair")
		if page in [6,8,10] and (stage.actor_facing("ali")!="left" or stage.actor_facing("radia")!="right"):return fail("proposal")
		var spoken=host._interior._story_text_lbl.text
		var tag="ending_%02d"%page
		note("LINE "+tag+" "+spoken.replace("\n"," "))
		motion_log.store_line("%s\t%s\t%s\t%d\tali_next\t%s"%[tag,g.ali.script_message_id(),g.calendar_text(),g.current_port_id(),g.narrative_text().replace("\n"," ")])
		if page==11 and not "咱们回家" in spoken:return fail("translation")
		await snap(tag)
		if page in [0,4,5,6,8,11,13]:
			if not checkpoint(tag):return false
		pages+=1
		await key(KEY_ENTER)
		await settle(3)
	stage_seen[g.ali.stage]=true
	if not g.has_reached_ending() or not checkpoint("ending"):return false
	note("ENDING "+str(g.ali.stage)+" "+str(stage_seen.keys()))
	return await credits()

func travel(dest:int)->bool:
	if g.current_port_id()==dest:return true
	if g.facility_steps().has(9) and 42 in Game.Outfitter.stock(g.current_port_id(),16):
		if not await gear(5):return false
	if not await navigate(dest):return false
	if g._flagship_hull()<40 and g.facility_steps().has(2):
		if not await enter(2):return false
		if not g.fleet_yard_service("flagship","repair"):return fail("repair")
	return true

func treaty(port:int,share:=75)->bool:
	if not await travel(port):return false
	if not await enter(0):return false
	var state=g.economy.port_state(port)
	var amount=int(state.commerce)*(share-int(state.shares[2]))
	if amount>0:
		var limit=g.economy.investment_limit(port,"commerce",g.balance)
		var quote=g.invest(mini(limit,amount))
		if not quote.get("ok",false):return fail("investment "+str(quote)+" "+str(state).left(170))
	note("ALLY "+str(port)+" "+str(g.economy.port_state(port).shares[2])+" total "+str(g.economy.allied_port_count(2))+" fame "+str(g.economy.trade_fame))
	return true

func _run()->void:
	await finish(await main())
