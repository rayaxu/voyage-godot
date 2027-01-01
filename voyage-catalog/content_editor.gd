extends CanvasLayer
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const Ink=preload("res://fonts/md_type.gd")
const Art=preload("res://hd/bank.gd")
const Border=preload("res://hd/paper.gd")
const RED=Color("#9b2a14")
const BROWN=Color("#774323")
const BLACK=Color("#2c1a0f")
const Rules=preload("res://voyage_rules.gd")
var host
var was_paused=false
var last_focus
var session=false
var snapshot={}
var vessel={}
var locations={}
var dirty={}
var target=""
var baseline={}
var popup
var batch
var headnote
var apply_button
var overlay
var leaving=false
var pad_ok=JOY_BUTTON_B
var pad_back=JOY_BUTTON_A
var db={}
var patch={}
var trail=[]
var steps=[]
var selected=""
var entry=[]
var keys={}
var tabs={}
var list
var rows
var search
var heading
var counter
var back
var forward
var output
var pace_button
var bulk_button
var project_heading
var base_heading
var draft_heading
var unit_heading
var scroll
var notice
var active_edits={}
var hand_preview=-1
var tx={}
func _ready():
	layer=115
	process_mode=Node.PROCESS_MODE_ALWAYS
	last_focus=get_viewport().gui_get_focus_owner()
	was_paused=get_tree().paused
	get_tree().paused=true
	var controller=host.get_node_or_null("VoyageGamepad")
	if controller and not controller.circle_accept:
		pad_ok=JOY_BUTTON_A
		pad_back=JOY_BUTTON_B
	boot()

func _exit_tree():
	get_tree().paused=was_paused

func close():
	leaving=true
	if is_instance_valid(last_focus) and last_focus.is_visible_in_tree():last_focus.grab_focus()
	queue_free()

func _input(event):
	if is_instance_valid(popup):return
	var cancel=event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F4)
	if event is InputEventJoypadButton:
		cancel=event.pressed and event.button_index==pad_back
		if event.button_index==pad_ok and event.pressed:
			var b=get_viewport().gui_get_focus_owner()
			if b is OptionButton and not b.disabled:b.show_popup()
			elif b is Button and not b.disabled:b.pressed.emit()
			get_viewport().set_input_as_handled()
			return
	if cancel:
		get_viewport().set_input_as_handled()
		if delta_open:close_review()
		else:request_close()

func add_live(tab,code,title,caption,path,options):
	var out=[]
	var source=snapshot
	for key in path:
		if source is Dictionary and not source.has(key):return
		source=source[key]
	for row in options:
		var k=row[0]
		if source is Dictionary and not source.has(k):continue
		var value=source[k]
		if not (value is int or value is float) or int(value)!=value or value<row[2] or value>row[3]:continue
		out.append([str(k),row[1],int(value),row[4] if row.size()>4 else "",row[2],row[3]])
		locations[tab+"/"+str(code)+"/"+str(k)]=path+[k]
	if not out.is_empty():
		db.get_or_add(tab,[]).append([str(code),title,caption,"仅在另存的编辑副本中生效",out])

func session_data():
	snapshot=host._slot_snapshot().duplicate(true)
	if is_instance_valid(host.sea):vessel=host.sea.ship_state().duplicate(true)
	var finance=[["balance","携带金",0,2147483647,"金"],["earned_piracy_fame","海盗声望",0,65535,"点"]]
	if snapshot.commissioned:
		snapshot["account"]=int(snapshot.bank_hundreds)*100+int(snapshot.bank_coins)
		finance.append(["account","银行存款",-1000000,9007199254740991,"金"])
	add_live("船长","fund","财物","航程",[],finance)
	add_live("船长","trade","商业声望","声望",["economy"],[["trade_fame","商业声望",0,65535]])
	add_live("船长","xp","等级与经验","成长",["voyage_experience"],[["navigation","航海等级",1,100],["combat","战斗等级",1,100],["navigation_xp","航海经验",0,999999],["combat_xp","战斗经验",0,999999]])
	add_live("船长","court","爵位","宫廷",["court"],[["rank","爵位等第",0,15]])
	add_live("舰队","flag","旗舰","水手与给养",[],[["sailors","在船水手",0,9999,"人"],["fleet_hull","耐久",0,999],["fleet_ammo","弹药",0,9999],["water_tenths","水",0,999999,"十分仓"],["food_tenths","粮",0,999999,"十分仓"],["materials_tenths","资材",0,999999,"十分仓"]])
	for i in snapshot.fleet_prizes.size():
		var ship=snapshot.fleet_prizes[i]
		if not ship is Dictionary:continue
		add_live("舰队","escort"+str(i),str(ship.get("name","僚舰 "+str(i+1))),"僚舰",["fleet_prizes",i],[["crew","水手",0,9999],["hull","耐久",0,999],["ammo","弹药",0,9999],["water_tenths","水",0,999999,"十分仓"],["food_tenths","粮",0,999999,"十分仓"]])
	for who in snapshot.recruit_roster.loyalty:
		var officer=host.game.recruit_roster._catalog.get(who,{})
		add_live("舰队","crew"+str(who),str(officer.get("name",who)),"在册航海士",["recruit_roster","loyalty"],[[who,"忠诚",0,100]])
	var nations=["葡萄牙","西班牙","奥斯曼","英格兰","意大利","荷兰","海盗","大明","日本"]
	var ties=snapshot.diplomacy.relations
	for i in mini(nations.size(),ties.size()):
		add_live("国势","favor"+str(i),nations[i],"本国好感",["diplomacy","standing"],[[i,"国家好感",0,200]])
		var other=[]
		for k in range(i+1,mini(nations.size(),ties[i].size())):other.append([k,"与"+nations[k]+"的友好度",0,100])
		add_live("国势","ties"+str(i),nations[i]+" · 外交","双向",["diplomacy","relations",i],other)
	live_trade_rules()
	for id in snapshot.merchant_board.fleets:
		var firm=host.game.merchant_board.firms.get(str(id).get_slice("@",0),{})
		add_live("商会",str(id),str(firm.get("name",id))+" · "+str(id).get_slice("@",1) if "@" in id else str(firm.get("name",id)),"运营",["merchant_board","fleets",id],[["profit","分队业绩" if "@" in id else "可用现款",0,99999999,"金"],["trips","累计航次",0,999999,"次"]])
	for key in ["east","campaign","ali","otto","ernst","pietro","nagasaki","massawa","finale"]:
		if key=="east" and not snapshot.captain_id in host.Opening.East.IDS:continue
		if key in ["ali","otto","ernst","pietro"] and key!=snapshot.captain_id:continue
		add_live("剧情",key,{"east":"东亚篇","campaign":"远航","ali":"阿里","otto":"奥托","ernst":"恩斯特","pietro":"皮耶特罗","nagasaki":"长崎","massawa":"马萨瓦","finale":"终章"}[key],"进度 · 需匹配前置条件",[key],[["step","剧情阶段",0,999],["page","当前页",0,999],["stage","阶段",0,999],["due","期限日",0,99999]])
	if locations.has("剧情/east/step"):
		db["剧情"][0][3]="仅改阶段。向前跳过的选项取首项，不补发奖励。剧情条件仍需满足。"
		db["剧情"][0][4][0][5]=host.Opening.East.BOOK.data[snapshot.captain_id].size()
	return db

