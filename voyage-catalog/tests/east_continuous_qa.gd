extends "res://tests/east_performance_qa.gd"
## Pilot sends headings to the live MD helm. No edits to position, supplies,
## weather, crew, date, story steps or money. Facilities use campaign actions.
const EpilogueView=preload("res://epilogue_view.gd")
const Finder=preload("res://sea_pursuit.gd")
const Motion=preload("res://jp_sea_motion.gd")
var finder:=Finder.new()
var helm_frames:=0
var pulse_ticks:=0
var goal:=-1
var calls:=0
var pilot_day:=-1
var pick_path:=0
# --flip=m1,b11 changes named decisions only. Deferral uses --again.
var flip_choices:=PackedStringArray()
var via_cape:="--cape" in OS.get_cmdline_user_args()
var start_ms:=0
var record:FileAccess
var supplied:=0
var pad_mode:=false
var pad_presses:=0
# A live route lets the engine tick the helm, stages and credits. Player actions
# must come from viewport input. The deterministic fixture paths remain available.
var live_route := false

func escort_orders() -> bool:
	if live_route: return failure("no escort menu driver")
	host._render()
	await settle()
	host._act("sail")
	await settle()
	if not is_instance_valid(host._port_popup) or host._port_popup.name!="EscortOrders":return failure("escort order")
	host._port_popup.find_child("EscortSortie",true,false).pressed.emit()
	await settle()
	return true

func return_to_street() -> bool:
	if not live_route:return host.game.act("back") or host.game.act("to_street")
	for i in 6:
		if is_instance_valid(host._east_page):return true
		if is_instance_valid(host.port_ui) and host.get_node("VoyageGamepad")._walking():return true
		await press_button(JOY_BUTTON_B)
		await settle(8)
	return false

func repair_flagship() -> bool:
	if live_route:return failure("no shipyard driver")
	return host.game.act("fleet_yard_repair")

func take_medicine(item,sea) -> bool:
	if live_route:return failure("no item menu driver")
	return host.game.use_sea_consumable(item,sea._ship)


func key(code:Key)->void:
	if not pad_mode:
		await super.key(code)
		return
	assert(code in [KEY_RIGHT,KEY_ENTER])
	await press_button(JOY_BUTTON_DPAD_RIGHT if code==KEY_RIGHT else JOY_BUTTON_A)

# Routes use A/B for logical accept/back. Convert once at the hardware
# boundary so the normal PC run sends Circle to accept and Cross to back.
func physical_button(code: JoyButton) -> JoyButton:
	if code in [JOY_BUTTON_A, JOY_BUTTON_B] and host.get_node("VoyageGamepad").circle_accept:
		return JOY_BUTTON_B if code == JOY_BUTTON_A else JOY_BUTTON_A
	return code

func send_pad_pair(code:JoyButton)->void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=7
		e.button_index=physical_button(code)
		e.pressed=down
		root.push_input(e,true)
	pad_presses+=1

func press_button(code:JoyButton)->void:
	send_pad_pair(code)
	await settle(3)
	# The MD cancel shortcut pulses the negative hand twice (18 ticks).
	# Wait for that visible feedback, never for the desired game state.
	var until := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < until:
		var hands = preload("res://md_gestures.gd").focused(host)
		if hands == null or not hands.cancelling: break
		await process_frame

func pad_choose(target:Button)->bool:
	if not is_instance_valid(target) or not target.is_visible_in_tree() or target.disabled:return false
	if target.has_meta("md_hands") and root.gui_get_focus_owner() != target:
		await press_button(JOY_BUTTON_DPAD_LEFT if target.get_index() == 0 else JOY_BUTTON_DPAD_RIGHT)
		if root.gui_get_focus_owner() != target: return false
	var board = host._east_page._chart if host._east_page is Conflict else null
	var chart_focus: bool = is_instance_valid(board) and not is_instance_valid(board._inspection) and board.is_ancestor_of(target)
	var popup: Control = host._port_popup
	# Paged documents and the officer roster reserve shoulder keys for
	# changing sections. The D-pad navigates actions within the active page.
	var paged := is_instance_valid(popup) and popup.is_ancestor_of(target) and (
		popup.find_child("OfficerAssignmentPanel", true, false) != null or popup.find_child("ReadingTabs", true, false) != null or popup.find_child("JournalScroll", true, false) != null)
	if paged: board = popup
	if chart_focus or paged:
		var here := root.gui_get_focus_owner()
		if not is_instance_valid(here): return false
		var pending: Array[Control] = [here]
		var paths := {here: []}
		while not pending.is_empty() and not paths.has(target):
			var control: Control = pending.pop_front()
			for direction in [[SIDE_LEFT, JOY_BUTTON_DPAD_LEFT], [SIDE_RIGHT, JOY_BUTTON_DPAD_RIGHT],
					[SIDE_TOP, JOY_BUTTON_DPAD_UP], [SIDE_BOTTOM, JOY_BUTTON_DPAD_DOWN]]:
				var neighbor := control.find_valid_focus_neighbor(direction[0])
				var skipped := {}
				while neighbor is BaseButton and neighbor.disabled:
					if skipped.has(neighbor): break
					skipped[neighbor] = true
					neighbor = neighbor.find_valid_focus_neighbor(direction[0])
				if neighbor is BaseButton and neighbor.disabled: continue
				if is_instance_valid(neighbor) and board.is_ancestor_of(neighbor) and not paths.has(neighbor):
					paths[neighbor] = paths[control] + [direction[1]]
					pending.append(neighbor)
		if not paths.has(target):
			note("NO D-PAD PATH "+str([here,target,paths.size()]))
			return false
		for code in paths[target]: await press_button(code)
		if root.gui_get_focus_owner() != target:
			note("D-PAD PATH "+str([here,target,paths[target],root.gui_get_focus_owner()]))
			return false
		await press_button(JOY_BUTTON_A)
		return true
	for cycle in 30:
		if root.gui_get_focus_owner()==target:
			await press_button(JOY_BUTTON_A)
			return true
		await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	return false

