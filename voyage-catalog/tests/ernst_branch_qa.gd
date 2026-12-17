extends "res://tests/ernst_continuous_qa.gd"
## E18. Buy and staff a ship with ordinary earnings, then leave it trading
## in Iberia. Never fill in the ledger, the apprenticeship or the travel log.
const Reader=preload("res://tests/letter_reader.gd")
var worker:=""
var keel:=""
var branch_option:=int("--fees" in OS.get_cmdline_user_args())

func departure(dest:int)->bool:
	if not g.merchant_board.active():
		if not await enter(6) or not g.company_action("register"):return fail("register")
		if not checkpoint("company"):return false
	return await super.departure(dest)

func look_for_captain()->bool:
	if not worker.is_empty():return true
	for door in [1,4]:
		if not await enter(door):return false
		var candidates:Array=g.officer_offers()
		candidates.sort_custom(func(x,y):return x.rank<y.rank)
		note("HANDS "+str([g.voyage_experience.navigation,g.voyage_experience.combat,candidates.map(func(x):return [x.name,x.rank,x.loyalty])]))
		for row in candidates:
			if row.rank>=g.voyage_experience.navigation+g.voyage_experience.combat:continue
			for round in 8:
				if g.hire_officer(row.id):
					worker=row.id
					note("JOIN "+str([worker,row.name,row.wage]))
					return checkpoint("captain")
				if g.last_recruit_feedback.outcome!="affection" or not g.treat_officer(row.id):break
	return true

func set_up()->bool:
	for port in [33,29,27,0]:
		if g.current_port_id()!=port and not await voyage_to(port):return false
		if not await look_for_captain():return false
	if worker.is_empty():return fail("no skipper")
	var mate=g.crew_officer("flagship","vice")
	if not await enter(2):return false
	var ships:Array=g.actions().filter(func(a):return a.id.begins_with("fleet_yard_build_"))
	note("YARD "+str(ships.map(func(a):return [a.id,a.label])))
	var choice:=""
	for model in ["nao","caravela_latina","brigantine"]:
		var offer:="fleet_yard_build_"+str(model)
		if not offer in action_keys():continue
		if g.act(offer):
			choice=offer
			break
	if choice.is_empty():return fail("order failed")
	if not g.act("fleet_yard_wait") or not g.act("fleet_yard_collect"):return fail("collection")
	if g.fleet_prizes.size()!=1:return fail("unexpected fleet")
	keel=g.fleet_prizes[0].id
	note("COLLECT "+str([keel,g.fleet_prizes[0].name]))
	if not await enter(1) or not g.hire_sailors(mini(18,g.hire_limit(1)),1):return fail("crew")
	if not await enter(6):return false
	return await take_office(mate)

func named(name:String)->bool:
	var button=host._port_popup.find_child(name,true,false)
	if not is_instance_valid(button) or not await pad_choose(button):
		note("FOCUS "+str([name,root.gui_get_focus_owner(),button]))
		await snap("stuck_"+name)
		return fail("select "+name)
	await settle(6)
	return true

func take_office(mate:String)->bool:
	var old=g.balance
	var assigned=g.crew_officer(keel,"captain")
	note("OFFICERS "+str([assigned,mate,worker]))
	host._open_trade_convoys()
	await settle(8)
	var panel=host._port_popup.find_child("TradeConvoyLedger",true,false)
	if not panel._dispatch.disabled or panel._officer.text != "待任命" or "接替" not in panel._quote.text:return fail("wrong vacancy")
	panel._capital.value=6000
	panel._route.select(1)
	await snap("vacancy")
	if not await named("ConvoyAppointments"):return false
	await press_button(JOY_BUTTON_B)
	await settle(6)
	if not is_instance_valid(host._port_popup) or host._port_popup.name!="TradeConvoyPanel" or g.crew_officer(keel,"captain")!=assigned or g.balance!=old:
		return fail("cancel appointment")
	panel=host._port_popup.find_child("TradeConvoyLedger",true,false)
	if panel._capital.value!=6000 or panel._route.selected!=1:return fail("cancelled draft")
	panel._route.select(0)
	if not await named("ConvoyAppointments"):return false
	if not await named("Officer_"+worker) or not await named("AppointCaptain"):return false
	if host._port_popup.find_child("CaptainVessel",true,false).get_selected_metadata()!=keel:return fail("wrong ship")
	await snap("succession")
	if not await named("ConfirmCaptain"):return false
	if g.crew_officer(keel,"captain")!=worker:return fail("commission")
	if assigned==mate and not mate.is_empty():
		if not await named("Officer_"+mate) or not await named("Appoint_vice"):return false
		if g.crew_officer("flagship","vice")!=mate:return fail("mate")
	if not await named("CloseOfficerRoster"):return false
	panel=host._port_popup.find_child("TradeConvoyLedger",true,false)
	if not is_instance_valid(panel) or panel._dispatch.disabled or panel._ship.get_selected_metadata()!=keel or panel._officer.get_selected_metadata()!=worker:return fail("office not refreshed")
	if panel._capital.value!=6000 or panel._route.selected!=0:return fail("lost draft")
	await settle(7)
	await snap("confirm_branch")
	if not await pad_choose(panel._dispatch):return fail("appoint station")
	await settle(8)
	if g.balance!=old-6000 or not g.fleet_prizes.is_empty() or g.trade_convoys.snapshot().is_empty():return fail("station debit")
	var dispatched:Dictionary=g.trade_convoys.snapshot()[0].ship
	if dispatched.get("gun_kind")!="":return fail("unarmed vessel did not retain yard configuration")
	var roundtrip:=Game.new()
	if not roundtrip.restore(JSON.parse_string(JSON.stringify(g.to_save()))):return fail("station save")
	if JSON.stringify(dispatched)!=JSON.stringify(roundtrip.trade_convoys.snapshot()[0].ship):return fail("station vessel changed on reload")
	note("STATION "+str([keel,worker,g.trade_convoys.snapshot()[0].ship.staff]))
	panel=host._port_popup.find_child("TradeConvoyLedger",true,false)
	var banner:String=panel.get_child(1).text
	if "母港 · 里斯本" not in banner or "⇄" in banner or "纳奥帆船 · 纳奥帆船" in banner:return fail("branch label "+banner)
	await snap("stationed")
	await press_button(JOY_BUTTON_B)
	await settle(7)
	if is_instance_valid(host._port_popup):return fail("leave station")
	return checkpoint("station")

