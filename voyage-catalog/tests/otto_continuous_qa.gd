extends "res://tests/collector_route_base.gd"
const Otto=Game.Otto
var fights:=0

func read_scene(want:="")->bool:
	var story=g.otto
	if want!="" and story.scene!=want:return fail("wanted "+want+" got "+story.scene)
	for i in 175:
		stage_seen[story.stage]=true
		if story.duel:
			var best=best_card(story.duel.snapshot())
			if not g.act("otto_card_"+str(best)):return fail("duel")
			continue
		if story.scene.is_empty():return true
		if story.page==0:
			note("EVENT "+story.scene+" #"+str(story.stage)+" piracy "+str(g.piracy_fame))
			script_points[story.scene]=true
		var cmd="otto_bargain" if "otto_bargain" in action_keys() else story.actions(g.balance)[0].id
		motion_log.store_line("%s\t%s\t%s\t%d\t%s\t%s"%[story.scene+"_%02d"%story.page,story.script_message_id(),g.calendar_text(),g.current_port_id(),cmd,g.narrative_text().replace("\n"," ")])
		motion_log.flush()
		if not g.act(cmd):return fail("advance "+story.scene)
		pages+=1
	return fail("scene stalled")

func enter(slot:int)->bool:
	if not await super.enter(slot):return false
	if g.otto.scene.ends_with("_reminder"):return await read_scene()
	return true

func visit(slot:int,want:String)->bool:
	if g._open_facility_slot()==slot and not g.act("back") and not g.act("to_street"):return fail("leave")
	if not await enter(slot) or not await read_scene(want):return false
	return checkpoint(want if want!="" else "gate"+str(g.otto.stage))

func main()->bool:
	if not await begin("otto"):return false
	if not await walk_intro() or not checkpoint("opening"):return false
	for event in [[5,"commission"],[2,"simpleton"],[3,"pier"],[1,"matthew"]]:
		if not await visit(event[0],event[1]):return false
	if not g.has_privateer_permit(3) or "马修" not in g.crew_names:return fail("crew/permit")
	return await scout()

func scout()->bool:
	note("LONDON "+str(g.fleet_yard_roster()))
	if not await departure(1):return false
	host._open_sea_commands("rations")
	await settle(2)
	host._run_sea_command("set_rations",{"food_ratio":0.85,"water_ratio":0.85})
	host._close_sea_commands()
	await settle(2)
	if g.sea_ration_percent.food!=85:return fail("rations")
	note("RATION "+str(g.sea_ration_percent))
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	if g.otto.stage!=Otto.SEVILLE:return fail("seville stage "+str(g.otto.stage))
	for event in [[1,"seville"],[3,"bacchus"]]:
		if not await visit(event[0],event[1]):return false
	return await launch()

func launch()->bool:
	note("SEVILLE "+str(g.fleet_yard_roster()))
	if g.fleet_yard_roster()[0].installed_gun_kind!="culverin" or g.campaign_flagship_profile().gun_kind!="culverin":return fail("stock fittings")
	if not await departure(1):return false
	if not await steer_to(-1,Game.Harbors.berth(0)):return false
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	if not await visit(9,"pursuer"):return false
	if not g.act("outfit_buy_3") or not g.act("equip_刺剑"):return fail("outfit")
	if not checkpoint("equipped"):return false
	if not await departure(1):return false
	if not await contact():return false
	if g.piracy_fame!=2152:return fail("piracy fame")
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	if not checkpoint("loyola"):return false
	return await venice()

func venice()->bool:
	if not await enter(1):return false
	if not g.dismiss_sailors(100,0):return fail("crew")
	if not await commerce(13,110) or not await navigate(13) or not await commerce(-1,0):return false
	if not checkpoint("venice"):return false
	return await cash()

