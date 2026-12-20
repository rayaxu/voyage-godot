extends "res://tests/collector_route_base.gd"
const C=preload("res://catalina_story.gd")
var fights:=0
var wins:=0 # Includes an enemy escaping. Only actual captures unlock the testimony.
var visits:=0

func read_scene(at_sea:=false)->bool:
	var story=g.campaign
	for i in 198:
		if at_sea and is_instance_valid(host.sea):host.sea.set_physics_process(false)
		stage_seen[story.stage]=true
		if story.duel:
			if not g.act("campaign_card_"+str(best_card(story.duel.snapshot()))):return fail("duel")
			continue
		if not story.captured.is_empty():
			note("DECLINE "+str(story.captured.size()))
			host._act("campaign_decline")
			await settle(2)
			continue
		if story.battle or g.fleet_battle:
			if not await naval():return false
			continue
		if story.scene.is_empty():return true
		if story.page==0:
			note("EVENT "+story.scene+" #"+str(story.stage)+" piracy "+str(g.piracy_fame))
			script_points[story.scene]=true
			if at_sea:await snap(story.scene)
		var cmd=story.actions()[0].id
		motion_log.store_line("%s\t%s\t%s\t%d\t%s\t%s"%[story.scene+"_%02d"%story.page,story.script_message_id(),g.calendar_text(),g.current_port_id(),cmd,g.narrative_text().replace("\n"," ")])
		motion_log.flush()
		if at_sea:
			host._act(cmd)
			await settle(2)
		elif not g.act(cmd):return fail("advance "+story.scene)
		pages+=1
	return fail("scene stalled")

func resume_helm()->bool:
	if not await read_scene(true):return false
	if g.has_reached_ending():return true
	await settle(2)
	return is_instance_valid(host.sea) and not host.sea.dialogue_paused or fail("no helm")

func enter(slot:int)->bool:
	if not await read_scene() or not await super.enter(slot):return false
	return await read_scene()

func visit(slot:int)->bool:
	if g._open_facility_slot()==slot and not g.act("back") and not g.act("to_street"):return fail("exit")
	if not await enter(slot):return false
	visits+=1
	return checkpoint("visit%d_%d"%( [visits,g.campaign.stage] ))

func main()->bool:
	if not await begin("catalina"):return false
	if not await walk_intro() or not checkpoint("opening"):return false
	if not await read_scene():return false
	for slot in [7,7,1,7,1,3]:
		if not await visit(slot):return false
	if not g.campaign.inherited_saber or g.sailors!=120 or g.campaign.stage!=C.BRIEFING:return fail("seizure")
	if not g.act("equip_军刀"):return fail("equip")
	if not checkpoint("seizure"):return false
	return await strait()

func strait()->bool:
	if not await commerce(-1,0):return false
	if not await departure(1):return false
	host._open_sea_commands("rations")
	await settle(2)
	host._run_sea_command("set_rations",{"food_ratio":0.85,"water_ratio":0.85})
	host._close_sea_commands()
	await settle(2)
	note("RATIONS "+str(g.sea_ration_percent))
	if not await steer_to(3,Game.Harbors.berth(3)):return false
	if not await enter(1) or not g.dismiss_sailors(60):return fail("small crew")
	for dest in [11,18,16,21,18,16,21,18]:
		if not await commerce(dest,100,3200,3100) or not await navigate(dest) or not await commerce(-1,0):return false
	if not await enter(9):return false
	for item in [18]:
		if not g.act("outfit_buy_"+str(item)) or not g.act("equip_"+Game.Outfitter.item(item).name):return fail("shop "+str(item))
	if not checkpoint("alexandria"):return false
	return await coast()

func coast()->bool:
	for dest in [11,3,26]:
		if not await commerce(dest,100,3200,3100) or not await navigate(dest) or not await commerce(-1,0):return false
	if not checkpoint("ceuta"):return false
	return await home()

func home()->bool:
	if not await commerce(1,100,3200,3100) or not await navigate(1) or not await commerce(-1,0):return false
	if not await enter(1) or not g.hire_sailors(120):return fail("hire")
	if not checkpoint("ready"):return false
	return await hunt()

func hunt()->bool:
	if not await departure(1):return false
	if not await patrol(1):return false
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	if not checkpoint("first_win"):return false
	return await chase()

func battle_here()->bool:
	if not host.sea.can_engage():return fail("missing pursuit "+str(g.campaign.target))
	host.sea.request_dock()
	if not await resume_helm():return false
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	return true