func make_copy():
	var copy=snapshot.duplicate(true)
	for id in patch:
		if id.begins_with(CURRENT_ROOT):continue
		var path=locations[id]
		var obj=copy
		for i in path.size()-1:obj=obj[path[i]]
		obj[path[-1]]=int(patch[id])
		if path.size()==4 and path[1]=="relations":copy.diplomacy.relations[path[3]][path[2]]=int(patch[id])
	# An explicit edit to the cashbox is an owner contribution/withdrawal.
	# It must not counterfeit sales, a chair's rebate or operating earnings.
	for id in copy.merchant_board.get("trade",{}):
		if not copy.merchant_board.fleets.has(id):continue
		var change=int(copy.merchant_board.fleets[id].profit)-int(snapshot.merchant_board.fleets[id].profit)
		if change==0:continue
		var book=copy.merchant_board.trade[id]
		if book.debt>0 and change>0:
			change+=int(book.debt)
			book.debt=0
		book.adjustment+=change
	if patch.has("船长/fund/account"):
		@warning_ignore("integer_division")
		var cents:int=int(copy.account)%100
		@warning_ignore("integer_division")
		copy.bank_hundreds=int(copy.account)/100-int(cents<0)
		copy.bank_coins=posmod(cents,100)
	copy.erase("account")
	if patch.has("剧情/east/step"):
		if not copy.captain_id in host.Opening.East.IDS:return "该航程没有东亚篇阶段。"
		var pos=int(copy.east.step)
		copy.east.choices=copy.east.choices.left(pos).rpad(pos,"0")
		copy.east.edition=host.Opening.East.EDITION
	var invalid=transfer_overrides(copy)
	if invalid!="":return invalid
	var sample=host.Opening.new()
	var parsed=JSON.parse_string(JSON.stringify(copy))
	if not sample.restore(parsed):return "未保存。请核对仓容、船员、数值范围和剧情前置条件。"
	if sample.is_at_sea():
		var chart=host.Sea.new()
		chart.voyage_model=sample
		var good=not chart.decode_ship_state(JSON.parse_string(JSON.stringify(vessel))).is_empty()
		chart.free()
		if not good:return "海上位置无效，未保存。"
	var again=sample.to_save()
	again["account"]=int(again.bank_hundreds)*100+int(again.bank_coins)
	for id in patch:
		if id.begins_with(CURRENT_ROOT):continue
		var item=again
		for part in locations[id]:
			if item is Dictionary and not item.has(part):return "该属性暂不能保存"
			item=item[part]
		if item!=patch[id]:return "数值被游戏规则修正，未保存。"
	if not host.slots.write(str(copy.captain_id)+"-edited",copy,vessel):return "存档写入失败，请检查档案大小与磁盘空间。"
	return ""

func label(p,text,color=BLACK,x=0,align=0):
	var l=Label.new()
	l.text=text
	l.clip_text=true
	l.horizontal_alignment=align
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x=x
	if x==0:l.size_flags_horizontal=3
	l.add_theme_color_override("font_color",color)
	Ink.apply(l)
	p.add_child(l)
	return l
func bar(p,horizontal=true):
	var line=HBoxContainer.new() if horizontal else VBoxContainer.new()
	p.add_child(line)
	line.add_theme_constant_override("separation",5)
	return line
func rule(p,vert=false):
	var n=ColorRect.new()
	n.color=Color("#95582399")
	n.custom_minimum_size=Vector2(1,0) if vert else Vector2(0,1)
	p.add_child(n)
func action(p,txt,fn,x=0,h=32):
	var u=Button.new()
	u.text=txt
	u.custom_minimum_size=Vector2(x,h)
	if x==0:u.size_flags_horizontal=3
	Paper.choice(u,true)
	Ink.apply(u)
	u.pressed.connect(fn)
	p.add_child(u)
	return u
func clip(p):
	var sc=ScrollContainer.new()
	sc.size_flags_vertical=3
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus=true
	p.add_child(sc)
	var sub=bar(sc,false)
	sub.size_flags_horizontal=3
	sub.add_theme_constant_override("separation",1)
	return sub
func clear(p):
	for n in p.get_children():
		p.remove_child(n)
		n.queue_free()
func boot():
	session=host.page=="play"
	if session:session_data()
	else:
		db=Rules.Book.data
		patch=Rules.chosen.duplicate()
	baseline=patch.duplicate()
	var backdrop=ColorRect.new()
	backdrop.color=Color("#25180e")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel=PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,10)
	var native=Paper.inset(24,19)
	var page=Art.load_sheet("parchment")
	panel.add_theme_stylebox_override("panel",Border.new().adapt(native,page,.16,32) if page else native)
	var body=bar(panel,false)
	var head=bar(body)
	label(head,"航海典册　·　"+("本局编辑" if session else "内容编辑"),RED)
	headnote=label(head,"仅另存副本，原航程保留" if session else "世界与规则　·　新开局生效",BROWN,280,2)
	pace_button=action(head,"扩张节奏",market_pace,94)
	pace_button.tooltip_text="稳健、均衡、进取三种经营方案，可继续逐项修改"
	review_button=action(head,"核对改动",review,94)
	review_button.name="ReviewChanges"
	review_button.tooltip_text="按类别核对草稿与原值。选「定位」返回那一项。"
	var close_btn=action(head,"关闭",request_close,70)
	var layout=preload("res://voyage_layout.gd")
	close_btn.tooltip_text="%s 或 %s 关闭"%[layout.hint(self,"editor"),layout.hint(self,"back")]
	rule(body)
	var section=bar(body)
	editing_tabs=section
	for name in db:tabs[name]=action(section,name,activate.bind(name))
	rule(body)
	var main=bar(body)
	editing_grid=main
	main.size_flags_vertical=3
	main.add_theme_constant_override("separation",12)
	var left=bar(main,false)
	left.custom_minimum_size.x=230
	search=LineEdit.new()
	search.placeholder_text="查名称、字段或编号"
	search.clear_button_enabled=true
	style(search)
	search.text_changed.connect(lookup)
	left.add_child(search)
	list=clip(left)
	rule(main,true)
	var side=bar(main,false)
	side.size_flags_horizontal=3
	var titleline=bar(side)
	heading=label(titleline,"",RED)
	counter=label(titleline,"",BROWN,184,2)
	var cap=bar(side)
	project_heading=label(cap,"项目",BROWN)
	base_heading=label(cap,"原值",BROWN,90,1)
	draft_heading=label(cap,"草稿",BROWN,199,1)
	unit_heading=label(cap,"单位",BROWN,60,1)
	label(cap,"",BROWN,64)
	var cap_tail=cap.get_child(-1)
	rule(side)
	rows=clip(side)
	scroll=rows.get_parent()
	var scrollbar=scroll.get_v_scroll_bar()
	var fit=func():
		if is_instance_valid(cap_tail) and cap_tail.is_inside_tree():cap_tail.custom_minimum_size.x=64+(scrollbar.size.x if scrollbar.visible else 0.0)
	scrollbar.visibility_changed.connect(fit)
	scrollbar.resized.connect(fit)
	rule(body)
	var foot=bar(body)
	editing_commands=foot
	summary=bar(body,false)
	summary.name="ChangeList"
	summary.size_flags_vertical=3
	summary.hide()
	notice=label(foot,"",BROWN)
	back=action(foot,"撤销",undo,58)
	forward=action(foot,"重做",redo,58)
	bulk_button=action(foot,"批量",bulk,62)
	bulk_button.tooltip_text="按当前检索范围，批量修改同一字段"
	action(foot,"全复原",reset_all,76)
	if not session:
		action(foot,"导入",load_pack,60)
		output=action(foot,"导出",export_pack,60)
	apply_button=action(foot,"另存副本" if session else "启用方案",apply,104)
	activate("船长" if session else "商会")
	if Rules.warnings!="":notice.text=Rules.warnings
	if list.get_child_count()>0:list.get_child(0).grab_focus()