func letter(key:String,option:int)->bool:
	if g._open_facility_slot()>=0:
		if not g.act("back") and not g.act("to_street"):return fail("return to street")
		host._render()
		await settle(5)
	if not await Reader.open_mail(self,key,"里斯本"):return false
	var button=host._port_popup.find_child("Mail_"+key+"_"+str(option),true,false)
	if not is_instance_valid(button) or button.disabled:return fail("letter "+key)
	await snap("prompt_"+key)
	if not await pad_choose(button):return fail("focus "+key)
	await settle(5)
	var book:Dictionary=g.merchant_board.state.world.voyage
	if book.archive.is_empty() or book.archive.front().id!="E18":return fail("archive "+key)
	note("REPLY "+key+" "+book.archive.front().text)
	await snap("answer_"+key)
	if not await Reader.back_to_street(self):return false
	return checkpoint(key)

func activity()->bool:
	var book:Dictionary=g.merchant_board.state.world.voyage
	for trip in 36:
		var fleet:Dictionary=g.trade_convoys.snapshot().front()
		note("PORT "+str([fleet.ship.name,fleet.voyages,fleet.cash,fleet.state,fleet.event,book.sailing_days,book.pending]))
		if book.pending.get("id","")=="E18":break
		if g._flagship_hull()<55:
			if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("hull")
		if not await navigate(26) or not await navigate(0):return false
	if book.pending.get("id","")!="E18":return fail("no apprenticeship")
	var before:int=g.balance
	if not await letter("E18_first",branch_option):return false
	if before-g.balance!=(140 if branch_option==0 else 0):return fail("training payment")
	var messages=book.letters.filter(func(r):return r.id=="E18")
	if messages.size()!=1:return fail("missing due date")
	for night in 30:
		if g._bank_elapsed_days>=int(messages[0].due):break
		if not await inn():return false
	var team=g.trade_convoys.snapshot().front()
	if not await letter("E18_reply",0):return false
	var after=g.trade_convoys.snapshot().front()
	if after.officer!=worker or after.ship.id!=keel or team.voyages<4:return fail("wrong branch")
	if branch_option==0:
		if not book.has("apprentice") or after.morale!=mini(100,team.morale+14):return fail("morale or referral")
	elif after.cash!=team.cash+240:return fail("missing refund")
	return checkpoint("branch")

func madeira()->bool:
	if not await set_up() or not await activity():return false
	if "--outpost" in options:return true
	if "--apprentice" in options:
		if not await introduction():return false
		for port in [26,11,13]:
			if not await navigate(port):return false
		if not checkpoint("debtvenice") or not await debt(40000):return false
		return await fit()
	for port in [27,29,33]:
		if not await voyage_to(port):return false
	return await super.madeira()

