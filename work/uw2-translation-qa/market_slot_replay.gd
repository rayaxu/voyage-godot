extends SceneTree

const Opening = preload("res://joao_opening.gd")
const Slots = preload("res://opening_slots.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Ali Istanbul checkpoint and an empty output directory")
		quit(1)
		return
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var slots := Slots.new()
	slots.directory = args[1]
	var original := Opening.new()
	if not original.restore(source.game):
		printerr("Checkpoint restore failed")
		quit(1)
		return
	original.seville_tick = 24
	if not original.act("door_0") or original.trading_port() != "istanbul":
		printerr("Market unavailable")
		quit(1)
		return
	var purchase := original.settle_trade(33,true,10,0)
	if purchase.is_empty():
		printerr("Copper purchase failed")
		quit(1)
		return
	for slot in ["manual","auto"]:
		if not slots.write(slot,original.to_save(),source.sea):
			printerr("Could not write ",slot)
			quit(1)
			return
	var prior := original.market_rates.save_state()
	var loaded := original.merchant_stock(33)
	var cash := original.balance
	var expected := original.settle_trade(33,false,4,0)
	if expected.is_empty():
		printerr("Reference sale failed")
		quit(1)
		return
	for slot in ["manual","auto"]:
		var records := Slots.new()
		records.directory = slots.directory
		var found := records.candidates(slot)
		var resumed := Opening.new()
		if found.size()!=1 or not resumed.restore(found[0].game):
			printerr("Unable to reopen ",slot)
			quit(1)
			return
		if resumed.balance!=cash or resumed.merchant_stock(33)!=loaded or resumed.market_rates.save_state()!=prior:
			printerr("State changed across ",slot)
			quit(1)
			return
		if resumed.settle_trade(33,false,4,0)!=expected or resumed.balance!=original.balance or resumed.cargo!=original.cargo or resumed.market_rates.save_state()!=original.market_rates.save_state():
			printerr("Sale after reload diverged in ",slot)
			quit(1)
			return
	print("Purchase ",purchase.paid,", sale ",expected.paid,", final balance ",original.balance,", stock ",original.merchant_stock(33),". Both disk slots reproduced the sale.")
	quit()
