extends "res://tests/east_streets_qa.gd"
## No port, letter, time, market or story state injection. Stop on actual
## arrivals. Open the journal, then use the normal controller buttons.
var handled:={}
var receipts:={}
var mail_verified:=false
var mail_args:=OS.get_cmdline_user_args()
var grain_done:=false
var pepper_done:=false
const LetterReader=preload("res://tests/letter_reader.gd")

func open_mail(key:String,sender:String)->bool:
	return await LetterReader.open_mail(self,key,sender)

func back_to_street()->bool:
	return await LetterReader.back_to_street(self)

func reply(row:Dictionary)->bool:
	var g=host.game
	var key:String=row.id+("_reply" if row.letter else "_first")
	if handled.has(key):return failure("duplicate letter "+key)
	var option:int=int("--different-mail" in OS.get_cmdline_user_args())
	var book:Dictionary=g.merchant_board.state.world.voyage
	var old=int(g.balance)
	var began=int(g._bank_elapsed_days)
	var spice:=int(g.market_rates.price(86,2,true,int(g.economy.port_state(86).commerce),false))
	if not await open_mail(key,row.scene.port):return false
	var button=host._port_popup.find_child("Mail_"+key+"_"+str(option),true,false)
	if not is_instance_valid(button):return failure("mail command "+key)
	note("MAIL "+key+" "+row.scene.title+" "+button.text)
	await snap("prompt_"+key)
	if not await pad_choose(button):return failure("mail focus "+key)
	await settle(5)
	if book.archive.is_empty() or book.archive[0].id!=row.id or book.archive[0].day!=began:return failure("mail archive "+key)
	if not row.letter and not row.scene.follow.is_empty():
		if not book.letters.any(func(a):return a.id==row.id and int(a.branch)==option):return failure("no followup "+key)
	elif book.letters.any(func(a):return a.id==row.id):return failure("not closed "+key)
	if row.id=="E11" and option==0 and g._bank_elapsed_days!=began+3:return failure("wedding dates")
	if not row.letter and old-int(g.balance)!=g.merchant_board.Voyage.cost(row.id,option):return failure("payment "+key)
	if row.id=="E01" and row.letter and option==1 and g.balance!=old+180:return failure("wage refund")
	if row.id=="E20" and option==0:
		if row.letter:
			var bill:Dictionary=book.orders.get(g.market_rates.bulletin_key(85,2),{})
			if bill.get("left",0)!=20 or int(bill.end)!=g._bank_elapsed_days+24:return failure("pepper bill")
			note("ORDER "+str(bill))
		else:
			var now:=int(g.market_rates.price(86,2,true,int(g.economy.port_state(86).commerce),false))
			if now<=0 or now>=spice:return failure("pepper price "+str([spice,now]))
			note("MARKET Malacca pepper "+str(spice)+" to "+str(now))
	if row.letter and row.id=="E05":
		var at:=88 if option==0 else 86
		var trend=g.market_rates.bulletins.get(g.market_rates.bulletin_key(at,13),{})
		if trend.get("shift",0)!=(22 if option==0 else 10) or trend.end!=g._bank_elapsed_days+16:return failure("grain bulletin")
		if option==1 and book.orders.get(g.market_rates.bulletin_key(at,13),{}).get("left",0)!=18:return failure("grain order")
		note("MARKET "+str(trend))
	note("ANSWER "+key+" "+str(book.archive[0].text))
	await snap("answer_"+key)
	if not await back_to_street():return false
	receipts[key]=book.archive[0].duplicate(true)
	handled[key]=g._bank_elapsed_days
	if not keep_bank(key):return false
	return true

func steer_to(dest:int,berth:Vector2)->bool:
	if not await super.steer_to(dest,berth):return false
	return await read_dock_mail()

func read_dock_mail()->bool:
	var g=host.game
	if g.is_at_sea() or not g._port_interaction_available() or is_instance_valid(host._east_page):return true
	for row in g.merchant_board.Voyage.inbox(g):
		if not row.ready:continue
		if "--pepper" in OS.get_cmdline_user_args() and row.id!="E20":continue
		if not g.merchant_board.Voyage.choice_issue(g,row.id,row.lead,row.letter).is_empty():continue
		if not await reply(row):return false
	return true

func deliver(port:int,good:int,qty:int,tag:String,extra:=2)->bool:
	var g=host.game
	var book:Dictionary=g.merchant_board.state.world.voyage
	var key:String=g.market_rates.bulletin_key(port,good)
	var bill:Dictionary=book.orders.get(key,{})
	if bill.is_empty() or g.merchant_stock(good)!=qty+extra:return failure("missing stock "+tag)
	var price=int(bill.price)
	if not await open_mail(tag,"可交%s %d 箱"%[g.MARKET_DATA.data.names[good],qty]):return false
	var sale:Button
	for b in host._port_popup.find_children("*","Button",true,false):
		if b.text.begins_with("交割 %d 箱"%qty):sale=b
	var before=int(g.balance)
	if not await pad_choose(sale):return failure("unavailable delivery")
	await settle(6)
	if g.balance-before!=price*qty or g.merchant_stock(good)!=extra or book.orders.has(key):return failure("short consignment")
	await snap(tag+"_delivered")
	note("DELIVER %d %s at %d paid %d surplus %d"%[qty,tag,price,g.balance-before,g.merchant_stock(good)])
	if not await back_to_street() or not keep_bank("delivered_"+tag):return false
	return true

