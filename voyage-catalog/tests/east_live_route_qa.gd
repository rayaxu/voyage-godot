extends "res://tests/east_pier_pad_qa.gd"
## Launch from the title, keep the simulation clocks running, and select
## services, destinations and orders with joypad events through the viewport.
var menu_fights := 0
var phase := ""

func _run() -> void:
	live_route=true
	var args:=OS.get_cmdline_user_args()
	if "--pad" not in args or "--from-title" not in args:
		push_error("Use --pad --from-title for the live controller route")
		quit(4)
		return
	await super._run()

func watch(panel,label:String,pick:int)->void:
	var cursor:=0
	while is_instance_valid(panel) and host._east_page==panel:
		var old_index:int=panel.index
		var choosing:bool=panel.deciding
		var tag:=label+"_%02d"%cursor
		var line:=str(panel.text.text)
		if line.is_empty() or line.begins_with("#") or not panel.is_processing():
			failure("invisible or paused story "+tag)
			return
		# Allow the entry walk and props to play using the game's own clock.
		await settle(96 if cursor==0 else 42)
		if not is_instance_valid(panel) or panel!=host._east_page:
			failure("automatic page "+tag)
			return
		motion_log.store_line("%s\t%s\t%s\t%s\t%s\t%s"%[active,tag,panel.place,panel.cue,panel.who.text,line])
		if cursor==0:note("LIVE STORY "+tag+" "+str(panel.scene.title))
		if choosing and pick==1:await press_button(JOY_BUTTON_DPAD_RIGHT)
		# Check the exact transition edge. The chart resumes on the next physics
		# tick, so waiting a fixed number of frames here masks a genuine drift.
		if host.game.is_at_sea():
			send_pad_pair(JOY_BUTTON_A)
		else:
			await press_button(JOY_BUTTON_A)
		if choosing and is_instance_valid(panel) and panel.chosen!=pick:
			failure("unexpected choice "+tag)
			return
		for tick in 120:
			if not is_instance_valid(panel) or panel!=host._east_page or panel.index!=old_index or panel.deciding!=choosing or panel.text.text!=line:break
			await process_frame
		if is_instance_valid(panel) and panel==host._east_page and panel.index==old_index and panel.deciding==choosing and panel.text.text==line:
			failure("stuck page "+str([tag,line,old_index,choosing]))
			return
		pages+=1
		cursor+=1
		if cursor>62:
			failure("too many pages "+tag)
			return
	motion_log.flush()

func repair_flagship() -> bool:
	if not await ready_at_counter():return false
	if not await choose_service("船体修理") or not await choose_service(host.game.ship_name):return false
	return await choose_service("修理")

func escort_orders()->bool:
	var g=host.game
	if g.balance < Game.East.MING_FIRST_BATTLE_GOLD or g.current_port_id()!=130 or not g.east.ming_briefed:
		return failure("muster conditions")
	if not await ready_at_counter():return false
	note("LIVE MUSTER "+str([g.balance,g.ship_name,g._bank_elapsed_days]))
	for attempt in 2:
		if not await choose_service("出航"):return false
		if panel()!="EscortOrders":return await counter_fail("missing escort choices")
		var focused:=root.gui_get_focus_owner()
		if not focused is Button or focused.text!="留港整备":return await counter_fail("unsafe sortie default")
		if attempt==0:
			await press_button(JOY_BUTTON_B)
			if panel()!="" or g.is_at_sea() or g.east.ready(g):return await counter_fail("sortie cancel")
			if not await ready_at_counter():return false
			note("LIVE ESCORT CANCEL")
			if "--exchange" in OS.get_cmdline_user_args() and not await exchange_flagship():return false
			if not await ready_at_counter():return false
			continue
		var button=host._port_popup.find_child("EscortSortie",true,false)
		await press_button(JOY_BUTTON_DPAD_DOWN)
		if root.gui_get_focus_owner()!=button:return await counter_fail("escort unreachable")
		await press_button(JOY_BUTTON_A)
		await settle(5)
		if not is_instance_valid(host._east_page):return await counter_fail("sortie dispatch")
		note("LIVE ESCORT ACCEPT")
	return true

