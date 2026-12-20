extends HBoxContainer
## The two native tiles denote loose coins and 10,000-coin ingots.
## The savings field is independent and can never finance a purchase here.
const Digits := preload("res://fonts/md_digits.gd")
const Tiles := preload("res://md_counter_tiles.gd")
const INGOT := 10000
const INK := Color("#291a17")
var coins: Label
var bars: Label
var bank: Label
var estimate: Label
var value := -1
var _revision := 0
var narrow := false

func _init() -> void:
	name = "MDPurse"
	add_theme_constant_override("separation", 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_symbol("coins", "随身金币")
	coins = _label("CarriedCoins")
	coins.custom_minimum_size.x = 36
	_symbol("ingot", "随身金锭，每块折一万金币")
	bars = _label("CarriedIngots")
	bars.custom_minimum_size.x = 26
	_symbol("bank", "银行存款，到银行提取后方可使用")
	bank = _label("BankSavings")
	estimate = _label("AfterTrade")
	estimate.size_flags_horizontal = SIZE_EXPAND_FILL
	estimate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	estimate.visible = false

func _symbol(key: String, hint: String) -> void:
	var art := Tiles.icon(key)
	art.tooltip_text = hint
	art.accessibility_name = hint
	art.mouse_filter = MOUSE_FILTER_PASS
	add_child(art)


func _label(id: String) -> Label:
	var label := Label.new()
	label.name = id
	label.add_theme_color_override("font_color", INK)
	label.add_theme_font_size_override("font_size", 15)
	if id != "AfterTrade": Digits.readout(label, 16)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func present(game, previous := -1, hold_frames := 1, clear_digits := true) -> void:
	present_amounts(int(game.balance), int(game.bank_account), previous, hold_frames, clear_digits)

func present_amounts(cash:int, savings:int, previous := -1, hold_frames := 1, clear_digits := true) -> void:
	if previous < 0:
		previous = value
	_revision += 1
	value = cash
	# Keep long balances legible without pushing the quote off the sheet.
	var length := str(savings).length()
	var bar_count := maxi(1, str(cash).length()-4)
	Digits.readout(bank, 16 if length <= 5 else (12 if length <= 9 else 8))
	Digits.readout(bars, 16 if bar_count <= 4 and length <= 7 else (12 if bar_count <= 7 else 8))
	if narrow:
		# Never widen a side counter when the carried/saved amounts grow.
		var cells := 4 + maxi(bar_count,str(previous).length()-4) + length
		var px := 16 if cells<=8 else (12 if cells<=12 else 8)
		add_theme_constant_override("separation",3)
		for field in [coins,bars,bank]:
			field.custom_minimum_size.x=0
			Digits.readout(field,px)
	bank.text = str(savings)
	tooltip_text = "携带 %d 金币，金锭每块折一万金币。存款须先提取。" % value
	preview(-1)
	_show_cash(value)
	if previous >= 0 and previous != value and is_inside_tree():
		_refresh_amount(_revision, previous, hold_frames, clear_digits)

func preview(after: int) -> void:
	estimate.visible = after >= 0
	estimate.text = "余 %d" % after if after >= 0 else ""

@warning_ignore("integer_division")
func _show_cash(cash: int) -> void:
	coins.text = str(cash % INGOT)
	bars.text = str(cash / INGOT)
	coins.self_modulate.a = 1.0
	bars.self_modulate.a = 1.0

static func finish_on_pad(host, action: Callable) -> void:
	var pad:Node=host.get_node_or_null("VoyageGamepad")
	if pad!=null and pad.has_signal("command_started"):
		pad.connect("command_started",action,CONNECT_ONE_SHOT)

func reveal() -> void:
	# Cancel a pending redraw when the next command arrives early.
	_revision += 1
	_show_cash(value)


func _refresh_amount(revision: int, old_value: int, frames: int, clear_digits: bool) -> void:
	# JP market: a purchase clears digits at +5 then draws at +6.
	# Sales redraw at +3 directly. Single-barrel supplies redraw at +10.
	# No player input or accounting waits on this animation.
	_show_cash(old_value)
	for step in frames:
		await get_tree().process_frame
		if revision != _revision or not is_inside_tree(): return
	if clear_digits:
		coins.self_modulate.a = 0.0
		bars.self_modulate.a = 0.0
		await get_tree().process_frame
		if revision != _revision or not is_inside_tree(): return
	_show_cash(value)
