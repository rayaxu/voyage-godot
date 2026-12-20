extends "res://tests/east_market_pad_qa.gd"
## Add the actual shop and pier prompts to the continuous voyage.
var paid_water:=0
var stocked:=0
var purchases:=0
var cleared:=0

func choose_service(label:String)->bool:
	return await choose_text(host.md_ui.counter.actions,label)

func gear(want:int):
	var g=host.game
	var oil=Game.Outfitter.STORM_OIL
	if g.inventory.count(oil)>=want or g.balance<1700:return true
	if not await enter(9) or not await ready_at_counter():return false
	if not await choose_service("购入"):return false
	var item:Dictionary=Game.Outfitter.item(42)
	while g.inventory.count(oil)<want and g.balance>=1700:
		var money=int(g.balance)
		var goods=int(g.inventory.count(oil))
		if not await choose_service("继续"):return false
		if panel()!="OutfitStock":return await counter_fail("shop stock")
		if not await choose_text(host._port_popup,item.name):return false
		if money!=g.balance or goods!=g.inventory.count(oil):return await counter_fail("charged before confirmation")
		if panel()!="OutfitQuote":return await counter_fail("price")
		if not purchases:
			await snap("oil_price")
			if not await choose_text(host._port_popup,"取消"):return false
			if panel()!="OutfitStock" or g.balance!=money or g.inventory.count(oil)!=goods:return await counter_fail("charged on cancellation")
			if not await choose_text(host._port_popup,item.name):return false
		if not await choose_text(host._port_popup,"确认购入"):return false
		if money-g.balance!=item.price or g.inventory.count(oil)!=goods+1:return await counter_fail("oil payment")
		purchases+=1
		note("OUTFIT "+str([item.name,item.price,goods+1]))
	return true

func visit_yard()->bool:
	var g=host.game
	if not await enter(2) or not await ready_at_counter():return false
	var quote:Dictionary=g.fleet_yard_quote("flagship","repair",0,0,"")
	if quote.is_empty() or quote.price+1600>g.balance:return true
	var old:=int(g._flagship_hull())
	var wallet:=int(g.balance)
	if not await choose_service("船体修理"):return false
	if not await choose_service(g.ship_name):return false
	await snap("yard_quote_"+str(g.current_port_id()))
	if not await choose_service("取消") or wallet!=g.balance or old!=g._flagship_hull():return await counter_fail("yard cancel")
	if not await choose_service(g.ship_name) or not await choose_service("修理"):return false
	if g._flagship_hull()!=g._flagship_hull_max() or wallet-g.balance!=quote.price:return await counter_fail("yard receipt")
	note("YARD_REPAIR "+str([old,g._flagship_hull(),quote.price]))
	return true

# Optional route for long, low-cash voyages. Buy fewer crates when the
# quoted remainder would not cover the next full provisioning at this port.
# This changes the test shopper only. Actual supplies still use the counter.
func purchase_plan(g,origin:int,dest:int,keep:int,reserve:int,min_cash:int)->Dictionary:
	var planned:Dictionary=super.purchase_plan(g,origin,dest,keep,reserve,min_cash)
	if planned.is_empty() or not "--reserve-stores" in OS.get_cmdline_user_args():return planned
	var unit_food:=int(g.market_rates.provision_price(origin,"food"))
	var unit_water:=int(g.market_rates.provision_price(origin,"water"))
	var free:=int(g.ship_hold_space(0))
	var delta:=int((g.ship_supply(0,"food")-g.ship_supply(0,"water"))/float(Game.SUPPLY_SCALE))
	var good:=int(planned.item)
	var expected:=int(g.market_rates.price(dest,good,false,int(g.economy.port_state(dest).commerce),false))
	for count in range(int(planned.count),0,-1):
		var room:=free-count
		var water:=clampi(int((room+delta)/2.0),0,room)
		var food:=clampi(int((room-delta)/2.0),0,room)
		# Local legs can be provisioned manually. Do not reserve cash
		# for filling an entire ocean-going hold on a coastal crossing.
		if origin in [94,98,99,130,131,135,136,140] and dest in [94,98,99,130,131,135,136,140]:
			water=mini(water,maxi(0,35-floori(float(g.ship_supply(0,"water"))/Game.SUPPLY_SCALE)))
			food=mini(food,maxi(0,35-floori(float(g.ship_supply(0,"food"))/Game.SUPPLY_SCALE)))
		var bill:=water*unit_water+food*unit_food
		var quote:Dictionary=g.trade_quote(good,true,count,0)
		if quote.units!=count or quote.cash_after<maxi(min_cash,bill) or expected*count<=quote.total:continue
		if count==int(planned.count):return planned
		note("RESERVE_STORES "+str([origin,planned.count,count,quote.cash_after,bill]))
		return {"item":good,"count":count,"cost":int(quote.total),"gain":expected*count-int(quote.total)}
	note("RESERVE_STORES skip "+str([origin,planned.count,g.balance]))
	return {}

