extends SceneTree
# Gate tests, separate from controller replays. Exercise both sides of
# the JP grant and reminder branches and serialization between pages.
const Game:=preload("res://joao_opening.gd")
var bad:=0
var checks:=0
func check(value:bool, label:String)->void:
	checks+=1
	if not value:
		push_error(label)
		bad+=1

func _initialize()->void:
	var opening:=Game.new()
	var seen:Array=[]
	opening.facility_seed_source=func(slot:int,tick:int)->int:
		seen.append([slot,tick])
		return 3636794956
	opening.start_catalina()
	check(seen==[[2,16]] and opening._visit_is_current(),"Catalina automatic yard draw")
	check(opening._active_visit.entry_cost==3 and opening.seville_tick==16,"yard time deferred")
	var resumed:=Game.new()
	check(resumed.restore(JSON.parse_string(JSON.stringify(opening.to_save()))),"save during automatic yard visit")
	if resumed._visit_is_current():
		resumed._return_from_facility()
		check(resumed.seville_tick==19 and resumed.location=="seville","pay for yard once")
		resumed._finish_facility_visit()
		check(resumed.seville_tick==19,"no second charge")
	else:check(false,"active yard visit lost")
	var g:=Game.new()
	var a:=g.ali
	a.stage=Game.Ali.SUBSCRIPTIONS
	a.funding=1
	g.balance=1000
	a.enter(2,3,g)
	for n in [79,80,82,83,84,85,86,87,88]:
		check(a.scene=="office" and a._message_span()[0]==n and not a.text().is_empty(),"first office "+str(n))
		if n==88:
			var old:Dictionary=a.save_state()
			old.page=9
			check(a.restore(old) and a.page==8,"legacy confirmation")
		a.advance("ali_next",g)
	check(a.scene=="" and g.balance==2000 and a.funding==3,"one receipt")
	for visit in 2:
		a.enter(2,3,g)
		for n in [75,76,77,78]:
			check(a.scene=="office_advice" and a._message_span()[0]==n and not a.text().is_empty(),"advice "+str(n))
			check(a.restore(JSON.parse_string(JSON.stringify(a.save_state()))),"restore advice")
			a.advance("ali_next",g)
		check(a.scene=="" and a.stage==Game.Ali.SUBSCRIPTIONS and g.balance==2000 and a.funding==3,"no duplicate receipt")
	a.funding=7
	g._sailors=0
	for stage in [Game.Ali.SUBSCRIPTIONS,Game.Ali.FIRST_SAIL]:
		a.stage=stage
		a.enter(2,3,g)
		for n in [137,138,139]:
			check(a.scene=="office_crew" and a._message_span()[0]==n and not a.text().is_empty(),"crew "+str(n))
			check(a.restore(a.save_state()),"crew save")
			a.advance("ali_next",g)
		check(a.scene=="" and a.stage==stage and g.balance==2000,"crew advice only")
	for visit in range(2):
		a.enter(2,1,g)
		for n in [135,136]:
			check(a.scene=="tavern_advice" and a._message_span()[0]==n and not a.text().is_empty(),"tavern advice "+str(n))
			var mid:=a.save_state()
			check(a.restore(mid),"restore advice in tavern")
			mid.slot=3
			check(not a.restore(mid),"reject advice outside tavern")
			a.advance("ali_next",g)
		check(a.scene=="" and a.stage==Game.Ali.FIRST_SAIL and a.funding==7 and g.balance==2000,"no second tavern advance")
	g._sailors=14
	a.enter(2,3,g)
	check(a.scene=="office_crew" and a._message_span()[0]==137,"advice even with fourteen hired sailors")
	for n in 3:a.advance("ali_next",g)
	check(a.scene=="" and g.sailors==14,"advice preserves assigned crew")
	a.departure()
	check(a.stage==Game.Ali.REPAY and a.scene.is_empty(),"no extra scene before helm")
	g.balance=2570
	a.enter(2,3,g)
	for n in [204,205,207,208]:
		check(a._message_span()[0]==n and a.restore(a.save_state()),"return to pier "+str(n))
		a.advance("ali_next",g)
	check(a.debts==0 and g.balance==2570 and a.scene.is_empty(),"creditor waits")
	var p:=g.pietro
	p.stage=Game.Pietro.SPONSOR
	p.enter(8,3,g)
	check(p.scene=="sponsor_reminder" and "公爵夫人" in p.text(),"Genoa pier 0084")
	check(p.restore(p.save_state()),"pending reminder")
	p.advance("pietro_next")
	check(p.scene=="" and p.stage==Game.Pietro.SPONSOR and p.restore(p.save_state()),"reminder does not award contract")
	p.enter(8,3,g)
	check(p.scene=="","reminder consumed")
	p.enter(0,7,g)
	check(p.scene=="sponsor","Lisbon audience")
	var legacy:=p.save_state()
	legacy.erase("sponsor_reminded")
	check(p.restore(legacy),"old saves")
	print("Opening stops ",checks," failures ",bad)
	quit(int(bad!=0))
