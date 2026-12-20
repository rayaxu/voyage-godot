extends "res://tests/collector_route_base.gd"
## New game through the Lisbon ending, no resume or state injection.
## --pad drives steering and docking. Story, shops and battle use game commands.
## A different start seed can lose the compulsory duels. Never reroll a fight.
var chapter_stages:={}
var card_moves:=0
var combat_results:=[]

func chapters()->Dictionary:
	return {"crown":g.crown,"pursuit":g.pursuit,"massawa":g.massawa,"nagasaki":g.nagasaki,"finale":g.finale}

func trace_stages():
	var all=chapters()
	for k in all:
		var current=all[k].stage
		if not chapter_stages.has(k):chapter_stages[k]=[]
		if current not in chapter_stages[k]:
			chapter_stages[k].append(current)
			note("STAGE %s %s"%[k,current])

func trace_page(key:String):
	trace_stages()
	var tag=g.location+"_%03d"%pages
	var msg=""
	var all=chapters()
	for k in all:
		var story=all[k]
		if story.scene.is_empty():continue
		tag="%s/%s_%02d"%[k,story.scene,story.page]
		msg=story.script_message_id()
		break
	if key.begins_with("card_"):
		card_moves+=1
		tag="duel/%03d"%card_moves
		msg=""
	if not msg.is_empty():script_points[msg]=true
	var line=g.narrative_text().replace("\n"," ").replace("\t"," ")
	motion_log.store_line("%s\t%s\t%s\t%d\t%s\t%s"%[tag,msg,g.calendar_text(),g.current_port_id(),key,line])
	motion_log.flush()

func verify_chapters()->bool:
	trace_stages()
	note("CHAPTERS %s IDs %d cards %d battles %s"%[chapter_stages,script_points.size(),card_moves,combat_results])
	var sizes={"crown":7,"pursuit":15,"massawa":21,"nagasaki":3,"finale":10}
	for k in sizes:
		for i in sizes[k]:
			if i not in chapter_stages[k]:return fail("missed %s %s"%[k,i])
	return (combat_results.size()==3 and combat_results.back()=="river win") or fail("combat coverage")

func _run():
	await finish(await main())

func action(key:String)->bool:
	trace_page(key)
	note("CLICK "+key)
	if not g.act(key):return fail("act "+key)
	pages+=1
	return true

func read_scene()->bool:
	for i in 130:
		trace_stages()
		if g._story_quiet() and not g.finale.is_duel():return true
		if action_keys().is_empty():return fail("no actions")
		var choice=action_keys()[0]
		if g.crown.in_duel():choice="card_"+str(best_card(g.crown.duel.snapshot()))
		if g.finale.is_duel():choice="card_"+str(best_card(g.finale.duel.snapshot()))
		if "sail_on" in action_keys():choice="sail_on"
		if not action(choice):return false
	return fail("dialog loop")

func enter(slot:int)->bool:
	if not await read_scene():return false
	if slot==4 and g.current_port_id()==0 and g._open_facility_slot()!=4:
		if g.location!="square" and not g.act("back") and not g.act("to_street"):return fail("to square")
		if not g.act("lodging"):return fail("lodging")
	elif not await super.enter(slot):return false
	return await read_scene()

func sleep_to(hour:int)->bool:
	if not await enter(4):return false
	return g.act("inn_stay",hour) or fail("sleep")

func main()->bool:
	if not await begin("joao",129178):return false
	trace_stages()
	if not await walk_intro():return false
	if g.location=="summons" and not action("next"):return false
	if g.location!="inn_intro" or not action("next") or not action("go_home") or not action("accept"):return false
	if not g._commissioned or not await enter(2) or not action("take_ship"):return fail("ship")
	if not await enter(10) or not action("recruit"):return false
	if not g.act("back") or not await enter(10) or not action("accept_gift"):return fail("church")
	if not await sleep_to(8) or not await enter(1):return false
	if not g._tavern_gift and not action("tavern_gift"):return false
	if not await read_scene() or not await sleep_to(22) or not await enter(7):return false
	if not g._visited_mother and not action("night_visit"):return false
	if not await read_scene() or not g._visited_mother or "银发饰" not in g.inventory:return fail("farewell")
	if not await sleep_to(8):return false
	if not checkpoint("lisbon"):return false
	return await trade_to_venice()

