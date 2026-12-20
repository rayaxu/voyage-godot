extends VBoxContainer
## One page for a hull under consideration, or a vessel already afloat.
## The yard snapshot contains capacities in crew/guns. The fleet roster
## has actual loads in those fields. Never count an empty hull as staffed.
const Tiles = preload("res://md_counter_tiles.gd")
const Digits = preload("res://fonts/md_digits.gd")
const Art = preload("res://ship_art.gd")
const Paper = preload("res://interior_ui/scripts/md_parchment.gd")
const Book = preload("res://fleet_info_book.gd")
const DESCRIPTIONS = [
	"这小船在里斯本风光过好些年。近岸跑跑还成，出远海可得挑个好天。",
	"北海商人爱用的船，肚子大，掉头可慢些。进港时得早些收帆。",
	"吃水浅，转舵也灵便。可惜船身经不起大浪，舱里也装不下多少货。",
	"船身宽，甲板又高。雇得起这许多水手，大可以用它跑长途。",
	"沿岸运货的好手。船小，水手的开销也就省下来了。",
	"三角帆吃得住斜风。沿着生疏的海岸探路，掌舵的都爱用它。",
	"把方帆也挂了上去，顺风时跑得更欢，舱里还能多塞些货。",
	"船身轻快，桨帆并用。拿它去追船，别忘了给桨手备足水粮。",
	"船舱深，能多带些水粮。绕过好望角的商人常来订这种船。",
	"高舷宽腹，远洋运货少不了它。遇上逆风，可要费一番工夫。",
	"两舷排得下不少炮，舱里也还装得下货。护航的差事正合适。",
	"帆大，船身修长。地中海上见它迎风赶来，可得留神。",
	"船尾收得窄，在浅水里也转得开。进陌生港湾，派它打头阵便好。",
	"一根桅杆，收帆换舷都省事。带上几名好手，沿岸来去很快。",
	"巡弋护航的快船，追得上对手，两舷的炮也派得上用场。",
	"帆装简便，省下水手的口粮，能给货物多腾些地方。",
	"几层方帆一齐吃满风，真是好看。桅上可得有老手照应。",
	"横着排开的帆骨，收放很便当。舱壁又分成几道，远航也稳妥。",
	"风歇了还有桨。海峡里来回巡一圈，这船使起来顺手。",
	"比寻常桨船多些舱位。沿岸运货，记得给桨手留足地方。",
	"船宽，炮也多。要把这么大的船划起来，可得招齐人手。",
	"长桨两边一字排开，最合抢上风、贴近敌船。可别让桨手饿着。",
	"船身披了铁，敌人的火箭没那么容易点着它。转向时可得早作打算。",
	"舷墙高，甲板上站得下许多人。两船一靠拢，便是它施展的时候。",
	"船身低，拢岸快。沿着岛屿往来，在狭水道里尤其得力。"
]
var host
var category := ""
var choices: Array
var page := 0
var vessel_id := ""

func offers(view, operation: String, rows: Array) -> void:
	host = view
	category = operation
	choices = rows
	name = "HullRegister"
	host.md_ui.counter_sheet("", "MDHullOffer", 552).add_child(self)
	turn(0)

func figures(view, ship: Dictionary) -> void:
	host = view
	vessel_id = ship.id
	name = "HullRegister"
	host.md_ui.counter_sheet("", "MDFigurehead", 540).add_child(self)
	_card(ship, false)
	host.md_ui.funds(self)
	var grid := GridContainer.new()
	grid.name = "FigureChoices"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	add_child(grid)
	var first: Button
	for i in host.game.FleetYard.FIGUREHEADS.size():
		var cost: Dictionary = host.game.fleet_yard_quote(vessel_id,"figure",i,0,"")
		host.md_ui._service(grid,host.game.FleetYard.FIGUREHEADS[i],_choose_figure.bind(i),cost.is_empty())
		var button := grid.get_child(-1) as Button
		button.name = "Figure_%02d"%i
		if not button.disabled:
			button.tooltip_text = "%d 金币"%int(cost.price)
			if first == null: first = button
	host._popup_back = _back_to_roster
	if first == null: _back_to_roster()
	else: first.grab_focus()

func _back_to_roster() -> void:
	host._close_port_popup()
	host.md_ui._figure_ships()

func _choose_figure(i: int) -> void:
	host._close_port_popup()
	host.md_ui._figure_price(vessel_id,i)

func _order() -> void:
	var selected: String = choices[page].id
	host._close_port_popup()
	host.md_ui._yard_detail(category)
	var yard = host._shipyard_panel
	yard._select_item(selected)
	var station:Button = yard.find_child("Vessel_"+selected,true,false)
	if is_instance_valid(station): station.grab_focus.call_deferred()

