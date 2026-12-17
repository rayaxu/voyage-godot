extends "res://tests/collector_route_base.gd"
const Pietro=Game.Pietro

func read_scene(want:="")->bool:
	var story=g.pietro
	if want!="" and story.scene!=want:return fail("wanted "+want+" got "+story.scene)
	for i in 160:
		stage_seen[story.stage]=true
		if story.scene.is_empty():return true
		if story.page==0:
			note("EVENT "+story.scene+" #"+str(story.stage)+" fame "+str(g.adventure_fame))
			script_points[story.scene]=true
		var tag=story.scene+"_%02d"%story.page
		var cmd="haggle" if story.scene=="price" else story.actions()[0].id
		motion_log.store_line("%s\t%s\t%s\t%d\t%s\t%s"%[tag,story.script_message_id(),g.calendar_text(),g.current_port_id(),cmd,g.narrative_text().replace("\n"," ")])
		motion_log.flush()
		if not g.act(cmd):return fail("advance "+tag)
		pages+=1
	return fail("scene stalled")

func enter(slot:int)->bool:
	if not await read_scene():return false
	if not await super.enter(slot):return false
	return await read_scene()

func visit(slot:int,want:String)->bool:
	if g.pietro.scene==want:
		if not await read_scene(want):return false
	else:
		if g._open_facility_slot()==slot:
			if not g.act("back") and not g.act("to_street"):return fail("leave")
		if not await super.enter(slot):return false
		if not await read_scene(want):return false
	return checkpoint(want)

func main()->bool:
	if not await begin("pietro"):return false
	if not await walk_intro():return false
	note("INTRO "+g.pietro.scene)
	if not checkpoint("opening"):return false
	for event in [[3,"debt"],[8,"debt_bank"],[10,"debt_church"],[4,"debt_inn"],[1,"camilo"]]:
		if not await visit(event[0],event[1]):return false
	return await sponsor()

func sponsor()->bool:
	if not await navigate(0):return false
	if not await visit(7,"sponsor") or not await visit(3,"first_departure"):return false
	if not await enter(1) or not g.hire_sailors(5):return fail("crew")
	for port in [1,26,11,13]:
		if not await commerce(port,17):return false
		if not await navigate(port) or not await commerce(-1,0):return false
	if not checkpoint("venice"):return false
	return await cash()

func cash()->bool:
	if not await debt(9000):return false
	return await outfit()

func outfit()->bool:
	if not await enter(2) or not g.fleet_yard_service("flagship","figure",7):return fail("figure")
	if not await along([11,3,26,57]):return false
	if not await visit(1,"sale"):return false
	note("MAP "+str(g.treasure_chart_site(Pietro.MEDAL_MAP)))
	return await medal()

func travel(port:int)->bool:
	if g.current_port_id()==port:return true
	if g._flagship_hull()<60 and g.facility_steps().has(2):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("repair in transit")
	if g.facility_steps().has(9) and 42 in Game.Outfitter.stock(g.current_port_id(),16):
		if not await gear(8):return false
	return await navigate(port)

func along(ports:Array)->bool:
	for p in ports:
		if not await travel(p):return false
	return true

# Native chart placement varies per game. Choose the nearer staging port
# on an itinerary we can actually sail and retrace it with regular supplies.
const ATLANTIC_LEGS:={
	56:[56],45:[56,45],42:[56,42],54:[56,54],48:[56,48],
	50:[56,48,50],44:[56,48,44],55:[56,48,55]
}
func chart_leg(chart:String,standard:Array)->Array:
	var target:=Vector2i(g.treasure_chart_site(chart))
	var origin:=Vector2i(Game.Harbors.berth(standard.back()))
	var best:int=finder.distance(origin,target)
	var plan:=standard
	for port in ATLANTIC_LEGS:
		var span:int=finder.distance(Vector2i(Game.Harbors.berth(port)),target)
		if span<best and span<=125:
			best=span
			plan=ATLANTIC_LEGS[port].duplicate()
	note("CHART_LEG "+chart+" "+str([target,plan,best]))
	return plan

func backtrack(plan:Array,base:int)->bool:
	var ports:=plan.slice(0,-1)
	ports.reverse()
	ports.append(base)
	return await along(ports)

func medal()->bool:
	var plan:=chart_leg(Pietro.MEDAL_MAP,[63,59,61,102,70,68,85,92,82,83,90])
	if not await along(plan):return false
	if not checkpoint("pasai" if plan.back()==90 else "medal_port"):return false
	return await relic(plan)

func relic(plan:Array)->bool:
	if not await dig(Pietro.MEDAL_MAP,Pietro.MEDAL,plan.back()):return false
	if not await visit(3,"medal"):return false
	note("FAME "+str(g.adventure_fame))
	return await lisbon(plan)

func lisbon(plan:Array)->bool:
	if not await backtrack(plan,57) or not await travel(0):return false
	if not await visit(7,"commission") or not await visit(3,"staff_departure"):return false
	return await rumor()

