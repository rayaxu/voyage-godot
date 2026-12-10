extends Control

## Standalone runnable showcase of InteriorView using real MD assets in voyage-catalog!
## Press 1-5 to switch rooms, F9 to toggle PC 16:9 / Samsung S23 Ultra 19.3:9, F10 for safe guides.

const Portraits := preload("res://character_portraits.gd")

var _view: InteriorView
var _current_demo: String = "market"
var _market_tab: String = "buy"
var _story_idx: int = 0

var _gold: int = 12480
var _cargo_used: int = 34
var _cargo_max: int = 120
var _food: int = 24
var _water: int = 18
var _crew: int = 20

var _story_lines := [
	{"speaker": "亨利八世", "text": "哦，来得好！ / 今日召卿前来，不为别事， / 乃是看重卿的才干，有要事相托。"},
	{"speaker": "奥托·斯宾诺拉", "text": "请陛下尽管吩咐， / 微臣定当竭尽犬马之劳。"},
	{"speaker": "亨利八世", "text": "西班牙正倚仗新大陆源源不绝的巨额财富， / 企图席卷整个欧洲。 / 朕命卿率领军舰，为英格兰开辟海上霸权！"},
]

var _goods := [
	{"name": "岩盐",   "spec": true,  "pct": 88,  "buy": 24,  "sell": 20,  "owned": 14},
	{"name": "杏仁",   "spec": true,  "pct": 96,  "buy": 48,  "sell": 42,  "owned": 10},
	{"name": "橄榄油", "spec": false, "pct": 102, "buy": 78,  "sell": 70,  "owned": 6},
	{"name": "葡萄酒", "spec": false, "pct": 104, "buy": 92,  "sell": 84,  "owned": 4},
	{"name": "羊毛",   "spec": false, "pct": 98,  "buy": 64,  "sell": 58,  "owned": 0},
	{"name": "香料·胡椒", "spec": false, "pct": 124, "buy": 0, "sell": 79, "owned": 0},
	{"name": "香料·肉豆蔻", "spec": false, "pct": 132, "buy": 0, "sell": 94, "owned": 0},
	{"name": "香料·丁香", "spec": false, "pct": 141, "buy": 0, "sell": 138, "owned": 0},
	{"name": "烟草",   "spec": false, "pct": 128, "buy": 0, "sell": 220, "owned": 0},
]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_view = InteriorView.new()
	add_child(_view)
	_view.story_advance_requested.connect(_next_story)
	_view.tab_selected.connect(_on_tab)
	_view.dock_command.connect(_on_dock)
	_show_market()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_1: _show_story_palace()
			KEY_2: _show_market()
			KEY_3: _show_tavern()
			KEY_4: _show_pier()
			KEY_5: _show_outfitter()


func _sync_header(title: String, meta: String) -> void:
	_view.set_header_status(title, meta, _gold, "舱%d/%d" % [_cargo_used, _cargo_max], _food, _water, _crew)


func _show_story_palace() -> void:
	_current_demo = "story"
	_sync_header("伦敦王宫 · 谒见厅", "1522年5月17日 · 奥托·斯宾诺拉 [按1-5切场景]")
	_view.set_room_artwork(load("res://art/story/lisbon_trial.png"), "伦敦王宫 · 谒见厅")
	var line: Dictionary = _story_lines[_story_idx % _story_lines.size()]
	var choices: Array[Dictionary] = []
	if _story_idx % _story_lines.size() == 2:
		choices = [
			{"label": "谨遵圣命！", "callback": func(): _show_market()},
			{"label": "重看谒见",   "callback": func(): _story_idx = 0; _show_story_palace()},
		]
	_view.set_story_dialogue(line["speaker"], line["text"], Portraits.for_person(line["speaker"], "otto"), choices)


func _next_story() -> void:
	_story_idx = (_story_idx + 1) % _story_lines.size()
	_show_story_palace()