# Take grain from Goa to Malacca. Keep two for the surplus check unless explicitly testing an exact load.
func grain_leg()->bool:
	var g=host.game
	if not await commerce(-1,0):return false
	var before=int(g.balance)
	var extra:=0 if "--exact-grain" in mail_args else 2
	if not await buy_lot(13,18+extra):return failure("grain purchase "+str(g.trade_limit(13,true,0)))
	note("PURCHASE grain "+str(18+extra)+" cost "+str(before-g.balance))
	if "--backhaul" in mail_args:
		var lot:=purchase_plan(g,85,86,26,500,450)
		if lot.is_empty() or int(lot.item)==13:return failure("no extra cargo")
		var cash:=int(g.balance)
		if not await buy_lot(int(lot.item),int(lot.count)):return failure("additional lot")
		note("GRAIN_EXTRA %d %s cost %d expected gain %d"%[lot.count,g.MARKET_DATA.data.names[lot.item],cash-g.balance,int(lot.gain)+int(lot.cost)+g.balance-cash])
	if not await navigate(86):return false
	if not await wait_order("E05"):return false
	if not await deliver(86,13,18,"grain",extra):return false
	if not await commerce(-1,0):return false
	note("CASH grain change "+str(g.balance-before))
	if g.balance<=before:return failure("grain trip loss")
	grain_done=true
	return await prepare_target(85,23)

func stay_overnight()->bool:
	if not await enter(4) or not host.game.act("inn_stay",8):return failure("overnight stay")
	host._render()
	await settle(5)
	return true

# A port call can precede the grain notice or balance of the spice order.
# Keep the cargo, sleep at the local inn and read the actual dated letter.
func wait_order(id:String)->bool:
	var g=host.game
	note("WAIT_ORDER "+str([id,handled,g.merchant_board.state.world.voyage.letters]))
	if not handled.has(id+"_first"):return failure("no invitation "+id)
	for i in 26:
		if handled.has(id+"_reply"):return true
		for row in g.merchant_board.Voyage.inbox(g):
			if row.id==id and row.ready and row.letter:
				return await reply(row)
		if not await stay_overnight():return false
	return failure("no reply "+id)

func wedding()->bool:
	var g=host.game
	for row in g.merchant_board.Voyage.inbox(g):
		if row.id=="E11" and row.ready:
			var accepted:bool=await reply(row)
			return accepted and handled.has("E11_first")
	return false

func pepper_leg()->bool:
	var g=host.game
	# Trade locally while awaiting fresh shipments. An earlier letter may
	# occupy the inbox for 30 days. Leave room for water in a gale.
	for trip in 12:
		if handled.has("E20_first"):break
		var world:Dictionary=g.merchant_board.state.world.voyage
		note("RETURN_FOR_SPICE "+str([trip,world.sailing_days,world.pending,world.get("spices",{})]))
		if not await super.prepare_target(91,26):return false
		if not await super.prepare_target(86,26):return false
	if not handled.has("E20_first"):return failure("no spice request after twelve returns")
	if not await commerce(-1,0):return false
	var before=int(g.balance)
	if not await buy_lot(2,22):return failure("pepper purchase "+str(g.trade_limit(2,true,0)))
	note("PURCHASE pepper 22 cost "+str(before-g.balance))
	if not await navigate(85):return false
	if not await wait_order("E20"):return false
	var delivery_paid:bool=await deliver(85,2,20,"pepper")
	if not delivery_paid:return false
	if not await commerce(-1,0):return false
	note("CASH pepper change "+str(g.balance-before))
	if g.balance<=before:return failure("pepper trip loss")
	pepper_done=true
	if mail_args.has("--wedding"):
		note("GOA wedding inquiry")
		# E11 is rolled on arrival, independently of E20. A missed
		# invitation needs another passage, not a night in the inn.
		var attended:bool=await wedding()
		# Short letters are only rolled on eligible arrivals. A different
		# port can claim the inbox for a month. Keep those trips and all
		# expenses, and stop if the invitation never arrives.
		for attempt in 16:
			if attended or "--revisit-goa" not in mail_args:break
			note("GOA no invitation, round trip %d, occupied %s"%[attempt+1,g.merchant_board.state.world.voyage.pending])
			var to_malacca:bool=await super.prepare_target(86,26)
			if not to_malacca:return failure("cannot leave Goa")
			note("GOA turn back now")
			var to_goa:bool=await super.prepare_target(85,26)
			if not to_goa:return failure("cannot revisit Goa")
			note("GOA revisit "+str(g.merchant_board.state.world.voyage.pending))
			attended=await wedding()
		if not attended:return failure("wedding after pepper")
	return await prepare_target(86,23)