func cash()->bool:
	var refitted:=false
	for j in 235:
		if g.piracy_fame>=30000:
			if not checkpoint("thirty"):return false
			return await london()
		if not await one_job():return false
		# Earnings depend on offers and weather. Keep a reserve for food and repairs.
		if jobs>=8 and not refitted and g.balance>=Game.FleetYard.figurehead_price(7)+5000:
			var before=g.balance
			if not await enter(2) or not g.fleet_yard_service("flagship","figure",7):return fail("figure")
			refitted=true
			note("FIGURE "+str([jobs,before,g.balance]))
		if jobs%10==0 and not checkpoint("debt"+str(jobs)):return false
	return fail("fame")

func leg(port:int)->bool:
	if g.current_port_id()==port:return true
	if g.facility_steps().has(9) and 42 in Game.Outfitter.stock(g.current_port_id(),16) and not await gear(6):return false
	if g._flagship_hull()<mini(90,g._flagship_hull_max()) and g.facility_steps().has(2):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("yard")
	return await navigate(port)

func london()->bool:
	for port in [11,3,26,0,27,29]:
		if not await leg(port):return false
	if not await visit(1,"ghost_story") or not await visit(3,"ghost"):return false
	return await appointment()

func appointment()->bool:
	if not await inn():return false
	if not await visit(0,"market"):return false
	if not await enter(1) or not await read_scene():return false
	if "otto_wait_meeting" in action_keys():
		if not g.act("otto_wait_meeting") or not await read_scene():return fail("wait meeting")
	if g.otto.stage!=Otto.INTELLIGENCE or not script_points.has("meeting"):return fail("missed")
	if not checkpoint("intelligence"):return false
	return await offer()

func offer()->bool:
	var gold=g.balance
	if not await visit(1,"offer_intro"):return false
	if not g.otto.informed or not g.otto.offer_paid or g.balance!=gold-5000:return fail("bargain")
	if not await visit(3,"") or not await visit(3,"royal_order"):return false
	if not await visit(5,"audience") or not await visit(6,"guild"):return false
	if not checkpoint("nantes"):return false
	return await armada()

func armada()->bool:
	# Optional nights in London. Use the inn and the live clock.
	for arg in options:
		if arg.begins_with("--london-nights="):
			var nights:=int(arg.get_slice("=",1))
			if nights<0 or nights>7:return fail("unsupported stay")
			for night in nights:
				if not await inn():return false
			note("LONDON NIGHTS "+str(nights))
	if not await enter(1) or not g.hire_sailors(110):return fail("crew change")
	if not await enter(2) or not g.fleet_yard_service("flagship","arm",70,0,"cannon"):return fail("refit")
	if g.campaign_flagship_profile().gun_kind!="cannon":return fail("unexpected loadout")
	if not await departure(28) or not await contact():return false
	if g.otto.stage!=Otto.ARMADA_TWO or not await steer_to(28,Game.Harbors.berth(28)):return fail("Nantes")
	if not checkpoint("armada_one"):return false
	return await caribbean()

func caribbean()->bool:
	if not await enter(9) or not g.act("outfit_buy_17") or not g.act("equip_锁子甲"):return fail("armour")
	for port in [27,0,57,56]:
		if not await leg(port):return false
	if not await visit(1,"caribbean_tip"):return false
	if g.sailors<175 and not g.hire_sailors(175-g.sailors):return fail("hire Cayenne")
	if not checkpoint("america"):return false
	return await domingo()

func domingo()->bool:
	if not await departure(48) or not await contact():return false
	if g.otto.stage!=Otto.INTERCESSION or not await steer_to(48,Game.Harbors.berth(48)):return fail("Domingo")
	if not checkpoint("armada_two"):return false
	return await amazon()

func amazon()->bool:
	if not await leg(56) or not await departure(56) or not await contact():return false
	if g.otto.stage!=Otto.THIRTY_THOUSAND or not await steer_to(56,Game.Harbors.berth(56)):return fail("Cayenne")
	if not await visit(3,"") or g.otto.stage!=Otto.CHALLENGE:return fail("promise")
	if g.otto.promise_warnings>0 or g.otto.promise_penalty:return fail("spared fleet attacked")
	if not checkpoint("promise"):return false
	return await home()

