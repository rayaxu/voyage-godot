extends RefCounted
const Notes=preload("res://pilot_notes.gd")
const Faces=preload("res://character_portraits.gd")
const Yard=preload("res://shipyard.gd")
const Art=preload("res://ship_art.gd")
const PAGES=["生涯","港口志","舰船谱","航海士","发现物"]
const RED=Color("#8b3122")

static func open(h,section:=0,selected:=-1)->void:
	var g=h.game
	var log=g.notes
	var body:VBoxContainer=h._open_ledger("航海图志","VoyageFolio",Vector2(704,0))
	var bar:=HBoxContainer.new()
	bar.name="ReadingTabs"
	bar.set_meta("page",section)
	body.add_child(bar)
	for i in PAGES.size():
		var tab:Button=h._menu_button(bar,PAGES[i],open.bind(h,i),32,i==section)
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab.name="FolioPage%d"%i
	var port:String="航行中" if g.is_at_sea() else g._snapshot_port_name()
	var rows:VBoxContainer=h._book_rows(body,280 if section==1 else 284,"%s　%s　%s"%[h._captain_display_name(),port,g.calendar_text()],52)
	var resume:Button
	var holds:=Notes.held_catalog(g)
	var owned:Dictionary={}
	for key in log.ships:owned[Notes.hull_id(g,key)]=true
	var hulls:Dictionary=owned.duplicate()
	hulls.merge(holds)
	for plans in log.yards.values():
		for model in plans:hulls.get_or_add(Notes.hull_id(g,model),-1)
	var ledger:Dictionary=g.discoveries.export_state()
	var mates:Dictionary={}
	for mate in g._base_officers():mates[mate.id]=mate
	var all:Dictionary=log.encounters.duplicate(true)
	for key in mates:all.get_or_add(key,[mates[key].name,-1,0])
	match section:
		0:
			_career(h,rows,hulls.size(),all.size(),ledger)
		1:
			resume=_ports(h,body,rows,selected)


		2:
			for key in hulls:
				var s:=Yard.native_shipyard_model(key)
				if s.is_empty():continue
				var model:String=s.get("id",key)
				var plate:=Art.plate(model)
				var line:=HBoxContainer.new()
				rows.add_child(line)
				if plate:
					var picture:TextureRect=h._menu_texture(plate,Vector2(88,62))
					line.add_child(picture)
					Art.bind_plate(picture,model)
				var status:="持有或已订" if holds.has(key) else ("曾持有" if owned.has(key) else "船厂所见")
				var text:String="%s　·　%s　%s\n舱容 %d　炮位 %d　水手 %d　最少 %d 人"%[s.name,status,str(s.get("role","")),s.hold,s.guns,s.crew,s.minimum_crew]
				h._ledger_text(line,text,16)
		3:
			_officers(h,body,rows,all,mates)


		4:
			for id in ledger.findings:
				var site:Dictionary=g.discoveries.village_data(int(id))
				var line:=HBoxContainer.new()
				rows.add_child(line)
				var art:Texture2D=h._finding_picture(int(id))
				if art:line.add_child(h._menu_texture(art,Vector2(60,60)))
				var text:String="%s　·　%s"%[site.finding,"已报告" if id in ledger.reports else "待报告"]
				if log.findings.has(str(int(id))):text+="　"+log.day_text(g,int(log.findings[str(int(id))]))
				text+="\n"+str(g.SeaObservation.bearing(Vector2(site.x,site.y),1))
				h._ledger_text(line,text,16)
	if rows.get_child_count()==0:h._ledger_text(rows,["","尚无港口记录。","造访船厂后，会在此记下所见船型。","在酒馆招募时会记下相识的航海士。","寻获发现物后，船员会将见闻绘在此处。"][section])
	h._ledger_back(body,h._open_voyage_book)
	if is_instance_valid(resume):
		resume.grab_focus()
		rows.get_parent().call_deferred("ensure_control_visible",resume)
	else:bar.get_child(section).grab_focus()


