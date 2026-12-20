extends RefCounted
const Notes=preload("res://pilot_notes.gd")
const Faces=preload("res://character_portraits.gd")
const Yard=preload("res://shipyard.gd")
const Art=preload("res://ship_art.gd")
const PAGES=["生涯","港口志","舰船谱","航海士","发现物"]
const RED=Color("#8b3122")

static func open(h,section:=0)->void:
	var g=h.game
	var log=g.notes
	var body:VBoxContainer=h._open_ledger("航海图志　·　"+h._captain_display_name(),"VoyageFolio",Vector2(704,0))
	var bar:=HBoxContainer.new()
	bar.name="ReadingTabs"
	bar.set_meta("page",section)
	body.add_child(bar)
	for i in PAGES.size():
		var tab:Button=h._menu_button(bar,PAGES[i],open.bind(h,i),32,i==section)
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab.name="FolioPage%d"%i
	var rows:VBoxContainer=h._journal_rows(body,270)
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
			h._ledger_text(rows,g.calendar_text()+"　"+g._snapshot_port_name() if not g.is_at_sea() else g.calendar_text()+"　航行中",18,RED)
			h._ledger_text(rows,"亲访港口 %d　记载船型 %d　相识航海士 %d"%[log.visits.size(),hulls.size(),all.size()])
			h._ledger_text(rows,"已绘海域 %d / %d　发现物 %d 件　报告 %d 件"%[g.chart.surveyed,g.chart.WORLD_CELLS,ledger.findings.size(),ledger.reports.size()])
			h._ledger_text(rows,"环球航行 %d 次　海战结算 %d 次　击沉 %d 艘"%[log.circuits,log.battle_count,log.sunk])
			h._ledger_text(rows,"最大单笔售货实收　%d 金币"%log.high_sale)
			h._ledger_text(rows,"航迹保留最近 768 个航点。环球次数按连续航行横跨经度累计。旧航程从有记录之日算起。",14)
			h._menu_button(rows,"展看航迹",h._open_voyage_chart,32)
		1:
			for site in g.discoveries.PORTS.data:
				if not Notes.known(g,site):continue
				var id:=int(site.id)
				var key:=str(id)
				var title:String=g._snapshot_port_name(id)+"　·　"+h._port_region(site)
				if site.supply:title+="　补给港"
				var btn:Button=h._menu_button(rows,title,h._open_voyage_chart.bind(id),32)
				btn.tooltip_text="在海图上定位"
				var text:="已知位置"
				if log.visits.has(key):
					text="亲访　"+log.day_text(g,int(log.visits[key]))
					if not site.supply:
						var state:Dictionary=g.economy.port_state(id)
						text+="　商业 %d　工业 %d"%[state.get("commerce",0),state.get("industry",0)]
				if log.prices.has(key):
					var q:Array=log.prices[key]
					text+="　上次见价 %s %d 金"%[g.MARKET_DATA.data.names[int(q[0])],q[1]]
				if log.yards.has(key):
					var list:=PackedStringArray()
					for model in log.yards[key]:
						var spec:=Yard.campaign_model(model)
						if not spec.is_empty():list.append(spec.name)
					if not list.is_empty():text+="\n船厂曾售　"+"、".join(list)
				h._ledger_text(rows,text,15)
		2:
			for key in hulls:
				var s:=Yard.native_shipyard_model(key)
				if s.is_empty():continue
				var model:String=s.get("id",key)
				var plate:=Art.plate(model)
				var line:=HBoxContainer.new()
				rows.add_child(line)
				if plate:line.add_child(h._menu_texture(plate,Vector2(88,62)))
				var status:="持有或已订" if holds.has(key) else ("曾持有" if owned.has(key) else "船厂所见")
				var text:String="%s　·　%s　%s\n舱容 %d　炮位 %d　水手 %d　最少 %d 人"%[s.name,status,str(s.get("role","")),s.hold,s.guns,s.crew,s.minimum_crew]
				h._ledger_text(line,text,16)
		3:
			for key in all:
				var rec:Array=all[key]
				var person:Dictionary=mates.get(key,{"id":key,"name":rec[0]})
				if str(key).begins_with("md_crew_"):person=person.merged({"md_record":str(key).get_slice("_",2).to_int()})
				var line:=HBoxContainer.new()
				rows.add_child(line)
				var portrait:=Faces.for_officer(person)
				if portrait:line.add_child(h._menu_texture(portrait,Vector2(40,48)))
				var text:String=str(rec[0])
				if mates.has(key):
					text+="　·　"+("分舰队" if g.trade_convoys.owns_officer(key) else "在册")
					var stats:Dictionary=person.get("stats",{})
					if not stats.is_empty():text+="　航海 %d　战斗 %d"%[stats.get("航海等级",1),stats.get("战斗等级",1)]
				if int(rec[1])>=0:text+="\n上次相见　%s　%s"%[g._snapshot_port_name(int(rec[1])),log.day_text(g,int(rec[2]))]
				h._ledger_text(line,text,16)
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
	bar.get_child(section).grab_focus()