func pad_chart_order(board, action: String) -> bool:
	var entries: Array = board._state.actions.filter(func(order): return order.id == action)
	if entries.is_empty(): return false
	var order: Dictionary = entries[0]
	var cells: Array = board._cursor_orders.keys().filter(func(cell): return board._cursor_orders[cell].id == action)
	if order.has("cell"): cells = [order.cell]
	if cells.is_empty(): return false
	if not board.is_cursor_active() and not await pad_choose(board._command_tabs.get_node("MoveTab")): return false
	var target: Vector2i = cells[0]
	var position: Vector2 = board._project_cell(target, Vector2.ZERO, 1.0)
	for move in 12:
		var current: Vector2i = board._cursor_cell
		if current == target:
			if board._cursor_orders.get(current,{}).get("id","") != action: return false
			if live_route and action.begins_with("board_") and (not board.is_cursor_active() or not board._cursor_status.text.contains("接舷")):
				return failure("boarding confirmation missing")
			await press_button(JOY_BUTTON_A)
			return true
		var origin: Vector2 = board._project_cell(current, Vector2.ZERO, 1.0)
		var nearest := origin.distance_squared_to(position)
		var axis := Vector2.ZERO
		for face in 6:
			var step: Vector2i = board.Battle.Tactics.step(current, face)
			if not board._can_point_at(step): continue
			var point: Vector2 = board._project_cell(step, Vector2.ZERO, 1.0)
			var distance := point.distance_squared_to(position)
			if distance < nearest:
				nearest = distance
				axis = (point - origin).sign()
		if order.has("path"):
			var walked: int = board._cursor_orders.get(current,{}).get("path",[]).size()
			if walked >= order.path.size(): return false
			var next: Vector2i = board.Battle.Tactics.step(current, order.path[walked])
			axis = (board._project_cell(next,Vector2.ZERO,1.0)-origin).sign()
		if axis.is_zero_approx(): return false
		# Each diagonal component stays below the dead zone until both arrive.
		var nudge := axis * (0.25 if axis.length_squared() > 1.0 else 0.7)
		# A pursuit can interrupt the crossing with the helm still held.
		# Release it before the first movement on the battle map.
		for vector in [Vector2.ZERO, nudge, Vector2.ZERO]:
			for component in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
				var event := InputEventJoypadMotion.new()
				event.device = 7
				event.axis = component
				event.axis_value = vector[component]
				root.push_input(event, true)
		await settle(1)
		if board._cursor_cell == current:
			note("CURSOR blocked "+str([current,target,nudge,host.get_node("VoyageGamepad").held]))
			return false
	return false


func order_from_pad(model,board,action:String)->bool:
	var matches:Array=model.actions().filter(func(a):return a.id==action)
	if matches.is_empty():return false
	var order:Dictionary=matches[0]
	if board._cursor_only(order):
		return await pad_chart_order(board,action)
	if action.get_slice("_",0) in ["fire","board","challenge"]:
		if board.is_cursor_active(): await press_button(JOY_BUTTON_B)
		if not await pad_choose(board._command_tabs.get_node("AttackTab")): return false
		if not board._aiming or not board.is_cursor_active(): return false
		var target: Vector2i = board._state.enemy_fleet[int(action.get_slice("_",1))].cell
		for index in board._attacks.size():
			if board._cursor_cell == target: break
			await press_button(JOY_BUTTON_DPAD_RIGHT)
		if board._cursor_cell != target: return false
		for index in board._attacks[target].size():
			if board._cursor_orders[target].id == action:
				if action.begins_with("board_") and "接舷" not in board._cursor_status.text: return false
				await press_button(JOY_BUTTON_A)
				return true
			await press_button(JOY_BUTTON_RIGHT_SHOULDER)
		return false
	if board.is_cursor_active():await press_button(JOY_BUTTON_B)
	var button:Button=board.find_child(action,true,false)
	if not is_instance_valid(button):return false
	if not button.is_visible_in_tree():
		var tab:String=board.COMMAND_TAB_NAMES[board._page_for(order)]
		if not await pad_choose(board._command_tabs.get_node(tab)):return false
	return await pad_choose(button)

func battle(control:Conflict)->void:
	if not pad_mode:
		await super.battle(control)
		return
	var scene_id:=control._scene_id
	await snap(scene_id+"_brief")
	assert(control.find_child("EastConflictBriefing",true,false)!=null)
	await press_button(JOY_BUTTON_A)
	var board=control._chart
	var model=control._model
	assert(is_instance_valid(board))
	if host.md_ui.enabled:
		assert(board._classic_chart())
		assert(board._state.courses.size()==board._state.player_fleet.size()+board._state.enemy_fleet.size())
	await snap(scene_id+"_chart")
	var count:=0
	var sent:=pad_presses
	if board.is_cursor_active(): await press_button(JOY_BUTTON_B)
	assert(await pad_choose(board._command_tabs.get_node("InformationTab")))
	assert(is_instance_valid(board._inspection))
	await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	assert(board._inspection.is_ancestor_of(root.gui_get_focus_owner()))
	await press_button(JOY_BUTTON_A)
	await snap(scene_id+"_inspect")
	await press_button(JOY_BUTTON_B)
	assert(not is_instance_valid(board._inspection))
	assert(root.gui_get_focus_owner().name=="InformationTab")
	assert(await pad_choose(board._command_tabs.get_node("MoveTab")))
	await press_button(JOY_BUTTON_B)
	assert(board._command_page==0 and root.gui_get_focus_owner().name=="MoveTab")
	while model._result.is_empty():
		var action:=_play(model,scene_id)
		var veil:Control=board._map.get_node("CRTMask")
		assert(veil.visible==host.crt)
		if count==0:await snap(scene_id+"_orders")
		assert(await order_from_pad(model,board,action),action)
		while is_instance_valid(board) and board.presenting(): await process_frame
		count+=1
		assert(count<105)
		if count==1:await snap(scene_id+"_fight")
	assert(model._result=="win")
	print("FIGHT ",scene_id," ",count," moves ",model._result," pad inputs ",pad_presses-sent)
	await snap(scene_id+"_won")
	var before:int=host.game.notes.battle_count
	await press_button(JOY_BUTTON_A)
	assert(host._east_page is Stage)
	assert(host.game.notes.battle_count==before+1,scene_id+" recorded once")
	hits+=1