func chase()->bool:
	# A captured vessel without an assigned crew cannot sail.
	if not g.fleet_prizes.is_empty():
		if not await sell_prizes():return false
		if not await crew(180):return false
	if g._flagship_hull()<35:
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("repair before chase")
	note("WARRANT "+str(g.piracy_fame))
	if not await visit(1) or g.campaign.stage!=C.CHASE_ONE:return fail("warrant")
	if not await departure(1) or not await battle_here():return false
	if g.campaign.stage!=C.CHASE_TWO or not checkpoint("first_chase"):return fail("first chase")
	return await second_chase()

func second_chase()->bool:
	if not await departure(1) or not await battle_here():return false
	if g.campaign.stage!=C.JOAO_RUMOR:return fail("second chase")
	if not checkpoint("pursuit"):return false
	return await venice()

func venice()->bool:
	if not await sell_prizes():return false
	if not await enter(1) or not g.dismiss_sailors(g.sailors-50):return fail("crew")
	if not await enter(2):return false
	if g._flagship_hull()<g._flagship_hull_max() and not g.fleet_yard_service("flagship","repair"):return fail("repair")
	for p in [26,3,11,13]:
		if not await commerce(p,100,3200,3100) or not await navigate(p) or not await commerce(-1,0):return false
	if not checkpoint("venice"):return false
	return await income()

func income()->bool:
	for j in 300:
		if g.piracy_fame>=30000:
			if not checkpoint("thirty"):return false
			return await investigate()
		if not await one_job():return false
		if g.balance>51000 and g.fleet_yard_roster()[0].figure<0 and (not await enter(2) or not g.fleet_yard_service("flagship","figure",7)):return fail("figure")
		if jobs%10==0 and not checkpoint("debt"+str(jobs)):return false
	return fail("threshold")

func travel(dest:int)->bool:
	if g.current_port_id()==dest:return true
	if "--lime" in options and g.facility_steps().has(9) and 43 in Game.Outfitter.stock(g.current_port_id(),16) and g.inventory.count(Game.Outfitter.LIME_JUICE)<5:
		if not await enter(9):return false
		while g.inventory.count(Game.Outfitter.LIME_JUICE)<5:
			var before:=g.balance
			if not g.act("outfit_buy_43") or g.balance>=before:return fail("lime")
		note("LIME stocked")
	if g.facility_steps().has(9) and 42 in Game.Outfitter.stock(g.current_port_id(),16):
		if not await gear(7):return false
	if g._flagship_hull()<g._flagship_hull_max() and g.facility_steps().has(2):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("repair en route")
	return await navigate(dest)

func investigate()->bool:
	if g.campaign.stage!=C.JOAO_RUMOR:return fail("rumour gate")
	for p in [11,3,26,1]:
		if not await travel(p):return false
	if not await enter(4) or not g.act("inn_stay",2) or not await enter(9):return fail("night trade")
	if not g.act("outfit_buy_13") or not g.act("equip_手半剑"):return fail("equipment")
	for slot in [0,1,4,4]:
		if not await visit(slot):return false
	if not checkpoint("leads"):return false
	return await clues()

func pass_night(p:int)->bool:
	if not await departure(p):return false
	var stage=g.campaign.stage
	host.sea.stop_sailing()
	for frame in 5600:
		if g.campaign.stage!=stage:break
		var sea=host.sea
		if sea.dialogue_paused or is_instance_valid(host._port_popup):
			if not await wait_modal():return false
		sea._physics_process(1.0/60)
		helm_frames+=1
		if host.sea!=sea and not await resume_helm():return false
		if frame%90==0:await process_frame
	if stage==g.campaign.stage:return fail("passage "+str(stage))
	stage_seen[g.campaign.stage]=true
	return await steer_to(p,Game.Harbors.berth(p))

func clues()->bool:
	for k in [C.FIRST_PASSAGE,C.SECOND_PASSAGE]:
		if g.campaign.stage!=k:return fail("lead "+str(g.campaign.stage))
		if not await pass_night(1) or not await inn():return false
		if g.campaign.stage==C.SECOND_LEAD and not await visit(4):return false
	if g.campaign.stage!=C.THIRD_LEAD or not await visit(0) or not await visit(2):return fail("yard stage "+str(g.campaign.stage))
	if g.campaign.stage!=C.EXIT_AFTER_JOAO or not await travel(0):return fail("first Lisbon")
	if not checkpoint("lisbon"):return false
	return await tavern()

