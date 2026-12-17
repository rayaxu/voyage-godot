extends "res://tests/expedition_voyage_qa.gd"
## A real outbound letter and a return to the issuing guild via the ledger.
func east()->bool:
	if not await travel(130) or not await enter(6):return false
	var destination=-1
	var chosen=""
	var day=g._bank_elapsed_days
	for event in g.actions():
		if event.id.begins_with("guild_job_list_"):
			chosen=event.id
			var entry=g._guild_listings(130)[chosen.trim_prefix("guild_job_list_")]
			destination=entry.port
			break
	if destination<0:return fail("no letter")
	note("SEND "+chosen+" to "+str(destination))
	if not await ledger(chosen,"issued"):return false
	if not checkpoint("outgoing") or not await travel(destination):return false
	if not await enter(6) or not await ledger("guild_job_deliver","deliver"):return false
	if g.guild_jobs.job.phase!=Game.GuildJobs.CLAIM or g.guild_jobs.job.late:return fail("delivery")
	if not checkpoint("receipt") or not await travel(130):return false
	if not await enter(6):return false
	var old=g.balance
	var fame=g.economy.trade_fame
	if not await ledger("guild_job_claim","paid"):return false
	if g.balance!=old+700 or g.economy.trade_fame!=fame+50 or not g.guild_jobs.job.is_empty():return fail("payment")
	note("RETURN %d days, 700G, 50 fame"%(g._bank_elapsed_days-day))
	return checkpoint("paid")

func choose_letter(button:Button)->bool:
	if pad_mode:return await pad_choose(button)
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:return false
	button.grab_focus()
	await key(KEY_ENTER)
	return true

func ledger(id:String,tag:String)->bool:
	var label=""
	for action in g.actions():
		if action.id==id:label=action.label
	if label=="":return fail("no action "+id)
	host._render()
	await settle(5)
	host._open_guild_jobs()
	await settle(5)
	await snap("letter_"+tag)
	var button:Button
	for b in host._port_popup.find_children("*","Button",true,false):
		if b.text==label:button=b
	if root.gui_get_focus_owner()!=button:return fail("default focus "+id)
	if not await choose_letter(button):return fail("cannot select "+id)
	await settle(4)
	if tag=="issued":
		if not is_instance_valid(host._port_popup):return fail("missing preview")
		await snap("letter_preview")
		if not await choose_letter(host._port_popup.find_child("GuildJobAccept",true,false)):return fail("accept")
		await settle(4)
	if not await wait_modal():return false
	return true
