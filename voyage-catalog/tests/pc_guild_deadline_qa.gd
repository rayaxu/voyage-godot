extends SceneTree
## Date-edge fixtures. Choose a town and day to isolate the contract; actual
## requests, lodging, delivery, return, payment & JSON validation run unmodified.
const Game := preload("res://joao_opening.gd")
const Jobs := preload("res://guild_jobs.gd")
var checks := 0
var errors := 0

func test(result: bool, label: String) -> bool:
	checks += 1
	if not result:
		errors += 1
		if errors <= 12:push_error(label)
	return result

func _initialize() -> void:
	var cal:=Game.new()
	var spans := {}
	var edge_dates := [0,30,31,57,58,59,304,364,365,1095,1824,36524]
	# Four ordinary years from the opening. The MD calendar has its
	# own century rule, tested below without advancing the whole economy.
	for d in range(0, 1461):
		cal._bank_elapsed_days = d
		var due := cal._guild_deadline()
		var mark := cal._guild_clock(d)+30
		test(cal._guild_clock(due)<=mark and cal._guild_clock(due+1)>mark,"last legal day "+str(d))
		spans[due-d]=1+spans.get(due-d,0)
	print("GUILD CLOCK natural spans ",spans)
	# Independently count from 1500-01-01 to March 1 in the MD calendar.
	# A 31st and the next 1st share a guild tick.
	for row in [[1600,1,false],[1700,1,true],[1800,2,true],[1900,3,true],[2000,4,false]]:
		var yr:int=row[0]
		var feb28:int=(yr-1500)*365+int(row[1])+58-(22*365+1+136)
		var first_march:=feb28+(2 if row[2] else 1)
		test(cal.calendar_date(feb28)==Vector3i(yr,2,28),"February "+str(yr))
		test(cal.calendar_date(first_march)==Vector3i(yr,3,1),"March "+str(yr))
		if row[2]:test(cal.calendar_date(feb28+1)==Vector3i(yr,2,29),"extra day "+str(yr))
		for d in range(feb28-31,first_march+3):
			cal._bank_elapsed_days=d
			var due:=cal._guild_deadline()
			var mark:=cal._guild_clock(d)+30
			test(cal._guild_clock(due)<=mark and cal._guild_clock(due+1)>mark,"century deadline "+str(d))
	for day in edge_dates:
		var fresh := Game.new()
		for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back"]:
			if not test(fresh.act(action),action): return quit(2)
		if not test(fresh.act("pier") and fresh.act("sail") and fresh.act("confirm_sail") and fresh.dock_foreign("port_29"),"depart for guild"):continue
		fresh._advance_bank_calendar(day)
		var origin:=29
		for p in [29,13,18,11,12,2,3,42,43,85,86]:
			if fresh._guild_listings(p).has("letter") and Game.TOWN_IDS.find_key(p)!=null:
				origin=p
				break
		if not room(fresh,origin,6):continue
		if not test(fresh.act("guild_job_list_letter"),"accept "+str(origin)+" day "+str(day)):continue
		var dest := int(fresh.guild_jobs.job.destination)
		var due := int(fresh.guild_jobs.job.deadline)
		if not test(Game.TOWN_IDS.find_key(dest)!=null,"town "+str(dest)):continue
		test(int(fresh.guild_jobs.job.day)==day and due>day,"contract start")
		var terms := fresh._guild_terms(fresh.guild_jobs.job)
		var prize := int(terms.reward)
		if not test(fresh.act("back"),"exit guild"):continue
		fresh._advance_bank_calendar(due-fresh._bank_elapsed_days)
		var on_date := saved(fresh,"due")
		if on_date==null:continue
		test(on_date._guild_days_left(on_date.guild_jobs.job)>=0 and not on_date.guild_job_status().contains("逾期"),"still deliverable")
		var early := settle(on_date,dest,prize,false)
		var morning := saved(fresh,"night")
		if morning==null or not room(morning,dest,4):continue
		if not test(morning.act("inn_stay",8),"rest on deadline"):continue
		morning=saved(morning,"after lodging")
		if morning==null:continue
		test(morning._bank_elapsed_days==due+1 and morning.seville_tick==16,"08:00 next day")
		test(morning._guild_days_left(morning.guild_jobs.job)<0 and morning.guild_job_status().contains("逾期"),"late status")
		var old := saved(morning,"expiry")
		if old==null or not room(old,origin,6):continue
		var money := old.balance
		test(old.act("guild_job_expired") and old.guild_jobs.job.is_empty() and old.balance==money,"close as overdue")
		test(not old.act("guild_job_claim") and old.balance==money,"expiry not payable")
		var late := settle(morning,dest,prize,true)
		print("LETTER ",[day,origin,dest,fresh.calendar_date(day),due,fresh.calendar_date(due),early,late])
	print("GUILD DEADLINE ",checks," checks FAILURES: ",errors)
	quit(1 if errors>0 else 0)

func saved(g:Game,where:String) -> Game:
	var prev:=g.to_save()
	var copy:=Game.new()
	if not test(copy.restore(JSON.parse_string(JSON.stringify(prev))),"reload "+where+" "+str([g.location,g._bank_elapsed_days,g.guild_jobs.job])):return null
	test(copy.balance==g.balance and copy.seville_tick==g.seville_tick and copy._bank_elapsed_days==g._bank_elapsed_days and copy.guild_job_status()==g.guild_job_status(),"stable save "+where)
	return copy

func room(g:Game,port:int,slot:int)->bool:
	var town=Game.TOWN_IDS.find_key(port)
	if not test(town!=null,"missing town "+str(port)):return false
	g.location=town
	g.seville_slot=-1
	g._active_visit={}
	g.seville_tick=18
	if not test(g.act("door_"+str(slot)), "entry "+str([port,slot,g.location,g.last_receipt])):return false
	return test(g._open_facility_slot()==slot,"open room "+str([port,slot,g.location,g.last_receipt]))

func settle(g:Game,port:int,reward:int,late:bool)->int:
	var origin:=int(g.guild_jobs.job.board)
	if not room(g,port,6):return -1
	if not test(g.act("guild_job_deliver"),"deliver "+str([port,g.location,g.guild_jobs.job])):return -1
	test(g.guild_jobs.job.phase==Jobs.CLAIM and g.guild_jobs.job.late==late,"fixed at delivery")
	test(not g.act("guild_job_deliver"),"cannot deliver twice")
	if not test(g.act("back"),"exit destination"):return -1
	g._advance_bank_calendar(4)
	var ready:=saved(g,"claim")
	if ready==null or not room(ready,origin,6):return -1
	var cash:=ready.balance
	var fame:=ready.economy.trade_fame
	if not test(ready.act("guild_job_claim"),"collect"):return -1
	var gain:=ready.balance-cash
	test(gain==(floori(reward/2.0) if late else reward) and ready.guild_jobs.job.is_empty(),"reward "+str(gain))
	test(ready.economy.trade_fame==fame+(0 if late else 50),"trade fame "+str(ready.economy.trade_fame))
	var settled:=saved(ready,"paid")
	if settled==null:return -1
	test(not settled.act("guild_job_claim") and settled.balance==cash+gain,"no double payment")
	return gain
