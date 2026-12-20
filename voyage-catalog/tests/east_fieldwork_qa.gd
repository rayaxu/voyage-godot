extends "res://tests/east_atlas_qa.gd"
## Model and old-save checks. No claim of sailing between these fixtures.

func _run()->void:
	for id:String in ["ming","urano","joao","otto","ali","ernst","pietro","catalina"]:
		var old:=Game.East.new()
		assert(old.restore(id,{}))
		assert(not old.save_state().has("field") and not old.save_state().has("armada"))
		for key:String in ["armada","london_due","pursuits","field"]:
			var bad:=old.save_state()
			bad[key]=1 if key=="pursuits" else ({"route":0} if key=="field" else true)
			assert(not Game.East.new().restore(id,bad))
	for step in [8,9,10,11,12]:
		var g:=setup_leg("ming",step)
		g.location="port_29"
		assert(g.east.ready(g)==(step==9))
		if g.east.ready(g):
			var funds:=g.balance
			assert(g.east.scene_data(g).armada and not g.east.finish(g,1))
			assert(g.east.finish(g,0) and not g.east.finish(g,0))
			g=checkpoint(g)
			assert(g.east.armada and not g.east.ready(g) and g.east.step==10)
			assert(g.balance==funds and g.east.current(g).port==86)
			var invalid:=g.east.save_state()
			invalid.armada=false
			assert(not Game.East.new().restore("ming",invalid))
	var game:=setup_leg("ming",12)
	game.location="port_136_room"
	game.seville_slot=5
	var script:=str(game.east.scene_data(game).lines)
	assert("《请修海防疏》" in script and "西洋船图" in script)
	var receipts:Array=game.east.scene_data(game).results
	assert("巡海" in receipts[0] and "归商" in receipts[1])
	assert(game.east.scene_data(game).results==receipts)
	assert(game.east.finish(game,1))
	game=checkpoint(game)
	assert(game.east.current(game).port==94 and game.east.first_choice==1)
	assert("东湾旧井" in str(game.east.scene_data(game).lines) and game.east.scene_data(game).printed)
	var letter:=setup_leg("ming",10)
	var prologue:Dictionary=letter.east.approach(letter)
	assert(prologue.room=="sunda_shipyard" and prologue.lines[16][3]=="sea")
	assert("程仪" in prologue.lines[1][2] and "带回去" in prologue.lines[5][2])
	assert("打灯" in prologue.lines[16][2] and letter.east.encounter(letter)=="ming_rescue")
	var waters=preload("res://east_waters.gd").new()
	waters.setup(prologue,"sea")
	waters.direct("追")
	for t in [.10,.50,.80,1.30,1.70,2.00]:assert(waters.lamp_lit(t))
	for t in [.60,1.05,1.80,2.19,2.50]:assert(not waters.lamp_lit(t))
	waters.direct("迎")
	waters.direct("追")
	assert(not waters.lamp_lit(.1))
	waters.setup(letter.east.scene_data(letter),"sea")
	assert(not waters.lantern_run)
	for pick in 2:
		var ending:=setup_leg("ming",12)
		ending.location="port_136_room"
		ending.seville_slot=5
		assert(ending.east.finish(ending,pick))
		ending=checkpoint(ending)
		var c:Dictionary=ending.east.scene_data(ending)
		assert(c.lines.size()==12 and c.lines==ending.east.scene_data(ending).lines)
		assert(("这封我收了" in str(c.lines))==(pick==0))
		assert(("大管家" in str(c.lines))==(pick==1))
		assert("东湾旧井" in c.lines[9][2])
	var sibling:=setup_leg("urano",12)
	var point:=Game.Harbors.berth(50)
	assert(sibling.east.field.next_page(sibling,point)=="")
	sibling.east.first_choice=0
	assert(sibling.east.field.next_page(sibling,point)=="drift")
	assert(sibling.east.field.next_page(sibling,Game.Harbors.berth(122))=="")
	var investor:=setup_leg("ming",5)
	investor.location="port_86_room"
	investor.seville_slot=0
	assert(not investor.invest(0).get("ok",false) and not investor.east.malacca_invested)
	var cash:int=investor.balance
	assert(investor.invest(100).ok and investor.balance==cash-100)
	assert(investor.invest(100).ok)
	investor=checkpoint(investor)
	assert(investor.east.malacca_invested and "泊位" in investor.east.scene_data(investor).lines[6][2])
	investor.east.step=10
	investor.east.choices="0".repeat(10)
	investor.east.armada=true
	var rescue:=Conflict.new()
	rescue.setup(investor,"ming_rescue")
	assert(rescue._plan().transports[1][2]==Conflict.SCENES.ming_rescue.transports[1][2]+15)
	rescue.free()
	var trader:=setup_leg("ming",5)
	var f=trader.east.field
	var start:=trader.economy.trade_fame
	f.transaction(trader,94,13,true,9)
	f.transaction(trader,94,13,false,9)
	assert(f.delivered==0 and f.origin==-1)
	f.transaction(trader,94,12,true,15)
	f.transaction(trader,95,13,false,8)
	f.transaction(trader,95,12,false,5)
	trader=checkpoint(trader)
	f=trader.east.field
	assert(f.delivered==5 and f.boxes==7)
	assert(trader._snapshot_port_name(94) in f.journal(trader) and "5/12" in f.journal(trader))
	assert(not f.transaction(trader,95,12,false,10).is_empty())
	assert(f.delivered==12 and trader.economy.trade_fame==start+100)
	f.transaction(trader,95,12,false,10)
	assert(trader.economy.trade_fame==start+100)
	for key in ["route","origin","boxes","article","delivered","destination"]:
		var broken:=trader.east.save_state()
		broken.field[key]=99999
		assert(not Game.East.new().restore("ming",broken))
	assert(not Game.East.new().restore("urano",trader.east.save_state()))
	for line in [[6,Vector2(950,421),"wake",1],[7,Vector2(725,585),"bounty",2],[9,Vector2(121,512),"witness",4]]:
		var stage:int=line[0]
		var kind:String=line[2]
		var game2:=setup_leg("urano",stage)
		var book=game2.east
		assert(book.Pursuit.patrol(stage,0,line[1])==kind)
		assert(book.Pursuit.patrol(stage,0,Vector2(1080,340)).is_empty())
		assert(not book.settle_pursuit(game2,kind))
		game2.location="sea"
		assert(book.settle_pursuit(game2,kind))
		assert(not book.settle_pursuit(game2,kind))
		assert(book.Pursuit.patrol(stage,book.pursuits,line[1]).is_empty())
		assert(book.pursuits==line[3] and not book.Pursuit.valid(book.pursuits,"urano",stage-1))
		var restored:=Game.East.new()
		assert(restored.restore("urano",book.save_state()) and restored.pursuits==line[3])
	print("FIELDWORK_OK London, legacy, receipts, warrants, invalid saves")
	quit()
