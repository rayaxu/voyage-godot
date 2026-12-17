extends "res://tests/merchant_war_qa.gd"
const NATIONS=[0,1,2,3,4,5,7,8]
const CAPTAINS=["lisbon0","lisbon11","lisbon22","lisbon33","lisbon44","lisbon55","ming","urano"]

func ledger(g):
	var taxes:=[]
	for n in NATIONS:
		taxes.append(g.economy.regional_revenues(n).reduce(func(sum,x):return sum+x,0))
	return taxes

func game_start(index:int):
	var id=CAPTAINS[index]
	var g=Game.new()
	# Synthetic calendar test. Vary registration date independently of voyage or fame.
	if index>=6:
		g._advance_bank_calendar(index*11)
		g.start_east(id)
	else:
		for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
			assert(g.act(action),action)
		g._advance_bank_calendar(index*11)
		g.regional_mode=1
		g.economy.open_overseas()
		g.market_rates.open_overseas()
		g.discoveries.overseas_enabled=true
		g.merchant_board.bind_market(g.economy,g.market_rates)
		g.merchant_board.start(g._bank_elapsed_days)
		W.sync(g,g._bank_elapsed_days)
	return g

func history(index:int,months:int):
	var g=game_start(index)
	var first=ledger(g)
	var totals=first.duplicate()
	totals.fill(0)
	var opened=0
	var ended=0
	var new_pairs:={}
	var changes=0
	var longest:=0
	var max_wars:=0
	var seasons:=0
	var chairs:=0
	var last_season=0
	var no_income=0
	var collapsed=0
	var wars={}
	var begin=g._bank_elapsed_days
	var capitals={}
	for p in Game.Court.CAPITALS:capitals[p]=g.realm_port_nation(p)
	for month in months:
		var b=g.merchant_board
		var owners:={}
		for p in b.region_of:owners[p]=g.realm_port_nation(p)
		tick(g)
		for p in capitals:assert(capitals[p]==g.realm_port_nation(p))
		var world=b.state.world
		for port in owners:
			var after=g.realm_port_nation(port)
			if after==owners[port]:continue
			changes+=1
			assert(port not in Game.Court.CAPITALS)
		for id in wars:
			if not world.wars.has(id):
				ended+=1
				longest=maxi(longest,g._bank_elapsed_days-int(wars[id].since))
		for id in world.wars:
			var w=world.wars[id]
			if not wars.has(id):
				opened+=1
				new_pairs[id]=int(new_pairs.get(id,0))+1
			assert(g.diplomacy.relation(w.a,w.c)<50)
		max_wars=maxi(max_wars,world.wars.size())
		wars=world.wars.duplicate(true)
		var season=floori(float(b.state.day)/90)
		if season!=last_season:
			seasons+=1
			last_season=season
			assert(b.state.chairs.size()==14 and b.state.last.size()==14)
			for k in b.state.chairs:
				if b.state.chairs[k]!="":chairs+=1
		var revenue=ledger(g)
		for j in NATIONS.size():totals[j]+=revenue[j]
		if revenue[6]==0 or revenue[7]==0:no_income+=1
		for issue in world.issues:
			for line in issue.news:assert(not line.contains("日　") and not line.contains(" 单") and not line.contains("交货 "))
		if month%12==11:
			var record=encode(g)
			var restored=Game.new()
			if not restored.restore(record):
				print("RESTORE FAILED ",CAPTAINS[index]," month ",month+1)
				assert(false,"annual save")
			assert(ledger(restored)==revenue)
			g=restored
			if world.coalition.size()>0:collapsed+=1
	var details={"id":CAPTAINS[index],"start":begin,"months":months,"wars":opened,"peace":ended,
		"max_active":max_wars,"longest":longest,"moves":changes,"initial":first,
		"sum":totals,"dry":no_income,"seasons":seasons,"chairs":chairs,"coalition":collapsed,"pairs":new_pairs}
	print("DIPLO ",JSON.stringify(details))
	return details


func no_third_party():
	var g=voyage()
	var b=g.merchant_board
	var w={"zone":3,"a":0,"c":4,"since":0}
	for p in W.ports(b,3):
		g.economy.wartime_transfer(p,2)
	var prev=g.economy.save_state()
	assert(W._target(b,0,4,3)!=3)
	for day in range(1,33):
		W._contest(b,g,day,w)
		assert(g.economy.save_state()==prev)
	print("THIRD_PARTY_OK")

func season_rules():
	var b=voyage().merchant_board
	var names=b.entrants(0)
	assert(names.size()>=2)
	var a=names[0]
	var c=names[1]
	b.state.scores["0"]={"self":35,a:33,c:32}
	assert(b.ranking(0).chair=="")
	b.state.scores["0"]={"self":36,a:33,c:31}
	assert(b.ranking(0).chair=="self")
	b._review(0)
	assert(b.state.last["0"].self==36 and b.state.scores["0"].is_empty() and b.state.chairs["0"]=="self")
	assert(b.ranking(0).total==0 and b.ranking(0).chair=="")
	for i in 2:
		b.state.scores["0"]={"self":20,a:20,c:10}
		b._review(0)
		assert(b.state.chairs["0"]==("self" if i==0 else ""))
	b.state.scores["0"]={"self":29,a:26,c:25,"new":20}
	assert(b.ranking(0).chair=="")
	b.state.scores["0"]={"self":30,a:26,c:24,"new":20}
	assert(b.ranking(0).chair=="self")
	print("CHAIRS_OK 29/30, 2/3, tie and grace")

func audit_fiscal():
	var g=game_start(6)
	assert(ledger(g)==[1952,788,1340,352,782,868,1167,287])
	# A tax-paying American holding is credited by its own port. Southeast
	# Asia opens the route to India, and losing it disconnects that income.
	for n in [7,8]:
		var h=game_start(n-1)
		var local=ledger(h)[n-1]
		assert(h.economy.wartime_transfer(81,n))
		assert(h.economy.regional_revenues(n)[5]==0)
		for p in [84,86,87,88,89,90,91]:
			h.economy.wartime_transfer(p,n)
		assert(h.economy.regional_revenues(n)[6]>0 and h.economy.regional_revenues(n)[5]==0)
		assert(h.economy.wartime_transfer(85,n) and h.economy.regional_revenues(n)[5]>0)
		var expected=ledger(h)[n-1]
		h.court.rank=9
		h.diplomacy.adjust_merchant_standing(n,50)
		tick(h)
		var due=mini(100,floori(float(expected)*9/3000))*1000
		assert(due>0 and h.diplomacy.royal_gold(n)==due)
		assert(resume(h).diplomacy.royal_gold(n)==due)
		for p in [84,86,87,88,89,90,91]:
			h.economy.wartime_transfer(p,1)
		assert(h.economy.regional_revenues(n)[5]==0 and ledger(h)[n-1]==local)
		print("AID_OK ",n," home ",local," connected ",expected," grant ",due)

func run():
	no_third_party()
	season_rules()
	audit_fiscal()
	for i in CAPTAINS.size():
		var sample=history(i,120)
		assert(sample.dry==0 and sample.seasons==40 and sample.peace>0 and sample.wars>=sample.peace and sample.longest<=410)
	print("CALENDAR_8_FINISHED")
	quit()
