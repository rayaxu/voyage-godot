extends "res://tests/east_mail_qa.gd"
## Use the merchant's MD menus. Never emit the pressed signal directly.
## Verify the amount on the counter before agreeing, then check the hold.
var bought:=0
var sold:=0
var deals:=0
var bid_saved:=0

func panel()->String:
	return str(host._port_popup.name) if is_instance_valid(host._port_popup) else ""

func counter_fail(reason:String)->bool:
	var focus=root.gui_get_focus_owner()
	var labels:=[]
	var visible=host._port_popup if is_instance_valid(host._port_popup) else host._interior
	if is_instance_valid(visible):
		for c in visible.find_children("*","Button",true,false):
			if c.is_visible_in_tree():labels.append(c.text)
	note("COUNTER "+str([panel(),focus,labels]))
	await snap("counter_error")
	return failure(reason)

func choose_text(parent:Node,prefix:String)->bool:
	var chosen:Button
	for b in parent.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and (b.text==prefix or b.text.begins_with(prefix+"　")):
			chosen=b
			break
	var selected:bool=await pad_choose(chosen)
	if not selected:return await counter_fail("missing "+prefix)
	await settle(4)
	return true

func walk_to_counter(stage)->bool:
	var path:Array=stage._room.entry_walk_path
	var cell:=Vector2i(stage.actor_cell("captain").round())
	var at:=path.find_custom(func(pt):return Vector2i(pt[0],pt[1])==cell)
	if at<0:return await counter_fail("off path "+str(cell))
	# Every turn of the room-specific walk uses a held D-pad direction.
	while at+1<path.size() and not host.md_ui.menu_open:
		var delta:=Vector2i(path[at+1][0],path[at+1][1])-cell
		at+=1
		var target:=cell+delta
		while at+1<path.size() and Vector2i(path[at+1][0],path[at+1][1])==target+delta:
			at+=1
			target+=delta
		if not DIR_KEYS.has(delta):return await counter_fail("gap "+str(path))
		direction(delta,true)
		for tick in 104:
			if Vector2i(stage.actor_cell("captain").round())==target or host.md_ui.menu_open:break
			await process_frame
		direction(delta,false)
		await settle(10)
		cell=Vector2i(stage.actor_cell("captain").round())
		if cell!=target and not host.md_ui.menu_open:return await counter_fail("walk "+str([cell,target,path]))
	if not host.md_ui.menu_open:
		direction(Vector2i.UP,true)
		await settle(4)
		# At higher frame rates four ticks may leave part of the last step.
		# Hold the same direction until centred. Never move the actor from QA.
		for frame in 60:
			if host.md_ui.menu_open:break
			var origin:Vector2=stage.actor_cell("captain")
			if origin.distance_to(origin.round())<0.0001:break
			await process_frame
		direction(Vector2i.UP,false)
		await settle(4)
		if not host.md_ui.menu_open:await press_button(JOY_BUTTON_A)
		await settle(8)
	return true

func ready_at_counter()->bool:
	for i in 80:
		if is_instance_valid(host._live_stage):break
		await process_frame
	var stage=host._live_stage
	if not is_instance_valid(stage):return await counter_fail("stage")
	for i in 200:
		if host._facility_arrived:break
		await process_frame
	await settle(8)
	note("STEP IN "+str([host._facility_arrived,host.md_ui.counter_allowed,host.md_ui.menu_open,stage.actor_cell("captain"),stage.actor_facing("captain")]))
	if bought==0 and sold==0:await snap("door")
	if not host.md_ui.menu_open:
		if not await walk_to_counter(stage):return false
	note("DESK "+str([host._facility_arrived,host.md_ui.counter_allowed,host.md_ui.menu_open,stage.actor_cell("captain"),stage.actor_facing("captain")]))
	if not is_instance_valid(host.md_ui.counter) or not host.md_ui.menu_open or not panel().is_empty():return await counter_fail("counter")
	var actions=host.md_ui.counter.actions
	if actions.get_child_count()==1 and actions.get_child(0).text=="继续":
		if not await choose_text(actions,"继续"):return false
	return true