func style(e):
	Ink.apply(e)
	e.add_theme_color_override("font_color",BLACK)
	e.add_theme_color_override("font_placeholder_color",BROWN)
	e.add_theme_color_override("caret_color",RED)
	var box=Paper.selection()
	box.bg_color=Color("#fff7d870")
	box.border_color=Color("#88532680")
	box.set_content_margin_all(4)
	e.add_theme_stylebox_override("normal",box)
	e.add_theme_stylebox_override("focus",Paper.selection())
	e.custom_minimum_size.y=30
func highlight(u,yes):
	u.add_theme_stylebox_override("normal",Paper.selection() if yes else StyleBoxEmpty.new())
	u.add_theme_color_override("font_color",RED if yes else BLACK)
func activate(section):
	selected=section
	pace_button.visible=section==("商规" if session else "商会")
	for t in tabs:highlight(tabs[t],t==section)
	search.text=""
	lookup("")
func lookup(needle):
	clear(list)
	list.get_parent().scroll_vertical=0
	keys={}
	var matches=[]
	for obj in db[selected]:
		if not matches_entry(obj,needle):continue
		var b=action(list,"  "+obj[1],show_entry.bind(obj),0,31)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text=true
		b.tooltip_text=obj[1]+"  ·  "+obj[2]+"\n"+obj[3]
		keys[obj[0]]=b
		matches.append(obj)
	if matches.is_empty():
		label(list,"未找到相符项目",BROWN)
		show_entry([])
	else:show_entry(matches[0])
func show_entry(obj):
	entry=obj
	var stations=not obj.is_empty() and obj[0]=="headports"
	project_heading.text="商会　·　所属国" if stations else "项目"
	base_heading.text="默认港" if stations else "原值"
	draft_heading.text="开局本港" if stations else "草稿"
	var dispositions=selected=="商会" and not session and not obj.is_empty() and obj[0]=="investment"
	var hand=null
	if dispositions:hand_preview=draft_market("registration/draw")
	if dispositions and draft_market("registration/draw")>0:
		hand=preload("res://merchant_board.gd").new()
		hand.roll_presidents(draft_market("registration/draw"))
	if dispositions:project_heading.text="商会　·　所属国"
	unit_heading.text="性格" if dispositions else "可选" if stations else "单位"
	bulk_button.disabled=batch_groups().is_empty()
	bulk_button.tooltip_text="当前没有可同时调整的同类项目" if bulk_button.disabled else "预览检索范围内的同类改动，写入后可统一撤销"
	clear(rows)
	active_edits={}
	scroll.scroll_vertical=0
	for id in keys:highlight(keys[id],not obj.is_empty() and obj[0]==id)
	if obj.is_empty():
		heading.text=""
		counter.text=""
		update_state()
		return
	heading.text=obj[1]+"　·　"+obj[2]
	heading.tooltip_text=obj[3]
	var edit_rows=[]
	for item in obj[4]:edit_rows.append([obj,item])
	if obj[0]=="registration" and selected=="商会" and not session:
		var shortcuts=["trade/capital","trade/permit","purchase/cost2","purchase/max","overseas/sites","rival/fleets","chair/share","chair/lead"]
		var definitions={}
		for group in db[selected]:
			for f in group[4]:definitions[group[0]+"/"+f[0]]=[group,f]
		for name in shortcuts:
			if definitions.has(name):edit_rows.append(definitions[name])
	counter.text=str(edit_rows.size())+" 项"
	for pair in edit_rows:
		var field=pair[1]
		var owner_group=pair[0]
		var id=selected+"/"+owner_group[0]+"/"+field[0]
		var def=int(field[2])
		var record={"key":id,"item":owner_group[1],"label":field[1],"base":def,"unit":field[3]}
		tx[id]=record
		record.low=int(field[4])
		record.high=int(field[5])
		var row=bar(rows)
		row.add_theme_constant_override("separation",5)
		var short_names={"registration/start":"原六人登记时机","trade/capital":"每家初始周转金","trade/permit":"其他商会进货","purchase/cost2":"第二队购价","rival/fleets":"劲敌最少舰队","chair/share":"本会夺席最低份额","chair/lead":"本会夺席至少领先"}
		var tag=label(row,short_names.get(owner_group[0]+"/"+field[0],field[1]) if obj[0]=="registration" else field[1])
		tag.tooltip_text=owner_group[3]+"\n"+id+"　%d ～ %d"%[field[4],field[5]]
		if session and selected=="商会" and field[0]=="profit":
			tag.tooltip_text="该分队的经营记录，不计入商会现款。" if "@" in id else "所有舰队共用的账上现款。手动改动记为出资或取款，不增加销售额或市场份额。"
		elif selected in ["商会","商规"]:
			tag.tooltip_text=rule_help(id,tag.tooltip_text)
		if stations:
			tag.tooltip_text=obj[3]
			port_choice(row,id,field,tag)
			continue
		if preset_switch(owner_group,field):
			option_row(row,id,field,tag,owner_group)
			continue
		label(row,str(def),BROWN,90,1)
		var minus=action(row,"−",adjust.bind(id,-1),38,30)
		var edit=LineEdit.new()
		edit.tooltip_text=tag.tooltip_text
		edit.custom_minimum_size.x=113
		edit.alignment=HORIZONTAL_ALIGNMENT_CENTER
		style(edit)
		edit.select_all_on_focus=true
		edit.text_submitted.connect(submit.bind(id,edit))
		edit.focus_exited.connect(commit.bind(id,edit))
		row.add_child(edit)
		var plus=action(row,"+",adjust.bind(id,1),38,30)
		for step in [minus,plus]:step.tooltip_text="按住 Shift 每次加减 10"
		if dispositions:
			var nature=hand.policy(field[0]) if hand!=null else "随机"
			var tip=label(row,nature,BROWN,60,1)
			tip.tooltip_text=hand.DISPOSITIONS[nature] if hand!=null else "设定开局的商会抽签号后可预览性格。"
		else:label(row,field[3],BROWN,60,1)
		var reset=action(row,"复原",change.bind(id,def),64,30)
		active_edits[id]=[tag,edit,reset]
	update_state()
	reveal_match(obj)
