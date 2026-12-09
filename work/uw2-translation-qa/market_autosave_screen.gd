extends SceneTree

const Screen = preload("res://opening.tscn")
const Opening = preload("res://joao_opening.gd")
const Counter = preload("res://iberian_market_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func transact(page: Node, buying: bool, units: int) -> bool:
	var market := page.find_child("TradeCounter",true,false) as Counter
	if market == null: return false
	var item := market.chooser.get_item_index(33)
	if item < 0: return false
	market.chooser.select(item)
	market.chooser.item_selected.emit(item)
	market.quantity.value = units
	var button := market.buy if buying else market.sell
	if button.disabled: return false
	button.pressed.emit()
	return true

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		printerr("Pass the Ali Istanbul checkpoint and an empty slot directory")
		quit(1)
		return
	var source = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var page := Screen.instantiate()
	page.slots.directory = args[1]
	root.add_child(page)
	page.game = Opening.new()
	if not page.game.restore(source.game):
		printerr("Ali checkpoint failed")
		quit(1)
		return
	page.game.seville_tick = 24
	page._navigate("play")
	page._act("door_0")
	var start: int = page.game.balance
	for units: int in [10,-4]:
		var expected: Dictionary = page.game.trade_quote(33,units>0,absi(units))
		var owned: int = page.game.merchant_stock(33)
		if expected.units!=absi(units) or not transact(page,units>0,absi(units)):
			printerr("Market order unavailable")
			quit(1)
			return
		var rates: Dictionary = page.game.market_rates.save_state()
		page.free()
		page = Screen.instantiate()
		page.slots.directory = args[1]
		root.add_child(page)
		page._load_slot("auto")
		if page.game==null or page.game.trading_port()!="istanbul" or page.game.balance!=expected.cash_after or page.game.merchant_stock(33)!=owned+units or page.game.market_rates.save_state()!=rates:
			printerr("Trade button did not persist the expected transaction")
			quit(1)
			return
		print("Restored order ",units,", cash ",page.game.balance,", copper ",page.game.merchant_stock(33))
	print("Starting balance ",start)
	quit()