func rumor()->bool:
	if not await along([57,63,59,61,102,70,68,72]):return false
	if not await visit(1,"rumor"):return false
	note("TELLER "+str(g.pietro.fortune_port))
	return await fortune()

func fortune()->bool:
	if not await along([68,70,102,61,59,63,57,26,5,18,g.pietro.fortune_port]):return false
	if not await visit(11,"fortune"):return false
	note("GUARDIAN "+str(g.pietro.guardian_port))
	return await guardian()

func guardian()->bool:
	if not await along([5,26,57,63,59,61,102,70,68,72,g.pietro.guardian_port]):return false
	if not await visit(1,"guardian"):return false
	note("MAP "+str(g.treasure_chart_site(Pietro.STAFF_MAP)))
	return await staff()

func staff()->bool:
	if not await along([80,68,70,102,61]):return false
	var plan:=chart_leg(Pietro.STAFF_MAP,[61])
	if plan.back()!=61:
		plan=[59,63,57]+plan
		if not await along(plan):return false
	if not await dig(Pietro.STAFF_MAP,Pietro.STAFF,plan.back()):return false
	if not checkpoint("relic"):return false
	if plan.back()!=61 and not await backtrack(plan,61):return false
	if not await along([102,70,68,72,74]):return false
	if not await visit(1,"delivery") or Pietro.STAFF in g.inventory:return fail("not delivered")
	return await fama()

func fama()->bool:
	if not await along([72,68,70,102,61,59,63,57,26,3,11,13]):return false
	if not checkpoint("venice2"):return false
	if not await debt(40000):return false
	return await message()

func message()->bool:
	if not await visit(3,"ali"):return false
	if not await along([11,3,26,57,63,59,61,102,70,68,85,92,82,83,90,86,95,94,99]):return false
	if not await visit(3,"first_japan"):return false
	if not await travel(98) or not await visit(3,"ernst"):return false
	note("RESCUE "+str(g.pietro.rescue_port))
	return await atlantic()

func atlantic()->bool:
	if not await along([99,94,95,86,90,83,82,92,85,68,70,102,61,59,63,57]):return false
	if not checkpoint("rescuebound"):return false
	return await rescue()

func rescue()->bool:
	# Guatemala is on the Pacific coast. A nearby Caribbean berth can be
	# an entire continent away by sea. This captain cannot rent the Urano ship.
	var target:int=g.pietro.rescue_port
	var plan:=[56,48,target]
	if target==51:plan=[56,52,53,128,125,126,124,51]
	elif target==52:plan=[56,52]
	elif target==53:plan=[56,52,53]
	elif target==56:plan=[56]
	elif target==48:plan=[56,48]
	note("RESCUE_ROUTE "+str(plan))
	if not await along(plan):return false
	if not await visit(3,"rescue"):return false
	if not await backtrack(plan,57) or not await travel(0):return false
	if not await visit(7,"ending"):return false
	note("ENDING "+str(stage_seen.keys())+" "+str(g.adventure_fame))
	return await credits()

func dig(chart:String,item:String,port:int)->bool:
	if chart not in g.inventory:return fail("missing "+chart)
	var site=g.treasure_chart_site(chart)
	if not await departure(port):return false
	var origin=Vector2i(host.sea._ship.floor())
	var candidates=[]
	const Shore=preload("res://shore_exploration.gd")
	for dy in range(-2,3):
		for dx in range(-2,3):
			var ship=site+Vector2i(dx,dy)
			if not g.shore_landing_allowed(ship,site):continue
			for heading in Shore.DIRECTIONS.values():
				if g.shore_target(ship,heading)==site:
					candidates.append([ship,heading])
					break
	candidates.sort_custom(func(a,b):return finder.distance(origin,a[0])<finder.distance(origin,b[0]))
	for pair in candidates:
		if pair[0]!=origin and finder._find_route(origin,pair[0]).is_empty():continue
		note("SEARCH "+chart+" "+str(site)+" from "+str(pair))
		if not await steer_to(-1,Vector2(pair[0])):return false
		host._open_shore()
		await settle(3)
		var shore=host.sea.get_node_or_null("ShoreCamp")
		if not shore or shore.ship!=pair[0]:return fail("shore position")
		shore.show_map(chart)
		await settle(3)
		var picture=shore.find_child("TreasureChartPicture",true,false)
		if not is_instance_valid(picture) or not picture.texture or picture.get_meta("site")!=site:return fail("chart marker")
		await snap("chart"+str(g.pietro.stage))
		shore._back_from_map()
		shore.land(g.shore_target(shore.ship,pair[1]))
		if g.camp_cell!=site:return fail("camp")
		shore.search()
		await settle(3)
		if chart in g.inventory or item not in g.inventory:return fail("no treasure")
		note("RECOVERED "+item+" "+str(g.camp_cell))
		await snap("find"+str(g.pietro.stage))
		shore.depart()
		await settle(2)
		return await steer_to(port,Game.Harbors.berth(port))
	return fail("no water nearby "+str(site))

func _run()->void:
	await finish(await main())