func prepare_target(dest:int,keep:=0)->bool:
	var g=host.game
	if "--service-ship" in OS.get_cmdline_user_args() and g.captain_id=="urano" and g.east.step==11 and g.current_port_id()==63 and dest==57:
		if not await visit_yard():return false
		# Discharge remaining cargo and leave all space for food and water.
		keep=0
	return await super.prepare_target(dest,keep)

# Large holds need not be filled before a short coastal run. Buy each
# commodity at the counter by moving the cursor over the decimal places.
func partial_stores(budget: int) -> bool:
	var g = host.game
	var pair := maxi(1, g.supply_price("water") + g.supply_price("food"))
	var target := mini(35, mini(floori(float(budget)/pair), floori(float(g.ship_hold_space(0))/2)))
	var wallet := int(g.balance)
	var receipt := 0
	var opened := false
	for kind in ["water", "food"]:
		var start := int(g.ship_supply(0,kind))
		var units := target - floori(float(start)/Game.SUPPLY_SCALE)
		if units <= 0: continue
		if not opened:
			if not await choose_service("补给") or panel() != "MDProvision": return false
			if not await pad_choose(host._port_popup.find_child("ProvisionShip_0",true,false)): return await counter_fail("flagship selection")
			opened = true
		if panel() != "MDProvisionShip" or not await pad_choose(host._port_popup.find_child("Supply_"+kind,true,false)):
			return await counter_fail("stores "+kind)
		var prompt = host.md_ui.provision
		if prompt.maximum < units or not prompt.digits.has_focus(): return await counter_fail("stores limit")
		var value := str(units).pad_zeros(str(prompt.maximum).length())
		for i in value.length():
			if i: await press_button(JOY_BUTTON_DPAD_RIGHT)
			for j in int(value[i]): await press_button(JOY_BUTTON_DPAD_UP)
		if prompt.amount != units: return await counter_fail("stores digits")
		receipt += units * g.supply_price(kind)
		await press_button(JOY_BUTTON_A)
		if g.ship_supply(0,kind) != start + units*Game.SUPPLY_SCALE or g.balance != wallet-receipt:
			return await counter_fail("stores tally")
		paid_water += units
	if not opened: return true
	await press_button(JOY_BUTTON_B)
	if panel() != "MDProvision": return await counter_fail("stores back")
	await press_button(JOY_BUTTON_B)
	if not await ready_at_counter(): return false
	stocked += 1
	note("MANUAL_STORES "+str([target,receipt,g.balance]))
	return true

func departure(dest:int)->bool:
	var g=host.game
	var start=int(g.current_port_id())
	if host._on_quay and g.can_name_harbor():
		if not await street(3):return false
		if host._on_quay:return failure("walk into supply office")
		entered+=1
		note("QUAY "+str(start))
	elif not g.at_supply_pier() and not await enter(3):return false
	if not g.at_supply_pier():return failure("pier")
	if not await ready_at_counter():return false
	var plan=g.full_supply_quote()
	var bill:=0
	var starting_balance := int(g.balance)
	var budget := maxi(0, starting_balance - Game.East.MING_FIRST_BATTLE_GOLD) if g.captain_id=="ming" and g.east.step==1 and dest==130 else starting_balance
	var local: bool = g.captain_id=="ming" and g.east.step==1 and dest!=130
	if not plan.loads.is_empty() and (plan.cost>budget or local):
		if not await partial_stores(budget): return false
		bill = starting_balance - int(g.balance)
		supplied += bill
	elif not plan.loads.is_empty():
		var wallet=int(g.balance)
		var supplies=[g._water_tenths,g._food_tenths]
		if not await choose_service("补给"):return false
		if panel()!="MDProvision":return await counter_fail("stores")
		if not await choose_text(host._port_popup,"全部补给"):return false
		if panel()!="MDProvisionQuote":return await counter_fail("stores quote")
		if not stocked:
			await snap("supply_confirm")
			if not await choose_text(host._port_popup,"取消"):return false
			if panel()!="MDProvision" or g.balance!=wallet or supplies!=[g._water_tenths,g._food_tenths]:return await counter_fail("changed when cancelled")
			if not await choose_text(host._port_popup,"全部补给"):return false
		if not await choose_text(host._port_popup,"确定"):return false
		bill=int(plan.cost)
		if g.balance!=wallet-bill or g._water_tenths!=supplies[0]+plan.water*Game.SUPPLY_SCALE or g._food_tenths!=supplies[1]+plan.food*Game.SUPPLY_SCALE:
			return await counter_fail("stores payment "+str([plan,supplies,g._water_tenths,g._food_tenths,wallet,g.balance]))
		supplied+=bill
		paid_water+=plan.water+plan.food
		stocked+=1
		note("STORES "+str([plan.water,plan.food,bill]))
		if not await ready_at_counter():return false
	if not await choose_service("出航"):return false
	if not g._departure_confirmation:return await counter_fail("departure "+g.departure_notice)
	if not cleared:await snap("check_before_sail")
	var button:Button
	for b in host.md_ui.counter.actions.get_children():
		if b is Button and b.text=="确认出港":button=b
	if not is_instance_valid(button):return await counter_fail("depart now")
	for cycle in 20:
		if root.gui_get_focus_owner()==button:break
		await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	if root.gui_get_focus_owner()!=button:return await counter_fail("confirm focus")
	for down in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.device=7
		e.button_index=physical_button(JOY_BUTTON_A)
		e.pressed=down
		root.push_input(e,true)
	pad_presses+=1
	for frame in 36:
		if is_instance_valid(host.sea):break
		await process_frame
	cleared+=1
	return await check_castoff(start,dest,bill)