func digits(value:int)->bool:
	if panel()!="MDMarketNumber":return await counter_fail("amount")
	var order=host.md_ui.market_order
	if order.maximum<value or order.number!=0 or order.cursor!=0:return await counter_fail("range "+str([order.number,order.maximum,value]))
	# Alternate direct digit entry and the one-press maximum during actual voyages.
	# Never apply the shortcut when the clerk is negotiating a price.
	if order.is_quantity and value==order.maximum and (sold if order.selling else bought)%2==0:
		var balance:int=host.game.balance
		var aboard:int=host.game.merchant_stock(order.good)
		await press_button(JOY_BUTTON_DPAD_LEFT)
		if order.cursor!=0 or order.number!=value or host.game.balance!=balance or host.game.merchant_stock(order.good)!=aboard:
			return await counter_fail("left must only preview the maximum")
		note("LEFT_MAX %s %d %d"%["sell" if order.selling else "buy",order.good,value])
	else:
		var str_value=str(value).pad_zeros(str(order.maximum).length())
		for i in str_value.length():
			if i:await press_button(JOY_BUTTON_DPAD_RIGHT)
			if order.cursor!=i:return await counter_fail("digit cursor")
			for j in int(str_value[i]):await press_button(JOY_BUTTON_DPAD_UP)
	if order.number!=value:return await counter_fail("number mismatch")
	if bought+sold<4:await snap("amount_%d_%d"%[bought+sold,value])
	await press_button(JOY_BUTTON_A)
	await settle(4)
	return true

func next_dialog()->bool:
	if panel()!="MDMarketDialogue":return await counter_fail("dialogue")
	for field in ["MarketSpeaker","MarketLine","MarketSpeakerPortrait"]:
		var part=host._port_popup.find_child(field,true,false)
		if not is_instance_valid(part) or not part.is_visible_in_tree() or not host.get_viewport_rect().encloses(part.get_global_rect()):
			return await counter_fail("speaker "+field)
		if part is Label and part.get_visible_line_count()!=part.get_line_count():return await counter_fail("short line "+part.text)
	await press_button(JOY_BUTTON_A)
	await settle(4)
	return true

# A sold-out row used to capture focus and send RB back to the
# beginning of the grid. Check both directions before selecting silver.
func review_stock()->bool:
	var valid:=[]
	for b in host._port_popup.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled:valid.append(b)
	if valid.is_empty():return await counter_fail("no active goods")
	for i in valid.size():
		if root.gui_get_focus_owner()!=valid[i]:return await counter_fail("next stock "+str(i))
		await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	for i in valid.size():
		await press_button(JOY_BUTTON_LEFT_SHOULDER)
		if root.gui_get_focus_owner()!=valid[-i-1]:return await counter_fail("previous stock "+str(i))
	note("CYCLE "+str(valid.map(func(b):return b.text)))
	if host.game.current_port_id()==99 and valid[0].text.begins_with("生姜"):
		await press_button(JOY_BUTTON_DPAD_RIGHT)
		await press_button(JOY_BUTTON_DPAD_UP)
		var focused=root.gui_get_focus_owner()
		if not is_instance_valid(focused) or not focused.text.begins_with("白银"):return await counter_fail("dpad to silver")
		await snap("silver_ready")
	return true