func note(line:String):
	var g=host.game
	var text="%s %d.%02d %s %d %s %s %d %d.%d %s"%[active,g._bank_elapsed_days,g.seville_tick,g.location,
		g.current_port_id(),str(host.sea._ship) if is_instance_valid(host.sea) else "port",
		str([g._water_tenths,g._food_tenths,g._sailors,g._flagship_hull()]),g.balance,g.east.step,g.east.bonds.path.length(),line]
	record.store_line(text)
	record.flush()
	print(text)

func failure(reason:String)->bool:
	if host.game==null:print("SETUP STOP ",reason)
	else:note("STOP "+reason+" "+str(host.game.actions()).left(420))
	quit(2)
	return false

func wait_modal()->bool:
	var g=host.game
	for j in 80:
		if g.voyage_lost:return failure("voyage lost")
		if g.is_at_sea() and is_instance_valid(host._east_page):
			var scene=host._east_page
			if scene is Stage and scene.scene.has("field"):
				var tag:String=scene.scene.field
				var pick:=int("--second-survey" in OS.get_cmdline_user_args())
				var position_before=host.sea.ship_state()
				var fame_before=g.adventure_fame
				if not keep_bank(tag+"_before"):return false
				await watch(scene,tag,pick)
				if host.sea.dialogue_paused or g.east.field.route!=pick:return failure("field entry")
				if position_before!=host.sea.ship_state() or g.adventure_fame!=mini(fame_before+100,50000):return failure("field award")
				if not keep_bank(tag+"_after"):return false
				note("FIELD "+tag+" "+str(g.east.field.save_state()))
				continue
			if not scene is Stage or not scene.scene.has("pursuit"):return failure("unexpected pursuit scene")
			var kind:String=scene.scene.pursuit
			var before=host.sea.ship_state()
			var date=[g._bank_elapsed_days,g.seville_tick,g.balance,g._water_tenths,g._food_tenths]
			if not keep_bank(kind+"_before"):return false
			await watch(scene,kind+"_approach",0)
			if not host._east_page is Conflict or not host.sea.dialogue_paused:return failure("pursuit missing")
			await battle(host._east_page)
			await watch(host._east_page,kind+"_aftermath",0)
			if before!=host.sea.ship_state() or date!=[g._bank_elapsed_days,g.seville_tick,g.balance,g._water_tenths,g._food_tenths]:return failure("pursuit clock/helm drift")
			if host.sea.dialogue_paused or not (g.east.pursuits&Conflict.Pursuit.BITS[kind]):return failure("pursuit flag")
			if not keep_bank(kind+"_after"):return false
			note("ESCAPED "+kind+" "+str(g.east.pursuits))
			continue
		if is_instance_valid(host._port_popup):
			var card=host._port_popup
			var b=root.gui_get_focus_owner()
			if card.name in ["StormWarning","StormHit"] and card.find_child("CalmStorm",true,false):
				# The missing ship letter requires first-hand storm damage in the
				# Indian Ocean. Decline only the first warning on the way to Cochin.
				var risk:bool = card.name=="StormWarning" and goal==82 and g._flagship_hull()>35 \
					and "--lost-ship" in OS.get_cmdline_user_args() and not "--grain" in OS.get_cmdline_user_args() \
					and not g.merchant_board.state.world.voyage.seen.has("E03")
				if not risk: b=card.find_child("CalmStorm",true,false)
				else: note("COCHIN ride out first wave")
			if card.name=="PortDockConfirm":
				b=card.find_child("ConfirmPortDock" if host.sea._nearby_port()==goal else "CancelPortDock",true,false)
			if not (b is Button) or not card.is_ancestor_of(b):
				for child in card.find_children("*","Button",true,false):
					if not child.disabled and child.is_visible_in_tree():
						b=child
						break
			if not b is Button:return failure("no focus "+str(card.name))
			if j==0 or j>4:note("NOTICE "+str(card.name)+" "+b.text)
			if card.name=="StormHit":await snap("storm_"+str(helm_frames))
			if pad_mode:
				if not await pad_choose(b):return failure("popup button unavailable")
			else:
				b.grab_focus()
				await key(KEY_ENTER)
			continue
		if is_instance_valid(host._sea_dialogue):
			await key(KEY_ENTER)
			continue
		if is_instance_valid(host.sea) and host.sea.dialogue_paused:
			await settle(1)
			continue
		return true
	return failure("modal stuck")

func enter(slot:int)->bool:
	var g=host.game
	if g._open_facility_slot()==slot:return true
	if g.location.ends_with("_room") or g._open_facility_slot()>=0:
		if not g.act("back") and not g.act("to_street"):return failure("no exit")
	if g.location=="regional_pier":
		if not g.act("enter_harbor_town"):return failure("no town")
	var action="door_"+str(slot)
	if g.location=="square":action=Game.LISBON_SLOTS.find_key(slot)
	if not g.act(action):return failure("entry "+str(action))
	if g._denied_facility_slot>=0:
		if not g.act("wait_open"):return failure("wait")
	return g._open_facility_slot()==slot or failure("closed "+str(slot))

func buy_lot(good:int,qty:int)->bool:
	return host.game.trade(good,true,qty,0)

func sell_lots()->bool:
	return host.game.act("sell_all_cargo")

func unload_at_counter()->bool:
	var g=host.game
	if g.ship_manifest(0).is_empty():return true
	var total=g.sell_all_cargo_preview()
	var previous:=int(g.balance)
	# Keep the callback, cash movement and manifest as three independent
	# observations. The callback alone cannot prove the sale was posted.
	var unloaded=await sell_lots()
	var expected_balance:=previous+int(total.total_gold)
	var actual_balance:=int(g.balance)
	var remaining:Dictionary=g.ship_manifest(0).duplicate(true)
	if typeof(unloaded)!=TYPE_BOOL or unloaded!=true:
		return failure("sale callback "+str([typeof(unloaded),unloaded,expected_balance,actual_balance,remaining]))
	if actual_balance!=expected_balance:return failure("sale balance "+str([previous,total,expected_balance,actual_balance]))
	if not remaining.is_empty():return failure("sale manifest "+str(remaining))
	note("SOLD %d units %d gold"%[total.total_boxes,total.total_gold])
	return true