func battle(control:Conflict)->void:
	if "--retry" in OS.get_cmdline_user_args() and control._scene_id in ["urano_nagasaki","urano9","ming5"]:
		if not await drill_again(control,control._scene_id=="urano9"):return
	await super.battle(control)
	menu_fights+=1
	note("LIVE BATTLE "+str(menu_fights))

# Exercise the optional yard before taking the first escort order. Spending
# after the briefing must not undo it or force a fight on leaving the yard.
func exchange_flagship() -> bool:
	var g = host.game
	if not keep_bank("before_exchange"): return false
	if not await enter(2) or not await ready_at_counter(): return false
	if host.md_ui.yard_page == 1:
		if not await choose_service("不用了"):return false
	var quotes: Dictionary = g.shipyard_menu_snapshot()
	var used: Dictionary = quotes.categories.filter(func(c):return c.id=="buy_used")[0]
	if used.items.is_empty() or used.items[0].model!="md_ship_17": return failure("expected East Asian second-hand junk")
	var lot: Dictionary = used.items[0]
	var cash: int = g.balance
	var flagship: String = g.ship_name
	var refund: int = g.flagship_resale_value()
	note("LIVE YARD "+str([lot.name,lot.price,flagship,refund]))
	if not await choose_service("买二手船"): return false
	if not await choose_text(host._port_popup,"选此船"):return false
	if not await choose_text(host._interior, "确认买船"):return false
	if g.balance!=cash-lot.price or g.fleet_prizes.size()!=1: return await counter_fail("yard payment")
	var ship:Dictionary=g.fleet_prizes[0]
	if ship.type!=lot.model or g.ship_name!=flagship:return failure("wrong lot")
	if not host.md_ui.menu_open or not root.gui_get_focus_owner() is Button or root.gui_get_focus_owner().text!="继续":return await counter_fail("yard receipt focus")
	if not host._interior.has_node("ReceiptFunds"):return failure("missing payment")
	note("LIVE BUY SHIP "+str([ship.name,ship.type,ship.hull,ship.staff,g.balance]))
	if not keep_bank("two_ships"):return false
	if not await enter(2) or not await ready_at_counter():return false
	if not await choose_service("卖船"):return false
	if not await choose_text(host._interior,"确认出售旗舰"):return false
	if g.ship_name!=ship.name or g.balance!=cash-lot.price+refund or not g.fleet_prizes.is_empty():return await counter_fail("successor")
	if g._sailors!=0 or not g.east.ming_briefed:return failure("empty lot and briefing")
	if not host.md_ui.menu_open or not root.gui_get_focus_owner() is Button or root.gui_get_focus_owner().text!="继续":return await counter_fail("sale focus")
	note("LIVE PROMOTE "+str([g.ship_name,g._fleet_class,g._flagship_hull(),g.balance]))
	if not keep_bank("promoted"):return false
	if not await enter(1) or not await ready_at_counter():return false
	if not await choose_service("雇用水手"):return false
	if not await choose_text(host._port_popup,"召集"):return false
	if panel()!="MDHireAmount" or g.hire_limit(0)<30:return await counter_fail("recruit")
	cash=g.balance
	var salary:int=g.hire_price()*30
	await press_button(JOY_BUTTON_DPAD_LEFT)
	for i in 3:await press_button(JOY_BUTTON_DPAD_UP)
	if host.md_ui._hire_count!=30:return failure("30 sailors")
	await press_button(JOY_BUTTON_A)
	if not await choose_text(host._port_popup,"确定"):return false
	if g._sailors!=30 or g.balance!=cash-salary:return failure("hire price")
	note("LIVE HIRE "+str([g.ship_name,g._sailors,salary]))
	if not await enter(3) or not await ready_at_counter():return false
	cash=g.balance
	var plan:Dictionary=g.full_supply_quote()
	if not await choose_service("补给"):return false
	if not await choose_text(host._port_popup,"全部补给"):return false
	if not await choose_text(host._port_popup,"确定"):return false
	if g.balance!=cash-plan.cost or g._water_tenths!=plan.water*Game.SUPPLY_SCALE or g._food_tenths!=plan.food*Game.SUPPLY_SCALE:
		return failure("top-up after changing flag")
	if not g.east.ming_briefed or not g._ready_to_depart():return failure("departure after exchange")
	note("LIVE RESTOCK "+str([g.ship_name,plan.water,plan.food,plan.cost]))
	return keep_bank("exchange_ready")