func buy_lot(good:int,qty:int)->bool:
	note("INTENT "+str([good,qty]))
	var g=host.game
	var start=int(g.balance)
	var price=int(g.market_price(good,true))
	var before=int(g.merchant_stock(good))
	var caption:String=g.MARKET_DATA.data.names[good]
	if not await ready_at_counter():return false
	if not await choose_text(host.md_ui.counter.actions,"商品买入"):return false
	if not await choose_text(host.md_ui.counter.actions,"继续"):return false
	if panel()!="MDMarketGoods":return await counter_fail("goods")
	if bought<3:await snap("stock_"+str(bought))
	if (bought==0 or g.current_port_id()==99) and not await review_stock():return false
	if not await choose_text(host._port_popup,caption):return false
	if not g.crew_officer("flagship","accountant").is_empty():
		if not bought:await snap("accountant")
		if not await next_dialog():return false
	if not bought:await snap("ask_price")
	var agreed:int=price
	var ask:Dictionary=g.purchase_terms(good,1)
	if "--haggle" in OS.get_cmdline_user_args() and deals<3 and ask.get("counter",0)>0 and ask.get("price",0)>0:
		await press_button(JOY_BUTTON_B)
		await settle(4)
		if not await digits(1):return false
		for phase in 3:
			await snap("bid_%d_%d"%[deals,phase])
			if not await next_dialog():return false
		agreed=int(ask.price)
		note("BARGAIN "+str([caption,price,ask.counter,agreed,qty]))
		bid_saved+=(price-agreed)*qty
		deals+=1
	elif not await next_dialog():return false
	if panel()!="MDMarketShips" or int(host.md_ui.market_order.price)!=agreed:return await counter_fail("agreed price")
	if not await choose_text(host._port_popup,g.ship_name):return false
	if int(g.balance)!=start or int(g.merchant_stock(good))!=before:return await counter_fail("charged before confirmation")
	if not await digits(qty):return false
	if panel()!="MDMarketGoods" or start-g.balance!=agreed*qty or g.merchant_stock(good)!=before+qty:return await counter_fail("receipt "+str([price,qty,start,g.balance]))
	note("COUNTER_PAID %s %d x %d = %d"%[caption,qty,agreed,start-g.balance])
	bought+=1
	await press_button(JOY_BUTTON_B)
	await settle(5)
	if not panel().is_empty():return await counter_fail("return from goods")
	return true

func sell_lots()->bool:
	var g=host.game
	var cargo:Dictionary=g.ship_manifest(0).duplicate()
	if not await ready_at_counter():return false
	if not await choose_text(host.md_ui.counter.actions,"积货卖出"):return false
	if panel()!="MDMarketSaleShips":return await counter_fail("ship list")
	if not await choose_text(host._port_popup,g.ship_name):return false
	for key in cargo:
		var name_zh:String=g.MARKET_DATA.data.names[int(key)]
		var price=int(g.market_price(int(key),false))
		var start=int(g.balance)
		if panel()!="MDMarketSaleGoods":return await counter_fail("cargo")
		if sold<3:await snap("cargo_"+str(sold))
		var picked:bool=await choose_text(host._port_popup,name_zh)
		if not picked:return await counter_fail("pick cargo "+name_zh)
		var accepted:bool=await digits(cargo[key])
		if not accepted:return await counter_fail("quantity "+name_zh)
		if g.balance-start!=price*int(cargo[key]) or g.merchant_stock(int(key))!=0:return await counter_fail("sale")
		sold+=1
		note("RECEIVED %s %d x %d = %d"%[name_zh,cargo[key],price,g.balance-start])
		if g.ship_manifest(0).is_empty() and g.crew_officer("flagship","accountant") in ["asumi","yuxi"]:
			var report=host._port_popup.find_child("MarketLine",true,false)
			if not is_instance_valid(report) or not (" %d 金币"%(g.balance-start)) in report.text:return await counter_fail("receipt")
			if sold==1:await snap("received")
	# Record the visible transaction boundaries, not just a callback result.
	if not g.ship_manifest(0).is_empty():return await counter_fail("leftover "+str(g.ship_manifest(0)))
	var phase:=panel()
	note("BILL "+str([phase,sold]))
	var cleared_sale:bool=await next_dialog()
	note("BILL_CLOSED "+str([cleared_sale,panel(),sold]))
	if not cleared_sale:return await counter_fail("close sale")
	if not panel().is_empty() or not g.ship_manifest(0).is_empty():return await counter_fail("sale incomplete")
	return true

func voyage(id:String,limit:int)->bool:
	if not await super.voyage(id,limit):return false
	print("MD_MARKET ",id," bought ",bought," sold ",sold," haggled ",deals," saved ",bid_saved)
	return bought>4 and sold>4 and (not "--haggle" in OS.get_cmdline_user_args() or bid_saved>0)