func read_value(id):
	return patch.get(id,tx[id].base)
func submit(_raw,id,e):
	commit(id,e)

func commit(id,e):
	if not is_instance_valid(e) or not e.is_inside_tree() or leaving:return
	var raw=e.text.strip_edges()
	if not raw.is_valid_int() or int(raw)<tx[id].low or int(raw)>tx[id].high:
		e.text=str(read_value(id))
		notice.text="请输入 %d 到 %d 的整数"%[tx[id].low,tx[id].high]
		return
	change(id,int(raw))

func adjust(id,inc):
	change(id,clampi(read_value(id)+inc*(10 if Input.is_key_pressed(KEY_SHIFT) else 1),tx[id].low,tx[id].high))

func replace(new_pack):
	if patch==new_pack:
		update_state()
		return
	trail.append(patch)
	if trail.size()>80:trail.pop_front()
	patch=new_pack
	steps.clear()
	update_state()

func change(id,value):
	var next=patch.duplicate()
	if value==tx[id].base:next.erase(id)
	else:next[id]=value
	replace(next)

func undo():
	if trail.is_empty():return
	steps.append(patch)
	patch=trail.pop_back()
	update_state()

func redo():
	if steps.is_empty():return
	trail.append(patch)
	patch=steps.pop_back()
	update_state()

func update_state():
	if not session and selected=="商会" and not entry.is_empty() and entry[0]=="investment":
		var draw=draft_market("registration/draw")
		if draw!=hand_preview:
			show_entry(entry)
			return
	for id in active_edits:
		var ui=active_edits[id]
		ui[0].add_theme_color_override("font_color",RED if patch.has(id) else BLACK)
		if ui[1] is OptionButton:
			if tx[id].has("choices"):refresh_port(id,ui)
			else:ui[1].select(int(read_value(id)))
		elif not ui[1].has_focus() or ui[1].text!=str(read_value(id)):ui[1].text=str(read_value(id))
		ui[1].add_theme_color_override("font_color",RED if patch.has(id) else BLACK)
		ui[2].disabled=not patch.has(id)
	back.disabled=trail.is_empty()
	forward.disabled=steps.is_empty()
	apply_button.disabled=baseline==patch or (session and patch.is_empty())
	notice.text="已修改 %d 项"%patch.size()+("　·　未保存" if baseline!=patch else "　·　共 %d 条"%db[selected].size())
	notice.tooltip_text=""
	notice.add_theme_color_override("font_color",BROWN)
	if selected==("商规" if session else "商会"):
		var warning=trade_warning()
		if not warning.is_empty():
			notice.text="提示　"+warning[0]
			notice.tooltip_text=warning[1]
			notice.add_theme_color_override("font_color",RED)

func modal(title):
	var box=ConfirmationDialog.new()
	box.title=title
	box.exclusive=true
	box.ok_button_text="确定"
	box.cancel_button_text="取消"
	box.confirmed.connect(dispose.bind(box))
	box.canceled.connect(dispose.bind(box))
	add_child(box)
	popup=box
	return box

func dispose(box):
	box.queue_free()
	popup=null

func ask(msg,fn):
	var win=modal("航海典册")
	win.dialog_text=msg
	win.confirmed.connect(fn)
	win.popup_centered(Vector2i(420,140))

func request_close():
	var focus=get_viewport().gui_get_focus_owner()
	if focus is LineEdit:focus.release_focus()
	if patch==baseline:close()
	else:ask("放弃尚未保存的修改并退出？",close)

func reset_all():
	if not patch.is_empty():ask("复原本册所有数值？仍可撤销。",replace.bind({}))

# Bulk operations use the displayed meaning as well as the field key.
# A station limit and a required number of mature stations both use "sites".
# Sub-fleet performance and a firm's cash balance both use "profit".
var batch_fields=[]
var batch_state={}
const BULK_ROWS=6

func batch_groups():
	if entry.is_empty():return []
	var choices=[]
	if selected==("商规" if session else "商会"):
		if entry[0] not in ["investment","purchase"]:return []
		var prices=entry[0]=="purchase"
		var scope=[]
		var word=search.text.strip_edges().to_lower()
		var entire=word.is_empty() or (entry[0]+" "+entry[1]+" "+entry[2]).to_lower().contains(word)
		for f in entry[4]:
			if prices and not str(f[0]).begins_with("cost"):continue
			if not entire and not (str(f[0])+" "+f[1]).to_lower().contains(word):continue
			scope.append([entry,f,f[1]])
		if scope.size()>1:choices.append(["各队购价" if prices else "各会扩张意愿",scope])
		return choices
	var bins={}
	for obj in db[selected]:
		if not keys.has(obj[0]):continue
		for f in obj[4]:
			bins.get_or_add(batch_key(f),[]).append([obj,f,obj[1]])
	for src in entry[4]:
		var matching=bins.get(batch_key(src),[])
		if matching.size()>1:choices.append([src[1],matching])
	return choices

func batch_key(f):
	# A loyalty or favour row uses an officer/country ID, not a shared key.
	var indexed=(f[1]=="忠诚" and selected=="舰队") or (f[1]=="国家好感" and selected=="国势")
	return ["" if indexed else f[0],f[1],f[3]]

func batch_selector(parent,choices,width):
	var box=OptionButton.new()
	box.fit_to_longest_item=false
	box.clip_text=true
	box.custom_minimum_size=Vector2(width,32)
	box.alignment=HORIZONTAL_ALIGNMENT_CENTER
	Paper.choice(box,true)
	Ink.apply(box)
	for text in choices:box.add_item(text)
	parent.add_child(box)
	return box