# Keep port rows the same height, including ports with long local names or
# several recorded shipyard designs. Keep those details on hover and focus.
const PORT_COLUMNS:=[1.33,1.26,1.32,0.67,0.67,1.46]

static func _ports(h,body:VBoxContainer,rows:VBoxContainer,chosen:int)->Button:
	var g=h.game
	var log=g.notes
	var head:=MarginContainer.new()
	head.add_theme_constant_override("margin_left",16)
	head.add_theme_constant_override("margin_right",rows.get_parent().get_v_scroll_bar().get_combined_minimum_size().x)
	body.add_child(head)
	body.move_child(head,rows.get_parent().get_index())
	var columns:HBoxContainer=h._book_columns(head,["港口","地区","上次到访","商业","工业","特产报价"],PORT_COLUMNS,true,"",[3,4,5])
	h._company_columns(columns,{0:"选中港名，可在海图上定位。",2:"横线表示尚未到访。",5:"上次在交易所记下的每箱进价。"})
	rows.name="FolioPorts"
	var chosen_row:Button
	var sites:=[]
	for site in g.discoveries.PORTS.data:
		if Notes.known(g,site):sites.append(site)
	var here:int=-1 if g.is_at_sea() else g.current_port_id()
	sites.sort_custom(func(a,b):
		if a.id==b.id:return false
		if a.id==here:return true
		if b.id==here:return false
		var left:int=log.visits.get(str(int(a.id)),-1)
		var right:int=log.visits.get(str(int(b.id)),-1)
		return left>right if left!=right else a.id<b.id)
	var memo:Label=h._ledger_text(body,"",15,h.BOOK_SEPIA)
	memo.name="FolioPortNote"
	memo.custom_minimum_size.y=19
	memo.autowrap_mode=TextServer.AUTOWRAP_OFF
	memo.max_lines_visible=1
	memo.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	memo.visible=false
	for site in sites:
		var id:=int(site.id)
		var key:=str(id)
		var port:String=g._snapshot_port_name(id)
		var region:String=h._port_region(site)
		var last:="—"
		var commerce:="—"
		var industry:="—"
		var price:="—"
		var more:=PackedStringArray()
		if site.supply:region="补给港"
		if log.visits.has(key):
			last=log.day_text(g,int(log.visits[key]))
			if not site.supply:
				var economy:Dictionary=g.economy.port_state(id)
				commerce=str(economy.get("commerce",0))
				industry=str(economy.get("industry",0))
		if log.prices.has(key):
			var quote:Array=log.prices[key]
			price="%s %d 金"%[g.MARKET_DATA.data.names[int(quote[0])],quote[1]]
			more.append("访价　"+log.day_text(g,int(quote[2])))
		if log.yards.has(key):
			var hulls:=PackedStringArray()
			for design in log.yards[key]:
				var data:=Yard.campaign_model(design)
				if not data.is_empty():hulls.append(data.name)
			if not hulls.is_empty():more.append("船厂　"+"、".join(hulls))
		var info:="　".join(more)
		if not info.is_empty():memo.visible=true
		var fields:=[port,region,last,commerce,industry,price]
		var row:Button=h._menu_button(rows,"",_on_chart.bind(h,1,id),34)
		row.name="FolioPort_"+key
		row.accessibility_name="　".join(fields)
		row.tooltip_text=row.accessibility_name+("\n"+info if not info.is_empty() else "")+"\n在海图上定位"
		var line:HBoxContainer=h._book_columns(row,fields,PORT_COLUMNS,false,"",[3,4,5])
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left=16
		line.mouse_filter=Control.MOUSE_FILTER_IGNORE
		for control in line.find_children("*","Control",true,false):
			control.mouse_filter=Control.MOUSE_FILTER_IGNORE
			if control is Label:
				control.autowrap_mode=TextServer.AUTOWRAP_OFF
				control.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		if id==here:line.get_child(0).get_child(-1).add_theme_color_override("font_color",RED)
		if h.md_ui.enabled:h.LedgerCues.table(row,line)
		row.focus_entered.connect(_port_note.bind(memo,info))
		row.focus_exited.connect(_port_note.bind(memo,""))
		if chosen==id:chosen_row=row
	head.visible=not sites.is_empty()
	return chosen_row

