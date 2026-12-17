extends "res://tests/merchant_raids_qa.gd"
const W=preload("res://merchant_wars.gd")

func relation(g,a,c,n):
	g.diplomacy._change_relation(a,c,n-g.diplomacy.relation(a,c))

func tick(g):
	g._advance_bank_calendar(g.merchant_board._next_month(g,g._bank_elapsed_days)-g._bank_elapsed_days)

func borders():
	var g=voyage()
	var b=g.merchant_board
	relation(g,0,1,10)
	W.sync(g,g._bank_elapsed_days)
	assert(b.state.world.wars.is_empty())
	relation(g,0,1,9)
	W.sync(g,g._bank_elapsed_days,{"0:1":0})
	var w=b.state.world.wars["0:1"]
	assert(w.zone==0 and W.fighting(b,1,0) and not g.merchant_realm.hostile(1))
	assert(W.ports(b,0).size()==5 and 0 not in W.ports(b,0) and 1 not in W.ports(b,0))
	assert(not g.economy.wartime_transfer(0,1) and not g.economy.wartime_transfer(1,0))
	var initial=g.economy.save_state()
	var previous={}
	for p in range(146):previous[p]=g.economy.port_state(p)
	var saved=resume(g)
	tick(g)
	tick(saved)
	assert(g.diplomacy.relation(1,0)==13 and g.diplomacy.relation(0,1)==13)
	assert(saved.economy.save_state()==g.economy.save_state())
	var changed:=0
	for p in range(146):
		var after=g.economy.port_state(p)
		if after==previous[p]:continue
		changed+=1
		assert(p in W.ports(b,0) and after.owner!=previous[p].owner)
		assert(after.shares[after.owner]>=75 and after.industry==previous[p].industry and after.commerce==previous[p].commerce)
		assert(after.commerce_pending==0 and after.industry_pending==0)
		print("PORT_CHANGE ",p," ",previous[p].owner," -> ",after.owner," shares ",after.shares)
	assert(changed==1 and g.economy.trade_fame==initial.trade_fame)
	assert(not g.realm_port_blocked(1))
	relation(g,0,1,49)
	W.sync(g,g._bank_elapsed_days)
	assert(W.fighting(b,1,0))
	assert(Raids.policy(g,1,false).trade==0)
	g.inventory.append(Game.Outfitter.item(29).name)
	assert(Raids.policy(g,1,false).writ=="war")
	var before=g.economy.save_state()
	tick(g)
	assert(g.diplomacy.relation(0,1)==50 and not W.fighting(b,0,1))
	assert(g.economy.save_state()==before and Raids.policy(g,1,false).writ=="neutral")
	assert(not W.fighting(resume(g).merchant_board,0,1))
	print("BORDERS_10_9_49_50_OK")

func control():
	var g=voyage()
	var b=g.merchant_board
	relation(g,0,1,8)
	W.sync(g,g._bank_elapsed_days,{"0:1":0})
	for id in W.ports(b,0):
		if id!=58:g.economy.wartime_transfer(id,0)
	W.sync(g,g._bank_elapsed_days)
	assert(W.fighting(b,0,1))
	g.economy.wartime_transfer(58,0)
	W.sync(g,g._bank_elapsed_days)
	assert(not W.fighting(b,0,1) and g.diplomacy.relation(0,1)==50)
	assert(g.economy.port_state(1).owner==1 and g.economy.port_state(0).owner==0)
	var entry=b.state.world.issues[0].fronts["0:1"]
	assert(entry.title.contains("停战") and entry.text.contains("全区"))
	assert(b.state.world.issues[0].fronts.size()==1)
	assert(resume(g).economy.port_state(58).owner==0)
	print("UNIFICATION_OK ",entry)

func diplomatic_pressure():
	var g=voyage()
	var b=g.merchant_board
	var notes:=[]
	var rows:=[{"zone":0,"a":"pt_1","b":"es_1","gap":0,"total":4},{"zone":7,"a":"pt_2","b":"es_1","gap":1,"total":5}]
	relation(g,0,1,29)
	b.World.Wars.friction(b,g,rows,notes)
	assert(g.diplomacy.relation(0,1)==21)
	b.state.world.rivalry={"zone":7,"members":["pt_2","es_1"],"flags":["pt","es"]}
	W.friction(b,g,rows,notes)
	assert(W.fighting(b,0,1) and b.state.world.wars["0:1"].zone==7)
	W.friction(b,g,rows,notes)
	assert(g.diplomacy.relation(0,1)==9)
	var forged=encode(g)
	forged.merchant_board.world.wars["0:1"].a=1
	assert(not Game.new().restore(forged))
	var legacy=encode(g)
	legacy.merchant_board.world.erase("wars")
	legacy.merchant_board.world.war={"zone":7,"members":["pt_2","es_1"],"flags":["pt","es"]}
	for issue in legacy.merchant_board.world.issues:issue.erase("fronts")
	assert(Game.new().restore(legacy))
	print("FRICTION_29_21_9_OK")

func natural():
	var g=voyage()
	var original=resume(g)
	var open:={}
	var starts:=0
	var treaties:=0
	var conquests:=0
	var changes:=0
	for step in 60:
		var owners:={}
		for port in g.merchant_board.region_of:owners[port]=g.realm_port_nation(port)
		tick(g)
		for port in owners:
			if g.realm_port_nation(port)!=owners[port]:
				assert(port not in Game.Court.CAPITALS)
				changes+=1
		var b=g.merchant_board
		var w=b.state.world
		for id in w.wars:
			if not open.has(id):
				starts+=1
				open[id]=w.wars[id].zone
		for id in open.keys():
			if not w.wars.has(id):open.erase(id)
		for article in w.issues[0].fronts.values():
			if article.text.contains("全区"):conquests+=1
			if article.text.contains("和谈达成"):treaties+=1
		for issue in w.issues:
			for line in issue.news:
				assert(not line.contains("日　") and not line.contains(" 单") and not line.contains("交货 "))
		g=resume(g)
	original._advance_bank_calendar(g._bank_elapsed_days-original._bank_elapsed_days)
	assert(g.diplomacy.save_state()==original.diplomacy.save_state())
	assert(g.economy.save_state()==original.economy.save_state())
	var left=encode(g).merchant_board.world
	var right=encode(original).merchant_board.world
	for i in left.issues.size():
		for field in left.issues[i]:
			var x=left.issues[i][field]
			var y=right.issues[i][field]
			if x!=y:print("MISMATCH ",i,field," ",x," / ",y)
	assert(left==right)
	print("NATURAL_MONTHS 60 wars ",starts," transfers ",changes," diplomatic ",treaties," territorial ",conquests)
	assert(starts>0 and changes>0 and treaties+conquests>0)

func run():
	borders()
	control()
	diplomatic_pressure()
	natural()
	assert(View._gazette_sentence("13日　北非商战结束，金穗完成 3 单，海鸥完成 2 单。")=="北非商战结束。")
	print("NATION_WAR_OK")
	quit()
