extends "res://tests/east_pier_pad_qa.gd"
## Synthetic ten-ship layout exercise. Never count this as a continuous run.
func probe_box(tag:String)->bool:
	await settle(8)
	var sheet=host._port_popup.get_child(0).get_child(0)
	var rect=sheet.get_global_rect()
	var fits=host.get_viewport_rect().encloses(rect)
	note("SHEET "+tag+" "+str([host.get_viewport_rect(),rect,fits]))
	await snap(tag)
	var scroll=host._port_popup.find_children("*","ScrollContainer",true,false)
	if scroll.size()!=1:return failure("missing fleet list")
	var rows=scroll[0].get_child(0)
	if rows.get_child_count()!=10:return failure("missing ships")
	var last=rows.get_child(9)
	for cycle in 15:
		if root.gui_get_focus_owner()==last:break
		await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	await settle(8)
	if root.gui_get_focus_owner()!=last or not scroll[0].get_global_rect().encloses(last.get_global_rect()):
		return failure("last ship "+str([last.get_global_rect(),scroll[0].get_global_rect()]))
	var title:Label=sheet.get_child(0).get_child(0)
	if "10 / 10" not in title.text:return failure("last range "+title.text)
	await snap(tag+"_last")
	await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	var back=root.gui_get_focus_owner()
	if not is_instance_valid(back) or not back.text.begins_with("返回") or not host.get_viewport_rect().encloses(back.get_global_rect()):
		return failure("fleet back "+str(back))
	return fits

func voyage(id:String,limit:int)->bool:
	active=id
	root.size=Vector2i(960,540)
	root.content_scale_size=Vector2i(960,540)
	await settle(4)
	host._start_game(id)
	var g=host.game
	g._departed=true
	g._ship=true
	g.east.step=12
	g.east.choices="0".repeat(12)
	g.location="port_47"
	g.cargo={"0":2,"5":4}
	for j in 9:
		g._append_yard_vessel("spare","caravela_latina",{"name":"早潮%d号"%(j+1),"hull":27,"crew":30,"guns":10,"movement":3,"hold":80})
		g._set_escort_crew(g.fleet_prizes[j],8)
		g.fleet_prizes[j].cargo={"1":4}
	var passed:=true
	if not g.act("door_3"):return failure("pier setup")
	host._render()
	if not await ready_at_counter() or not await choose_service("补给"):return false
	passed=await probe_box("ten_stores") and passed
	await press_button(JOY_BUTTON_RIGHT_SHOULDER)
	if root.gui_get_focus_owner().text!="全部补给":return failure("back to all")
	await press_button(JOY_BUTTON_A)
	if panel()!="MDProvisionQuote":return failure("no quote")
	await settle(7)
	var text=host._port_popup.find_child("CounterLine",true,false)
	if not is_instance_valid(text) or not str(g.full_supply_quote().cost-g.balance) in text.text:return failure("shortfall")
	if not host.get_viewport_rect().encloses(text.get_global_rect()):return failure("shortfall layout")
	await snap("shortfall")
	if not await choose_text(host._port_popup,"返回"):return failure("shortfall return")
	await press_button(JOY_BUTTON_B)
	if not await enter(0) or not await ready_at_counter():return false
	if not await choose_service("积货卖出"):return false
	passed=await probe_box("ten_sell") and passed
	await press_button(JOY_BUTTON_B)
	if not await choose_service("商品买入") or not await choose_service("继续"):return false
	await press_button(JOY_BUTTON_A)
	if not g.crew_officer("flagship","accountant").is_empty() and not await next_dialog():return false
	if not await next_dialog() or panel()!="MDMarketShips":return await counter_fail("ship selection")
	passed=await probe_box("ten_buy") and passed
	await press_button(JOY_BUTTON_B)
	if not passed:return failure("panel overflow")
	return true
