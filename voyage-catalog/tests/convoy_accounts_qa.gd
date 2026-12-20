extends "res://tests/resident_trade_qa.gd"

const Wars := preload("res://merchant_wars.gd")
const SHIP := "old-hauler"
const INITIAL := 10000
var checks := 0
var errors := 0

func verify(result:bool, detail:String)->void:
	checks+=1
	if result:return
	if errors<6:push_error(detail)
	errors+=1

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var policy:=args[0] if args.size()>0 else "auto"
	var war:bool="--conflict" in args
	var enlist:bool="--join" in args
	var guard:bool="--guard" in args
	var span:=args[1].to_int() if args.size()>1 else 365
	var start:=args[2].to_int() if args.size()>2 else 0
	var wide:bool=policy=="expand" or "--wide" in args
	var g:Game=make_game()
	g.market_rates.rng_state=184197
	if start>0:g._advance_bank_calendar(start)
	var who:String=g.recruit_roster.officers()[0].id
	if war:
		g.diplomacy._change_relation(0,1,9-g.diplomacy.relation(0,1))
		Wars.sync(g,g._bank_elapsed_days,{"0:1":0})
		verify(Wars.fighting(g.merchant_board,0,1),"expected Iberian front")
	var manager=g.trade_convoys
	var issue:String=manager.station(g,SHIP,who,INITIAL,"old-guard" if guard else "",wide,policy)
	if not issue.is_empty():
		push_error(issue)
		quit(2)
		return
	if enlist:
		var front:String=g.merchant_realm.Fronts.key(0,g.merchant_board.state.world.wars["0:1"])
		var response:String=g.merchant_realm.action(g,"war",front)
		verify(not response.is_empty() and g.merchant_realm.hostile(1),"take local commission "+response)
	var conscript:=0
	var stopped_wartime:=0
	var net:=0
	var settled:=0
	var ships:=0
	var cases:=0
	var loot:=0
	var hits:=0
	var sent_boxes:=0
	var war_deliveries:=0
	var sent:=0
	var stopped:=0
	var active_days:=0
	var relief:=0
	var shortage:=0
	var loaded:=0
	var rolled:=0
	var wage:=0
	var first_build:=-1
	var last:=""
	var destinations:={}
	var prior:={}
	var ended:={}
	var wars:=[]
	var intervals:=[]
	var ended_count:=0
	var current:Dictionary={}
	var tag:=[policy,guard,war,wide,span,start,enlist]
	for day in range(1,span+1):
		var entered:bool=g.merchant_realm.hostile(1)
		if entered:conscript+=1
		var prior_f:Dictionary=manager._find(SHIP)
		var before:=str(prior_f.state)
		var elapsed:=int(prior_f.elapsed)
		var covered:=int(prior_f.get("hazard",{}).get("chance",0))
		var cargo:Dictionary=Manager.Office.cargo(prior_f)
		var boxes:=int(cargo.values()[0]) if not cargo.is_empty() else 0
		var goal:=int(prior_f.get("to",0))
		g._advance_bank_calendar(1)
		var f:Dictionary=manager._find(SHIP)
		if f.is_empty():
			push_error("missing vessel")
			quit(3)
			return
		net=f.net
		if f.state=="sailing" and before!="sailing":
			sent+=1
			loaded+=int(not Manager.Office.cargo(f).is_empty())
			if int(f.branch.extra.size())==0:
				for count in Manager.Office.cargo(f).values():
					verify(int(count)<=Manager.freight_limit(f.ship,f.hold),"freight cap exceeded")
		if f.state=="sailing" and before=="sailing" and elapsed==f.elapsed:stopped+=1
		if f.state=="docked" and before=="docked":
			stopped+=1
			if f.event.contains("不足"):shortage+=1
		if entered and before==str(f.state) and elapsed==f.elapsed:stopped_wartime+=1
		if f.state=="docked" and before=="sailing":
			if boxes>0:
				cases+=1
				sent_boxes+=boxes
				if Wars.fighting(g.merchant_board,0,1):war_deliveries+=1
				rolled+=covered
				if str(f.get("last_loss",""))!=last:
					last=str(f.get("last_loss",""))
					var lost:=int(last.get_slice("损失 ",1).get_slice(" /",0))
					loot+=lost
					hits+=1
					verify(lost>0 and lost<=floori(boxes*0.30),"damage cap "+last)
			if f.event.contains("战区补给"):relief+=1
			destinations[str(goal)]=true
			if f.event.contains("船员分成及维护"):wage+=int(f.event.get_slice("船员分成及维护 ",1).get_slice(" ",0))
		if ships!=f.branch.extra.size():
			ships=f.branch.extra.size()
			if first_build<0:first_build=day
		var world=g.merchant_board.state.world
		var today:Dictionary=world.wars
		if Wars.fighting(g.merchant_board,0,1):active_days+=1
		for pair in prior:
			if not today.has(pair):
				ended[pair]=day
				ended_count+=1
		for pair in today:
			if prior.has(pair):continue
			wars.append([pair,day])
			if ended.has(pair):intervals.append([pair,day-int(ended[pair])])
		prior=today.duplicate()
		verify(f.cash>=0 and f.payout>=0,"negative balance "+str(day))
		verify(INITIAL+net==int(f.cash)+int(f.payout)+settled+int(f.cost)+int(f.branch.spent),
			"day %d ledger "%day+str([net,f.cash,f.payout,settled,f.cost,f.branch.spent]))
		if day%90==0 or day==span:
			var gold:=int(g.balance)
			var payout:=int(f.payout)
			if payout>0:
				verify(manager.claim(g,SHIP).is_empty() and g.balance==gold+payout,"quarterly dividend")
				settled+=payout
				verify(not manager.claim(g,SHIP).is_empty() and g.balance==gold+payout,"no duplicate claim")
			var copy:=Game.new()
			if not copy.restore(JSON.parse_string(JSON.stringify(g.to_save()))):
				push_error("restore at "+str(day))
				quit(4)
				return
			verify(JSON.stringify(copy.trade_convoys.snapshot())==JSON.stringify(manager.snapshot()) or
				JSON.parse_string(JSON.stringify(copy.trade_convoys.snapshot()))==JSON.parse_string(JSON.stringify(manager.snapshot())),"branch after restore at "+str(day))
			g=copy
			manager=g.trade_convoys
			current=manager._find(SHIP)
			if day%360==0 or day==span:
				print("RESULT ",JSON.stringify({"scenario":tag,"enlisted":conscript,"stopped_war":stopped_wartime,"day":day,"net":net,"collected":settled,"cash":current.cash,"cost":current.cost,"reserve":current.branch.reserve,
					"reinvest":current.branch.spent,"new_ships":ships,"first_build":first_build,"idle":stopped,"shortage":shortage,"visits":destinations.size(),"trips":current.voyages,
					"legs":sent,"loaded":loaded,"unloaded":cases,"lost_boxes":loot,"hits":hits,"sent_boxes":sent_boxes,"wartime_sales":war_deliveries,"risk_pct_sum":rolled,"relief":relief,"wages":wage,"at_war":active_days,"wars":wars.size(),"peace":ended_count,"next":intervals}))
	print("CONVOY ",tag," checks ",checks," FAILURES: ",errors)
	quit(0 if errors==0 else 1)
