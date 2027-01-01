extends RefCounted
## Same balance, limits and calendar as the ledger. This only edits a quote.
const Bank := preload("res://iberian_bank_view.gd")
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
var host
var op := ""
var amount := 0
var cursor := 0
var limit := 0
var digits: Button
var preview: Label


func open(view, operation: String, initial := 0) -> void:
	host = view
	op = operation
	limit = host.game.bank_limit(op)
	amount = clampi(initial, 0, limit)
	cursor = 0
	var body: VBoxContainer = host._open_ledger(Bank.OPERATIONS[op], "MDBankAmount", Vector2(454,0))
	host.md_ui.funds(body)
	host._ledger_text(body, Bank.terms(host.game, op), 16)
	host._popup_back = host._close_port_popup
	if limit == 0:
		host._ledger_back(body, host._close_port_popup)
		return
	digits = host._menu_button(body, "", _quote)
	Paper.choice(digits,true)
	if host.md_ui.enabled:host.LedgerCues.unframe(digits)
	host.md_ui.bind_arrows(digits, adjust)
	digits.gui_input.connect(_input)
	digits.grab_focus()
	preview = host._ledger_text(body, "", 16)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	for pair in [["◀",Vector2.LEFT],["▲",Vector2.UP],["▼",Vector2.DOWN],["▶",Vector2.RIGHT]]:
		var key: Button = host._menu_button(row,pair[0],_click.bind(pair[1]))
		key.focus_mode = Control.FOCUS_NONE
		key.custom_minimum_size.x = 62
	var all: Button = host._menu_button(row,"全部",_change.bind(limit))
	all.focus_mode = Control.FOCUS_NONE
	all.custom_minimum_size.x = 86
	host._book_tip(digits,"左右选位，上下改数。最左位再按左选全部，确定后复核。")
	_refresh()


func _click(axis: Vector2) -> void:
	digits.grab_focus()
	adjust(axis)


func _change(value: int) -> void:
	digits.grab_focus()
	amount = clampi(value,0,limit)
	_refresh()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed: return
	if event.unicode in range(48,58):
		_change(amount * 10 + event.unicode - 48)
	elif event.keycode == KEY_BACKSPACE:
		_change(floori(amount / 10.0))
	else:
		return
	digits.accept_event()


func adjust(axis: Vector2) -> bool:
	if not is_instance_valid(digits) or not digits.is_visible_in_tree() or not digits.has_focus(): return false
	if not is_instance_valid(host._port_popup) or not host._port_popup.is_ancestor_of(digits): return false
	var before := Vector2i(cursor, amount)
	var width := str(limit).length()
	if axis.x < 0 and cursor == 0:
		amount = limit
	elif axis.x != 0:
		cursor = posmod(cursor + int(axis.x), width)
	elif axis.y != 0:
		var place := int(pow(10, width - cursor - 1))
		var digit := floori(float(amount) / place) % 10
		var rest := amount - digit * place
		var top := mini(9, floori(float(limit - rest) / place))
		amount = rest + posmod(digit - int(axis.y), top + 1) * place
	if before != Vector2i(cursor, amount): host.music.menu_chime("ui_cursor")
	_refresh()
	return true


func _refresh() -> void:
	var text := str(amount).pad_zeros(str(limit).length())
	digits.text = text.left(cursor) + "【" + text[cursor] + "】" + text.substr(cursor+1) + " 金币"
	preview.text = _after(host.game.bank_quote(op,amount)) if amount > 0 else "输入金额，零为取消。"


func _after(quote: Dictionary) -> String:
	if quote.is_empty():return "可用金额已变动，请重填。"
	return "办理后　现款 %d　%s %d" % [quote.cash, "欠款" if quote.account < 0 else "存款", absi(quote.account)]


func _quote() -> void:
	if amount == 0:
		host._close_port_popup()
		return
	var offer: Dictionary = host.game.bank_quote(op,amount)
	if offer.is_empty():
		open(host,op)
		return
	var body: VBoxContainer = host._open_ledger("核对账目","MDBankCheck",Vector2(454,0))
	host.md_ui.funds(body)
	host._ledger_text(body,"%s %d 金币。\n%s" % [Bank.OPERATIONS[op], amount, _after(offer)],17)
	host._popup_back = open.bind(host,op,amount)
	host.md_ui.binary(body,"确定",_settle.bind(offer),"重填",host._popup_back)


func _settle(offer: Dictionary) -> void:
	if not is_instance_valid(host._port_popup) or host._port_popup.name != &"MDBankCheck": return
	var before: int = host.game.balance
	if host.game.bank_quote(op,amount) != offer or not host.game.bank_transaction(op,amount):
		open(host,op)
		return
	host._close_port_popup()
	host._save_receipt("已%s %d 金币。" % [Bank.OPERATIONS[op],amount])
	host._interior.set_facility_quote(host.notice)
	host.md_ui.receipt_funds(before,3,false)