func bulk():
	if delta_open or entry.is_empty():return
	var focus=get_viewport().gui_get_focus_owner()
	if focus is LineEdit:focus.release_focus()
	batch_fields=batch_groups()
	if batch_fields.is_empty():
		notice.text="当前范围没有可一起改动的项目"
		return
	last_label=headnote.text
	delta_open=true
	delta_rows=[]
	editing_grid.hide()
	editing_tabs.hide()
	editing_commands.hide()
	pace_button.hide()
	review_button.text="返回编辑"
	headnote.text="批量调整　·　"+selected
	clear(summary)
	summary.show()
	var top=bar(summary)
	var names=[]
	for item in batch_fields:names.append(item[0])
	label(top,"项目",BROWN,50)
	var field=batch_selector(top,names,218)
	label(top,"调整方式",BROWN,110,2)
	var mode=batch_selector(top,["按草稿百分比","统一设成","增减数值"],175)
	var amount=LineEdit.new()
	amount.custom_minimum_size.x=145
	amount.text="110"
	amount.select_all_on_focus=true
	amount.alignment=HORIZONTAL_ALIGNMENT_CENTER
	style(amount)
	top.add_child(amount)
	var unit=label(top,"%",BROWN)
	rule(summary)
	var tip=bar(summary)
	for pair in [["对象",0],["当前草稿",143],["调整后",143],["可用范围",230]]:
		label(tip,pair[0],BROWN,pair[1],0 if pair[1]==0 else 1)
	rule(summary)
	var items=bar(summary,false)
	items.size_flags_vertical=Control.SIZE_EXPAND_FILL
	rule(summary)
	var foot=bar(summary)
	var warn=label(foot,"",BROWN)
	var prev=action(foot,"上页",batch_turn.bind(-1),70)
	var page=label(foot,"",BROWN,90,1)
	var next=action(foot,"下页",batch_turn.bind(1),70)
	var apply_all=action(foot,"写入草稿",batch_accept,128)
	batch_state={"field":field,"mode":mode,"amount":amount,"unit":unit,"items":items,"warn":warn,"prev":prev,"page":page,"next":next,"accept":apply_all,"at":0}
	field.item_selected.connect(func(_v):batch_preview())
	mode.item_selected.connect(func(_v):
		amount.text="110" if mode.selected==0 else "0"
		batch_preview()
		amount.grab_focus()
		amount.select_all())
	amount.text_changed.connect(func(_v):batch_preview())
	amount.text_submitted.connect(func(_v):
		if not apply_all.disabled:apply_all.grab_focus())
	batch_preview()
	amount.grab_focus()
	amount.select_all()

func batch_turn(step):
	if batch_state.is_empty():return
	batch_preview(batch_state.at+step)

func batch_preview(page=0):
	if batch_state.is_empty():return
	var p=batch_state
	var scope=batch_fields[p.field.selected][1]
	var mode=p.mode.selected
	var raw=p.amount.text.strip_edges()
	var valid=raw.is_valid_int() and raw.length()<=16 and absi(int(raw))<=9007199254740991
	var amount=int(raw) if valid else 0
	p.unit.text="%" if mode==0 else scope[0][1][3]
	var rows_data=[]
	var after=patch.duplicate()
	var issue=-1
	var edits=0
	for detail in scope:
		var f=detail[1]
		var id=selected+"/"+detail[0][0]+"/"+f[0]
		var start=patch.get(id,int(f[2]))
		var end=roundi(float(start)*(float(amount)/100.0)) if mode==0 and absi(amount)<=9999999 else amount if mode==1 else start+amount
		var bad=not valid or (mode==0 and absi(amount)>9999999) or end<f[4] or end>f[5]
		if bad and issue<0:issue=rows_data.size()
		rows_data.append([detail[2],start,end,f,bad])
		if not bad and end!=start:
			edits+=1
			if end==f[2]:after.erase(id)
			else:after[id]=end
	p.after=after
	var pages=ceili(float(rows_data.size())/BULK_ROWS)
	p.at=clampi(page,0,pages-1)
	p.page.text="%d / %d"%[p.at+1,pages]
	p.prev.disabled=p.at==0
	p.next.disabled=p.at+1==pages
	clear(p.items)
	for i in range(p.at*BULK_ROWS,mini((p.at+1)*BULK_ROWS,rows_data.size())):
		var item=rows_data[i]
		var f=item[3]
		var line=bar(p.items)
		line.custom_minimum_size.y=31
		var name_label=label(line,item[0])
		name_label.tooltip_text=item[0]
		label(line,str(item[1])+f[3],BROWN,143,1)
		var shown=str(item[2])+f[3] if valid else "—"
		if item[4] and valid:shown="超限"
		label(line,shown,RED if item[4] or item[1]!=item[2] else BROWN,143,1)
		label(line,"%d ～ %d"%[f[4],f[5]],BROWN,230,1)
	var failure=""
	if not valid:failure="请输入整数"
	elif issue>=0:failure="%s超出范围　·　第 %d 页"%[rows_data[issue][0],floori(float(issue)/BULK_ROWS)+1]
	elif not session and selected=="舰船":failure=Rules.validate(after)
	p.warn.text=failure if failure!="" else "选中 %d 项　·　将修改 %d 项"%[scope.size(),edits]
	p.warn.add_theme_color_override("font_color",RED if failure!="" else BROWN)
	p.warn.tooltip_text=p.warn.text
	p.accept.disabled=failure!="" or edits==0

func batch_accept():
	if batch_state.is_empty():return
	batch_preview(batch_state.at)
	if batch_state.accept.disabled:return
	var after=batch_state.after
	close_review()
	replace(after)


func apply():
	var focus=get_viewport().gui_get_focus_owner()
	if focus is LineEdit:focus.release_focus()
	if session:
		ask("写入本船长的「编辑副本」？可在船长档案读取。\n保留前一个副本，其他存档和当前航程不变。",write_save)
	else:
		ask("启用该方案供后续新开局使用？已有存档沿用各自的数值。",enable_rules)

func write_save():
	var err=make_copy()
	if err!="":
		notice.text=err
		notice.tooltip_text=err
		return
	baseline=patch.duplicate()
	update_state()
	notice.text="已保存。船长档案 → 编辑副本"

func enable_rules():
	var err=Rules.select(patch)
	if err!="":
		notice.text=err
		notice.tooltip_text=err
		return
	baseline=patch.duplicate()
	update_state()
	notice.text="新开局已启用 %d 项调整"%patch.size()

func export_pack():
	var focus=get_viewport().gui_get_focus_owner()
	if focus is LineEdit:focus.release_focus()
	var n=1
	var name="rules-%03d.json"%n
	while FileAccess.file_exists(Rules.DIRECTORY+"/"+name):
		n+=1
		name="rules-%03d.json"%n
	var err=Rules.store(Rules.DIRECTORY+"/"+name,patch)
	notice.text="已导出 "+name if err=="" else err
	notice.tooltip_text=ProjectSettings.globalize_path(Rules.DIRECTORY) if err=="" else err

func load_pack():
	DirAccess.make_dir_recursive_absolute(Rules.DIRECTORY)
	var dialog=FileDialog.new()
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.current_dir=ProjectSettings.globalize_path(Rules.DIRECTORY)
	dialog.filters=PackedStringArray(["*.json ; 航海典册"])
	dialog.title="导入规则包"
	dialog.exclusive=true
	add_child(dialog)
	popup=dialog
	dialog.file_selected.connect(func(path):
		dispose(dialog)
		import_pack(path))
	dialog.canceled.connect(dispose.bind(dialog))
	dialog.popup_centered_ratio(0.80)

func import_pack(path):
	var data=Rules.decode(path)
	if data.has("error"):
		notice.text=data.error
		notice.tooltip_text=data.error
		return
	replace(data.values)
	notice.text="已导入 %d 项　·　可撤销"%patch.size()

# Draft editing is independent of global rule resources. Existing runs
# can change operational controls in a separate copy, never their origins.
const TRADE_ROOT:="商会/"
const CURRENT_ROOT:="商规/"