func tavern()->bool:
	if not await visit(4) or not await visit(1):return false
	var tip=g.campaign.tip_port
	note("TIP "+str(tip))
	if not await visit(7) or not await travel(tip) or not await visit(1):return false
	for step in 96:
		if g.campaign.stage!=C.PEROT_AFTER:break
		var slot=[4,1,4,0,3,1][g.campaign.investigation_step]
		if not await visit(slot):return false
	if g.campaign.stage!=C.LISBON_TAVERN or not await travel(0):return fail("Lisbon return")
	if not checkpoint("lucia"):return false
	return await lucia()

func lucia()->bool:
	if not await visit(1) or not await visit(4):return false
	if "wait_appointment" in action_keys() and (not g.act("wait_appointment") or not await read_scene()):return fail("waiting")
	for attempt in 4:
		if g.campaign.stage!=C.LISBON_INN:break
		if not await visit(4):return false
	if g.campaign.stage!=C.CEUTA or not await travel(26):return fail("Ceuta")
	if not await visit(4) or not await visit(1):return false
	for p in [3,11,18]:
		if not await travel(p):return false
	if not await visit(0) or g.campaign.stage!=C.PEROT_FIGHT:return fail("Perot")
	if not await enter(1) or not g.hire_sailors(130):return fail("new crew")
	if not await enter(2) or not g.fleet_yard_service("flagship","arm",70,0,"cannon"):return fail("arm")
	if not checkpoint("perot"):return false
	return await pursue()

func pursue()->bool:
	# Nightfall ends combat. Sail from Alexandria at dawn rather than
	# meeting Perot with only three turns of daylight left.
	if g.seville_tick > 20 or g.seville_tick < 10:
		if not await enter(4) or not g.act("inn_stay",6):return fail("rest before Perot")
	if not await departure(18):return false
	host.sea.stop_sailing()
	for i in 6600:
		if host.sea.can_engage():break
		if host.sea.dialogue_paused or is_instance_valid(host._port_popup):
			if not await wait_modal():return false
		host.sea._physics_process(1.0/60.0)
		helm_frames+=1
		if i%120==0:await process_frame
	if not host.sea.can_engage():return fail("fleet did not catch up")
	if not g.set_crew_watch("flagship",12,3):return fail("boarding assignment")
	host.sea.request_dock()
	if not await resume_helm() or g.campaign.stage!=C.FIFTEEN_THOUSAND:return fail("Perot result")
	if not g.set_crew_watch("flagship",50,25):return fail("reset watch")
	if not await steer_to(18,Game.Harbors.berth(18)):return false
	if not checkpoint("rival"):return false
	return await retrace()

func crew(num:int)->bool:
	if g.sailors==num:return true
	if not await enter(1):return false
	if g.sailors>num:return g.dismiss_sailors(g.sailors-num) or fail("dismiss")
	return g.hire_sailors(num-g.sailors) or fail("recruit")

func retrace()->bool:
	if not await crew(50):return false
	for p in [11,3,26,1]:
		if not await travel(p):return false
	if not await visit(4) or g.campaign.stage!=C.CAPTIVE:return fail("captive")
	if not await crew(175) or not checkpoint("strait_again"):return false
	return await intercept()

func intercept()->bool:
	for arg in options:
		if arg.begins_with("--strait-nights="):
			var nights:=int(arg.get_slice("=",1))
			if nights<0 or nights>7:return fail("unsupported stay")
			for night in nights:
				if not await inn():return false
			note("SEVILLE NIGHTS "+str(nights))
	if not await departure(1):return false
	if not await patrol(g.piracy_fame+1) or g.campaign.stage!=C.MASSAWA:return fail("interception")
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	if not checkpoint("sea_clue"):return false
	return await red_sea()

func sell_prizes()->bool:
	if g.fleet_prizes.is_empty():return true
	if not await enter(2):return false
	var count=g.fleet_prizes.size()
	for i in count:
		if not g.apply_shipyard_menu_action("shipyard_sell",{"vessel_id":g.fleet_prizes[0].id}):return fail("sale")
	note("SOLD "+str(count)+" prizes")
	return g.fleet_prizes.is_empty()

func red_sea()->bool:
	if not await sell_prizes() or not await crew(50):return false
	return await africa()

func africa()->bool:
	var coast_ports=[1,26,57,63,59,61,102,70,69,67,68,72,74]
	for p in coast_ports.slice(coast_ports.find(g.current_port_id())+1):
		if not await travel(p) or not checkpoint("around_"+str(p)):return false
	for slot in [4,3,4]:
		if not await visit(slot):return false
	if g.campaign.stage!=C.OTTOMANS:return fail("office")
	if not checkpoint("ottomans"):return false
	return await ottomans()

