extends SceneTree
const Game=preload("res://joao_opening.gd")
const Jobs=Game.GuildJobs
const Finder=preload("res://sea_pursuit.gd")
var checks:=0
var failures:=0
var snapshots:=0
var voyages:=0
var max_route:=0
func check(ok:bool,reason:String)->bool:
	checks+=1
	if not ok:
		if failures<12:printerr("FAIL ",reason)
		failures+=1
	return ok

func _initialize():run.call_deferred()

func run():
	var cal=Game.new()
	var finder=Finder.new()
	var jobs=Jobs.new()
	var notes={}
	for port in range(130,146):
		var pool={}
		for days in 90:
			var date=cal.calendar_date(days)
			var board=jobs.available_at(port,date,152)
			var seen={}
			check(board.keys()==["letter","letter_2","letter_3"] and board==jobs.available_at(port,date,152),"repeat board")
			for job in board.values():
				check(job.kind=="letter" and job.port!=port and not seen.has(job.port),"repeat destination")
				seen[job.port]=true
				pool[job.port]=true
		check(pool.size()==5,"pool "+str(port))
		for dest in pool:
			var note=Jobs.Mail.note(port,dest)
			check(not note.is_empty() and not notes.has(note),"reason "+str(port))
			notes[note]=true
			var a=Vector2i(Game.Harbors.berth(port))
			var b=Vector2i(Game.Harbors.berth(dest))
			for route in [finder._find_route(a,b),finder._find_route(b,a)]:
				check(route.size()>0 and route.size()<=150,"travel "+str([port,dest,route.size()]))
				max_route=maxi(route.size(),max_route)
			await letter(port,dest)
		await process_frame
	for invalid in [-1,146,999]+range(100,130):
		check(jobs.available_at(invalid,cal.calendar_date(0)).is_empty(),"no board at "+str(invalid))
	var old=0
	for id in 100:
		for day in 28:
			var board=jobs.available_at(id,cal.calendar_date(day))
			check(board.size()==3 and board.values().all(func(row):return row.port>=0 and row.port<100),"native bounds")
			old+=1
	print("REGIONAL_MAIL ",checks," checks ",snapshots," saves ",voyages," paid letters ",max_route," longest path ",old," old boards ",failures," failures")
	quit(1 if failures else 0)

func reload(g:Game,stage:String)->bool:
	var data=JSON.parse_string(JSON.stringify(g.to_save()))
	var other=Game.new()
	snapshots+=1
	var restored=other.restore(data)
	return check(restored and JSON.stringify(other.guild_jobs.job)==JSON.stringify(data.guild_jobs.job) and other.balance==g.balance and other.guild_job_status()==g.guild_job_status(),"reload "+stage)

# Fixture switches town and date to exhaust all 80 pairs independently.
func arrive(g:Game,port:int,day:int)->bool:
	g._active_visit={}
	g._advance_bank_calendar(day-g._bank_elapsed_days)
	g.location=Game.TOWN_IDS.find_key(port)
	g.seville_tick=18
	if not check(g.facility_steps().has(6),"no guild "+str(port)):return false
	var action="door_6" if g.location!="square" else Game.LISBON_SLOTS.find_key(6)
	return check(g.act(action) and g._open_facility_slot()==6,"door "+str(port))

func actions(g:Game)->Array:
	return g.actions().map(func(row):return row.id)

func letter(port:int,dest:int):
	var g=Game.new()
	g.start_ali()
	g.generate_new_treasure_layout(2222)
	g.seville_tick=18
	for slot in [2,1,3,8,2]:
		if not check(g.act("door_"+str(slot)),"opening"):return
		for i in 100:
			if g.ali.scene.is_empty():break
			if not check(g.act(g.ali.actions()[0].id),"opening dialogue"):return
		if g.location.ends_with("_room") and not check(g.act("to_street"),"exit"):return
	if not check(g.act("door_6") and g.company_action("register") and g.act("to_street"),"registration"):return
	var chosen=""
	var issued=0
	for day in 90:
		g._advance_bank_calendar(day-g._bank_elapsed_days)
		var entries=g._guild_listings(port)
		for id in entries:
			if entries[id].port==dest:
				chosen="guild_job_list_"+id
				issued=day
				break
		if chosen!="":break
	var label=str([port,dest])
	if not arrive(g,port,issued) or not check(chosen!="" and chosen in actions(g),label+" listing "+chosen):return
	var details=g.guild_job_details(chosen)
	var title=g._snapshot_port_name(dest)+g.facility_name(6,dest)
	if not check(details.can_start and Jobs.Mail.note(port,dest) in details.text and title in details.text and "700" in details.text,label+" preview"):return
	if not check(g.act(chosen) and not g.guild_jobs.job.is_empty() and title in g.guild_job_status(),label+" accept"):return
	for bad in [port,100,122,129,146,null,94.5,"90",-1]:
		var data=g.guild_jobs.save_state().duplicate(true)
		data.job.destination=bad
		check(not Jobs.new().restore(data),label+" invalid "+str(bad))
	if not reload(g,label+" active"):return
	var broken=g.to_save().duplicate(true)
	broken.merchant_board={}
	check(not Game.new().restore(broken),label+" closed board")
	if not arrive(g,dest,issued+4):return
	if not check("guild_job_deliver" in actions(g) and g.act("guild_job_deliver") and g.guild_jobs.job.phase==Jobs.CLAIM,label+" deliver"):return
	if not check(g.facility_name(6,port) in g.guild_job_status(),label+" issuer") or not reload(g,label+" claim"):return
	if not arrive(g,port,issued+8):return
	var gold=g.balance
	var fame=g.economy.trade_fame
	if not check("guild_job_claim" in actions(g) and g.act("guild_job_claim") and g.guild_jobs.job.is_empty(),label+" claim"):return
	check(g.balance==gold+700 and g.economy.trade_fame==fame+50 and not g.act("guild_job_claim"),label+" payment")
	if not reload(g,label+" paid"):return
	voyages+=1