func live_trade_rules():
	var pack=snapshot.get("rule_book_v1",{})
	var sections=[]
	for group in Rules.Book.data["商会"]:
		if group[0] in ["headports","registration"]:continue
		var fields=[]
		for field in group[4]:
			if group[0]=="trade" and field[0]=="capital":continue
			var option=field.duplicate(true)
			var code=group[0]+"/"+option[0]
			option[2]=int(pack.get(TRADE_ROOT+code,option[2]))
			fields.append(option)
		if not fields.is_empty():
			sections.append([group[0],group[1],"编辑副本",group[3],fields])
	if not sections.is_empty():db["商规"]=sections

func transfer_overrides(copy):
	var pack=copy.get("rule_book_v1",{}).duplicate()
	for id in patch:
		if not id.begins_with(CURRENT_ROOT):continue
		var key=TRADE_ROOT+id.trim_prefix(CURRENT_ROOT)
		if not Rules.catalog().has(key) or not Rules.fields[key][6].is_empty():return "未知的本局商会参数"
		if int(Rules.fields[key][2])==patch[id]:pack.erase(key)
		else:pack[key]=int(patch[id])
	var message=Rules.validate(pack)
	if message!="":return message
	if pack.is_empty():copy.erase("rule_book_v1")
	else:copy.rule_book_v1=pack
	return ""

func port_name(options,p):
	for opt in options:
		if int(opt[0])==int(p):return opt[1]
	return "未设"

func port_choice(row,id,field,tag):
	var opts=field[7]
	var base=int(field[2])
	var old=label(row,port_name(opts,base),BROWN,90,1)
	old.tooltip_text=old.text
	var pick=OptionButton.new()
	pick.fit_to_longest_item=false
	pick.custom_minimum_size=Vector2(199,30)
	pick.clip_text=true
	pick.name="Port_"+field[0]
	pick.alignment=HORIZONTAL_ALIGNMENT_CENTER
	pick.add_theme_constant_override("h_separation",4)
	Paper.choice(pick,true)
	Ink.apply(pick)
	row.add_child(pick)
	var menu=pick.get_popup()
	menu.add_theme_constant_override("v_separation",6)
	menu.prefer_native_menu=false
	menu.max_size=Vector2i(400,380)
	for option in opts:
		pick.add_item(option[1],int(option[0]))
		pick.set_item_tooltip(pick.item_count-1,option[2]+"　·　"+option[1])
	pick.item_selected.connect(func(index):choose_port(id,pick.get_item_id(index)))
	var district=label(row,"",BROWN,60,1)
	var reset=action(row,"复原",choose_port.bind(id,base),64,30)
	active_edits[id]=[tag,pick,reset,district]
	tx[id].choices=opts

func choose_port(id,value):
	var next=patch.duplicate()
	var from=int(read_value(id))
	var swapped=""
	for other in active_edits:
		if other==id or int(read_value(other))!=int(value):continue
		if not tx[other].choices.any(func(o):return int(o[0])==from):
			update_state()
			notice.text=tx[other].label.get_slice("　",0)+"已在该港。请先为它另选本港。"
			notice.tooltip_text=notice.text
			return
		if from==tx[other].base:next.erase(other)
		else:next[other]=from
		swapped=tx[other].label.get_slice("　",0)
		break
	if int(value)==tx[id].base:next.erase(id)
	else:next[id]=int(value)
	replace(next)
	if swapped!="":notice.text="已与"+swapped+"互换本港　·　可撤销"

func refresh_port(id,ui):
	var choice=ui[1]
	var n=choice.get_item_index(int(read_value(id)))
	choice.select(n)
	var selected_port=tx[id].choices[n]
	choice.tooltip_text=selected_port[1]+"　·　"+selected_port[2]
	ui[3].text=""
	# Occupied ports can be selected only as a reciprocal exchange.
	for i in choice.item_count:
		var code=choice.get_item_id(i)
		var text=tx[id].choices[i][1]
		for other in active_edits:
			if other!=id and int(read_value(other))==code:
				text+="　·　"+tx[other].label.get_slice("　",0)
				break
		if choice.get_item_text(i)!=text:choice.set_item_text(i,text)
	ui[0].tooltip_text=tx[id].label+"\n在有经营权的港口中选一座。港名后的商会正占用该港。\n双方都有经营权时可直接互换。"
	ui[3].text=str(tx[id].choices.size())+" 港"
	ui[3].tooltip_text="本会可选的本港总数，包含已占用的港口。"

func matches_entry(obj,query):
	var words=query.strip_edges().to_lower()
	if words.is_empty():return true
	if (obj[0]+" "+obj[1]+" "+obj[2]).to_lower().contains(words):return true
	for field in obj[4]:
		if (field[0]+" "+field[1]).to_lower().contains(words):return true
		if obj[0]=="headports":
			for port in field[7]:
				if port[1].contains(words) or port[2].contains(words):return true
	return false

func reveal_match(obj):
	var word=search.text.strip_edges().to_lower()
	if word=="" or (obj[0]+" "+obj[1]+" "+obj[2]).to_lower().contains(word):return
	for key in active_edits:
		var part=tx[key]
		var match_name=(key.get_slice("/",2)+" "+part.label).to_lower().contains(word)
		if part.has("choices"):
			match_name=match_name or part.choices.any(func(o):return o[1].contains(word) or o[2].contains(word))
		if match_name:
			active_edits[key][0].add_theme_color_override("font_color",RED)
			scroll_to_result.call_deferred(active_edits[key][1])
			break

func scroll_to_result(editor):
	if not is_instance_valid(editor) or not editor.is_inside_tree() or not rows.is_ancestor_of(editor):return
	scroll.ensure_control_visible(editor)

func set_market_pace(index):
	# Each profile changes only the displayed management parameters.
	var keys_to_set=PACE_FIELDS
	var presets=PACE_PROFILES
	if index<0 or index>=presets.size():return
	var next=patch.duplicate()
	for i in keys_to_set.size():
		var rule=TRADE_ROOT+keys_to_set[i]
		var id=(CURRENT_ROOT if session else TRADE_ROOT)+keys_to_set[i]
		var field=Rules.catalog()[rule]
		var original=int(snapshot.get("rule_book_v1",{}).get(rule,field[2])) if session else int(field[2])
		var change_to=int(field[2]) if index==1 else presets[index][i]
		if change_to==original:next.erase(id)
		else:next[id]=change_to
	replace(next)
	notice.text="已套用「"+["稳健","均衡","进取"][index]+"」　·　可撤销"

const PACE_FIELDS=["purchase/trips","purchase/achieved","purchase/use","purchase/p2","purchase/p3","scale/scale","overseas/openings","scale/expansion"]
const PACE_PROFILES=[[10,6,55,18,26,92,3,60],[],[4,3,40,10,16,62,5,46]]
const PACE_NAMES=["稳健","均衡","进取"]

func use_pace(index):
	if not delta_open or not delta_rows.is_empty():return
	close_review()
	set_market_pace(index)

