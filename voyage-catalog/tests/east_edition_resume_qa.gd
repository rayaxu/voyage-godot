extends "res://tests/east_pier_pad_qa.gd"
## Continuation only. Always resume a real captured bank and identify it in the log.
# The regular voyage test still starts at the title and checks its complete itinerary.
func verify_mail()->bool:
	var book:Dictionary=host.game.merchant_board.state.world.voyage
	for key in handled:
		if not book.seen.has(key.get_slice("_",0)) or not receipts.has(key) or not book.archive.has(receipts[key]):
			return failure("missing resumed letter "+key)
	return true

func voyage(id:String,limit:int)->bool:
	active=id
	var source:=""
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--source="):source=option.trim_prefix("--source=")
	if not pad_mode or not FileAccess.file_exists(source):return failure("missing original slot")
	var slot=JSON.parse_string(FileAccess.get_file_as_string(source))
	if not slot is Dictionary or slot.game.captain_id!=id or slot.game.east.has("edition"):
		return failure("wrong edition or captain")
	var stage:=int(slot.game.east.step)
	if id=="ming" and stage not in [13,14,15]:return failure("expected return from India")
	if id=="urano" and stage not in [11,12,13,14,15]:return failure("expected Atlantic or Pacific landfall")
	if not host.slots.write("manual",slot.game,slot.sea):return failure("slot write")
	host._load_slot("manual")
	await settle(5)
	var g=host.game
	if host.page!="play" or not g or g.captain_id!=id:return failure("load")
	var expected:=10 if id=="ming" else 12
	if g.east.step!=expected or g.has_reached_ending():return failure("wrong continuation")
	if g.balance!=slot.game.balance or g._bank_elapsed_days!=slot.game.bank_elapsed_days:return failure("cash or date after migration")
	print("RESUME_ONLY ",id," ",source.get_file()," ",stage," -> ",expected," sha256 ",FileAccess.get_sha256(source))
	note("OLD_SLOT "+str(g.east.save_state()))
	if not keep_bank("resumed"):return false
	var passed:=await play_remaining(id,limit,2 if id=="ming" else 1)
	if passed:print("CONTINUED_TO_TITLE ",id," ",source.get_file()," ",hits," fights ",calls," calls")
	return passed

func passage(dest:int)->bool:
	var g=host.game
	var origin:int=g.current_port_id()
	if origin==122 and dest==44:
		if g.isthmus.hired():
			if not await prepare_target(46):return false
			if not await reclaim():return false
		else:
			# A ship that rounded South America has no deed to redeem.
			# Keep the original flagship around the cape, no overland transfer.
			var original:String=g.ship_name
			for stop in [51,124,126,125,128,53,52,56,42,43,50]:
				if not await prepare_target(stop):return false
			if g.isthmus.hired() or g.ship_name!=original:return failure("lost original ship")
			print("PACIFIC_ROUND ",original)
		return await prepare_target(44,25)
	if dest==86 and origin in [85,92]:
		if origin==85 and not await prepare_target(92,18):return false
		if not await prepare_target(82,19):return false
		return await prepare_target(86,20)
	return await super.passage(dest)

func reclaim()->bool:
	var g=host.game
	if not await enter(3) or not await ready_at_counter():return false
	if not g.isthmus.hired() or not g.isthmus.issue(g).is_empty():return failure("return unavailable "+g.isthmus.issue(g))
	var before:Dictionary=g.isthmus.receipt.duplicate(true)
	var coins:=int(g.balance)
	var day:=int(g._bank_elapsed_days)
	if not await choose_service("还船取契") or panel()!="IsthmusPanel":return failure("deed panel")
	await press_button(JOY_BUTTON_B)
	if not panel().is_empty() or not g.isthmus.hired() or g.balance!=coins:return failure("deed cancel")
	if not await choose_service("还船取契"):return failure("reopen deed")
	if not await pad_choose(host._port_popup.find_child("SignIsthmus",true,false)):return failure("sign")
	await settle(12)
	if g.current_port_id()!=47 or g.isthmus.hired():return failure("wrong return bank")
	if g._bank_elapsed_days!=day+g.isthmus.DAYS or g.balance!=coins:return failure("return day or price")
	if g.isthmus._pack(g)!=before:return failure("stored fleet changed")
	if not keep_bank("reclaimed"):return false
	print("OLD_DEED_RETURN ",g.ship_name," ",g._sailors," crew, hull ",g._flagship_hull())
	return true