func commerce(dest:int,keep:int,reserve:=500,min_cash:=450)->bool:
	var g=host.game
	var origin=g.current_port_id()
	if not await enter(0):return false
	var unloaded:bool=await unload_at_counter()
	if not unloaded:return false
	if dest<0:return true
	var best:=purchase_plan(g,origin,dest,keep,reserve,min_cash)
	if best.is_empty():return true
	var money_before:=int(g.balance)
	var complete:bool=await buy_lot(best.item,best.count)
	if not complete:return failure("buy")
	var actual:=money_before-int(g.balance)
	note("BUY %d %s cost %d expected +%d"%[best.count,g.MARKET_DATA.data.names[best.item],actual,int(best.gain)+int(best.cost)-actual])
	return true

func purchase_plan(g,origin:int,dest:int,keep:int,reserve:int,min_cash:int)->Dictionary:
	var there=g.economy.port_state(dest)
	var spare=g.ship_hold_space(0)
	for item in ["food","water"]:
		spare-=maxi(0,ceili(float(keep*10-g.ship_supply(0,item))/10.0))
	var best:={}
	var profit=0
	for id in g.market_rates.RULES.data.ports[origin].offers:
		var good=int(id)
		if good==44:continue
		var cost=g.market_price(good,true)
		if cost<=0:continue
		var price=g.market_rates.price(dest,good,false,int(there.commerce),false)
		var b=g.trade_quote(good,true,mini(spare,floori(float(g.balance-reserve)/cost)),0)
		if b.units<=0 or b.cash_after<min_cash:continue
		var gain=price*b.units-b.total
		if gain>profit:
			best={"item":good,"count":int(b.units),"cost":int(b.total),"gain":gain}
			profit=gain
	return best

func gear(want:int):
	var g=host.game
	if g.inventory.count(Game.Outfitter.STORM_OIL)>=want or g.balance<1700:return true
	if not await enter(9):return false
	while g.inventory.count(Game.Outfitter.STORM_OIL)<want and g.balance>=1700:
		var before=g.balance
		if not g.act("outfit_buy_42") or g.balance==before:return failure("no oil "+str(g.facility_steps()))
	note("OIL "+str(g.inventory.count(Game.Outfitter.STORM_OIL)))
	return true

func equip(dest:int,keep:int):
	var g=host.game
	if g._flagship_hull() * 2 < g._flagship_hull_max() and g.facility_steps().has(2):
		if not await enter(2): return false
		var repair = g.fleet_yard_quote("flagship", "repair", 0, 0, "")
		if not repair.is_empty() and repair.price <= g.balance:
			if not await repair_flagship(): return failure("flagship repair")
			note("REPAIRED flagship")
	if g.current_port_id() in [94,85,27,3,48,20]:
		if not g.ship_manifest(0).is_empty():
			if not await commerce(-1,0):return false
		var want=mini(5,maxi(1,floori(float(g.balance-1000)/1150.0)))
		if not await gear(want):return false
	if keep>0 or not g.ship_manifest(0).is_empty():
		if not await commerce(dest if keep>0 else -1,keep):return false
	return true

func prepare_target(dest:int,keep:=0)->bool:
	if not await equip(dest,keep):return false
	return await navigate(dest)

func departure(dest:int)->bool:
	var g=host.game
	var start=g.current_port_id()
	if not g.at_supply_pier():
		if not await enter(3):return false
	if not g.at_supply_pier():return failure("pier")
	var plan=g.full_supply_quote()
	if calls < 10: note("STOW "+str([g._fleet_class,g.hold_capacity(),g.ship_hold_space(0),plan,g.crew_morale]))
	var starting_balance := int(g.balance)
	var short_escort_leg: bool = g.captain_id == "ming" and g.east.step==1 and dest==130
	var reserve := Game.East.MING_FIRST_BATTLE_GOLD if short_escort_leg else 0
	var budget := maxi(0, starting_balance - reserve)
	var local_trading:bool=g.captain_id=="ming" and g.east.step==1 and dest!=130
	if not local_trading and not plan.loads.is_empty() and plan.cost <= budget:
		if not g.fill_stores(plan):return failure("supplies "+str(plan))
	elif not plan.loads.is_empty():
		var pair_price := maxi(1, g.supply_price("water") + g.supply_price("food"))
		var target := mini(25, mini(floori(float(budget) / pair_price), floori(float(g.ship_hold_space(0)) / 2)))
		for kind in ["water", "food"]:
			var quantity := target - floori(float(g.ship_supply(0, kind)) / 10)
			if quantity > 0 and not g.resupply(kind, quantity):
				return failure("partial supplies " + kind)
	var bill := starting_balance - int(g.balance)
	supplied += bill
	if not g.act("sail"):return failure("departure "+g.departure_notice)
	host._act("confirm_sail")
	return await check_castoff(start,dest,bill)

func check_castoff(start:int,dest:int,bill:int)->bool:
	var g=host.game
	var campaign_afloat:bool=g.is_at_sea()
	var sea_mounted:bool=is_instance_valid(host.sea)
	if not campaign_afloat or not sea_mounted:
		note("STATE "+str([campaign_afloat,sea_mounted,g.is_at_sea(),is_instance_valid(host.sea),host.sea==null,g._bank_elapsed_days,g.seville_tick,g.captain_id]))
		note("DISPATCH "+str([host.game==g,g.location,host.game.location,host.page,host.sea,host.notice,host._live_stage,host._interior,host._port_popup,g.campaign.scene,g.voyage_lost,g.fleet_battle]))
		await snap("departure_trouble")
		return failure("departure failed")
	if not live_route:host.sea.set_physics_process(false)
	await settle(3)
	goal=dest
	note("DEPART %d to %d MD %s stores %d"%[start,dest,host.sea.md_interface,bill])
	if host.music.current!=host.music.EAST_THEMES.get(active,"sea_"+active) or (gpu and not host.music.stream):return failure("sea music")
	if not host.sea.md_interface or host.sea.voyage_model!=g:return failure("MD helm")
	if host.sea._nearby_port()!=start:return failure("wrong start "+str(host.sea._nearby_port()))
	return true

