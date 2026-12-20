extends VBoxContainer

signal completed(receipt: String)

const OPERATIONS := {"deposit": "存款", "withdraw": "取款", "borrow": "借款", "repay": "还款"}

var game: RefCounted
var operation := OptionButton.new()
var quantity := SpinBox.new()
var submit := Button.new()
var _account := Label.new()
var _terms := Label.new()
var _preview := Label.new()


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	_account.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_account)
	var row := HBoxContainer.new()
	add_child(row)
	for label: String in OPERATIONS.values():
		operation.add_item(label)
	operation.custom_minimum_size.y = 44
	operation.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(operation)
	quantity.min_value = 1
	quantity.max_value = 1
	quantity.value = 1
	quantity.update_on_text_changed = true
	quantity.custom_minimum_size = Vector2(110, 44)
	quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quantity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(quantity)
	submit.custom_minimum_size.y = 44
	add_child(submit)
	_terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_terms)
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_preview)
	operation.item_selected.connect(func(_index: int): _refresh())
	quantity.value_changed.connect(func(_value: float): _refresh_submit())
	submit.pressed.connect(_transact)
	_refresh()


func _selected_operation() -> String:
	return OPERATIONS.keys()[operation.selected]


func _refresh() -> void:
	var account: int = game.bank_account
	_account.text = "现款　%d 金币\n存款　%d　　欠款　%d" % [game.balance, maxi(0, account), maxi(0, -account)]
	var action := _selected_operation()
	var limit: int = game.bank_limit(action)
	quantity.max_value = maxi(1, limit)
	quantity.editable = limit > 0
	_terms.text = terms(game,action)
	_refresh_submit()


static func terms(model, action: String) -> String:
	var account: int = model.bank_account
	var limit: int = model.bank_limit(action)
	var detail := "本次最多可%s %d 金币。" % [OPERATIONS[action], limit]
	if limit == 0:
		match action:
			"deposit":
				if account < 0: detail = "还清贷款后可存款。"
				elif model.balance <= model.BANK_DEPOSIT_THRESHOLD: detail = "现款超过 1,000 金币后可存款。"
				else: detail = "存款已达上限。"
			"withdraw": detail = "没有可提取的存款。" if account <= 0 else "现款已接近携带上限。"
			"borrow": detail = "取完存款后可借款。" if account > 0 else "当前没有可借额度。"
			"repay": detail = "目前没有欠款。" if account >= 0 else "现款不足，无法还款。"
	return "%s\n月息 · 存款 3%%，借款 10%%\n存款超过 100 万金的部分不计息。" % detail



func _refresh_submit() -> void:
	var action := _selected_operation()
	submit.text = "%s %d 金币" % [OPERATIONS[action], int(quantity.value)]
	var quote: Dictionary = game.bank_quote(action, int(quantity.value))
	submit.disabled = quote.is_empty()
	_preview.visible = not submit.disabled
	if _preview.visible:
		var account := int(quote.account)
		var account_label := "欠款" if account < 0 else "存款"
		_preview.text = "办理后　现款 %d　%s %d" % [quote.cash, account_label, absi(account)]


func _transact() -> void:
	var action := _selected_operation()
	var amount := int(quantity.value)
	var settled: bool = game.bank_transaction(action, amount)
	_refresh()
	if settled:
		completed.emit("已%s %d 金币" % [OPERATIONS[action], amount])
