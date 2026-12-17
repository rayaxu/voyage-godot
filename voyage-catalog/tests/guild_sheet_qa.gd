extends "res://tests/ali_continuous_qa.gd"
## Layout fixtures for the guild ledger. Calendar, city and navigation are
## chosen to exercise every job kind in the same viewport. No travel claims.
var inspected:={}
func inspect_job(id:String,kind:String)->bool:
	host._open_guild_jobs()
	await settle(8)
	var popup=host._port_popup
	if not popup.is_ancestor_of(root.gui_get_focus_owner()):return fail("guild focus "+id)
	if not fits(popup):return fail("clipped listings "+id)
	host._inspect_guild_job(id)
	await settle(8)
	popup=host._port_popup
	if not is_instance_valid(popup) or popup.name!="GuildJobDetails":return fail("no preview")
	if not fits(popup):return fail("clipped details "+id)
	if root.gui_get_focus_owner().text!="返回":return fail("unsafe default")
	await snap("terms_"+kind)
	if pad_mode:await press_button(JOY_BUTTON_B)
	else:await key(KEY_ESCAPE)
	await settle(4)
	if not is_instance_valid(host._port_popup) or host._port_popup.name!="GuildJobsPanel":return fail("back to guild")
	host._close_port_popup()
	inspected[kind]=true
	return true

func fits(popup:Control)->bool:
	var frame=popup.get_child(0).get_child(0)
	if not popup.get_global_rect().encloses(frame.get_global_rect()):return false
	for sc in popup.find_children("*","ScrollContainer",true,false):
		if sc.size.y<40 or sc.size.x<200:return false
		if sc.get_child(0).size.x>sc.size.x+1:return false
	return true

func main()->bool:
	if not await begin("ali"):return false
	if not await walk_intro() or not await watch_ali():return false
	for slot in [2,1,3,8,2]:
		if not await enter(slot) or not await watch_ali():return false
	if not await enter(6) or not g.company_action("register"):return fail("register")
	for p in [29,136,135]:
		g.location=Game.TOWN_IDS.find_key(p)
		g._active_visit={}
		g.seville_tick=18
		if not await enter(6):return false
		host._render()
		await settle(3)
		var seen={}
		for day in 30:
			var entries=g._guild_listings(p)
			for id in entries:
				var entry=entries[id]
				if seen.has(entry.kind):continue
				if not await inspect_job("guild_job_list_"+id,str(p)+"_"+entry.kind):return false
				seen[entry.kind]=true
			if seen.size()==(5 if p==29 else 1):break
			g._advance_bank_calendar(1)
		if seen.size()!=(5 if p==29 else 1):return fail("missing job kinds")
	note("LEDGERS "+str(inspected.keys()))
	return true

func _run()->void:
	await finish(await main())