func _show_market() -> void:
	_current_demo = "market"
	_sync_header("里斯本 · 皇家交易所", "1522年5月17日 14:00 · 约翰·法雷尔")
	_view.set_room_artwork(load("res://art/lisbon/market.png"), "里斯本 · 皇家交易所")
	_view.set_facility_header(
		"icon_market", "皇家交易所账簿",
		"商业度 840 · 物价指数 102% · 旗舰：赫尔墨斯II号",
		"交易所老板",
		"“老爷，今日里斯本岩盐行情低至 88%，运往塞维利亚或北欧定能获利颇丰！”",
		Portraits.for_facility("market")
	)
	_view.set_facility_tabs([
		{"id": "buy",    "label": "本港出售 (5)"},
		{"id": "sell",   "label": "高价收购 (4)"},
		{"id": "invest", "label": "商业投资"},
	], _market_tab)
	_view.clear_ledger()

	var body := _view.get_ledger_body()
	if _market_tab == "invest":
		_add_row_card(body, "向里斯本商馆投资 2,000 金币", "提升港口商业度与特产库存，加速解锁珍稀交易品", "投资 2,000G", func():
			if _gold >= 2000:
				_gold -= 2000
				_show_market()
		)
	else:
		# High-density multi-column antique ledger table
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 4)
		body.add_child(hdr)
		for col in [["交易品", 110], ["行情", 52], ["买价", 52], ["卖价", 52], ["持有", 44], ["快捷操作", 118]]:
			var l := Label.new()
			l.text = col[0]
			l.custom_minimum_size.x = col[1]
			l.add_theme_font_size_override("font_size", 11)
			l.add_theme_color_override("font_color", InteriorUITheme.COL_BRONZE)
			hdr.add_child(l)
		body.add_child(HSeparator.new())

		for g in _goods:
			if _market_tab == "buy" and g["buy"] <= 0:
				continue
			if _market_tab == "sell" and g["buy"] > 0:
				continue
			var well := PanelContainer.new()
			well.theme_type_variation = "InsetPanel"
			body.add_child(well)
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 4)
			well.add_child(r)

			var n_lbl := Label.new()
			n_lbl.text = g["name"] + ("★" if g["spec"] else "")
			n_lbl.custom_minimum_size.x = 104
			n_lbl.add_theme_color_override("font_color", InteriorUITheme.COL_CRIMSON if g["spec"] else InteriorUITheme.COL_INK)
			r.add_child(n_lbl)

			var p_lbl := Label.new()
			p_lbl.text = "%d%%" % g["pct"]
			p_lbl.custom_minimum_size.x = 48
			p_lbl.add_theme_color_override("font_color", InteriorUITheme.COL_GREEN if g["pct"] < 100 else InteriorUITheme.COL_CRIMSON)
			r.add_child(p_lbl)

			var b_lbl := Label.new()
			b_lbl.text = ("%dG" % g["buy"]) if g["buy"] > 0 else "—"
			b_lbl.custom_minimum_size.x = 50
			r.add_child(b_lbl)

			var s_lbl := Label.new()
			s_lbl.text = "%dG" % g["sell"]
			s_lbl.custom_minimum_size.x = 50
			s_lbl.add_theme_color_override("font_color", InteriorUITheme.COL_SEPIA)
			r.add_child(s_lbl)

			var o_lbl := Label.new()
			o_lbl.text = "%d箱" % g["owned"]
			o_lbl.custom_minimum_size.x = 42
			r.add_child(o_lbl)

			if g["buy"] > 0:
				var bb := Button.new()
				bb.text = "买5"
				bb.custom_minimum_size = Vector2(52, 26)
				bb.pressed.connect(func():
					var q := mini(5, _cargo_max - _cargo_used)
					if q > 0 and _gold >= q * g["buy"]:
						_gold -= q * g["buy"]; g["owned"] += q; _cargo_used += q
						_show_market()
				)
				r.add_child(bb)
			var bs := Button.new()
			bs.text = "卖5"
			bs.custom_minimum_size = Vector2(52, 26)
			bs.disabled = g["owned"] <= 0
			bs.pressed.connect(func():
				var q := mini(5, g["owned"])
				if q > 0:
					_gold += q * g["sell"]; g["owned"] -= q; _cargo_used -= q
					_show_market()
			)
			r.add_child(bs)

	var foot := _view.get_ledger_footer()
	var sw := Button.new()
	sw.text = "预览王宫剧情 [1]"
	sw.pressed.connect(_show_story_palace)
	foot.add_child(sw)
	var sell_all := Button.new()
	sell_all.theme_type_variation = "CrimsonButton"
	sell_all.text = "全部清仓卖出"
	sell_all.pressed.connect(func():
		for g in _goods:
			if g["owned"] > 0:
				_gold += g["owned"] * g["sell"]; _cargo_used -= g["owned"]; g["owned"] = 0
		_show_market()
	)
	foot.add_child(sell_all)