func prepare_target(dest:int,keep:=0)->bool:
	# The rescue now starts at the anchorage. Read any local invitation
	# once the battle is over, before leaving its port of issue.
	if host.game.current_port_id()==86 and not await read_dock_mail():return false
	# Optional route variation. The Cochin letter needs regional storm damage.
	# Actually visit the inn and wait before this leg, never force weather.
	if dest==82 and host.game.current_port_id()==86 and host.game.east.step==6 and mail_args.has("--lost-ship"):
		for arg in mail_args:
			if not arg.begins_with("--malacca-nights="):continue
			var count := clampi(int(arg.get_slice("=",1)),0,30)
			note("MALACCA lodging "+str(count))
			for n in count:
				if not await stay_overnight():return false
	if dest==68 and host.game.current_port_id()==85 and mail_args.has("--lost-ship") and not mail_args.has("--grain") and not handled.has("E03_first"):
		if not await revisit_cochin(): return false
	if dest==68 and host.game.current_port_id()==85 and "--grain" in OS.get_cmdline_user_args() and not grain_done:
		if not await grain_leg():return false
	if dest==95 and host.game.current_port_id()==86 and "--pepper-haul" in OS.get_cmdline_user_args() and not pepper_done:
		if not await pepper_leg():return false
	return await super.prepare_target(dest,keep)

# Malacca may issue E05 before the first arrival at Cochin. Return from
# Goa when a new long-form event is allowed. Never write weather or mail.
func revisit_cochin()->bool:
	var g=host.game
	var book:Dictionary=g.merchant_board.state.world.voyage
	note("COCHIN "+str([book.facts.get("storm",0),book.facts.get("storm_region",0),book.last_long]))
	for day in 31:
		if g._bank_elapsed_days-int(book.last_long)>=30:break
		if not await stay_overnight():return false
	# A ready reply takes priority over starting a new correspondence.
	if not await read_dock_mail():return false
	if not await super.prepare_target(82,24):return false
	if not handled.has("E03_first") and handled.has("E05_reply"):
		if not await super.prepare_target(92,24) or not await super.prepare_target(82,24):return false
	if not handled.has("E03_first"):return failure("no Cochin invitation "+str(book.facts))
	if not await super.prepare_target(85,24):return false
	return true


# One more silver run before calling at Sakai. A sale in a second
# voyage is required. Two partial sales on the same trip must not count.
func passage(dest:int)->bool:
	var g=host.game
	if "--silver" in OS.get_cmdline_user_args() and dest==98 and g.current_port_id()==99 and not handled.has("E01_first"):
		for other in [94,99,94,99]:
			if not await prepare_target(other,19):return false
		var facts:Dictionary=g.merchant_board.state.world.voyage.facts
		if facts.get("silver",0)<2 or not handled.has("E01_first"):return failure("two silver shipments "+str(facts))
	return await super.passage(dest)

# Completion of the main plot alone is insufficient. Check the selected
# side trips in a synchronous function, independent of the dialogue driver.
func verify_mail()->bool:
	var required:Array[String]=[]
	if mail_args.has("--grain") and not grain_done:return failure("no delivery")
	if mail_args.has("--pepper-haul") and not pepper_done:return failure("no pepper delivery")
	if mail_args.has("--pepper"):
		required.assign(["E20_first","E20_reply"])
	elif mail_args.has("--silver"):
		required.assign(["E01_first","E01_reply"])
	elif mail_args.has("--lost-ship") and not mail_args.has("--grain"):
		# Require both halves of the missing ship event, never an arbitrary letter.
		required.assign(["E03_first","E03_reply"])
	else:
		required.assign(["E05_first","E05_reply"])
	if mail_args.has("--wedding"):required.append("E11_first")
	var book:Dictionary=host.game.merchant_board.state.world.voyage
	for key in required:
		var id:=key.get_slice("_",0)
		if not handled.has(key) or not book.seen.has(id):return failure("missing event "+key)
		if key.ends_with("_reply") and handled[key]<=handled[id+"_first"]:return failure("reply order "+id)
		if not receipts.has(key) or receipts[key].id!=id or not book.archive.has(receipts[key]):return failure("missing archived decision "+key)
	print("MAIL_VERIFIED ",required)
	return true

func keep_bank(label:String)->bool:
	if not super.keep_bank(label):return false
	# Returning to the title clears host.game. Audit the live archive while
	# the final episode and the ending save still refer to this captain.
	if host.game.has_reached_ending():
		mail_verified=verify_mail()
		return mail_verified
	return true

func voyage(id:String,limit:int)->bool:
	var complete:bool=await super.voyage(id,limit)
	if not complete:return false
	print("MAILDAYS ",handled)
	return mail_verified
