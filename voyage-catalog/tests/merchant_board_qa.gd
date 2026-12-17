extends SceneTree
const Game = preload("res://joao_opening.gd")
const View = preload("res://opening_view.gd")
func _initialize():
	run.call_deferred()

func visit(game,p:int,slot:int):
	game._active_visit={}
	game.seville_tick=18
	game.seville_slot=slot if p else -1
	game.location=str(Game.TOWN_IDS.find_key(p))+"_room" if p else {6:"guild",1:"inn",0:"market"}[slot]
	assert(game.current_port_id()==p and game._open_facility_slot()==slot,"port "+str(p))

func run():
	var game=Game.new()
	game.location="square"
	game.seville_tick=18
	game._forced_entry_cost_ticks=1
	game._commissioned=true
	game._ship=true
	game._enrico=true
	game._tavern_gift=true
	game._visited_mother=true
	game._sailors=20
	game._water_tenths=100
	game._food_tenths=100
	game.balance=150000
	assert(game.act("guild"))
	var legacy=game.to_save()
	legacy.erase("merchant_board")
	assert(Game.new().restore(legacy))
	assert(game.company_action("register"))
	var b=game.merchant_board
	print("firm/people/port ",b.firms.size(),"/",b.people.size(),"/",b.region_of.size())
	assert(b.people.size()==68 and b.firms.size()==20 and b.region_of.size()==116)
	var offer=b.offers(game)[0]
	visit(game,0,0)
	assert(game.trade(offer.good,true,2))
	visit(game,0,6)
	offer=b.offers(game)[0]
	assert(game.company_action("solo",offer.id))
	assert(b.state.jobs[0].bought==0)
	assert(not game.company_action("solo",offer.id))
	visit(game,0,0)
	assert(game.trade(offer.good,true,offer.qty))
	assert(b.state.jobs[0].bought==offer.qty)
	var temp=Game.new()
	var saved=JSON.parse_string(JSON.stringify(game.to_save()))
	assert(temp.restore(saved),"contract reload")
	assert(temp.merchant_board.state.jobs.size()==1)
	visit(temp,offer.to,0)
	assert(temp.trade(offer.good,false,offer.qty))
	assert(temp.merchant_board.state.jobs.is_empty())
	saved.merchant_board.jobs[0].sold=100
	assert(not temp.restore(saved))
	visit(game,offer.to,0)
	assert(game.trade(offer.good,false,3))
	assert(b.state.jobs[0].sold==3)
	var cash=game.balance
	var due=game.sell_all_cargo_preview().total_gold
	assert(game._sell_all_cargo())
	assert(b.state.jobs.is_empty() and game.balance==cash+due+b.reward(offer,""))
	assert(b.ranking(0).scores.self==1)
	print("BULK_OK ",game.last_action_notice)
	for i in range(1,7):
		game._advance_bank_calendar(12)
		visit(game,0,6)
		var list=b.offers(game)
		assert(not list.is_empty())
		var j=list[0]
		assert(game.company_action("solo" if i==1 else "partner",j.id))
		visit(game,0,0)
		assert(game.trade(j.good,true,j.qty),"buy")
		visit(game,j.to,0)
		var quote=game.trade_quote(j.good,false,j.qty,Game.ALL_SHIPS)
		assert(game.trade(j.good,false,j.qty),"sell")
		assert(game.balance==quote.cash_after+b.reward(j,""))
	visit(game,0,6)
	assert(game.company_action("commission","pt_1"))
	for stop in [57,58,0]:
		visit(game,stop,6)
		assert(game.company_action("handover","pt_1"))
	assert("variant_pt_1" in game._local_plans(0,770))
	assert("variant_pt_1" not in game._local_plans(0,649))
	print("LICENSE_OK ",b.state.licenses," ",b.state.invitations)
	visit(game,0,1)
	var id="guild_pt_1_1"
	var wage=game.monthly_wages()
	assert(game.company_action("hire",id))
	assert(not game.company_action("hire",id))
	assert(game.monthly_wages()==wage+120)
	assert(game.assign_crew_officer("flagship","navigator",id))
	var person=game.officer_roster_snapshot().members.back()
	assert(person.id==id and person.portrait_slot==0)
	assert(Game.OfficerPortraits.for_officer(person) is AtlasTexture)
	assert(temp.restore(JSON.parse_string(JSON.stringify(game.to_save()))),"hire reload")
	assert(temp.crew_officer("flagship","navigator")==id)
	print("HIRE_OK ",person.name)
	game._advance_bank_calendar(18)
	assert(b.state.last["0"].self==2)
	print("SEASON_OK ",b.state.chairs)
	visit(game,0,6)
	var j=b.offers(game)[0]
	assert(game.company_action("solo",j.id))
	assert(game.company_action("cancel",j.id))
	assert(b.offers(game).is_empty())
	game._advance_bank_calendar(12)
	game._fleet_class="variant_pt_2"
	j=b.offers(game)[0]
	assert(game.company_action("partner",j.id))
	var other=b.offers(game)[0]
	assert(other.good!=j.good and other.to==j.to)
	assert(game.company_action("solo",other.id))
	assert(b.offers(game).is_empty())
	assert(b.reward(j,"variant_nl_2")>b.reward(j,""))
	assert(b.reward(j,"variant_es_1")>b.reward(j,""))
	visit(game,0,0)
	assert(game.trade(j.good,true,j.qty))
	assert(game.trade(other.good,true,other.qty))
	visit(game,j.to,0)
	due=game.sell_all_cargo_preview().total_gold
	cash=game.balance
	assert(game._sell_all_cargo())
	assert(game.balance==cash+due+b.reward(j,"")+b.reward(other,"") and b.state.jobs.is_empty())
	print("DOUBLE_OK")
	game._advance_bank_calendar(12)
	visit(game,0,6)
	j=b.offers(game)[0]
	assert(game.company_action("solo",j.id))
	game._advance_bank_calendar(j.deadline-b.state.day)
	assert(b.state.jobs.size()==1)
	game._advance_bank_calendar(1)
	assert(b.state.jobs.is_empty())
	print("EXPIRY_OK")
	var clock=Game.MerchantBoard.new()
	clock.start(0)
	clock.advance(47)
	var copy=Game.MerchantBoard.new()
	assert(copy.restore(JSON.parse_string(JSON.stringify(clock.state)),47))
	for day in range(48,361):copy.advance(day)
	clock.advance(360)
	var left=JSON.parse_string(JSON.stringify(clock.state))
	var right=JSON.parse_string(JSON.stringify(copy.state))
	for k in left:assert(left[k]==right[k],k)
	var active_firms=0
	var trips=0
	for fleet in clock.state.fleets.values():
		if fleet.trips>0:active_firms+=1
		trips+=fleet.trips
	print("NPC_OK ",active_firms," companies ",trips," journeys")
	assert(active_firms==20)
	var check=Game.new()
	check._ship=true
	check._commissioned=true
	check.merchant_board.start(0)
	check.market_rates.open_overseas()
	check.economy.open_overseas()
	check.discoveries.japan_unlocked=true
	check.discoveries.changan_locked=false
	var ports=0
	var applicable={}
	var candidates=0
	for p in range(100)+range(130,146):
		visit(check,p,0)
		var proposals=check.merchant_board.offers(check)
		if not proposals.is_empty():ports+=1
		for prop in proposals:
			assert(prop.to!=p and prop.to<146)
			assert(check.market_price(prop.good,true)>0,"town "+str(p))
			applicable[prop.firm]=true
			candidates+=1
	print("MARKETS_OK ",ports," towns ",applicable.size()," firms ",candidates," proposals")
	assert(applicable.size()==20)
	var view=View.new()
	root.add_child(view)
	view.game=game
	assert(game.company_action("partner",b.offers(game)[0].id))
	view._open_voyage_log()
	assert(view.find_child("VoyageMerchantJob",true,false)!=null)
	view._close_port_popup()
	view._show_facility()
	assert(view.find_child("MerchantBoardTile",true,false)!=null)
	for tab in ["orders","standings","news","people","plans"]:
		view._open_company(tab)
		assert(view._port_popup.name=="CompanyPanel")
	view._close_port_popup()
	visit(game,0,1)
	view._show_facility()
	assert(view.find_child("MerchantNewsTile",true,false)!=null)
	view._open_company()
	view._close_port_popup()
	game.location="square"
	var street=View.PortUIScene.instantiate()
	root.add_child(street)
	var data=View.PortUIBridge.live_state(game)
	assert(not data.company_news.is_empty())
	street.bind_live_state(data)
	street.nearby_building={}
	street.nearby_npc=street.npcs[0]
	street._trigger_context_action(false)
	assert(street._speech_text.text in data.company_news)
	street._trigger_context_action(false)
	assert(street._speech_text.text==street.nearby_npc.dialog)
	print("CHAT_OK ",data.company_news[0])
	street.queue_free()
	view.queue_free()
	await process_frame
	print("PANELS_OK")
	quit()