func rendezvous()->bool:
	var target=g.campaign.target
	if target.x<0:return fail("missing target")
	if not host.sea.can_engage() and not await steer_to(-1,target):return false
	if g.campaign.stage==C.MARTINEZ and (g.seville_tick>=28 or g.seville_tick<10):
		# A late approach can bring down the sun before the chase ends.
		# Wait offshore until morning, including real watches and provisions.
		note("MARTINEZ waiting for daylight")
		host.sea.stop_sailing()
		for n in 7200:
			if g.seville_tick==10:break
			if host.sea.dialogue_paused or is_instance_valid(host._port_popup):
				if not await wait_modal():return false
			if not g.is_at_sea() or g.voyage_lost:return fail("offshore watch")
			host.sea._physics_process(1.0/60)
			helm_frames+=1
			if n%120==0:await process_frame
		if g.seville_tick!=10:return fail("dawn")
	if not host.sea.can_engage():return fail("contact "+str(target))
	note("CONTACT "+str(host.sea._ship)+" / "+str(target))
	if g.campaign.stage==C.MARTINEZ and not g.set_crew_watch("flagship",8,2):return fail("boarders")
	host.sea.request_dock()
	return await resume_helm()

func ottomans()->bool:
	if not await departure(74) or not await rendezvous():return false
	if g.campaign.stage!=C.AKSUM or not await steer_to(74,Game.Harbors.berth(74)):return fail("Aksum")
	if not checkpoint("aksum"):return false
	return await aksum()

func aksum()->bool:
	if not await visit(7) or g.campaign.stage!=C.THIRTY_THOUSAND:return fail("audience")
	if not await pass_night(74) or not await visit(4):return false
	if g.campaign.stage!=C.LISBON_MANOR or not checkpoint("foreign"):return fail("foreign inn")
	return await circumnavigate()

func circumnavigate()->bool:
	if not await crew(50):return false
	for dest in [72,68,67,69,70,102,61,59,63,57,0]:
		if not await travel(dest):return false
	if not await visit(7) or g.campaign.stage!=C.SOUTH_SEARCH:return fail("manor")
	if not checkpoint("manor"):return false
	return await south()

func galley()->bool:
	if not await enter(2):return false
	for cmd in ["fleet_yard_material_oak","fleet_yard_build_md_ship_20","fleet_yard_wait","fleet_yard_collect"]:
		if not g.act(cmd):return fail(cmd)
		note("YARD "+cmd+" "+str(g.last_receipt))
	if g.fleet_prizes.size()!=1:return fail("galley")
	var replacement=g.fleet_prizes[0].id
	if not g.apply_shipyard_menu_action("shipyard_sell",{"vessel_id":"flagship","successor_id":replacement}):return fail("promote")
	if not g.fleet_yard_service("flagship","figure",7):return fail("figurehead")
	if not await crew(60):return false
	return checkpoint("galley")

func south()->bool:
	for p in [26,3,8]:
		if not await travel(p):return false
	if not await galley():return false
	for p in [3,26,57,56]:
		if not await travel(p):return false
	for attempt in 150:
		if g.campaign.stage!=C.SOUTH_SEARCH:break
		if not await visit(4):return false
	if g.campaign.stage!=C.RUDOLF or not await travel(g.campaign.clue_port):return fail("tavern clue")
	if not checkpoint("rudolf"):return false
	return await rudolf()

func rudolf()->bool:
	if not await visit(1) or g.campaign.stage!=C.COUNCIL:return fail("Rudolf")
	if not await crew(400):return false
	if not await visit(3) or g.campaign.stage!=C.ALLIES:return fail("council")
	if not checkpoint("council"):return false
	return await allies()

func allies()->bool:
	if not await departure(g.campaign.clue_port) or not await rendezvous():return false
	if g.campaign.stage!=C.MARTINEZ or not await rendezvous():return fail("Martinez")
	if g.campaign.stage!=C.COMPLETE:return fail("finale")
	if fights!=5 or wins<2:return fail("battle count")
	note("ENDING "+str(stage_seen.keys())+" fights "+str(fights)+" encounters "+str(wins))
	if not checkpoint("complete"):return false
	return await credits()

func job_range(day:int)->int:
	return 55 if day<15 else 92