func turn(delta: int) -> bool:
	if choices.is_empty(): return false
	for child in get_children():
		remove_child(child)
		child.queue_free()
	page = posmod(page+delta,choices.size())
	var ship:Dictionary = choices[page]
	_card(ship,true)
	var funds = host.md_ui.funds(self)
	funds.preview(host.game.balance-int(ship.price))
	var n := Art.MODELS.find(str(ship.model))
	var note: String = DESCRIPTIONS[n] if n>=0 else str(ship.get("ship_note", ""))
	var offer := "船价 %d 金币"%int(ship.price)
	if category=="build": offer+="　工期 %d 天"%int(ship.days)
	else: offer="旧"+offer
	host._ledger_text(self, "§ 造船厂老板 §　"+offer, 16, Paper.INK).name="HullQuote"
	var desc:Label = host._ledger_text(self,note,16,Paper.INK)
	desc.custom_minimum_size.y=46
	var nav:=HBoxContainer.new()
	add_child(nav)
	host.md_ui._service(nav,"上艘",turn.bind(-1),choices.size()<2)
	host.md_ui._service(nav,"选此船　%d/%d"%[page+1,choices.size()],_order)
	nav.get_child(1).size_flags_stretch_ratio=1.8
	host.md_ui._service(nav,"下艘",turn.bind(1),choices.size()<2)
	host.md_ui._service(nav,"返回",host._close_port_popup)
	nav.get_child(1).grab_focus()
	return true

func _card(ship: Dictionary, offer: bool) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation",22)
	top.alignment=BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation",9)
	add_child(top)
	var identity := VBoxContainer.new()
	identity.add_theme_constant_override("separation",8)
	top.add_child(identity)
	var id := str(ship.get("model",""))
	if not offer:
		var model: Dictionary = host.game.FleetYard.Shipyard.native_shipyard_model(ship.type)
		id = str(model.get("id",ship.type))
	var art := Book.HullPlate.new()
	art.name="HullPlate"
	art.custom_minimum_size=Vector2(160,120)
	art.texture_filter=TEXTURE_FILTER_NEAREST
	art.show_hull(Art.register_plate(id,true),id in Art.MODELS)
	identity.add_child(art)
	var title: Label = host._label(identity,ship.name,18,Paper.INK)
	title.name="HullName"
	title.clip_text=true
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	title.tooltip_text=ship.name
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_value(identity,"cargo", "%d/%d"%[ship.get("occupied",0),ship.hold],"货舱")
	var stats:=VBoxContainer.new()
	stats.add_theme_constant_override("separation",6)
	top.add_child(stats)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",22)
	grid.add_theme_constant_override("v_separation",6)
	stats.add_child(grid)
	_value(grid,"turn",str(int(ship.rudder)),"转向")
	var before := 0 if offer and category=="build" else int(ship.hull)
	_value(grid,"gunports","%d/%d"%[before,ship.hull_max],"建造进度与竣工耐久" if offer and category=="build" else "耐久")
	_value(grid,"sail",str(int(ship.propulsion)),"推进")
	_value(grid,"sailors","%d/%d"%[0 if offer else ship.crew,ship.crew_max],"船员")
	var gear := HBoxContainer.new()
	gear.add_theme_constant_override("separation",24)
	stats.add_child(gear)
	var gun:=0 if offer or ship.guns<=0 else int(host.game.SAILING_GUN_IDS.get(ship.gun_kind,2))
	var figure:=0 if offer else int(ship.figure)+1
	var gunname:String = host.game.FleetYard.CANNONS[ship.gun_kind].name if gun else "未装炮"
	_gear(gear, "cannon_%02d"%gun, gunname, "%d/%d"%[0 if offer else ship.guns,ship.gunports])
	_gear(gear, "figure_%02d"%figure, host.game.FleetYard.FIGUREHEADS[figure-1] if figure else "未装船首像","")

func _value(parent: Control, key: String, text: String, hint: String) -> void:
	var row:=HBoxContainer.new()
	row.tooltip_text=hint
	row.mouse_filter=MOUSE_FILTER_STOP
	row.add_theme_constant_override("separation",10)
	row.alignment=BoxContainer.ALIGNMENT_CENTER if key=="cargo" else BoxContainer.ALIGNMENT_BEGIN
	parent.add_child(row)
	row.add_child(Tiles.icon(key,2))
	var v:Label=host._label(row,text,16,Paper.INK)
	v.name="Value_"+key
	Digits.readout(v,16)

func _gear(parent: Control, key:String, hint:String, value:String) -> void:
	var cell:=VBoxContainer.new()
	cell.size_flags_horizontal=SIZE_EXPAND_FILL
	cell.mouse_filter=MOUSE_FILTER_STOP
	cell.tooltip_text=hint
	parent.add_child(cell)
	cell.add_child(Tiles.icon(key,2))
	if not value.is_empty():
		var label:Label=host._label(cell,value,16,Paper.INK)
		Digits.readout(label,16)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