var stick_changes:=0

func steer(sea,heading:Vector2)->bool:
	if not pad_mode:
		sea.set_gamepad_course(heading)
		return true
	# The two joystick axes travel independently through the viewport.
	# Centre them before a new command so a dismissed sheet leaves no held axis.
	for course in [Vector2.ZERO,heading]:
		for axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			var input:=InputEventJoypadMotion.new()
			input.device=7
			input.axis=axis
			input.axis_value=course[axis]
			root.push_input(input,true)
	stick_changes+=1
	return sea._gamepad_course.is_equal_approx(heading.normalized()) or failure("stick command "+str(heading)+" received "+str(sea._gamepad_course))

func dock_command(dest:int)->bool:
	if not pad_mode:
		host._prompt_port_dock(dest,host.sea.PORTS.data[dest].name)
		return true
	await press_button(JOY_BUTTON_A)
	if not is_instance_valid(host._port_popup):return failure("sea menu absent")
	var sail=host._port_popup.find_child("sail",true,false)
	if not await pad_choose(sail):return failure("sail cross")
	if not is_instance_valid(host._command_grid):return failure("sail page absent")
	var land:Button
	for child in host._command_grid.get_children():
		if child is Button and child.text=="入港":land=child
	if not await pad_choose(land):return failure("dock action absent")
	if host.sea.nearby_village<0:
		if not is_instance_valid(host._port_popup) or host._port_popup.name!="PortDockConfirm":return failure("single port confirmation")
		if calls==0:await snap("first_dock")
		return true
	if not is_instance_valid(host._sea_commands_panel):return failure("landfall panel")
	var choice=host._sea_commands_panel.find_child("TravelDestination%d"%dest,true,false)
	if calls==0:await snap("first_dock")
	if not await pad_choose(choice):return failure("no destination "+str(dest))
	if not is_instance_valid(host._port_popup) or host._port_popup.name!="PortDockConfirm":return failure("missing confirmation")
	return true

# A neutral trader can be intercepted without requesting a battle. Steer
# to a legal edge with ordinary orders, preserving damage and elapsed time.
func evade_patrol()->bool:
	var game=host.game
	var encounter:String=game.merchant_board.state.engagement.get("id","")
	if not encounter.begins_with("living/pirate/") and not encounter.begins_with("living/reprisal/"):
		return await resume_helm()
	note("INTERCEPT "+encounter)
	for attempt in 96:
		var state:Dictionary=game.fleet_battle.snapshot()
		if not state.result.is_empty():
			if state.result=="loss":return failure("lost patrol encounter")
			note("PATROL "+state.result+" turn "+str(state.turn))
			if live_route:return failure("patrol needs settlement control")
			host._act("fleet_finish")
			if is_instance_valid(host.sea):host.sea.set_physics_process(false)
			await settle(2)
			return (game.fleet_battle==null and is_instance_valid(host.sea) and not game.voyage_lost) or failure("patrol settlement")
		var order:="hold"
		var best:=10000
		for action in state.actions:
			if action.id in ["retreat","decline_challenge","head_move_north"]:
				order=action.id
				break
			if not action.has("cell"):continue
			var cell:Vector2i=action.cell
			var distance:=mini(mini(cell.x,31-cell.x),mini(cell.y,30-cell.y))
			var score:int=distance*100-Game.NavalBattle.Tactics.distance(state.enemy.cell,cell)
			if score<best:
				best=score
				order=action.id
		if not state.actions.any(func(row):return row.id==order):return failure("missing patrol command")
		if live_route:return failure("patrol needs map controls: "+order)
		host._act(order)
		await settle(2)
	return failure("patrol limit")

func resume_helm()->bool:
	return failure("unexpected sea view change")

func navigate(dest:int)->bool:
	if not await departure(dest):return false
	return await steer_to(dest,Game.Harbors.berth(dest))