var nights:=0
var transfers:=0

func stay_overnight()->bool:
	var g=host.game
	if not await enter(4) or not await ready_at_counter():return false
	var day=int(g._bank_elapsed_days)
	if not await choose_service("住宿"):return false
	if not nights:
		if not await choose_service("另选时间"):return false
		await press_button(JOY_BUTTON_DPAD_RIGHT)
		for tick in 2:await press_button(JOY_BUTTON_DPAD_DOWN)
		if host.md_ui.wake_hour!=8 or g._bank_elapsed_days!=day:return await counter_fail("set hour")
		await snap("wake_select")
		if not await choose_service("确定"):return false
	elif not await choose_service("好"):return false
	if not await choose_service("休息"):return false
	for tick in 600:
		if not is_instance_valid(host._inn_sleep_layer):break
		await process_frame
	await settle(6)
	if is_instance_valid(host._inn_sleep_layer) or g._bank_elapsed_days!=day+1 or g.seville_tick!=16:
		return failure("inn clock "+str([g.current_port_id(),day,g._bank_elapsed_days,g.seville_tick]))
	nights+=1
	note("WAKE "+str(nights))
	return true

func cross_road()->bool:
	var g=host.game
	var road=g.isthmus
	var path=[false,true,false] if "--round-trip" in OS.get_cmdline_user_args() else [false]
	var ship=String(g.ship_name)
	var goods=g.cargo.duplicate(true)
	var crew=int(g._sailors)
	for returning in path:
		if not await enter(3) or not await ready_at_counter():return false
		var label="还船取契" if returning else "陆路换海"
		var day=int(g._bank_elapsed_days)
		var purse=int(g.balance)
		if not await choose_service(label):return false
		if panel()!="IsthmusPanel":return await counter_fail("ship manifest")
		await snap("crossing_"+str(transfers))
		await press_button(JOY_BUTTON_B)
		if not panel().is_empty() or g.balance!=purse or g._bank_elapsed_days!=day or road.hired()!=returning:
			return await counter_fail("cancelling road")
		if not await choose_service(label):return false
		if not await pad_choose(host._port_popup.find_child("SignIsthmus",true,false)):return await counter_fail("sign")
		await settle(12)
		if not panel().is_empty() or g.current_port_id()!=(47 if returning else 46) or road.hired()==returning:return failure("wrong shore")
		if g.balance!=purse-(0 if returning else road.FEE) or g._bank_elapsed_days!=day+road.DAYS:return failure("crossing fee")
		if returning:
			if g.cargo!=goods or g._sailors!=crew or g.ship_name!=ship:return failure("missing stored fleet")
		elif g.ship_name!=road.NAME or g._sailors!=16 or not g.cargo.is_empty():return failure("rental")
		var probe=Game.new()
		if not probe.restore(JSON.parse_string(JSON.stringify(g.to_save()))) or probe.isthmus.hired()!=road.hired():return failure("deed lost")
		transfers+=1
		note("PASS "+str([returning,g.ship_name,g.balance-purse]))
	return true

func voyage(id:String,limit:int)->bool:
	if not await super.voyage(id,limit):return false
	print("MD_PIER ",id," out ",cleared," stock ",stocked," barrels ",paid_water," oil ",purchases," nights ",nights," crossings ",transfers)
	if id=="urano" and transfers!=0:return failure("unexpected transfer")
	return stocked>10 and cleared>=calls and purchases>=1