func market_pace():
	if delta_open:return
	var focus=get_viewport().gui_get_focus_owner()
	if focus is LineEdit:focus.release_focus()
	delta_rows=[]
	delta_open=true
	last_label=headnote.text
	editing_tabs.hide()
	editing_grid.hide()
	editing_commands.hide()
	pace_button.hide()
	review_button.text="返回编辑"
	headnote.text="商会扩张节奏"
	summary.show()
	clear(summary)
	var line=bar(summary)
	label(line,"经营条件",BROWN)
	label(line,"当前草稿",RED,148,1)
	for title in PACE_NAMES:label(line,title,BROWN,144,1)
	rule(summary)
	var changes=[0,0,0]
	var captions=["主队最低往返","新队最低往返","参考出勤率","第二队参考份额","第三队起参考份额","第五队各区份额合计","每季全球新开外埠","第五队参考出勤"]
	for i in PACE_FIELDS.size():
		var id=PACE_FIELDS[i]
		var field=Rules.catalog()[TRADE_ROOT+id]
		var current=draft_market(id)
		line=bar(summary)
		line.custom_minimum_size.y=30
		var tag=label(line,captions[i])
		tag.tooltip_text=rule_help(TRADE_ROOT+id,field[1])
		var unit=field[3]
		label(line,str(current)+unit,RED,148,1)
		for j in PACE_NAMES.size():
			var dst=int(field[2]) if j==1 else PACE_PROFILES[j][i]
			if dst!=current:changes[j]+=1
			label(line,str(dst)+unit,BLACK if dst!=current else BROWN,144,1)
	var space=Control.new()
	space.size_flags_vertical=Control.SIZE_EXPAND_FILL
	summary.add_child(space)
	rule(summary)
	var tail=bar(summary)
	var subtitle="自定"
	var live_choice=-1
	for i in PACE_NAMES.size():
		if changes[i]==0:
			live_choice=i
			subtitle=PACE_NAMES[i]
	label(tail,"当前　"+subtitle,BROWN)
	label(tail,"写入草稿",BROWN,148,1)
	var first=review_button
	for j in PACE_NAMES.size():
		var choice=action(tail,("已选" if j==live_choice else "套用")+PACE_NAMES[j],use_pace.bind(j),144)
		choice.name="SetPace"+str(j)
		choice.disabled=j==live_choice
		choice.tooltip_text="修改 %d 项，保留本港、购舰价格与各家扩张意愿。可一次撤销。"%changes[j]
		if not choice.disabled and (first==review_button or (j==1 and live_choice<0)):first=choice
	first.grab_focus()


func draft_market(key):
	var source=TRADE_ROOT+key
	var field=Rules.catalog()[source]
	var base=snapshot.get("rule_book_v1",{}).get(source,field[2]) if session else field[2]
	return int(patch.get((CURRENT_ROOT if session else TRADE_ROOT)+key,base))

func trade_warning():
	var limit=draft_market("purchase/max")
	if limit<draft_market("rival/fleets"):
		return ["舰队上限低于劲敌门槛","新商会买不到所需舰队。可调高“舰队购置”上限，或调低“商海劲敌”的最少自有舰队。已有舰队仍会保留。"]
	if maxi(draft_market("chair/share"),draft_market("chair/lead"))==100:
		return ["本会很难夺席","市场会保留未占份额，份额或领先要求设为 100 时，本会无法主动夺席。"]
	if maxi(draft_market("chair/npc_share"),draft_market("chair/npc_lead"))==100 or draft_market("rival/area")==100:
		return ["商会无法成为新劲敌","市场留有未占份额。请核对其他商会的首席条件及劲敌所需地区份额。"]
	if limit>=7 and draft_market("overseas/sites")<draft_market("scale/sites"):
		return ["外埠不足以买第七队","可在“开设外埠”提高每家上限，或在“大型商会”降低稳定外埠要求。"]
	if limit>(1+draft_market("overseas/sites"))*draft_market("purchase/berths"):
		return ["驻港名额少于舰队上限","本港与每座外埠均按每港驻队上限购船。请核对商站和驻队上限。"]
	return []

func rule_help(id,fallback):
	var key=id.get_slice("/",1)+"/"+id.get_slice("/",2)
	var help_text={
		"registration/draw":"填 0 时每局重新抽签。填入固定编号后，可在扩张意愿页预览二十位会长的性格。只固定商会的抽签结果，不固定贸易结果、宝物或天气。",
		"registration/start":"首日登记会同时开放外埠和新增商品。大明、日本始终首日登记。只对新开的航程生效。",
		"trade/capital":"每家电脑商会开局时拥有的货款。不改变玩家携带金。",
		"trade/permit":"所有电脑商会进货时的计税方式。玩家仍须自行取得免税证。",
		"purchase/max":"每家商会的自有舰队总数，含本港第一队。下调后暂停超额购舰，保留已有船队。",
		"purchase/reserve":"按现有队数预留周转金，再评估购舰、设站与首航进货。预留金仍在账上。",
		"purchase/achieved":"上次新购的舰队跑完这些往返后，才会考虑再买一队。",
		"purchase/turns":"赚钱的短途航次也要装卸。折日只用于评估添船，劲敌资格按真正出海的天数算。",
		"purchase/use":"每季以出海天数和盈利航次估计忙闲。性格与各家的扩张意愿也影响决定。",
		"purchase/idle_gold":"可投资金达到下一队价格的这个倍数后，会放宽部分购舰条件。第一单仍须有货可运。",
		"purchase/berths":"同一家商会在一座港口最多常驻多少支舰队，含本港第一队。",
		"scale/scale":"将各地份额按百分点相加。例，三地各占 30%，合计 90 点。资金充足时可先去外埠发展。",
		"scale/support":"周转金以外的现金够付指定倍数的船价，且在至少两区立足时，可按此合计点数给外埠添第六队。仍须达到单区参考份额、有利可图且出勤达标。设 0 停用。",
		"scale/step":"从第六队起，每多买一队，需要的各地合计份额再加这些点。",
		"scale/fronts":"第七队起需要足够多的地区达标，并在至少一地凭当季实力坐上首席。",
		"scale/sites":"第七队起需要的稳定外埠数。只计已经站稳且近期仍在经营的商站。",
		"rival/fleets":"每季评一次。还要有本季达标的地区首席、出勤和地区份额。只影响可选挑战。",
		"rival/service":"全体舰队实际在海上的天数，除以舰队数和季度天数。装卸不计入。",
		"rival/breadth":"分别达到下方最低份额的经营区数量。无须全部成为首席。",
		"overseas/attract":"某家份额超过此值时，对手会更重视能在当地售货的盈利航线。设为 100 即停用这项航线偏好。",
		"overseas/trial":"两队都守在本港却难以扩大份额时，主队达到此往返次数可在已有经营权的外地添第三队。仍需盈利、周转金与可做的第一笔买卖。",
		"overseas/cost":"开第二座时付两倍，第三座付三倍。舰队和进货另计。",
		"overseas/openings":"全球每季可新设的商站总数。同一地区每季至多新设一座。",
		"chair/lead":"按百分点算。例，次席占 27%，要求领先 10 点，本会至少要有 37%，并满足最低份额。",
		"showdown/share":"在对方的经营区约战所需的本会份额。本区首席及向其夺席成功者可直接约战。",
		"showdown/base":"会长旗舰和第一批护航。每多一支贸易舰队增一艘，首席和当季劲敌另有援军，总计至多十二艘。",
		"showdown/capital":"归附时由原商会拨给新驻队的营运金，归驻队所有。",
		"showdown/rest":"海战未取胜，在此期间不能再次约战同一会长。撤回未出港的战书不算交战。",
		"chair/relief":"仅给其他商会当选首席的地区。按盈利加成，亏损不补，不增加售货额。"
	}
	var hint=help_text.get(key,"")
	if key.begins_with("investment/"):
		hint="正数让这家更早考虑添船，负数让它更谨慎。不会改变性格、收入或船价。"
	if hint=="":return fallback
	return hint+"\n"+fallback.get_slice("\n",1)

