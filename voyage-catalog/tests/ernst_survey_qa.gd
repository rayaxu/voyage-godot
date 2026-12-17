extends "res://tests/ernst_continuous_qa.gd"
## Supplementary test for the survey commission after a real chart report.
## Same calendar and ship throughout. --public publishes the chart.
const Reader=preload("res://tests/letter_reader.gd")
var payouts:=0

func departure(dest:int)->bool:
	if not g.merchant_board.active():
		if not await enter(6) or not g.company_action("register"):return fail("register")
		note("REGISTER "+g.last_receipt)
		if not checkpoint("company"):return false
	return await super.departure(dest)

func mail(key:String,option:int)->bool:
	if g._open_facility_slot()>=0:
		if not g.act("back") and not g.act("to_street"):return fail("return to street")
		host._render()
		await settle(5)
	if not await Reader.open_mail(self,key,"伦敦" if key=="E19_reply" and "--public" in options else "阿姆斯特丹"):return false
	var button=host._port_popup.find_child("Mail_"+key+"_"+str(option),true,false)
	if not is_instance_valid(button) or button.disabled:return fail("letter "+key)
	await snap("prompt_"+key)
	if not await pad_choose(button):return fail("focus "+key)
	await settle(5)
	var book:Dictionary=g.merchant_board.state.world.voyage
	if book.archive.is_empty() or book.archive.front().id!="E19":return fail("archive "+key)
	note("REPLY "+key+" "+book.archive.front().text)
	await snap("answer_"+key)
	if not await Reader.back_to_street(self):return false
	return checkpoint(key)

func madeira()->bool:
	if not await survey():return false
	return await super.madeira()

func survey()->bool:
	var book:Dictionary=g.merchant_board.state.world.voyage
	var public_chart:bool="--public" in options
	var first_port:=32 if public_chart else 29
	if book.facts.get("survey",0)<=0:return fail("no chart reports")
	for i in 26:
		note("SURVEY_RETURN "+str([book.sailing_days,book.pending,book.last_long,book.facts.get("survey")]))
		if book.pending.get("id","")=="E19":break
		if not await navigate(first_port) or not await navigate(33):return false
	if book.pending.get("id","")!="E19":return fail("no request within 26 visits")
	if not await mail("E19_first",int(public_chart)):return false
	var demands:Array=book.letters.filter(func(m):return m.id=="E19")
	if demands.size()!=1 or book.facts.sounding!=0:return fail("bad survey")
	var due=int(demands.front().due)
	for i in 28:
		if g._bank_elapsed_days>=due:break
		if not await inn():return false
	if g._bank_elapsed_days<due:return fail("survey clock")
	# Read the overdue letter before either sounding. Payment stays locked.
	if g._open_facility_slot()>=0 and not g.act("back") and not g.act("to_street"):return fail("leave inn")
	host._render()
	await settle(5)
	if not await Reader.open_mail(self,"overdue","待亲航"):return false
	for i in 2:
		var action=host._port_popup.find_child("Mail_E19_reply_"+str(i),true,false)
		if not is_instance_valid(action) or not action.disabled:return fail("premature reply")
	await snap("overdue")
	if not await Reader.back_to_street(self):return false
	for port in [first_port,29 if public_chart else 32]:
		if not await navigate(port):return false
		var mask=book.facts.sounding
		note("SOUNDING "+str(mask))
		if mask!=((1 if port==32 else 2) if port==first_port else 3):return fail("no sounding")
		if not checkpoint("lead_"+str(port)):return false
	if not await navigate(33) or not await mail("E19_reply",1):return false
	if not book.has("pilot") or int(book.pilot.end)!=g._bank_elapsed_days+90:return fail("terms")
	var passage=g.merchant_board.Voyage.Rare.Passages
	if public_chart:
		if not passage.escort(g,29,32) or passage.escort(g,29,41):return fail("escort scope")
	else:
		if passage.escort(g,29,32):return fail("private contract")
		for port in [29,32,33,29,33]:
			if not await departure(port):return false
			var before=int(g.balance)
			if not await steer_to(port,Game.Harbors.berth(port)):return false
			var paid=int(g.balance)-before
			note("PILOT "+str(port)+" paid "+str(paid))
			if paid!=(180 if payouts<3 else 0):return fail("pilot fee")
			payouts+=1
		if book.has("pilot"):return fail("all fees used")
	return checkpoint("survey_complete")
