extends "res://tests/collector_route_base.gd"
const Ernst=Game.Ernst

func read_scene(want:="")->bool:
	var story=g.ernst
	if want!="" and story.scene!=want:return fail("wanted "+want+" got "+story.scene)
	for i in 120:
		stage_seen[story.stage]=true
		if story.scene.is_empty():return true
		if story.page==0:
			note("EVENT "+story.scene+" #"+str(story.stage)+" fame "+str(g.adventure_fame))
			script_points[story.scene]=true
		var tag=story.scene+"_%02d"%story.page
		motion_log.store_line("%s\t%s\t%s\t%d\t%s"%[tag,story.script_message_id(),g.calendar_text(),g.current_port_id(),story.text().replace("\n"," ")])
		if not g.act("ernst_next"):return fail("advance "+tag)
		pages+=1
	return fail("scene stalled")

func enter(slot:int)->bool:
	if not await read_scene():return false
	if not await super.enter(slot):return false
	return await read_scene()

func visit(slot:int,want:="")->bool:
	if g._open_facility_slot()==slot:
		if not g.act("back") and not g.act("to_street"):return fail("leave")
	if not await super.enter(slot):return false
	if not await read_scene(want):return false
	return true

# Replace casualties with paid tavern hires. Never set the crew count or
# dismiss an interception. A supply-only pier has no recruiting counter.
func departure(dest:int)->bool:
	if g.sailors<18 and g.notes.battle_count>0 and g.location!="regional_pier" and g.facility_steps().has(1) and not Game.Harbors.exterior_only(g.current_port_id(),1):
		if not await enter(1):return false
		var amount:=mini(24-int(g.sailors),g.hire_limit())
		if amount>0:
			var fee:int=amount*g.hire_price()
			var balance:int=g.balance
			if not g.hire_sailors(amount) or g.balance!=balance-fee:return fail("replace casualties")
			note("RECRUIT "+str(amount)+" paid "+str(fee))
	return await super.departure(dest)

func report(want:="report")->bool:
	if not await visit(7,want):return false
	var cells=g.chart.pending
	var gold=g.balance
	var before=g.adventure_fame
	if cells>0:
		if not g.act("submit_map"):return fail("submit")
		if g.chart.pending!=0 or g.balance!=gold+80*cells or g.adventure_fame!=before+5*cells:return fail("chart payment")
	note("CHART "+str(cells)+" fame "+str(g.adventure_fame))
	return true

func main()->bool:
	if not await begin("ernst"):return false
	if not await walk_intro():return false
	if not checkpoint("opening"):return false
	if not await read_scene("contract"):return false
	for event in [[7,"departure_reminder"],[3,"first_pier"]]:
		if not await visit(event[0],event[1]):return false
	if not checkpoint("signed"):return false
	if not await enter(1) or not g.hire_sailors(4):return fail("hire")
	for port in [41,33]:
		if not await navigate(port):return false
	if not await report():return false
	if not checkpoint("bergen"):return false
	return await venice()

func venice()->bool:
	for port in [29,27,26,11,13]:
		if not await commerce(port,18):return false
		if not await navigate(port) or not await commerce(-1,0):return false
	if not checkpoint("venice"):return false
	if not await debt(5000):return false
	return await homeport()

func homeport()->bool:
	for port in [11,26,27,29,33]:
		if not await navigate(port):return false
	if not await report():return false
	if not await visit(3,"paula") or "保拉" not in g.crew_names:return fail("no paula")
	if not await report("report_with_paula") or not checkpoint("paula"):return false
	return await madeira()

func madeira()->bool:
	for port in [29,27,26,57]:
		if not await navigate(port):return false
	if not await visit(3,"atlas_reputation") or g.ernst.stage!=Ernst.ATLAS_REPUTATION:return fail("no reputation")
	if not checkpoint("atlas"):return false
	for port in [26,11,13]:
		if not await navigate(port):return false
	if not checkpoint("debtvenice"):return false
	if not await debt(40000):return false
	return await fit()

func advance_pier(stage:int)->bool:
	for check in 60:
		if g.ernst.stage==stage:
			return checkpoint("stage"+str(stage))
		if not await visit(3):return false
	return fail("no stage "+str(stage))

func fit()->bool:
	if not await enter(2):return false
	if not g.fleet_yard_service("flagship","figure",7):return fail("figure "+g.last_receipt)
	return await academy()

func academy()->bool:
	for port in [11,26,57]:
		if not await navigate(port):return false
	for stage in [Ernst.ROYAL_ACADEMY,Ernst.ZIPANG_READY,Ernst.SEEK_ZIPANG]:
		if not await advance_pier(stage):return false
	return await eastward()

func voyage_to(port:int)->bool:
	if g._flagship_hull()<60 and g.facility_steps().has(2):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("repair in transit")
	if g.facility_steps().has(9) and 42 in Game.Outfitter.stock(g.current_port_id(),16):
		if not await gear(5):return false
	return await navigate(port)

func eastward()->bool:
	for port in [63,59,61,102,70,68,85,92,82]:
		if not await voyage_to(port):return false
	if not await visit(3,"zipang_unknown") or not checkpoint("india"):return false
	return await chinasea()

func chinasea()->bool:
	for port in [83,90,86,95]:
		if not await voyage_to(port):return false
	if not await advance_pier(Ernst.VISIT_ZIPANG):return false
	if not g.discoveries.japan_unlocked or not g.discoveries.changan_locked:return fail("gates")
	return await japan()

func japan()->bool:
	if not await voyage_to(99) or not await advance_pier(Ernst.ASK_PAULA):return false
	if not await visit(4,"paula_memory"):return false
	for attempt in 50:
		if g.ernst.stage!=Ernst.ASK_YELLOW_SEA:break
		if not await visit(4):return false
	if not g.discoveries.changan_locked or g.ernst.stage!=Ernst.TRACE_YELLOW_RIVER:return fail("rumor")
	if not await advance_pier(Ernst.FIND_HOME) or g.discoveries.changan_locked:return fail("river")
	if not await navigate(97) or not await visit(7,"chang_an"):return false
	if not checkpoint("ending"):return false
	note("ENDING "+str(stage_seen.keys())+" "+str(g.adventure_fame))
	return await credits()

func _run()->void:
	await finish(await main())