func _show_tavern() -> void:
	_current_demo = "tavern"
	_sync_header("里斯本 · 红鲸亭酒馆", "1522年5月17日 18:30 · 约翰·法雷尔")
	_view.set_room_artwork(load("res://art/lisbon/tavern.png"), "红鲸亭 · 酒馆")
	_view.set_facility_header(
		"icon_tavern", "红鲸亭 · 招募与情报",
		"水手 20/36 · 士气 96% · 葡萄牙海员云集",
		"露琪亚",
		"“哎呀，约翰！你可算回来了——快坐下喝杯马德拉葡萄酒，顺便听听水手们带回来的新航路传闻吧！”",
		Portraits.for_person("露琪亚")
	)
	_view.set_facility_tabs([{"id": "crew", "label": "水手与请客"}, {"id": "officer", "label": "航海士招募"}], "crew")
	_view.clear_ledger()
	var body := _view.get_ledger_body()
	_add_row_card(body, "招募葡萄牙水手 (+5 名)", "安家费 150G · 当前 %d / 36 名" % _crew, "招募 +5", func():
		if _gold >= 150 and _crew < 36:
			_gold -= 150; _crew = mini(36, _crew + 5); _show_tavern()
	)
	_add_row_card(body, "请全场水手喝一杯 (80G)", "提振士气并打听加勒比与东非最新行情", "请客打听", func():
		if _gold >= 80: _gold -= 80; _show_tavern()
	)
	_add_row_card(body, "与吧女露琪亚谈心 / 赠礼", "增进好感 · 留存里斯本远航牵挂", "倾听近况", func(): pass)


func _show_pier() -> void:
	_current_demo = "pier"
	_sync_header("里斯本 · 出港所码头", "1522年5月17日 14:00 · 赫尔墨斯II号")
	_view.set_room_artwork(load("res://art/lisbon/pier.png"), "里斯本 · 出港所")
	_view.set_facility_header(
		"icon_pier", "出港所 · 舰队给养与起航",
		"空舱 %d 桶 · 粮 %d / 水 %d" % [_cargo_max - _cargo_used, _food, _water],
		"港务总管",
		"“提督大人，舰队粮水偏低！建议一键补满后再解缆驶出塔霍河口。”",
		Portraits.for_facility("pier")
	)
	_view.set_facility_tabs([], "")
	_view.clear_ledger()
	var body := _view.get_ledger_body()
	_add_row_card(body, "补充航海干粮 (+20 桶)", "费用 100G · 当前 %d 桶" % _food, "补粮", func():
		if _gold >= 100: _gold -= 100; _food += 20; _show_pier()
	)
	_add_row_card(body, "补充清澈淡水 (+20 桶)", "费用 40G · 当前 %d 桶" % _water, "补水", func():
		if _gold >= 40: _gold -= 40; _water += 20; _show_pier()
	)
	_add_row_card(body, "一键补满全舰队给养", "直接加满 100 粮 / 100 水与基础修船资材", "一键补满", func():
		_food = 100; _water = 100; _show_pier()
	)


func _show_outfitter() -> void:
	_current_demo = "outfitter"
	_sync_header("里斯本 · 航海道具店", "1522年5月17日 02:00 · 秘宝夜")
	_view.set_room_artwork(load("res://art/lisbon/outfitter.png"), "里斯本 · 道具店 (02:00)")
	_view.set_facility_header(
		"icon_itemshop", "道具店 · 凌晨02:00 秘宝账簿",
		"持有金币 %dG · 秘宝柜台已悄然开启" % _gold,
		"道具店掌柜",
		"“嘘……唯有凌晨两点才摆出来的圣骑士板甲与黄金星盘，提督可别错过！”",
		Portraits.for_facility("outfitter")
	)
	_view.set_facility_tabs([], "")
	_view.clear_ledger()
	var body := _view.get_ledger_body()
	_add_row_card(body, "圣骑士板甲 ★ 凌晨秘宝", "防御力 +38 · 葡萄牙王室锻造", "9,800G", func(): pass)
	_add_row_card(body, "黄金星盘 ★ 凌晨秘宝", "极精准测量经纬度 · 远洋探索必备", "8,200G", func(): pass)
	_add_row_card(body, "黄铜六分仪", "常规航海测量仪器", "3,600G", func(): pass)
	_add_row_card(body, "托莱多西洋剑", "甲板单挑攻击力 +18", "4,500G", func(): pass)


func _add_row_card(parent: VBoxContainer, title: String, desc: String, btn_txt: String, cb: Callable) -> void:
	var well := PanelContainer.new()
	well.theme_type_variation = "InsetPanel"
	parent.add_child(well)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	well.add_child(hb)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var t := Label.new()
	t.text = title
	vb.add_child(t)
	var d := Label.new()
	d.text = desc
	d.add_theme_font_size_override("font_size", 11)
	d.add_theme_color_override("font_color", InteriorUITheme.COL_SEPIA)
	vb.add_child(d)
	var b := Button.new()
	b.text = btn_txt
	b.custom_minimum_size = Vector2(92, 30)
	b.pressed.connect(cb)
	hb.add_child(b)


func _on_tab(tid: String) -> void:
	if _current_demo == "market":
		_market_tab = tid
		_show_market()


func _on_dock(cid: String) -> void:
	match cid:
		"back":     _show_story_palace()
		"quicknav": _show_tavern()
		"fleet":    _show_pier()
		"logbook":  _show_outfitter()
		"sail":     _show_market()