func trade_to_venice()->bool:
	for port in [1,26,3,11,13]:
		if not await commerce(port,23) or not await navigate(port) or not await commerce(-1,0):return false
	if g._stowaway_step!=Game.STOWAWAY_JOINED:return fail("Domingo")
	if not checkpoint("venice"):return false
	return await commission()

func commission()->bool:
	if not await debt(2000):return false
	if not checkpoint("two"):return false
	return await to_france()

func purchase(item:int)->bool:
	if not await enter(9):return false
	var name=Game.Outfitter.item(item).name
	return (g.act("outfit_buy_"+str(item)) and g.act("equip_"+name)) or fail("equipment "+name)

func travel(port:int)->bool:
	if g.current_port_id()==port:return true
	if g.facility_steps().has(9) and 42 in Game.Outfitter.stock(g.current_port_id(),16) and not await gear(4):return false
	if g._flagship_hull()<g._flagship_hull_max() and g.facility_steps().has(2):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("yard")
	return await navigate(port)

func to_france()->bool:
	for port in [11,3,26,1]:
		if not await travel(port):return false
	if not await sleep_to(2) or not await purchase(13):return false
	for port in [0,27,28]:
		if not await travel(port):return false
	if not await purchase(17) or not checkpoint("nantes"):return false
	return await rumor()

func rumor()->bool:
	if not await travel(27) or not await enter(3) or not await sleep_to(8) or not await enter(1):return false
	if not g.tavern_seen:return fail("Domingo lead")
	if not checkpoint("prince"):return false
	return await prince()

func prince()->bool:
	var step=0
	for point in [[27,2],[27,3],[0,7],[0,5],[0,7],[0,3]]:
		step+=1
		if not await travel(point[0]) or not await enter(point[1]):return false
		if g.crown.stage!=step or not checkpoint("crown"+str(step)):return fail("crown "+str(step))
	return await second_trip()

func second_trip()->bool:
	if "波刃剑" in g.inventory and not g.act("equip_波刃剑"):return fail("gift")
	for port in [26,3,11,13]:
		if not await travel(port):return false
	if not await debt(40000):return false
	if not await enter(2) or not g.fleet_yard_service("flagship","figure",7):return fail("figure")
	if not checkpoint("rich"):return false
	return await bordeaux()

func bordeaux()->bool:
	for port in [11,3,26,27,29,34]:
		if not await travel(port):return false
	# The ordinary route buys plate mail in the daytime. The outfitter's
	# fourth slot opens at 02:00. This branch pays for better protection
	# rather than changing a duel roll or retrying the same fight.
	if "--night-armor" in options:
		var before = g.balance
		if not await sleep_to(2) or not await purchase(78):return false
		if g.equipped_armor != Game.Outfitter.item(78).name or before - g.balance < Game.Outfitter.item(78).price:return fail("night purchase")
		note("NIGHT ARMOR "+str(g.equipped_armor)+" "+str(before-g.balance))
	elif not await purchase(19):return false
	for port in [29,27]:
		if not await travel(port):return false
	if not await enter(3) or g.pursuit.stage!=2:return fail("ambush")
	for port in [27,0]:
		if not await travel(port) or not await sleep_to(8) or not await enter(1):return false
		var milestone=4 if port==27 else 8
		for tries in 18:
			if g.pursuit.stage==milestone:break
			if not await enter(2 if tries%2==0 else 4):return false
		if g.pursuit.stage!=milestone or not await enter(3):return fail("reunion")
	if not await travel(1) or not await enter(3):return false
	if not checkpoint("pursuit"):return false
	return await seville()

func seville()->bool:
	if not await departure(1):return false
	if not await resume_helm() or g.pursuit.stage!=14:return fail("pursuit")
	if not await steer_to(1,Game.Harbors.berth(1)):return false
	if not checkpoint("duel"):return false
	return await al()

func along(ports:Array)->bool:
	for p in ports:
		if not await travel(p):return false
	return true