func patrol(target:int, sortied:=0)->bool:
	if not await steer_to(-1,Vector2(132,382)):return false
	host.sea.stop_sailing()
	for n in 14000:
		var sea=host.sea
		if g.piracy_fame>=target and g.campaign.stage!=C.CAPTIVE:return true
		if g._least_supply()<g.sailors*3:
			# Changing a single earlier broadside can shift this patrol by months.
			# Return under sail, pay for the next load and search again.
			if sortied>=6:return fail("no contact after seven patrols")
			note("PATROL returning for provisions "+str(sortied+1))
			if not await steer_to(1,Game.Harbors.berth(1)):return false
			if not checkpoint("strait_resupply_%d_%d"%[target,sortied]):return false
			if not await departure(1):return false
			return await patrol(target,sortied+1)
		if sea.dialogue_paused or is_instance_valid(host._port_popup):
			if not await wait_modal():return false
		if n%2400==0:
			var around=g.fleet_contacts.nearby(sea._ship,sea.regular_fleet_day,240)
			note("AROUND "+str(sea._ship)+" "+str(around.size())+" "+str(around.map(func(x):return [x.id,snapped(x.distance,0.1)])))
		var closest=sea._nearest_encounter()
		if not closest.is_empty() and Game.FleetCatalog.COMMANDERS.data.any(func(row):return int(row.fleet)==int(closest.id.trim_prefix("md-")) and int(row.combat)<=12):
			note("REGULAR "+str(sea._nearest_encounter()))
			sea.request_regular_fleet()
			if not await resume_helm():return false
			continue
		sea._physics_process(1.0/60)
		helm_frames+=1
		if g.is_at_sea() and host.sea!=sea:
			if not await resume_helm():return false
		if n%120==0:await process_frame
	return fail("strait timed out")

func _run()->void:
	await finish(await main())

func naval()->bool:
	var regular=g.fleet_battle!=null
	var engine=g.fleet_battle if regular else g.campaign.battle
	# In the on-foot route it can still be morning at the first chase.
	# Take the allowed retreat instead of staking the voyage on a duel.
	var avoid_first:bool="--avoid-first" in options and g.campaign.stage==C.CHASE_ONE
	var flee=not regular and (avoid_first or g.campaign.stage in [C.CHASE_TWO,C.OTTOMANS])
	var tag=("regular_%d"%wins) if regular else ("fight_"+str(g.campaign.stage))
	await settle(2)
	for step in 180:
		var state=engine.snapshot()
		if step==0:
			if not checkpoint(tag):return false
			await snap(tag)
		if not state.result.is_empty():
			note(tag+" "+state.result+" turn "+str(state.turn)+" "+str(state.get("resolution","")))
			await snap(tag+"_end")
			# Only the two chases and the Red Sea interception accept a draw or retreat.
			var optional=not regular and g.campaign.stage in [C.CHASE_ONE,C.CHASE_TWO,C.OTTOMANS]
			if state.result!="win" and not (optional and state.result in ["draw","retreat"]):return fail("lost battle")
			host._act("fleet_finish" if regular else "campaign_settle")
			await settle(2)
			if regular:wins+=1
			else:fights+=1
			note("RESULT "+g.last_receipt)
			return not g.campaign.battle and not g.fleet_battle or fail("settlement")
		var board=g.campaign.stage in [C.PEROT_FIGHT,C.MARTINEZ,C.CAPTIVE]
		if regular and "--regular-duel" in options:board=false
		var order="board_0" if board else "approach"
		if flee and state.duel.is_empty():
			if state.challenge:order="decline_challenge"
			elif "retreat" in action_keys():order="retreat"
			elif state.choose_heading:order="head_move_north"
			else:
				var least=999
				for a in state.actions:
					if not a.has("cell"):continue
					var score=min(a.cell.x,31-a.cell.x,a.cell.y,30-a.cell.y)*10-Game.NavalBattle.Tactics.distance(state.enemy.cell,a.cell)
					if score<least:
						order=a.id
						least=score
		elif not state.duel.is_empty():order="card_"+str(best_card(state.duel))
		elif state.challenge:order="decline_challenge" if board else "accept_challenge"
		elif not board and "challenge_flagship" in action_keys():order="challenge_flagship"
		elif state.choose_heading:order="head_move_north"
		# Against a screened flagship a lone pursuer can end up circling
		# inside the escorts' broadside. Let it cross our bow once.
		elif regular and not board and state.turn==2 and state.distance==2 \
				and state.player_fleet.size()==1 and state.enemy_fleet.size()>=5 \
				and "hold" in action_keys():
			order="hold"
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