# Continue E18 through the public three-stop survey, not a grant of plans.
func company_button(prefix:String,shot:String)->bool:
	var keys:Array=[]
	for b in host._port_popup.find_children("*","Button",true,false):
		keys.append(b.text)
		if b.text.begins_with(prefix) and b.is_visible_in_tree() and not b.disabled:
			for moves in 42:
				if root.gui_get_focus_owner()==b:
					await settle(6)
					await snap(shot)
					var parent=b.get_parent()
					while parent!=null and parent!=host:
						if parent is ScrollContainer:
							note("CLIP "+str([shot,parent.get_global_rect(),b.get_global_rect()]))
							if not parent.get_global_rect().grow(1).encloses(b.get_global_rect()):return fail("clipped "+shot)
							if shot=="interview":
								var old=g.balance
								var count=g.officer_capacity_count()
								var y=parent.scroll_vertical
								parent.scroll_vertical=0 if y>0 else int(parent.get_v_scroll_bar().max_value)
								await settle(4)
								if parent.get_global_rect().intersects(b.get_global_rect()):return fail("expected hidden hire")
								await press_button(JOY_BUTTON_A)
								await settle(4)
								if g.balance!=old or g.officer_capacity_count()!=count or not is_instance_valid(b):return fail("invisible hire")
								if root.gui_get_focus_owner()!=b or not parent.get_global_rect().grow(1).encloses(b.get_global_rect()):return fail("reveal hire")
								await snap("revealed")
						parent=parent.get_parent()
					await press_button(JOY_BUTTON_A)
					await settle(6)
					return true
				await press_button(JOY_BUTTON_RIGHT_SHOULDER)
			break
	note("BUTTONS "+str(keys))
	await snap("stuck_"+shot)
	return fail("no focus "+prefix)

func contract_step(step:int)->bool:
	var b=g.merchant_board
	var firm="pt_1"
	var plan=b.firms[firm].ship
	var trail=b.Commissions.RUNS[firm]
	if step>=0 and g.current_port_id()!=trail[step][0]:return fail("contract port")
	if not await enter(6):return false
	host._open_company()
	await settle(7)
	if not await company_button("图纸","plans_"+str(step)):return false
	var prefix="承接联测海图" if step<0 else "办理 · "+b.Commissions.text(trail[step])
	if not await company_button(prefix,"request_"+str(step)):return false
	var receipt=host._port_popup.find_child("CompanyReceipt",true,false)
	if not is_instance_valid(receipt) or receipt.text.is_empty():return fail("no contract receipt")
	note("CONTRACT "+str([step,receipt.text,b.state.expeditions,b.state.licenses]))
	if step<2:
		if b.state.expeditions.get(firm,-1)!=step+1 or b.state.licenses.has(plan):return fail("survey stage")
	elif not b.state.licenses.has(plan) or b.state.expeditions.has(firm):return fail("no plans")
	await snap("receipt_"+str(step))
	await press_button(JOY_BUTTON_B)
	await settle(6)
	if is_instance_valid(host._port_popup):return fail("leave contract")
	return checkpoint("survey_"+str(step))

func interview()->bool:
	var b=g.merchant_board
	var who:String=b.state.world.voyage.get("apprentice","")
	if not b.people.has(who) or not b.state.invitations.has(who):return fail("no apprentice "+who)
	var person=b.people[who]
	note("INTRODUCTION "+b.Voyage.Rare.introduction(b))
	for i in 65:
		if b.hireable(who,0):break
		if not await inn():return false
	if not await enter(1):return false
	var old=g.balance
	var crew=g.officer_capacity_count()
	host._open_company()
	await settle(7)
	var message=host._port_popup.find_child("ShipyardIntroduction",true,false)
	if not is_instance_valid(message) or person.name not in message.text:return fail("no hiring instructions")
	var sheet=host._port_popup.find_child("JournalScroll",true,false)
	await snap("introduction")
	await press_button(JOY_BUTTON_DPAD_RIGHT)
	await settle(4)
	if sheet.scroll_vertical<=0:return fail("page down")
	await press_button(JOY_BUTTON_DPAD_LEFT)
	await settle(4)
	if sheet.scroll_vertical!=0:return fail("page up")
	if not await company_button("聘请"+person.name,"interview"):return false
	if not b.state.hires.has(who) or b.state.invitations.has(who) or not b.Voyage.Rare.introduction(b).is_empty():return fail("hire flags")
	if g.balance!=old-2*person.wage or g.officer_capacity_count()!=crew+1:return fail("double pay")
	var receipt=host._port_popup.find_child("CompanyReceipt",true,false)
	if not is_instance_valid(receipt) or person.name not in receipt.text or host._port_popup.find_child("ShipyardIntroduction",true,false)!=null:return fail("stale introduction")
	note("APPRENTICE "+str([who,person.name,receipt.text,g.officer_capacity_count()]))
	await snap("apprentice")
	await press_button(JOY_BUTTON_B)
	await settle(7)
	return checkpoint("apprentice")

func introduction()->bool:
	if not await contract_step(-1) or not await navigate(57):return false
	if not await visit(3,"atlas_reputation") or g.ernst.stage!=Ernst.ATLAS_REPUTATION:return fail("no reputation")
	if not checkpoint("atlas") or not await contract_step(0):return false
	for pair in [[58,1],[0,2]]:
		if not await navigate(pair[0]) or not await contract_step(pair[1]):return false
	return await interview()