func al()->bool:
	if not await enter(1) or g.massawa.stage!=1:return fail("Al")
	if not await enter(2):return false
	for cmd in ["fleet_yard_material_oak","fleet_yard_build_md_ship_10","fleet_yard_wait","fleet_yard_collect"]:
		if not g.act(cmd):return fail(cmd)
		note("YARD "+cmd+" "+str(g.last_receipt))
	if g.fleet_prizes.size()!=1:return fail("build")
	var replacement=g.fleet_prizes[0].id
	if not g.apply_shipyard_menu_action("shipyard_sell",{"vessel_id":"flagship","successor_id":replacement}):return fail("promote")
	if not g.fleet_yard_service("flagship","figure",7):return fail("figurehead")
	if not await enter(1) or not g.hire_sailors(45):return fail("sailors")
	if not await travel(0) or not await enter(1) or g.massawa.stage!=2:return fail("Lisbon lead")
	if not checkpoint("cross"):return false
	return await basra()

const EAST=[57,63,59,61,102,70,69,67,68]
const WEST=[67,69,70,102,61,59,63,57]
func basra()->bool:
	if not await along(EAST+[80,76]):return false
	if not await enter(1) or g.massawa.stage!=3:return fail("Basra")
	if not checkpoint("basra"):return false
	return await constantinople()

func constantinople()->bool:
	if not await along([80,68]+WEST+[26,3,11,5,2]):return false
	if not await enter(1) or not await enter(4) or g.massawa.stage!=5:return fail("Istanbul")
	if not checkpoint("tips"):return false
	return await redsea()

const M=Game.Massawa

func room(slot:int)->bool:
	if g._open_facility_slot()==slot and not g.act("back") and not g.act("to_street"):return fail("exit")
	if not await enter(slot):return false
	if "massawa_audience" in action_keys():
		if not g.act("massawa_audience") or not await read_scene():return false
	note("ROOM %d crown %d pursuit %d Massawa %d Nagasaki %d finale %d"%[slot,g.crown.stage,g.pursuit.stage,g.massawa.stage,g.nagasaki.stage,g.finale.stage])
	return true

func redsea()->bool:
	if not await along([5,11,3,26]+EAST+[72,74]):return false
	if g.massawa.stage==M.AL_TIP and not g.massawa.al_tip_armed:
		if not await departure(74):return false
		host.sea.stop_sailing()
		for frame in 2500:
			if g._sea_days-g._departure_day>=5:break
			if not await wait_modal():return false
			host.sea._physics_process(1.0/60.0)
			helm_frames+=1
			if frame%90==0:await process_frame
		if not await steer_to(74,Game.Harbors.berth(74)):return false
	if g.massawa.stage==M.AL_TIP and not await room(3):return false
	if g.massawa.stage!=M.MASSAWA_ARRIVAL or not await room(1) or not await room(10):return fail("temple")
	if not checkpoint("church"):return false
	return await palace()

func palace()->bool:
	if not await room(7) or not await room(7):return false
	if g.massawa.stage!=M.PIETRO_REQUEST:return fail("Pietro")
	if not await along([72,68]+WEST+[0]) or not await room(7):return false
	if g.massawa.stage!=M.RETURN_AUDIENCE or not checkpoint("rome"):return fail("return")
	return await collect()

func collect()->bool:
	if not await along(EAST+[72,74]) or not await room(7):return false
	if not checkpoint("delay"):return false
	return await king()

func king()->bool:
	for day in 55:
		if g.massawa.stage!=M.RETURN_AUDIENCE:break
		if not await sleep_to(8):return false
		var date=g.calendar_date(g._bank_elapsed_days)
		if g.massawa.month_index(date.x,date.y)>g.massawa.massawa_return_month and date.z>=11 and not await room(7):return false
	if g.massawa.stage!=M.SIEGE_RUMOR:return fail("king")
	for slot in [1,7,3]:
		if not await room(slot):return false
	if g.massawa.stage!=M.READY_FOR_BATTLE:return fail("truce")
	if not checkpoint("sortie"):return false
	return await siege()

