extends "res://tests/east_streets_qa.gd"
## Local counter fixture. Start at the guild door, walk up and sideways,
## accept an order with the pad, then read it again in both views.
func voyage(id:String,limit:int)->bool:
	active=id
	var g=Game.new()
	g.start_east(id)
	g._advance_bank_calendar(7 if id=="ming" else 17)
	g.economy.trade_fame=1200
	g.balance=50000
	g._active_visit={}
	g.seville_tick=20
	g.seville_slot=6
	g.location=str(Game.TOWN_IDS.find_key(Game.Court.CAPITALS.find_key(g.country_id)))+"_room"
	g._announce_court_invitation(6)
	host.page="play"
	host.game=g
	host._render()
	await settle(20)
	direction(Vector2i.UP,true)
	await settle(80)
	direction(Vector2i.UP,false)
	await settle(9)
	var st=host._live_stage
	assert(st._occupied_cells(st._player_id).has(Vector2i(10,4)))
	direction(Vector2i.RIGHT,true)
	await settle(24)
	direction(Vector2i.RIGHT,false)
	await settle(5)
	direction(Vector2i.UP,true)
	await settle(4)
	direction(Vector2i.UP,false)
	await settle(5)
	if not host.md_ui.menu_open:await press_button(JOY_BUTTON_A)
	await settle(4)
	if not host.md_ui.menu_open or st.actor_facing(st._player_id)!="up":return failure("counter facing")
	await snap("orders")
	var accepted=false
	for button in host.md_ui.counter.find_children("*","Button",true,false):
		if "接受" in button.text and "委托" in button.text and button.is_visible_in_tree():
			accepted=await pad_choose(button)
			break
	if not accepted:return failure("cannot accept")
	await settle(8)
	print("ISSUE ",host.notice," written ",host._interior._fac_npc_quote.text)
	var name:String="堺折扇" if id=="urano" else "云锦"
	if name not in host.notice or host.notice!=host._interior._fac_npc_quote.text:return failure("missing receipt")
	if st.actor_facing(st._player_id)!="up":return failure("turn after order")
	await snap("issue")
	await press_button(JOY_BUTTON_A)
	await settle(6)
	await snap("register")
	print("REGISTER ",host.notice," written ",host._interior._fac_npc_quote.text)
	if name not in host.notice or "已有 0 箱" not in host._interior._fac_npc_quote.text:return failure("register")
	host._open_voyage_log()
	await settle(5)
	var row=host.find_child("VoyageCourtOrder",true,false)
	if not is_instance_valid(row) or name not in row.text:return failure("journal")
	if is_instance_valid(row):
		var parent=row.get_parent()
		while parent and not (parent is ScrollContainer):parent=parent.get_parent()
		if parent:parent.ensure_control_visible(row)
	await settle(3)
	await snap("log")
	print("COUNTER_OK ",id," ",name)
	return true