# Compare the rules used when the book opened with the current draft.
# Each page has at most eight jump targets even after a whole price list import.
const REVIEW_ROWS=8
var review_button
var editing_grid
var editing_tabs
var editing_commands
var summary
var delta_page=0
var delta_rows=[]
var delta_open=false
var last_label=""
func value_text(obj,field,n):
	if obj[0]=="headports":return port_name(field[7],n)
	if obj[0]=="registration" and field[0]=="draw":return "随机" if int(n)==0 else str(int(n))
	if preset_switch(obj,field):return switch_terms(obj)[int(n)]
	return str(int(n))+(" "+str(field[3]) if field[3]!="" else "")

func list_deltas():
	var changes=[]
	var unchanged=[]
	for tab in db:
		for obj in db[tab]:
			var root_key=tab+"/"+obj[0]+"/"
			for field in obj[4]:
				var k=root_key+field[0]
				if not patch.has(k) and not baseline.has(k):continue
				var original=int(field[2])
				var applied=int(baseline.get(k,original))
				var pending=int(patch.get(k,original))
				if original==applied and applied==pending:continue
				var row=[k,tab,obj,field,applied,pending]
				if applied==pending:unchanged.append(row)
				else:changes.append(row)
	return changes+unchanged

func review():
	if delta_open:
		close_review()
		return
	var focus=get_viewport().gui_get_focus_owner()
	if focus is LineEdit:focus.release_focus()
	delta_rows=list_deltas()
	if delta_rows.is_empty():
		notice.text="没有改动"
		return
	delta_open=true
	delta_page=0
	last_label=headnote.text
	editing_tabs.hide()
	editing_grid.hide()
	editing_commands.hide()
	headnote.text="核对改动　·　共 %d 项"%delta_rows.size()
	pace_button.hide()
	review_button.text="返回编辑"
	summary.show()
	render_review(0)
	review_button.grab_focus()

func close_review():
	if not delta_open:return
	var batch=not batch_state.is_empty()
	var pace=delta_rows.is_empty() and not batch
	batch_state={}
	batch_fields=[]
	delta_open=false
	summary.hide()
	clear(summary)
	delta_rows=[]
	headnote.text=last_label
	editing_tabs.show()
	editing_grid.show()
	editing_commands.show()
	pace_button.visible=selected==("商规" if session else "商会")
	review_button.text="核对改动"
	if batch:bulk_button.grab_focus()
	elif pace and pace_button.visible:pace_button.grab_focus()
	else:review_button.grab_focus()

func render_review(page):
	clear(summary)
	var pages=ceili(float(delta_rows.size())/REVIEW_ROWS)
	delta_page=clampi(page,0,pages-1)
	var banner=bar(summary)
	var original="本局" if session else "默认"
	var last="上次另存" if session else "已启用"
	for pair in [["类别",70],["对象",173],["项目",0],[original,116],[last,116],["草稿",116],["",67]]:
		label(banner,pair[0],BROWN,pair[1],0 if pair[1]<=70 or pair[1]>120 else 1)
	rule(summary)
	for i in range(delta_page*REVIEW_ROWS,mini((delta_page+1)*REVIEW_ROWS,delta_rows.size())):
		var change_row=delta_rows[i]
		var key=change_row[0]
		var obj=change_row[2]
		var f=change_row[3]
		var line=bar(summary)
		var unsaved=change_row[4]!=change_row[5]
		var ink=RED if unsaved else BLACK
		label(line,change_row[1],BROWN,70)
		var subject=label(line,obj[1],BLACK,173)
		subject.tooltip_text=obj[1]+"　·　"+obj[2]
		var title=label(line,f[1],ink)
		title.tooltip_text=f[1]+"\n"+key
		for col in [0,1,2]:
			var raw=[f[2],change_row[4],change_row[5]][col]
			var cell=label(line,value_text(obj,f,raw),ink if col==2 else BROWN,116,1)
			cell.tooltip_text=cell.text
		var go=action(line,"定位",jump_to_field.bind(change_row),67,30)
		go.name="Locate"+str(i)
		go.tooltip_text=subject.tooltip_text+"　·　"+f[1]
	var gap=Control.new()
	gap.size_flags_vertical=Control.SIZE_EXPAND_FILL
	summary.add_child(gap)
	rule(summary)
	var foot=bar(summary)
	label(foot,"朱色为尚未保存的改动",BROWN)
	var prev=action(foot,"上页",render_review.bind(delta_page-1),70)
	prev.disabled=delta_page==0
	label(foot,"%d / %d"%[delta_page+1,pages],BROWN,105,1)
	var nxt=action(foot,"下页",render_review.bind(delta_page+1),70)
	nxt.disabled=delta_page==pages-1
	var back_link=action(foot,"返回",close_review,70)
	if page>0 or review_button.is_visible_in_tree() and not review_button.has_focus():
		(nxt if not nxt.disabled else prev if not prev.disabled else back_link).grab_focus()

func jump_to_field(row):
	close_review()
	activate(row[1])
	var key=row[0]
	var target=keys.get(row[2][0])
	if target==null:return
	show_entry(row[2])
	list.get_parent().ensure_control_visible.call_deferred(target)
	if active_edits.has(key):
		var ctrl=active_edits[key][1]
		ctrl.grab_focus()
		scroll_to_result.call_deferred(ctrl)
		if ctrl is LineEdit:ctrl.select_all()

func preset_switch(obj,field):
	return (obj[0]=="registration" and field[0]=="start") or (obj[0]=="trade" and field[0]=="permit")

func switch_terms(obj):
	return ["手动登记","开局即登记"] if obj[0]=="registration" else ["照常缴税","进货免税"]

func option_row(row,id,field,tag,obj):
	var base=int(field[2])
	var terms=switch_terms(obj)
	var orig=label(row,terms[base],BROWN,90,1)
	orig.tooltip_text=orig.text
	var opt=OptionButton.new()
	opt.custom_minimum_size=Vector2(199,30)
	opt.alignment=HORIZONTAL_ALIGNMENT_CENTER
	opt.name="Choice_"+field[0]
	opt.tooltip_text=tag.tooltip_text
	Paper.choice(opt,true)
	Ink.apply(opt)
	for t in terms:opt.add_item(t)
	opt.item_selected.connect(func(index):change(id,index))
	row.add_child(opt)
	label(row,"",BROWN,60)
	var reset=action(row,"复原",change.bind(id,base),64,30)
	active_edits[id]=[tag,opt,reset]