# A voyage may stop at a named village or the water alongside a treasure.
# Route to that cell with the same collision, supply and storm simulation.
func steer_to(dest:int,berth:Vector2)->bool:
	var g=host.game
	var sea=host.sea
	goal=dest
	var origin=Vector2i(sea._ship.floor())
	var route=finder._find_route(origin,Vector2i(berth.floor()))
	if route.is_empty() and origin!=Vector2i(berth.floor()):return failure("route to "+str(berth))
	var old:Vector2=sea._ship
	var heading:=Vector2.ZERO
	var since_change=0
	var underway_stall:=0
	var first=helm_frames
	var last_tick=-1
	var ticks:=0
	note("ROUTE "+str(route.size())+" to "+str(berth))
	while g.is_at_sea():
		if is_instance_valid(host._port_popup) or is_instance_valid(host._sea_dialogue) or g.voyage_lost or sea.dialogue_paused:
			if not await wait_modal():return false
			if not g.is_at_sea():break
		if dest<0 and Vector2i(sea._ship.floor())==Vector2i(berth.floor()):
			return steer(sea,Vector2.ZERO)
		if dest>=0 and sea._nearby_port()==dest:
			if not steer(sea,Vector2.ZERO):return false
			if not await dock_command(dest):return false
			if not await wait_modal():return false
			if not g.is_at_sea():break
			return failure("landfall")
		if g.sea_health.scurvy and Game.Outfitter.LIME_JUICE in g.inventory:
			if not await take_medicine(Game.Outfitter.LIME_JUICE,sea) or g.sea_health.scurvy:return failure("lime")
			note("LIME used, remaining "+str(g.inventory.count(Game.Outfitter.LIME_JUICE)))
		if g.sailing_weather.storm and not g.sailing_weather.storm_pending and Game.Outfitter.STORM_OIL in g.inventory:
			if not await take_medicine(Game.Outfitter.STORM_OIL,sea):return failure("oil")
			note("OIL used, remaining "+str(g.inventory.count(Game.Outfitter.STORM_OIL)))
		var pos=Vector2i(sea._ship.floor())
		# A heavily laden hull can take over 420 frames per tile in a
		# headwind. Check sub-tile progress instead of the rounded cell.
		if not old.is_equal_approx(sea._ship):
			old=sea._ship
			since_change=0
		# The MD hull crosses from 0 to 2158 and vice versa. The 1x1 path
		# search includes cell 2159, which the live 2x2 ship cannot occupy.
		if not route.is_empty() and route.back().x==2159 and pos.x in [0,2158]:
			while not route.is_empty() and route.back().x==2159:route.pop_back()
		while not route.is_empty() and route.back()==pos:route.pop_back()
		if route.is_empty():return failure("at berth but no port")
		if finder.distance(pos,route.back())>1 and not (pos.x in [0,2158] and route.back().x in [0,2158]):
			route=finder._find_route(pos,Vector2i(berth.floor()))
			if route.is_empty():return failure("off route")
		var delta:Vector2i=route.back()-pos
		delta.x=wrapi(delta.x,-1080,1080)
		heading=Vector2(delta).sign()
		# Hidden GPU windows can receive a pause when another window
		# opens. Dispatch the normal resume notification to this test
		# instance only. Do not simulate elapsed days or move the ship.
		if sea._application_suspended:
			note("HELM_RESUME "+str(helm_frames))
			sea.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		if not sea._gamepad_course.is_equal_approx(heading.normalized()) and not steer(sea,heading):return false
		if live_route:
			if not sea.is_physics_processing():return failure("helm not running")
			await process_frame
		else:sea._physics_process(1.0/60.0)
		if g.is_at_sea() and host.sea!=sea:
			if g.fleet_battle!=null:
				if not await evade_patrol():return false
			elif not await resume_helm():return false
			sea=host.sea
		helm_frames+=1
		since_change+=1
		underway_stall=0 if since_change==1 or g.sailing_weather.strength==0 else underway_stall+1
		if last_tick!=g.seville_tick:
			last_tick=g.seville_tick
			ticks+=1
			pulse_ticks+=1
			if g._bank_elapsed_days!=pilot_day:
				pilot_day=g._bank_elapsed_days
				note("SAIL %d left %d"%[dest,route.size()])
		# A becalmed sailing vessel can sit still for several calendar days.
		# Keep ticking stores and weather. A nonzero speed with no motion is
		# still a blockage, and the leg always has a finite time budget.
		if since_change==420 or (since_change>420 and since_change%480==0):
			note("STALL %d wind %d strength %d sails %d speed %d"%[since_change,g.sailing_weather.direction,g.sailing_weather.strength,sea.sail_level,g.sailing_knots(Game.SailingWeather.heading(heading),sea._ship)])
		if since_change>3600 or underway_stall>420 or helm_frames-first>120000:return failure("stuck "+str(sea._ship)+" -> "+str(route.back())+" paused "+str(sea._application_suspended)+" visible "+str(sea.is_visible_in_tree())+" "+str(sea._hint.text))
		if helm_frames-first==121 and g.is_at_sea() and calls%4==0 and not sea.dialogue_paused:
			if not keep_bank("sea_%04d_%d_%07d"%[calls,dest,helm_frames]):return false
		if not live_route and helm_frames%120==0:await process_frame
	await settle(3)
	if g.current_port_id()!=dest:return failure("wrong arrival")
	calls+=1
	note("DOCK %d frames %d ticks %d"%[dest,helm_frames-first,ticks])
	return true

func cross_road()->bool:
	if not await enter(3):return false
	host._cross_isthmus(false)
	await settle()
	return host.game.current_port_id()==46 or failure("isthmus")

func passage(dest:int)->bool:
	var g=host.game
	var from=g.current_port_id()
	var legs=[dest]
	match [from,dest]:
		[136,86]:legs=[94,95,86]
		[131,86]:legs=[94,95,86]
		[99,98]:legs=[94,98]
		[130,99]:legs=[94,99] if g.captain_id=="urano" else [99]
		[92,0]:legs=[85,68,70,102,61,59,63,57,0]
		[0,29]:legs=[27,29]
		[85,0]:legs=[68,70,102,61,59,63,57,0]
		[29,86]:legs=[27,0,57,63,59,61,102,70,68,85,92,82,86]
		[86,94]:legs=[95,94]
		[86,92]:legs=[82,92]
		[0,85]:legs=[57,63,59,61,102,70,68,85]
		[0,86]:legs=[57,63,59,61,102,70,68,85,92,82,86]
		[86,0]:legs=[82,92,85,68,70,102,61,59,63,57,0]
		[92,136]:legs=[86,95,94,136]
		[0,44]:legs=[57,48,44]
		[44,50]:legs=[50]
	for p in legs:
		from=g.current_port_id()
		var reserve=0
		if g.east.step in [10,11] and [from,p] in [[82,86],[86,82]]:reserve=20
		if from in [94,131,130,98,99,135,136,95] and p in [94,99,130,135,136,98,95,131]:reserve=19
		if from in [85,82,92] and p in [85,82,92]:reserve=15
		if from in [0,57,59,63,48,44] and p in [0,57,59,63,48,44] and [from,p]!=[57,48]:reserve=25
		if from==44 and p==50:reserve=25
		if not await prepare_target(p,reserve):return false

	return true

# Optional whole menu path. Never load or replace a slot from the title.
func start_route(id:String)->bool:
	if "--from-title" not in OS.get_cmdline_user_args():
		host._start_game(id)
		return true
	if not pad_mode or host.page!="title" or not host.md_ui.enabled:return false
	await snap("menu_intro")
	await press_button(JOY_BUTTON_START)
	if host.md_ui.title_step!=host.md_ui.TitleStep.PROMPT:return false
	await press_button(JOY_BUTTON_START)
	if host.md_ui.title_step!=host.md_ui.TitleStep.MENU:return false
	await snap("menu_new")
	await press_button(JOY_BUTTON_A)
	if host.page!="select":return false
	var grid=host.find_child("CaptainFiles",true,false)
	if not grid or grid.get_child_count()!=8:return false
	var seat=host.Profiles.ROWS.keys().find(id)
	if seat<0:return false
	if seat>=4:await press_button(JOY_BUTTON_DPAD_DOWN)
	for i in seat%4:await press_button(JOY_BUTTON_DPAD_RIGHT)
	var focus=root.gui_get_focus_owner()
	if not focus or focus.get_parent().name!=id:return false
	await snap("menu_select")
	await press_button(JOY_BUTTON_A)
	if not is_instance_valid(host._port_popup):return false
	await snap("menu_profile")
	await press_button(JOY_BUTTON_A)
	await press_button(JOY_BUTTON_B)
	await snap("menu_confirm")
	await press_button(JOY_BUTTON_A)
	if host.page!="play" or host.game.captain_id!=id:return false
	print("FROM_TITLE ",id," ",host.game.captain_name)
	return true