func siege()->bool:
	if not await departure(74):return false
	for wave in 2:
		if not await meet():return false
		if g.massawa.battles_completed!=wave+1:return fail("wave "+str(wave))
	if not await steer_to(74,Game.Harbors.berth(74)):return false
	if not checkpoint("defended"):return false
	return await crowned()

func meet()->bool:
	var target=host.sea.defense_target()
	if not target.is_finite():return fail("missing marker")
	note("TARGET "+str(target))
	if g.finale.stage!=F.SEEK_MARTINEZ and not host.sea.can_engage() and not await steer_to(-1,target):return false
	host.sea.stop_sailing()
	for frame in 3900:
		if host.sea.can_engage():break
		if host.sea.dialogue_paused or is_instance_valid(host._port_popup):
			if not await wait_modal():return false
		host.sea._physics_process(1.0/60.0)
		helm_frames+=1
		if frame%90==0:await process_frame
	if not host.sea.can_engage():return fail("no contact "+str(host.sea.defense_target()))
	host.sea.request_dock()
	return await resume_helm()

func crowned()->bool:
	for slot in [3,7,3]:
		if not await room(slot):return false
	if g.massawa.stage!=M.COMPLETE:return fail("crown")
	if not checkpoint("crowned"):return false
	return await nagasaki()

const ASIA=[85,92,82,83,90,86,95,94]
const INDIAN=[94,95,86,90,83,82,92,85,68]
const F=Game.Finale

func nagasaki()->bool:
	if not await room(1) or not g.nagasaki.is_japan_unlocked():return fail("Enrico")
	if not await along([72,68]+ASIA+[99]):return false
	if not await room(1) or not await room(3):return false
	if g._enrico or g.nagasaki.stage!=Game.Nagasaki.COMPLETE:return fail("Nagasaki")
	if not checkpoint("nagasaki"):return false
	return await letter()

func letter()->bool:
	if not await along(INDIAN+WEST+[0]):return false
	if not await room(3) or not await room(6):return false
	if g.finale.stage!=F.SAKAI_VISIT:return fail("guild letter")
	if not checkpoint("letter"):return false
	return await sakai()

func sakai()->bool:
	if not await along(EAST+ASIA+[99,98]) or not await room(7):return false
	if g.finale.stage!=F.SOUTH_AMERICA:return fail("Sakai")
	if not checkpoint("sakai"):return false
	return await south()

func south()->bool:
	if not await along([99]+INDIAN+WEST+[0]):return false
	return await refit()

func refit()->bool:
	if not await along([26,3,8]):return false
	if not await enter(2):return false
	for cmd in ["fleet_yard_build_md_ship_20","fleet_yard_wait","fleet_yard_collect"]:
		if not g.act(cmd):return fail(cmd)
		note("YARD "+cmd+" "+str(g.last_receipt))
	if g.fleet_prizes.size()!=1:return fail("fleet")
	var replacement=g.fleet_prizes[0].id
	if not g.apply_shipyard_menu_action("shipyard_sell",{"vessel_id":"flagship","successor_id":replacement}):return fail("promote")
	if not g.fleet_yard_service("flagship","figure",7):return fail("figurehead")
	if not g.fleet_yard_service("flagship","arm",50,0,"cannon"):return fail("battery")
	if not await enter(1) or not g.hire_sailors(60-g.sailors):return fail("sailors")
	if not await along([3,26]):return false
	if not await enter(3) or not g.resupply("ammo",26):return fail("powder")
	if not await travel(57) or not await travel(56):return false
	if not checkpoint("cayenne"):return false
	return await rescue()

func rescue()->bool:
	for attempt in 120:
		if g.finale.south_visits>=2:break
		if not await sleep_to(8):return false
		if g.finale.south_visits<2 and not await room(0):return false
	if g.finale.south_visits<2:return fail("street")
	if not await room(1) or g.finale.stage!=F.COUNCIL:return fail("rescue")
	if not checkpoint("challenge"):return false
	return await rendezvous()