func home()->bool:
	for port in [57,0,27]:
		if not await leg(port):return false
	if not await enter(2):return false
	if g._flagship_hull()<g._flagship_hull_max() and not g.fleet_yard_service("flagship","repair"):return fail("Bordeaux repair")
	if not await visit(1,"challenge") or not g.otto.challenged:return fail("challenge")
	if g.sailors<180 and not g.hire_sailors(180-g.sailors):return fail("hiring")
	if not await visit(4,"deployment"):return false
	if not g.act("otto_wait_date") or g._bank_elapsed_days!=g.otto.due:return fail("wait")
	if not checkpoint("day"):return false
	return await victory()

func victory()->bool:
	if not await departure(27) or not await contact():return false
	if g.otto.stage!=Otto.HOMECOMING or not await steer_to(27,Game.Harbors.berth(27)):return fail("victory")
	if not await leg(29) or not await visit(5,"ending"):return false
	if fights!=4:return fail("battle count")
	note("ENDING "+str(stage_seen.keys())+" "+str(g.piracy_fame)+" fights "+str(fights))
	return await credits()

func contact()->bool:
	var target=g.otto.target
	if target.x<0:return fail("missing target")
	if not host.sea.can_engage() and not await steer_to(-1,target):return false
	if not host.sea.can_engage():return fail("no contact")
	note("CONTACT "+str(host.sea.ship_state())+" / "+str(target))
	host.sea.request_dock()
	if not await resume_helm():return false
	return true

func naval()->bool:
	var engine=g.otto.battle
	var tag="fight_"+str(g.otto.stage)
	await settle(2)
	for step in 180:
		var state=engine.snapshot()
		if step==0:
			if not checkpoint(tag):return false
			await snap(tag)
		if not state.result.is_empty():
			note(tag+" "+state.result+" turn "+str(state.turn))
			await snap(tag+"_end")
			if state.result!="win":return fail("lost battle")
			host._act("otto_settle")
			await settle(2)
			fights+=1
			return not g.otto.battle and not g.otto.scene.is_empty() or fail("settlement")
		var order="fire_0"
		if not state.duel.is_empty():order="card_"+str(best_card(state.duel))
		elif state.challenge:order="decline_challenge" if g.otto.stage==Otto.LAST_BATTLE and "--decline-final" in options else "accept_challenge"
		elif (g.otto.stage==Otto.ARMADA_TWO or (g.otto.stage==Otto.LAST_BATTLE and "--decline-final" not in options)) and "challenge_flagship" in action_keys():order="challenge_flagship"
		elif state.choose_heading:order="head_move_north"
		if order not in state.actions.map(func(a):return a.id):
			var dist=999
			order="hold"
			for cmd in state.actions:
				if not cmd.has("cell"):continue
				var gap=Game.NavalBattle.Tactics.distance(cmd.cell,state.enemy.cell)
				if gap<dist:
					dist=gap
					order=cmd.id
		if order not in action_keys():return fail("order "+order)
		note("ORDER %d %s %d/%d %d/%d %s/%s"%[state.turn,order,state.player.hull,state.player.crew,state.enemy.hull,state.enemy.crew,state.player.cell,state.enemy.cell])
		host._act(order)
		await settle(2)
	return fail("turn limit")

func resume_helm()->bool:
	for i in 186:
		if is_instance_valid(host.sea):host.sea.set_physics_process(false)
		var story=g.otto
		stage_seen[story.stage]=true
		if story.battle:
			if not await naval():return false
			continue
		if story.scene.is_empty():
			await settle(2)
			return is_instance_valid(host.sea) and not host.sea.dialogue_paused or fail("missing helm")
		if story.page==0:
			note("EVENT "+story.scene+" #"+str(story.stage))
			script_points[story.scene]=true
			await snap(story.scene)
		var cmd=story.actions(g.balance)[0].id
		motion_log.store_line("%s\t%s\t%s\t%d\t%s\t%s"%[story.scene+"_%02d"%story.page,story.script_message_id(),g.calendar_text(),g.current_port_id(),cmd,g.narrative_text().replace("\n"," ")])
		motion_log.flush()
		host._act(cmd)
		pages+=1
		await settle(2)
	return fail("sea story stalled")

func _run()->void:
	await finish(await main())