func extra_sailing()->bool:
	if not await departure(50):return false
	var home=Game.Harbors.berth(50)
	var route=finder._find_route(Vector2i(home),Vector2i(Game.Harbors.berth(44)))
	if route.size()<16:return failure("short route")
	if not await steer_to(-1,Vector2(route[-16])):return false
	await snap("extra_sea")
	if not await steer_to(50,home):return false
	note("RETURN after postponing the sign")
	return not host.game.east.deferred or failure("did not clear deferral")

# In addition to the small model snapshots, save with the real menu code.
# Use a separate reviewer bank in the session directory, never a player's file.
func keep_bank(label:String)->bool:
	if "--banks" not in OS.get_cmdline_user_args():return true
	if not host._save("review"):return failure("save bank "+label)
	var banks:Array=host.slots.candidates("review",true)
	if banks.is_empty():return failure("missing bank "+label)
	var last:Dictionary=banks.front()
	if last.game.captain_id!=active or last.game.location!=host.game.location:return failure("wrong bank "+label)
	if host.game.is_at_sea() and not host.game.has_reached_ending() and last.sea.is_empty():return failure("missing helm "+label)
	var folder:=out+"/banks"
	DirAccess.make_dir_recursive_absolute(folder)
	var stream:=FileAccess.open(folder+"/"+label+".json",FileAccess.WRITE)
	if not stream:return failure("copy "+label)
	stream.store_string(last.contents)
	stream.close()
	return true

func voyage(id:String,limit:int)->bool:
	active=id
	if not await start_route(id):
		print("START_FAILED ",host.page," ",host.md_ui.title_step," ",root.gui_get_focus_owner())
		return false
	return await play_remaining(id,limit,5 if id=="ming" else 8)

func fund_first_ming_battle() -> bool:
	var g = host.game
	for attempt in 32:
		if g.current_port_id() == 94 and g.balance >= Game.East.MING_FIRST_BATTLE_GOLD + 4000:
			if not await gear(1): return false
			return int(g.balance) >= Game.East.MING_FIRST_BATTLE_GOLD
		if not await enter(0):return false
		var destination:=94
		var best_gain:=-1
		var origin:=int(g.current_port_id())
		if g.balance<Game.East.MING_FIRST_BATTLE_GOLD+4000:
			for candidate in [94,135,136,137,95,140]:
				if candidate==origin:continue
				var offer:=purchase_plan(g,origin,candidate,22,900,500)
				if not offer.is_empty() and int(offer.gain)>best_gain:
					best_gain=int(offer.gain)
					destination=candidate
		if destination==origin:destination=135
		if not await commerce(destination,22,900) or not await navigate(destination):
			return false
		if not await commerce(-1, 0):
			return false
	return failure("opening trade reserve")