func rendezvous()->bool:
	if g._flagship_hull()<g._flagship_hull_max() and g.facility_steps().has(2):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("repairs")
	if not await enter(1) or not g.hire_sailors(400-g.sailors):return fail("recruit")
	if not await room(3) or g.finale.stage!=F.DEPARTURE:return fail("council")
	var departure_hour := 11
	for opt in options:
		if opt.begins_with("--cayenne-hour="):departure_hour=clampi(int(opt.get_slice("=",1)),6,17)
	if not await sleep_to(departure_hour) or not await enter(3):return false
	if not g.set_crew_watch("flagship",8,2):return fail("watch")
	if not checkpoint("rally"):return false
	return await amazon()

func amazon()->bool:
	if not await departure(56):return false
	host._open_sea_commands("rations")
	await settle(2)
	host._run_sea_command("set_rations",{"food_ratio":0.85,"water_ratio":0.85})
	host._close_sea_commands()
	await settle(2)
	if not await meet():return false
	if g.finale.stage!=F.SEEK_MARTINEZ:return fail("allies")
	if not await meet() or g.finale.stage!=F.RETURN_LISBON:return fail("river")
	if not g.set_crew_watch("flagship",50,25):return fail("after battle")
	if not await steer_to(56,Game.Harbors.berth(56)):return false
	if not checkpoint("freedom"):return false
	return await ending()

func ending()->bool:
	if not await enter(1):return false
	if g.sailors>61 and not g.dismiss_sailors(g.sailors-61):return fail("dismiss")
	if g.sailors<60 and not g.hire_sailors(60-g.sailors):return fail("reserve")
	if not await along([57,0]) or not await room(7):return false
	if not g.finale.is_complete() or not checkpoint("ending"):return fail("ending")
	if not verify_chapters():return false
	return await credits()

# On deck the combatants and the meaning of a card come from the fleet
# engine. Use only the public snapshot. Never read the next draw or the
# opponent's hidden hand. A surviving crew can also elect to fight at range.
const Deck=preload("res://uw2_core/combat/deck_duel_engine.gd")

func deck_card(state:Dictionary)->int:
	# Optional, reproducible tactic using only the cards visible to the player.
	if "--high-card" in options:
		var highest:=0
		for index in state.cards.size():
			if state.cards[index].value>state.cards[highest].value:highest=index
		note("DECK %d %s %s %s"%[state.round,state.phase,state.stamina,state.cards[highest]])
		return highest
	var attack:bool=state.phase=="attack"
	var opponent:Dictionary=state.enemy
	var cuts:Array=Deck.CPU_DEFENSE[mini(int(opponent.armor/20.0),3)] if attack else Deck.CPU_ATTACK[opponent.family]
	var weights:=[int(cuts[0]),int(cuts[1])-int(cuts[0])+1,9-int(cuts[1])]
	var striker:Dictionary=state.player if attack else opponent
	var guard:Dictionary=opponent if attack else state.player
	var strength:=minf(100,(3*striker.fencing+striker.courage)/4.0)
	var resistance:=minf(40,(3*mini(guard.fencing,20)+guard.courage)/4.0)
	var cover:=minf(40,resistance*(30+mini(guard.armor,70))/100.0)
	var best:=-INF
	var choice:=-1
	for index in state.cards.size():
		var card:Dictionary=state.cards[index]
		var score:=0.0
		for other in 3:
			var blow:int=card.type if attack else other
			var parry:int=other if attack else card.type
			var factor:=Deck.matchup(blow,parry)
			if factor==4:continue
			var bonus:=minf(80,Deck.WEAPON_POWER[striker.family][blow]*striker.weapon/2.0)
			var power:=minf(100,strength*(20+bonus)/100.0)
			var damage:=power*100.0/(1.0+factor*(power+cover))+maxf(0.0,striker.fencing-1)*0.5
			var scale:float=(7.0+card.value)/13.0 if attack else 13.0/(7.0+card.value)
			score+=weights[other]*damage*scale*(1.0 if attack else -1.0)
		if score>best:
			best=score
			choice=index
	note("DECK %d %s %s %s"%[state.round,state.phase,state.stamina,state.cards[choice]])
	return choice

