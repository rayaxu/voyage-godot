extends SceneTree

const Opening = preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Pass the Ali Istanbul checkpoint")
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var game := Opening.new()
	if not game.restore(record.game):
		quit(1)
		return
	var offset := game.fleet_prizes.size()
	var vessel := {"id":"md-1-0","hull":32,"hull_max":40,"movement":2,"cell":[2,3],"crew":12,"crew_max":32,
		"guns":4,"gun_kind":"culverin","ammo":8,"cargo":{"33":7},"water_tenths":50}
	if not game.receive_prize(vessel,"甲"):
		quit(1)
		return
	vessel.gun_kind = "saker"
	vessel.cargo["33"] = 4
	vessel.ammo = 2
	if not game.receive_prize(vessel,"乙"):
		quit(1)
		return
	var resumed := Opening.new()
	if not resumed.restore(JSON.parse_string(JSON.stringify(game.to_save()))):
		printerr("Unable to reload two captured vessels")
		quit(1)
		return
	var first := resumed.fleet_prizes[offset]
	var second := resumed.fleet_prizes[offset+1]
	if first.id==second.id or first.name!="甲" or second.name!="乙" or first.type=="" or second.type!=first.type:
		printerr("Lost captured vessel identity")
		quit(1)
		return
	if first.cargo!={"33":7} or second.cargo!={"33":4} or first.ammo!=8 or second.ammo!=2 or first.staff!=0 or second.staff!=0:
		printerr("Cargo, ammunition or assigned crew changed")
		quit(1)
		return
	var roster := resumed.fleet_yard_roster()
	if roster[offset+1].installed_gun_kind!="culverin" or roster[offset+2].installed_gun_kind!="saker":
		printerr("Cannons mapped to wrong vessel")
		quit(1)
		return
	resumed.seville_tick = 24
	if not resumed.act("door_0") or not resumed.trade(33,false,3,offset+2) or first.cargo!={"33":7} or second.cargo!={"33":1}:
		printerr("Targeted unloading debited wrong vessel")
		quit(1)
		return
	print("Two prizes restored: ",first.id," / ",second.id,", model ",first.type,", copper after targeted sale ",first.cargo," / ",second.cargo)
	if not resumed.trade(33,false,7,offset+1) or not resumed.act("to_street") or not resumed.act("door_2"):
		printerr("Unable to unload first vessel and enter shipyard")
		quit(1)
		return
	var officers := resumed.fleet_officers()
	if not resumed.fleet_yard_service(first.id,"figure",1) or resumed.fleet_yard_roster()[offset+1].figure!=1:
		printerr("Unable to fit departing vessel with figurehead")
		quit(1)
		return
	if officers.is_empty() or not resumed.assign_crew_officer(first.id,"captain",officers[0].id) or not resumed.set_crew_watch(first.id,20,60):
		printerr("Unable to set departing vessel's officer and watch")
		quit(1)
		return
	var sell := "fleet_yard_sell_%d" % offset
	var quoted := Opening.FleetYard.resale_value(first)
	var offers := resumed.actions().filter(func(entry): return entry.id == sell)
	if quoted <= 7 or offers.size() != 1 or not str(offers[0].label).ends_with("%d 金币" % quoted):
		printerr("Missing resale quote for the selected vessel")
		quit(1)
		return
	var before := resumed.balance
	resumed._set_escort_crew(first,1)
	if resumed.act(sell) or resumed.act("fleet_yard_sell_%d" % (offset+1)) or resumed.balance != before:
		printerr("A staffed ship or a ship carrying copper was sold")
		quit(1)
		return
	resumed._set_escort_crew(first,0)
	var laden := Opening.new()
	if not laden.restore(JSON.parse_string(JSON.stringify(resumed.to_save()))):
		quit(1)
		return
	var quote_action := "fleet_yard_quote_loaded_" + str(second.id)
	var confirm_action := "fleet_yard_confirm_loaded_" + str(second.id)
	if laden.act(confirm_action) or not laden.act(quote_action) or not laden.act("fleet_yard_cancel_sale") or laden.act(confirm_action) or laden.balance != before or laden.fleet_prizes[offset+1].cargo != {"33":1}:
		printerr("Cancellation did not preserve ship, cargo and cash")
		quit(1)
		return
	var approved := Opening.new()
	if not laden.act(quote_action) or not approved.restore(JSON.parse_string(JSON.stringify(laden.to_save()))) or not approved.act(confirm_action):
		printerr("Could not confirm the selected laden vessel after restoring the quote")
		quit(1)
		return
	if approved.act(confirm_action) or approved.fleet_prizes.size() != offset+1 or approved.fleet_prizes[offset].id != first.id or approved.balance != before + Opening.FleetYard.resale_value(second) or approved.merchant_stock(33) != resumed.merchant_stock(33)-1:
		printerr("Incorrect loaded-ship sale settlement")
		quit(1)
		return
	print("Laden sale: cancellation preserved vessel; confirmed after reload, debited one copper, paid once.")
	for crew in [0, 7]:
		var transfer := Opening.new()
		if not transfer.restore(JSON.parse_string(JSON.stringify(resumed.to_save()))): quit(1); return
		var successor := transfer.fleet_prizes[offset+1]
		transfer._set_escort_crew(successor, crew)
		var select := "fleet_yard_successor_" + str(successor.id)
		var commit := "fleet_yard_handover_" + str(successor.id)
		var original_name := transfer.ship_name
		var price := transfer.flagship_resale_value()
		if not transfer.act(select) or not transfer.act("fleet_yard_cancel_handover") or transfer.act(commit) or transfer.ship_name != original_name or transfer.balance != before:
			printerr("Flagship cancellation lost state")
			quit(1)
			return
		if not transfer.act(select) or not transfer.restore(JSON.parse_string(JSON.stringify(transfer.to_save()))) or not transfer.act(commit):
			printerr("Flagship confirmation unavailable after reload")
			quit(1)
			return
		var handed := Opening.new()
		if not handed.restore(JSON.parse_string(JSON.stringify(transfer.to_save()))) or handed.act(commit) or handed.ship_name != second.name or handed.sailors != crew or handed.cargo != {"33":1} or handed.ship_supply(0,"water") != 50 or handed.ship_supply(0,"ammo") != 20 or handed.balance != before + price or handed.fleet_prizes.size() != offset+1 or handed._flagship_hull_max() != 40:
			printerr("Flagship settlement or reload lost successor state")
			quit(1)
			return
		print("Flagship transfer retained ", crew, " sailors, one copper, five water and two rounds; cash credited once.")
	for room: int in [quoted, 7, 0]:
		var fork := Opening.new()
		if not fork.restore(JSON.parse_string(JSON.stringify(resumed.to_save()))):
			quit(1)
			return
		fork.balance = Opening.BANK_CASH_CAP - room
		if not fork.act(sell) or fork.balance != Opening.BANK_CASH_CAP or fork.fleet_prizes.size() != offset + 1 or fork.fleet_prizes[offset].id != second.id or not fork.last_receipt.contains("收到 %d 金币" % room):
			printerr("Incorrect settlement: room=", room, " balance=", fork.balance, " count=", fork.fleet_prizes.size(), " receipt=", fork.last_receipt)
			quit(1)
			return
		var loaded := Opening.new()
		if not loaded.restore(JSON.parse_string(JSON.stringify(fork.to_save()))) or loaded.act(sell) or loaded.balance != fork.balance or loaded.fleet_prizes[offset].cargo != {"33":1}:
			printerr("Post-sale restore lost cargo or duplicated the sale")
			quit(1)
			return
	print("Resale quote ", quoted, "; credited full price, 7 and 0 at purse limits; crew and copper blocked sale.")
	if not resumed.act("fleet_yard_sell_%d" % offset) or resumed.fleet_prizes.size()!=offset+1:
		printerr("Unable to sell unloaded escort")
		quit(1)
		return
	if not resumed.receive_prize(vessel,"丙"):
		printerr("Unable to capture replacement")
		quit(1)
		return
	var again := Opening.new()
	if not again.restore(JSON.parse_string(JSON.stringify(resumed.to_save()))):
		printerr("Unable to restore replacement")
		quit(1)
		return
	var replacement := again.fleet_prizes[offset+1]
	if again.fleet_yard_roster()[offset+2].figure!=-1:
		printerr("Replacement inherited the sold vessel's figurehead")
		quit(1)
		return
	if replacement.id!=first.id or replacement.name!="丙" or again.crew_watch(replacement.id)!=Opening.FleetYard.DEFAULT_WATCH or not again.crew_officer(replacement.id,"captain").is_empty():
		printerr("Replacement inherited the sold vessel's settings")
		quit(1)
		return
	if again.fleet_prizes[offset].id!=second.id or again.fleet_prizes[offset].cargo!={"33":1} or not again.assign_crew_officer(second.id,"captain",officers[0].id):
		printerr("Retained vessel or officer unavailable after sale")
		quit(1)
		return
	print("Sold ",first.id,", reacquired ",replacement.id,", officer reassigned to ",second.id)
	quit()
