extends SceneTree
const Game = preload("res://joao_opening.gd")
const Service = preload("res://uw2_core/fleet_service.gd")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var copy := full_roster()
	assert(copy.officer_capacity_count()==100)
	print("ROSTER_100_OK")
	quit()


static func full_roster() -> Game:
	var g := Game.new()
	g.start_east("ming",true)
	g.east.finish(g,0)
	assert(g.act("door_2") and g.east.finish(g,0) and g.act("to_street"))
	g.balance=100000
	var b=g.merchant_board
	if not b.active():
		assert(g.act("door_6") and g.company_action("register") and g.act("to_street"))
	assert(g.act("door_1"))
	var zone:=b.region(g.current_port_id())
	# Bring each company back before testing recruitment. The cashbox and
	# any goods in transit must still balance when the save is reloaded.
	for slot in b.state.fleets.keys():
		var fleet:Dictionary=b.state.fleets[slot]
		if fleet.has("trade"):
			b.Exchange.return_home(b,fleet)
			fleet.ready=b.state.day
			b.Stations.reposition(b,b.state,slot,fleet.source,fleet.source)
	var available: Array=[]
	var others: Array=[]
	for id in b.people:
		if b.away(id)!=0:continue
		if b.people[id].company in b.entrants(zone):
			available.append(id)
			b.state.invitations[id]=true
		else:others.append(id)
	print("Pool ",g.officer_capacity_count()," ",available.size()," ",others.size()," ",g.recruit_roster._catalog.size())
	assert(available.size()>=3)
	var tavern := ""
	for id in g.recruit_roster._catalog:
		var officer:=g.recruit_roster._details(id)
		if tavern.is_empty() and officer.facility==1:
			tavern=id
			continue
		if g.officer_capacity_count()==30:
			assert(g.company_action("hire",available.pop_front()))
			assert(g.officer_capacity_count()==31)
			print("31st registered")
		g.recruit_roster.hire(officer)
	for id in others+available.slice(2):
		if g.officer_capacity_count()==99:break
		b.state.invitations.erase(id)
		b.state.hires[id]=true
	print("At ",g.officer_capacity_count())
	assert(g.officer_capacity_count()==99 and Service.OFFICER_LIMIT==100)
	var last:String=available[0]
	var spare:String=available[1]
	assert(g.company_action("hire",last))
	assert(g.officer_capacity_count()==100)
	var cash:=g.balance
	assert(not g.company_action("hire",spare))
	assert(not b.state.hires.has(spare) and g.balance==cash)
	g.recruit_roster.population.current_ports[tavern]=g.current_port_id()
	assert(not g.hire_officer(tavern) and g.last_recruit_feedback.outcome=="full")
	assert(not g.recruit_roster.is_hired(tavern) and g.balance==cash)
	g.recruit_roster.population.current_ports.erase(tavern)
	assert(g.assign_crew_officer("flagship","vice",last))
	var snapshot:=g.officer_roster_snapshot()
	print("100th ",last," rows ",snapshot.members.size()," cost ",g.monthly_wages())
	assert(snapshot.count==100 and snapshot.limit==100 and snapshot.members.size()==101)
	var slots = preload("res://opening_slots.gd").new()
	slots.directory = "user://roster_100_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	assert(slots.write("staff",g.to_save(),{}))
	var saved: Array = slots.candidates("staff")
	assert(saved.size()==1)
	var copy:=Game.new()
	assert(copy.restore(saved[0].game))
	assert(copy.officer_capacity_count()==100 and copy.crew_officer("flagship","vice")==last)
	assert(copy.monthly_wages()==g.monthly_wages() and copy.officer_roster_snapshot().members.size()==101)
	return copy