func play_remaining(id:String,limit:int,expected_fights:int)->bool:
	var will_defer=id=="urano" and "--again" in OS.get_cmdline_user_args()
	await settle(3)
	var g=host.game
	note("START")
	for i in limit:
		if id=="ming" and g.east.step==1:
			if not await fund_first_ming_battle():return false
			# Keep the earned reserve in hand on the way to the encounter.
			if g.current_port_id()!=130 and not await navigate(130):return false
			if not host._east_page is Stage or host._east_page.scene.voyage_key!="ming_muster":return failure("expected dockside warning")
			await watch(host._east_page,"muster",0)
			if is_instance_valid(host._east_page) or g.east.ready(g):return failure("premature battle")
			var copy:=Game.new()
			if not copy.restore(JSON.parse_string(JSON.stringify(g.to_save()))) or not copy.east.ming_briefed or copy.east.ready(copy):return failure("muster save")
			if not await enter(3):return false
			if not await escort_orders():return false
		if not g.east.ready(g):
			var next=g.east.current(g)
			if int(next.port)!=g.current_port_id():
				if not await passage(int(next.port)):return false
			if not g.east.ready(g):
				if next.has("slot"):
					if not await enter(int(next.slot)):return false
				elif not await return_to_street():return failure("need town")
				if not live_route:host._render()
				await settle()
		if not is_instance_valid(host._east_page):return failure("no scene")
		if is_instance_valid(host._status) and host._status.is_visible_in_tree():return failure("caption overlay "+host._status.text)
		if host._east_page is Stage and host._east_page.scene.has("approach"):
			var kind:String=g.east.encounter(g)
			await watch(host._east_page,kind+"_before",0)
			if not host._east_page is Conflict or host._east_page._scene_id!=kind:return failure("missing battle "+kind)
		if host._east_page is Conflict:
			if host.music.current!="battle" or (gpu and not host.music.stream):return failure("battle music")
			await battle(host._east_page)
		if host.music.current in ["battle","title","ending",""] or (gpu and not host.music.stream):return failure("town music")
		var stage=host._east_page
		var label=("b" if stage.scene.has("bond_index") else "m")+str(g.east.step)
		var witness=[]
		if g.east.first_choice>=0:label+="_return"
		if stage.scene.has("armada"):
			label="armada"
			witness=[g.east.step,g.east.choices,g.balance,g.piracy_fame,g._flagship_hull()]
			if not keep_bank("armada_before"):return false
		var choice=pick_path
		if label in flip_choices:
			if not stage.scene.has("options") or (id=="urano" and label=="m13"):return failure("not selectable "+label)
			choice=1-choice
			flip_choices.remove_at(flip_choices.find(label))
		if id=="urano" and label=="m13":
			choice=int(will_defer)
			if will_defer:label="m13_before"
			will_defer=false
		if stage.scene.has("options"):
			note("DECIDE "+label+" "+str(choice)+" "+stage.scene.options[choice])
		await watch(stage,label,choice)
		if label=="armada":
			if not g.east.armada or g.east.step!=10 or is_instance_valid(host._east_page):return failure("Channel did not close")
			if witness!=[g.east.step-1,g.east.choices.left(9),g.balance,g.piracy_fame,g._flagship_hull()]:return failure("observer state")
			note("ARMADA_OBSERVED "+str(witness))
		note("STAGE "+label)
		var slot=JSON.parse_string(JSON.stringify(g.to_save()))
		var loaded=Game.new()
		if not loaded.restore(slot):return failure("reload "+label)
		if loaded.east.save_state()!=g.east.save_state() or loaded.balance!=g.balance:return failure("inexact restore "+label)
		var proof=FileAccess.open(out+"/"+label+".json",FileAccess.WRITE)
		proof.store_string(JSON.stringify(slot))
		proof.close()
		if not keep_bank(label):return false
		if label=="m13_before":
			if not g.east.deferred or g.east.ready(g) or g.has_reached_ending():return failure("deferred scene")
			if not await extra_sailing():return false
		if g.has_reached_ending():break
	if not g.has_reached_ending() or not is_instance_valid(host._epilogue):return failure("missing ending")
	if not flip_choices.is_empty():return failure("unused choices "+str(flip_choices))
	if id=="ming" and not g.east.armada:return failure("no plans")
	if "--prove-notes" in OS.get_cmdline_user_args():
		if g.east.field.route<0 or (id=="ming" and g.east.field.delivered!=12):return failure("missing notes")
		note("NOTES_VERIFIED "+str(g.east.field.save_state()))
	if id=="urano" and g.east.pursuits!=7:return failure("missed pursuit "+str(g.east.pursuits))
	if id=="urano" and (g.east.step!=14 or g.current_port_id()!=50):return failure("missing return voyage")
	if hits!=expected_fights or g.east.bonds.path.length()!=(6 if id=="ming" else 5):
		return failure("battle or personal scene missing")
	if not g.east.complete(id) or not host._epilogue is EpilogueView:return failure("epilogue")
	print("COMPLETE ",id," complete=true epilogue=true chapters=",g.east.step)
	note("END %d calls %d frames %d ticks %d cost elapsed %.1fs"%[calls,helm_frames,pulse_ticks,supplied,(Time.get_ticks_msec()-start_ms)/1000.0])
	if host.music.current!="ending" or (gpu and not host.music.stream):return failure("ending music")
	var reel=host._epilogue
	if not live_route:reel.set_process(false)
	# The end roll is timed in seconds. Render FPS can differ from 60,
	# and the game deliberately pauses it in an unfocused window.
	var marks := [540,2700,3720,5280,6180]
	var start_roll := Time.get_ticks_msec()
	var assisted := 0
	var ticks := 0
	while host.page!="title":
		if not is_instance_valid(reel):return failure("credits vanished")
		if Time.get_ticks_msec()-start_roll>190000:return failure("credits timed out")
		if live_route:
			var previous:float=reel.seconds
			await process_frame
			if host.page=="title":break
			if not is_instance_valid(reel):return failure("missing live reel")
			if not reel.get_window().has_focus() and reel.seconds==previous:
				reel.advance(reel.get_process_delta_time())
				assisted+=1
		else:
			reel.advance(1.0/60.0)
			ticks+=1
			if ticks%60==0:await process_frame
		if host.page=="title":break
		if marks.is_empty() or reel.seconds*60.0 < int(marks[0]):continue
		var frame:int=marks.pop_front()
		print("ROLL_MARK ",id," ",frame," at ",reel.seconds," assisted ",assisted)
		if not reel.picture.texture or not reel.picture.is_visible_in_tree():return failure("missing image")
		if frame==540:
			var expected:="牙买加自由船坞" if id=="urano" else ("领命巡海" if g.east.choices[12]=="0" else "辞官归商")
			assert(expected in reel.caption.text)
			if id=="ming":assert(("寓西入幕相随" if g.east.choices[12]=="0" else "寓西坐镇总号") in reel.caption.text)
		if frame==2700:assert(("哈瓦那" if id=="urano" else "东湾船夫") in reel.caption.text)
		if frame==3720:
			assert(reel.portrait.visible and not reel.closing.is_empty())
			assert(host.get_viewport_rect().encloses(reel.portrait.get_global_rect()))
		await snap("ending_"+str(frame))
	if not marks.is_empty():return failure("credits cut short "+str(marks))
	await settle(3)
	record.store_line("Credits "+str(host.page))
	record.close()
	motion_log.close()
	if host.page!="title" or host.music.current!="title" or (gpu and not host.music.stream):return false
	print("TITLE_OK ",id," ",pages," pages, ",hits," fights, ",warnings.size()," review")
	return true

func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	start_ms=Time.get_ticks_msec()
	var args:=OS.get_cmdline_user_args()
	var id:="urano" if "--urano" in args else "ming"
	pad_mode="--pad" in args
	pick_path=int("--second" in args)
	gpu=DisplayServer.get_name()!="headless"
	if gpu:root.unfocusable=true
	out="user://continuous_"+id+"_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	record=FileAccess.open(out+"/walk.tsv",FileAccess.WRITE)
	motion_log=FileAccess.open(out+"/captions.tsv",FileAccess.WRITE)
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	if pad_mode:
		if "--cross" in args: host.get_node("VoyageGamepad").circle_accept=false
		print("PAD accept ", "Circle" if physical_button(JOY_BUTTON_A)==JOY_BUTTON_B else "Cross")
	current_scene=host
	host.slots.directory=out+"/slots"
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await settle(4)
	var sample:=129174
	for a in args:
		if a.begins_with("--flip="):flip_choices=a.get_slice("=",1).split(",",false)
		if a.begins_with("--sample="):sample=int(a.get_slice("=",1))
	if "--hd" in args:
		host.crt=false
		host._update_display()
	seed(sample)
	print("SESSION ",ProjectSettings.globalize_path(out)," sample ",sample," answer ",pick_path)
	if not await voyage(id,32):
		quit(2)
		return
	await close_campaign()
	print("INPUT pad button pairs ",pad_presses," stick changes ",stick_changes)
	print("CROSS_TEST_OK FAILURES: ",warnings.size())
	quit(0 if warnings.is_empty() else 3)