func river_command(screen,state,ship)->String:
	if not state.duel.is_empty():
		return "card_"+str(deck_card(state.duel))
	if ship.acted:return "end_turn"
	var engine=screen._engine
	var target=state.ships[state.enemy_ids[0]]
	if "--at-range" in options and "fire_0" in screen._commands:return "fire_0"
	if "board_0" in screen._commands:return "board_0"
	var seen=[ship.cell]
	var least=engine.hex_distance(ship.cell,target.cell)
	var choice="end_turn"
	for reach in engine.reachable(ship.id):
		if reach.cell in seen:continue
		seen.append(reach.cell)
		var gap=engine.hex_distance(reach.cell,target.cell)
		if gap<least:
			least=gap
			choice="move_"+str(seen.size())
	if choice=="end_turn":
		if "fire_0" in screen._commands:return "fire_0"
		for other in screen._commands:
			if other.begins_with("fire_") or other.begins_with("board_"):return other
	return choice

func hex_battle()->bool:
	var screen=host._negotiated_battle
	var tag="river" if g.finale.is_battle() else "wave"+str(g.massawa.battles_completed)
	await settle(2)
	await snap(tag)
	for i in 150:
		var engine=screen._engine
		var state=engine.snapshot()
		var ship=state.ships[state.player_ids[0]]
		if not state.outcome.is_empty():
			combat_results.append(tag+" "+state.outcome)
			note("WAVE "+tag+" "+state.outcome)
			await snap(tag+"_end")
			if state.outcome not in ["retreat","win"]:return fail("battle "+state.outcome)
			screen._act("fleet_finish")
			await settle(3)
			if is_instance_valid(host._port_popup) and not await wait_modal():return false
			return not is_instance_valid(host._negotiated_battle) or fail("battle settlement")
		var command="end_turn"
		if tag=="river":command=river_command(screen,state,ship)
		elif "retreat" in screen._commands:command="retreat"
		elif not ship.acted:
			var seen=[ship.cell]
			var least=engine._edge_distance(ship.cell)
			for reach in engine.reachable(ship.id):
				if reach.cell in seen:continue
				seen.append(reach.cell)
				var edge=engine._edge_distance(reach.cell)
				if edge<least:
					command="move_"+str(seen.size())
					least=edge
		note("HEX "+str(ship.cell)+" "+command+" "+str(ship.crew)+" crew "+str(ship.hull)+" hull")
		if command not in screen._commands:return fail("bad move")
		# A live order can play several ships before the new command list
		# is ready. Wait for the same unlock as a normal controller input.
		await screen._act(command)
		await settle(1)
		if not is_instance_valid(screen) or screen.presenting():return fail("turn did not unlock")
	return fail("battle too long")

func resume_helm()->bool:
	for step in 240:
		trace_stages()
		if is_instance_valid(host.sea):host.sea.set_physics_process(false)
		if g.voyage_lost:
			note("LOSS at "+str(g.pursuit.stage)+" cue "+host.music.current)
			await snap("lost")
			return fail("lost at sea")
		if is_instance_valid(host._negotiated_battle):
			if not await hex_battle():return false
			continue
		if g.finale.is_sea_scene():
			if g.finale.actions().is_empty():return fail("no river actions")
			var order=g.finale.actions()[0].id
			trace_page(order)
			if g.finale.page in [0,1]:await snap(g.finale.scene+str(g.finale.page))
			host._act(order)
			pages+=1
			await settle(2)
			continue
		if g.massawa.is_sea_scene():
			var order=g.massawa.actions()[0].id
			trace_page(order)
			if g.massawa.page==0:await snap(g.massawa.scene)
			host._act(order)
			pages+=1
			await settle(2)
			continue
		if not g.pursuit.is_sea_scene():
			await settle(2)
			return is_instance_valid(host.sea) and not host.sea.dialogue_paused or fail("missing helm")
		var cmd=g.pursuit.actions()[0].id
		if g.pursuit.in_duel():cmd="card_"+str(best_card(g.pursuit.duel.snapshot()))
		if cmd=="take_prize":cmd="leave_prize"
		note("SEA "+g.pursuit.scene+" "+cmd)
		trace_page(cmd)
		host._act(cmd)
		pages+=1
		await settle(2)
	return fail("sea loop")

func job_range(day:int)->int:
	return 55 if day<15 else (92 if day<40 else 190)
