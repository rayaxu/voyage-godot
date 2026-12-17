extends "res://tests/ali_continuous_qa.gd"
## From the same unmodified opening, register a company instead of pursuing
## the second audience. The final four receipts are the end of this QA route.
func second()->bool:
	if not g.fleet_yard_service("flagship","figure",7):return fail("figure")
	if not await enter(6) or not g.company_action("register"):return fail("company")
	if not await enter(7) or not g.act("sign_collector"):return fail("collector")
	if not checkpoint("charter"):return false
	for p in [20,5,26,57,63,59,61,102,70,68,85,92,82,83,90,86,95,94]:
		if not await travel(p):return false
	if not checkpoint("quanzhou"):return false
	return await east()

func east()->bool:
	if not await enter(9):return false
	for item in [104,105,106]:
		if not g.act("outfit_buy_"+str(item)):return fail("buy "+str(item))
	if not g.act("equip_柳叶刀"):return fail("equip")
	for id in [301,302]:
		if not await field(id,94):return false
	if not await travel(130) or not await field(300,130):return false
	return await west()

func west()->bool:
	for p in [94,95,86,90,83,82,92,85,68,70,102,61,59,63,57,56]:
		if not await travel(p):return false
	if not checkpoint("amazon"):return false
	return await amazon()

func amazon()->bool:
	if not await field(303,56):return false
	for p in [57,26,5,18]:
		if not await travel(p):return false
	if not await enter(7):return false
	for id in [301,302,300,303]:
		var quote=g.discoveries.report_quote(id,18)
		var old=g.balance
		var fame=g.adventure_fame
		var cmd="report_"+str(id)
		if not g.act(cmd) or g.balance-old!=int(quote.gold) or g.adventure_fame-fame!=int(quote.fame) or cmd in action_keys() or g.act(cmd):return fail("receipt "+str(id))
		note("REPORT "+str(quote))
	return checkpoint("paid")

func select_village(text:String)->bool:
	await settle(3)
	for button in host._village_panel.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text==text:
			if not pad_mode:
				button.grab_focus()
				await key(KEY_ENTER)
				return true
			return await pad_choose(button) or fail("cannot choose "+text)
	return fail("missing button "+text)

func field(id:int,port:int)->bool:
	if not await departure(port):return false
	var sea=host.sea
	var site=g.discoveries.village_data(id)
	var water=[]
	var start=Vector2i(sea._ship.floor())
	for dx in range(-2,3):
		for dy in range(-2,3):
			water.append(Vector2i(site.x+dx,site.y+dy))
	water.sort_custom(func(a,b):return finder.distance(start,a)<finder.distance(start,b))
	for cell in water:
		if cell!=start and finder._find_route(start,cell).is_empty():continue
		note("GO "+str(cell)+" village "+str(id))
		if not await steer_to(-1,Vector2(cell)):return false
		await settle(2)
		if sea.nearby_village!=id:return fail("no nearby village "+str(sea.nearby_village))
		sea._visit_nearby_village()
		await settle(2)
		if g.discoveries.village_id!=id or g.discoveries.hospitality!=0:return fail("landfall")
		await snap("land"+str(id))
		var cost=g._food_tenths
		for i in 18:
			if not await select_village("探索宝物"):return false
			await settle(3)
			if not await select_village("继续"):return false
			if g.discoveries.has_finding(id):
				await settle(2)
				var picture=host._village_panel.find_child("FindingPicture",true,false)
				if not is_instance_valid(picture) or not picture.texture or not picture.is_visible_in_tree():return fail("blank illustration")
				await snap("finding"+str(id))
				if not await select_village("继续"):return false
				break
			if not await select_village("款待") or not await select_village("是"):return false
			await settle(2)
			var status:=""
			for label in host._village_panel.find_children("*","Label",true,false):
				status+=label.text
			var ready:bool=g.discoveries.can_find(g.captain_attribute(7),g.captain_attribute(3),g.discoveries.hospitality,int(site.importance))
			if not ("愿意带路" if ready else "还不肯带路") in status:return fail("hospitality feedback "+status)
			if not await select_village("继续"):return false
			if g.discoveries.hospitality!=5*(i+1) or cost-g._food_tenths!=20*(i+1):return fail("entertain")
		note("DISCOVERY "+site.finding+" hospitality "+str(g.discoveries.hospitality)+" expense "+str(cost-g._food_tenths))
		if not g.discoveries.has_finding(id):return fail("not found")
		if not await select_village("出航") or not await select_village("是"):return false
		await settle(6)
		if not await steer_to(port,Game.Harbors.berth(port)):return false
		return checkpoint("finding"+str(id))
	return fail("unreachable "+str(id))
