extends SceneTree
## Focused staging checks. These use prepared chapters, not a continuous playthrough.
const Game=preload("res://joao_opening.gd")
const Stage=preload("res://east_stage.gd")

func _initialize()->void:
	_run.call_deferred()

func _at(id:String,step:int,choices:String,second:=false):
	var g:=Game.new()
	g.start_east(id)
	assert(choices.length()==step)
	g.east.step=step
	g.east.choices=choices
	g.east.first_choice=0 if second else -1
	return g

func _check_malacca()->void:
	for paper in 2:
		for ally in 2:
			var g=_at("urano",10,"00%d000000%d"%[paper,ally])
			var a:Dictionary=g.east.approach(g)
			var b:Dictionary=g.east.scene_data(g)
			assert(a.lines.size()==14 and b.lines.size()==14)
			assert(not "#" in str(a.lines)+str(b.lines) and not "/" in str(a.lines)+str(b.lines))
			assert(a.receipt==(paper==0) and ("收据" if paper==0 else "原账") in a.lines[4][2])
			assert(Stage.Props.prop(a,4)==("deed" if paper==0 else "ledger"))
			assert(a.lines[5][3]=="ceuta_pier" and a.lines[7][3]=="sea")
			assert(a.lines[12][1]=="停" and a.lines[13][1]=="袭")
			var ship:String=["燕子号","圣玛尔塔号"][ally]
			assert(ship in a.lines[13][2] and ship in b.lines[10][2])
			assert(("饭篮" if ally==0 else "老猫") in b.lines[10][2])
			assert(Stage.Props.prop(b,10)==("basket" if ally==0 else ""))
			assert("撕了" in b.lines[9][2] and "绳结" in b.lines[-1][2])
			assert(PackedInt32Array(b.alt_faces)==PackedInt32Array([3,6,7,13]))
			assert(g.east.current(g).before[4][2].begins_with("#2"))
			assert(g.east.current(g).lines[10][2].begins_with("#9"))

func _check_harbour()->void:
	for choice in 2:
		for rescue in [-1,0,1]:
			var g=_at("urano",12,"0".repeat(11)+str(choice),true)
			g.east.field.route=rescue
			var s:Dictionary=g.east.scene_data(g)
			assert(s.lines.size()==9+int(rescue>=0))
			assert(not "安家" in s.lines[2][2] and "放行" in s.lines[2][2])
			assert("铺盖" in s.lines[5][2] and s.lines[7][0]=="领舟人")
			assert("留下来开船坞" in s.lines[7][2] and "补结实" in s.lines[8][2])
			assert(("小艇" in s.lines[-1][2])==(rescue>=0))
			assert(("冒险声望＋85" if choice==0 else "贸易声望＋85") in s.lines[-1][2])
			assert(str(s.lines).count("＋85")==1 and g.east.current(g).lines.size()==9)
			g.east.step=13
			g.east.choices+="0"
			g.east.first_choice=-1
			assert("牙买加船户邀" in str(g.east.memories(g)))

func _check_invitation()->void:
	var g=_at("urano",12,"0".repeat(12),true)
	var panel:=Stage.new()
	panel.setup(g.east.scene_data(g))
	root.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for i in 7:panel.next()
	var t:=panel.text
	var invitation:String=panel.scene.lines[7][2]
	assert(panel.speaker=="领舟人" and t.text==invitation)
	var start:=invitation.rfind("。")+1
	for dims in [Vector2(960,540),Vector2(1280,540),Vector2(960,720)]:
		panel.size=dims
		panel._fit()
		await process_frame
		var line_count:=t.get_line_count()
		var split:=t.get_character_bounds(start)
		print("INVITE ",dims," lines ",line_count," split ",split," first ",t.get_character_bounds(0))
		if dims.x==960:
			assert(line_count==2 and split.position.y>t.get_character_bounds(0).position.y)
			assert(absf(split.position.x-t.get_character_bounds(0).position.x)<1)
		else:assert(line_count==1)
		assert(t.text==invitation and t.position.x+t.size.x<=panel.buttons.position.x)
	panel.next()
	assert(panel.speaker=="浦野新八郎" and t.size.x==784.0)
	panel.free()

func _check_ming()->void:
	for survey in [-1,0,1]:
		for delivery in [false,true]:
			var g=_at("ming",12,"0".repeat(12))
			g.east.field.route=survey
			if delivery:
				g.east.field.delivered=12
				g.east.field.article=53
			var s:Dictionary=g.east.scene_data(g)
			assert("永乐" in s.lines[3][2] and "臣所忧者" in s.lines[8][2])
			assert("船户" in s.lines[10][2] and Stage.Props.prop(s,10)=="book")
			assert(["行价","水深","候潮"][survey+1] in s.lines[10][2])
			assert(("两地收条" in s.lines[11][2])==delivery)
			assert((Stage.Props.prop(s,11)=="deed")==delivery)
			assert(s.lines.size()==14+int(delivery) and "意下如何" in s.lines[-1][2])
			assert(g.east.current(g).lines.size()==14)
	var ming=_at("ming",11,"0".repeat(11))
	var panel:=Stage.new()
	var warning:Dictionary=ming.east.approach(ming)
	assert(warning.lines.size()==8 and Stage.Props.prop(warning,2)=="chart")
	for i in warning.lines.size():
		assert(warning.lines[i][0]!="沈棠" and not Stage.Props.prop(warning,i) in ["letter","open"])
	panel.setup(ming.east.scene_data(ming))
	root.add_child(panel)
	assert(panel.scene.lines.size()==10)
	for i in 10:
		panel._process(1.8)
		assert(panel.place==("sea" if i<6 else "quanzhou_pier"))
		if i in [7,8]:
			assert(panel.who.text=="沈棠　〔杭州来信〕" and panel.speaker=="李光缙")
			assert(not panel.actors.has("沈棠") and panel.actors.has("李光缙"))
			assert(Stage.Props.prop(panel.scene,i)=="open")
		panel.next()
	panel.free()

func _run()->void:
	_check_malacca()
	_check_harbour()
	await _check_invitation()
	_check_ming()
	var m=_at("ming",3,"000").east
	var first:Array=m.BOOK.data.ming[3].before
	var second:Array=m.BOOK.data.urano[3].before
	assert("泉州" in first[1][2] and "补船" in second[1][2])
	for lines in [first,second]:
		var intro: int = lines.find_custom(func(row):return row[0]=="约翰" and "我叫约翰·法雷尔" in row[2])
		var lift: int = lines.find_custom(func(row):return row[0]=="洛克" and row[1]=="举")
		assert(intro>=0 and intro<lift and lift+7==lines.size())
		assert("两深一浅" in lines[lift][2])
		assert(lines[lift+3][0]=="阿澄" and "三道回针" in lines[lift+3][2])
	assert("靛青" in first[-3][2] and "父亲" in second[-3][2])
	print("EAST_REVISIONS_OK 4 ledger, 6 harbour, 6 court, letter and lanterns")
	quit()