static func _port_note(label:Label,text:String)->void:
	if not is_instance_valid(label):return
	label.tooltip_text=text
	label.text=text
	label.mouse_filter=Control.MOUSE_FILTER_PASS if not text.is_empty() else Control.MOUSE_FILTER_IGNORE

static func _on_chart(h,page:int,id:int)->void:
	h._open_voyage_chart(id,open.bind(h,page,id))

static func _career(h,rows:VBoxContainer,hulls:int,people:int,finds:Dictionary)->void:
	var g=h.game
	var log=g.notes
	var covered:float=100.0*g.chart.surveyed/g.chart.WORLD_CELLS
	var summary:Label=h._book_line(rows,"航海","到访 %d 港　海图 %.1f%%　环球 %d 次"%[log.visits.size(),covered,log.circuits])
	h._book_tip(summary,"已绘海域 %d / %d。环球次数按连续航程累计。"%[g.chart.surveyed,g.chart.WORLD_CELLS])
	h._book_line(rows,"见闻","船型 %d 种　相识航海士 %d 人"%[hulls,people])
	if not finds.findings.is_empty():h._book_line(rows,"发现物","发现 %d 件　已报告 %d 件"%[finds.findings.size(),finds.reports.size()])
	if log.battle_count or log.sunk:h._book_line(rows,"海战","交战 %d 次　击沉 %d 艘"%[log.battle_count,log.sunk])
	if log.high_sale>0:h._book_line(rows,"贸易","最高单笔售货 %d 金"%log.high_sale)
	var show:Button=h._menu_button(rows,"展看航迹",_on_chart.bind(h,0,-1),32)
	show.name="FolioChart"
	show.tooltip_text="记录最近的航点。早期存档从开始记录时算起。"

static func _officers(h,body:VBoxContainer,rows:VBoxContainer,people:Dictionary,crew:Dictionary)->void:
	if people.is_empty():return
	var game=h.game
	var widths:=[1.9,1.0,0.54,0.54,2.05]
	var head:=MarginContainer.new()
	head.add_theme_constant_override("margin_left",50)
	head.add_theme_constant_override("margin_right",rows.get_parent().get_v_scroll_bar().get_combined_minimum_size().x)
	body.add_child(head)
	body.move_child(head,rows.get_parent().get_index())
	h._book_columns(head,["航海士","所在","航海","战斗","上次相见"],widths,true,"",[2,3,4])
	for key in people:
		var rec:Array=people[key]
		var person:Dictionary=crew.get(key,{"id":key,"name":rec[0]})
		if str(key).begins_with("md_crew_"):
			person=person.merged({"md_record":str(key).get_slice("_",2).to_int()})
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		rows.add_child(row)
		var portrait:=Faces.for_officer(person)
		var image:Control=h._menu_texture(portrait,Vector2(40,48)) if portrait else Control.new()
		image.custom_minimum_size=Vector2(40,48)
		row.add_child(image)
		var aboard:=crew.has(key)
		var assigned:bool=aboard and game.trade_convoys.owns_officer(key)
		var role:="分舰队" if assigned else ("在册" if aboard else "未在册")
		var seen:="—"
		if int(rec[1])>=0:seen=game._snapshot_port_name(int(rec[1]))+"　"+game.notes.day_text(game,int(rec[2]))
		var stats:Dictionary=person.get("stats",{}) if aboard else {}
		var values:=[str(rec[0]),role,int(stats["航海等级"]) if stats.has("航海等级") else "—",int(stats["战斗等级"]) if stats.has("战斗等级") else "—",seen]
		var cells:HBoxContainer=h._book_columns(row,values,widths,false,"",[2,3,4])
		cells.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if assigned:cells.get_child(1).get_child(-1).add_theme_color_override("font_color",RED)
		for cell in cells.get_children():
			var text:Label=cell.get_child(-1)
			text.autowrap_mode=TextServer.AUTOWRAP_OFF
			text.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			h._book_tip(text,text.text)