var boarding_count := 0

func order_from_pad(model,board,action:String)->bool:
	# Directly point at the enemy. A list button could mask a missing
	# boarding cursor, or accidentally fire at a ship one cell away.
	if action.begins_with("board_"):return await pad_chart_order(board,action)
	# At range the helm plots only legal legs. Use Attack to move the
	# reticle between enemies without spending a movement order.
	return await super.order_from_pad(model,board,action)


func pad_chart_order(board, action:String)->bool:
	if action.begins_with("board_"):
		var b=host._east_page._model
		var own:Vector2i=b._fleet(true)[b._active_ship].cell
		var target:Vector2i=b._fleet(false)[action.get_slice("_",1).to_int()].cell
		if b.Tactics.distance(own,target)!=1 or not board._cursor_orders.has(target) or board._cursor_orders[target].id!=action:
			return failure("adjacent ship has no boarding cursor")
		boarding_count+=1
		note("LIVE BOARD "+str([b.kind,own,target]))
	return await super.pad_chart_order(board,action)

func drill_again(control:Conflict,escape:bool)->bool:
	var g=host.game
	var before:Dictionary=g.to_save().duplicate(true)
	var tag:=control._scene_id
	var previous:int=g.notes.battle_count
	await press_button(JOY_BUTTON_A)
	var model=control._model
	var board=control._chart
	if not is_instance_valid(board):return failure("drill chart")
	var start:Dictionary=model.snapshot().duplicate(true)
	var attempt:=0
	while model._result.is_empty() and attempt<52:
		var action:="hold"
		if escape:
			if model._choose_heading:action="head_move_north"
			elif model.actions().any(func(c):return c.id=="retreat"):action="retreat"
			else:action="move_north"
		if not await order_from_pad(model,board,action):
			return failure("drill action "+str([action,model._player.cell]))
		while is_instance_valid(board) and board.presenting():await process_frame
		attempt+=1
	var result:String=model._result
	if result!=("retreat" if escape else "loss"):return failure("drill outcome "+str([tag,result]))
	if not is_instance_valid(control.find_child("EastConflictResult",true,false)):return failure("absence of retry prompt")
	if g.to_save()!=before or g.notes.battle_count!=previous:return failure("battle mutated before acceptance")
	note("LIVE TRIAL "+str([tag,result,attempt,previous]))
	# Re-open the orders from the result. Check both routes through the
	# retry prompt. The failed attempt must be completely disposable.
	if not await choose_text(control,"重试本场海战"):return false
	if control._model.snapshot()!=start:return failure("retry initial deployment")
	model=control._model
	board=control._chart
	for i in 52:
		if not model._result.is_empty():break
		var action:="hold"
		if escape:
			if model._choose_heading:action="head_move_north"
			elif model.actions().any(func(c):return c.id=="retreat"):action="retreat"
			else:action="move_north"
		if not await order_from_pad(model,board,action):return failure("second attempt")
		while is_instance_valid(board) and board.presenting():await process_frame
	if model._result!=result or g.to_save()!=before:return failure("retry did not reproduce")
	if not await choose_text(control,"查看出航说明"):return false
	if not is_instance_valid(control.find_child("EastConflictBriefing",true,false)):return failure("return to orders")
	if g.to_save()!=before or g.notes.battle_count!=previous:return failure("review changed roster")
	note("LIVE RETRY "+str([tag,result,previous]))
	return true

# On the long Indian Ocean trading loop leave space for sixteen daily
# issues of each provision, including the one issued at departure. A
# replacement ship may have considerably more men than the original.
func purchase_plan(g,origin:int,dest:int,keep:int,reserve:int,min_cash:int)->Dictionary:
	if origin in [85,86] and dest in [85,86] and "--reserve-stores" in OS.get_cmdline_user_args():
		for k in ["water","food"]:
			keep=maxi(keep,ceili(float(16*g._ship_ration(0,k))/Game.SUPPLY_SCALE))
		note("LIVE RESERVE "+str([origin,dest,keep]))
	return super.purchase_plan(g,origin,dest,keep,reserve,min_cash)
