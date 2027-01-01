extends Control
const Terrain=preload("res://lisbon_terrain.gd")
const Chart=preload("res://cartography.gd")
const Nations=preload("res://court.gd")
const Notes=preload("res://pilot_notes.gd")
const AtlasPlate=preload("res://hd/cartouche.gd")
var plate
const TABS=["航路","政局","商会","贸易","舰队","探索"]
const INK=Color("#362217")
const SUN=Color("#ffe08b")
const FLAGS=["d43235","e19b24","73a677","f1e8ba","8e4ca0","537ce0","43454a","ec6236","df98bc"]
var host
var points:Array=[]
var index:=0
var layer:=0
var center:Vector2
var scale_level:=1
var texture:ImageTexture
var detail:Label
var pin:Button
var scale_button:Button
var tabs:Array[Button]=[]
var actual:Vector2

static func open(h,selected:=-1,when_closed:=Callable())->Control:
	var body:VBoxContainer=h._open_ledger("世界海图　　已绘 %d / %d　　待报告 %d"%[h.game.chart.surveyed,Chart.WORLD_CELLS,h.game.chart.pending],"VoyageChartWindow",Vector2(838,0))
	var map=load("res://world_atlas.gd").new()
	map.mount(h,body,selected,when_closed)
	return map

func mount(h,body:VBoxContainer,selected:int,when_closed:=Callable())->void:
	host=h
	name="ChartAtlas"
	var g=h.game
	if g.captain_id in g.East.IDS: scale_level=3
	var port:Dictionary=g.discoveries.PORTS.data[g.current_port_id()]
	actual=h.sea.ship_position() if is_instance_valid(h.sea) and g.is_at_sea() else Notes.position(port)
	var line:=HBoxContainer.new()
	body.add_child(line)
	for i in TABS.size():
		var b:Button=h._menu_button(line,TABS[i],switch.bind(i,-1),30)
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		tabs.append(b)
	body.add_child(self)
	custom_minimum_size=Vector2(0,clampf(h.get_viewport_rect().size.y-253,140,350))
	size_flags_horizontal=SIZE_EXPAND_FILL
	mouse_filter=MOUSE_FILTER_STOP
	detail=h._ledger_text(body,"",15)
	detail.custom_minimum_size.y=48
	var bar:=HBoxContainer.new()
	body.add_child(bar)
	h._popup_back=when_closed if when_closed.is_valid() else h._close_port_popup
	for item in [["◀ 前一处",move.bind(-1)],["后一处 ▶",move.bind(1)],["放大 / 全图",zoom],["标记目的港",mark],["收图",h._popup_back]]:
		var btn:Button=h._menu_button(bar,item[0],item[1],34)
		btn.size_flags_horizontal=SIZE_EXPAND_FILL
		if item[0]=="标记目的港":pin=btn
		if item[0]=="放大 / 全图":
			scale_button=btn
			btn.tooltip_text="滚轮选点，双击地图缩放。"
	paint(g.chart,g.canal_mask())
	if selected>=0:switch(0,selected)
	else:home()
	bar.get_child(1).grab_focus()

func paint(chart,mask:int)->void:
	var terrain=Terrain.new()
	terrain.sync_canals(mask)
	var img:=Image.create_empty(360,180,false,Image.FORMAT_RGB8)
	for y in 180:
		for x in 360:
			var c:=Color("#aa8855") if ((x*19+y*7)%13)>2 else Color("#a27e4e")
			if chart.known(x>>2,y>>2):
				c=Color("#47757a") if terrain.raw_water(Vector2i(x*6+3,y*6+3)) else Color("#ebcc8f")
			img.set_pixel(x,y,c)
	for line in terrain.canal_lines():
		for j in range(1,line.size()):
			var a:Vector2=line[j-1]
			var b:Vector2=line[j]
			var steps:=maxi(1,ceili(a.distance_to(b)/3))
			for i in steps+1:
				var pix:=Vector2i(a.lerp(b,float(i)/steps)/6)
				if chart.known(pix.x>>2,pix.y>>2):img.set_pixelv(pix,Color("#47757a"))
	texture=ImageTexture.create_from_image(img)
	texture_filter=TEXTURE_FILTER_NEAREST
	if is_instance_valid(plate):plate.queue_free()
	plate=AtlasPlate.new()
	plate.prepare(self,terrain)

func home()->void:
	var notes=host.game.notes
	if notes.destination_site>=0:switch(5,notes.destination_site)
	else:switch(0,notes.target if notes.target>=0 else -2)

func current_mark()->int:
	return host.game.notes.destination_site if layer==5 else host.game.notes.target

func switch(which:int,selected:int)->void:
	var g=host.game
	var board=g.merchant_board
	if selected==-1 and (which==5)==(layer==5) and not points.is_empty():selected=points[index].id
	layer=which
	for i in tabs.size():
		tabs[i].text=("◆ " if i==layer else "")+TABS[i]
	points.clear()
	var notes=g.notes
	var known:Dictionary=board.intelligence(g) if which==2 else {}
	if which==4:
		var positions:={}
		for pose in g.trade_convoys.movements():positions[pose.ship_id]=pose.position
		for f in g.trade_convoys.snapshot():
			var base:Dictionary=g.discoveries.PORTS.data[f.port]
			var info:=preload("res://trade_convoy_view.gd").sailing_status(g,f)
			var title:String=board.label(f.charter) if f.has("charter") else f.ship.name
			add(-1,positions.get(str(f.ship.id),Notes.position(base)),title,info,Color.AQUAMARINE)


	elif which==5:
		for site in g.discoveries.village_records():
			var id:=int(site.id)
			if g.discoveries.site_locked(site) or not (g.discoveries.has_sighted(id) or g.discoveries.finding_known(id)):continue
			var found:bool=g.discoveries.finding_known(id)
			add(id,Vector2(site.x,site.y),site.name,(str(site.finding)+(" · 已报告" if g.discoveries.report_known(id) else " · 待报告")) if found else "已望见，尚未发现",Color.LIGHT_GREEN if g.discoveries.report_known(id) else SUN)
	else:
		for site in g.discoveries.PORTS.data:
			if not Notes.known(g,site):continue
			var id:=int(site.id)
			var region:int=board.region(id)
			if which in [2,3] and region<0:continue
			if which==2 and not known.zones.has(region):continue
			var info:String=host._port_region(site)
			var color:=Color("#f9f0bb") if not site.supply else Color("#a8cbdd")
			if which==0 and notes.visits.has(str(id)):color=Color.AQUAMARINE
			if which==1:
				var owner:int=-1 if site.supply else g.realm_port_nation(id)
				info+="　"+(str(Nations.COUNTRY_NAMES[owner]) if owner>=0 and owner<Nations.COUNTRY_NAMES.size() else "中立")
				if owner>=0 and owner<FLAGS.size():color=Color(FLAGS[owner])
				for war in board.state.world.get("wars",{}).values():
					if war.zone==region:
						info+="　战区 · %s与%s交战"%[Nations.COUNTRY_NAMES[war.a],Nations.COUNTRY_NAMES[war.c]]
						color=Color.ORANGE_RED
				if not site.supply and g.realm_port_blocked(id):info+="　封锁"
			if which==2:
				var r:Dictionary=board.ranking(region)
				var top:String=r.first
				var total:=maxi(1,int(r.total))
				info+="　"+("尚无销售" if board.market_sum(r.scores)==0 else "并列" if top.is_empty() else "%s领跑 %d%%"%[board.label(top) if known.firms.has(top) else "未识商会",int(r.scores[top])*100/total])
				info+="　我方 %d%%"%(int(r.scores.self)*100/total)
				color=Color.AQUAMARINE if top=="self" else (Color.CORAL if not top.is_empty() else Color("#f9f0bb"))
			if which==3:
				color=Color("#a8cbdd")
				var q:Array=notes.prices.get(str(id),[])
				if q.is_empty():info+="　尚无特产报价"
				else:
					info+="　%s 每箱 %d 金（%d 日前）"%[g.MARKET_DATA.data.names[int(q[0])],q[1],maxi(0,int(g._bank_elapsed_days)-int(q[2]))]
					color=SUN
				for item in g.market_rates.RULES.data.ports[id].offers:
					var news:String=g.market_rates.bulletin_text(id,int(item))
					if not news.is_empty():
						info+="　"+news
						break
			add(id,Notes.position(site),g._snapshot_port_name(id),info,color)
	index=0
	var best:=INF
	for i in points.size():
		if selected>=0 and points[i].id==selected:
			index=i
			break
		var dist:=offset(points[i].pos,actual).length()
		if dist<best:
			best=dist
			index=i
	refresh()

func add(id:int,pos:Vector2,title:String,info:String,color:Color)->void:
	points.append({"id":id,"pos":pos,"title":title,"info":info,"color":color})

func offset(p:Vector2,q:Vector2)->Vector2:
	return Vector2(wrapf(p.x-q.x,-1080,1080),p.y-q.y)

func move(by:int)->void:
	if points.is_empty():return
	index=posmod(index+by,points.size())
	refresh()

func mark()->void:
	if points.is_empty() or points[index].id<0:return
	var g=host.game
	var p:int=points[index].id
	var remove:=current_mark()==p
	g.notes.target=-1 if layer==5 or remove else p
	g.notes.destination_site=p if layer==5 and not remove else -1
	host._autosave()
	refresh()

func zoom()->void:
	scale_level=3 if scale_level==1 else 1
	refresh()

func refresh()->void:
	var focused:Vector2=actual if points.is_empty() else points[index].pos
	center=Vector2(1080,540) if scale_level==1 else Vector2(focused.x,clampf(focused.y,180,900))
	scale_button.text="放大三倍" if scale_level==1 else "返回全图"
	pin.visible=layer!=4
	pin.disabled=points.is_empty() or points[index].id<0
	pin.text="撤销标记" if not pin.disabled and current_mark()==points[index].id else ("标记村落" if layer==5 else "标记目的港")
	if points.is_empty():
		detail.text="尚无分舰队。" if layer==4 else ("尚未望见村落。" if layer==5 else "尚无该海域的记录。")
	else:
		var row:Dictionary=points[index]
		var v:=offset(row.pos,actual)
		var direction:String="本地" if v.length()<1 else ["东","东南","南","西南","西","西北","北","东北"][posmod(roundi(v.angle()*4/PI),8)]
		var bearing:=direction if v.length()<1 else "%s · 直距 %d 格"%[direction,roundi(v.length())]
		detail.text="%d / %d　%s　%s　%s"%[index+1,points.size(),row.title,bearing,row.info]
	queue_redraw()

func frame()->Rect2:
	var w:=minf(size.x-(184 if size.x>=620 else 6),(size.y-6)*2)
	return Rect2((size-Vector2(w,w/2))/2,Vector2(w,w/2))

func project(p:Vector2)->Vector2:
	var box:=frame()
	var pixel:=(box.get_center()+offset(p,center)*(box.size.x*scale_level/2160.0))
	# Do not round the last valid column outside the right/bottom edge.
	if box.has_point(pixel):return pixel.round().clamp(box.position,box.end-Vector2.ONE)
	return pixel

func _gui_input(event:InputEvent)->void:
	if not event is InputEventMouseButton or not event.pressed:return
	if not frame().grow(4).has_point(event.position):return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		move(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
		accept_event()
	if event.button_index!=MOUSE_BUTTON_LEFT:return
	var best:=13.0
	var chosen:=-1
	for i in points.size():
		var p:=project(points[i].pos)
		var d:=p.distance_to(event.position)
		if frame().has_point(p) and d<best:
			best=d
			chosen=i
	if chosen>=0:
		index=chosen
		if event.double_click:zoom()
		else:refresh()
		accept_event()

func legend(box:Rect2)->void:
	if box.position.x<88 or box.size.y<175:return
	var entries:Array=[]
	match layer:
		0:entries=[["港口",Color("#f9f0bb")],["补给港",Color("#a8cbdd")],["亲访",Color.AQUAMARINE],["航迹",SUN]]
		1:
			for i in FLAGS.size():entries.append([Nations.COUNTRY_NAMES[i],Color(FLAGS[i])])
			entries.append(["战区",Color.ORANGE_RED])
		2:entries=[["我方居首",Color.AQUAMARINE],["他会居首",Color.CORAL],["并列",Color("#f9f0bb")]]
		3:entries=[["有报价",SUN],["未记价",Color("#a8cbdd")]]
		4:entries=[["分舰队",Color.AQUAMARINE]]
		5:entries=[["已报告",Color.LIGHT_GREEN],["未报告",SUN]]
	var font:=get_theme_default_font()
	var step:=minf(23,(box.size.y-10)/entries.size())
	var pos:=Vector2(box.end.x+14,box.get_center().y-(entries.size()-1)*step*0.5)
	for entry in entries:
		draw_rect(Rect2(pos-Vector2(5,5),Vector2(10,10)),INK)
		draw_rect(Rect2(pos-Vector2(4,4),Vector2(8,8)),entry[1])
		draw_string(font,pos+Vector2(11,5),entry[0],HORIZONTAL_ALIGNMENT_LEFT,-1,14,INK)
		pos.y+=step
	pos=Vector2(box.position.x-79,box.get_center().y-52)
	for row in [["本船",Color("#ae2020")],["选中",Color.WHITE],["目的地",SUN]]:
		draw_circle(pos,8,INK)
		if row[0]=="本船":
			draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-7),pos+Vector2(5,5),pos+Vector2(0,3),pos+Vector2(-5,5)]),row[1])
		else:draw_arc(pos,5,0,TAU,16,row[1],2)
		draw_string(font,pos+Vector2(13,5),row[0],HORIZONTAL_ALIGNMENT_LEFT,-1,14,INK)
		pos.y+=23


func _draw()->void:
	if texture==null:return
	var box:=frame()
	legend(box)
	if is_instance_valid(plate):plate.redraw()
	if not is_instance_valid(plate) or not plate.visible:_md_backing(box)
	draw_rect(box.grow(2),INK,false,2)
	for i in range(1,8):
		var x:=box.position.x+i*box.size.x/8
		draw_line(Vector2(x,box.position.y),Vector2(x,box.end.y),Color(INK,0.14))
	for i in range(1,4):
		var y:=box.position.y+i*box.size.y/4
		draw_line(Vector2(box.position.x,y),Vector2(box.end.x,y),Color(INK,0.14))
	if layer==0:
		var prev:=Vector2(-2000,-2000)
		for cell in host.game.notes.trail:
			var p:=project(Vector2(cell%360,cell/360)*6+Vector2(3,3))
			if box.has_point(prev) and box.has_point(p) and p.distance_to(prev)<box.size.x/12:draw_line(prev,p,SUN,1.5)
			prev=p
	for row in points:
		var v:=project(row.pos)
		if not box.has_point(v):continue
		draw_rect(Rect2(v-Vector2(2,2),Vector2(5,5)),INK)
		draw_rect(Rect2(v-Vector2.ONE,Vector2(3,3)),row.color)
		if row.id>=0 and current_mark()==row.id:draw_arc(v,9,0,TAU,16,SUN,2)
	if not points.is_empty():
		var cursor:=project(points[index].pos)
		if box.has_point(cursor):draw_arc(cursor,6,0,TAU,16,Color.WHITE,2)
	var here:=project(actual)
	if box.has_point(here):
		draw_colored_polygon(PackedVector2Array([here+Vector2(0,-7),here+Vector2(5,5),here+Vector2(0,3),here+Vector2(-5,5)]),Color("#ae2020"))
		draw_polyline(PackedVector2Array([here+Vector2(-5,5),here+Vector2(0,-7),here+Vector2(5,5)]),SUN,1.5)

func _md_backing(box: Rect2):
	var span:=box.size/scale_level
	var origin:=(center/6.0-span*360.0/box.size.x/2.0)
	var src:=Rect2(origin,Vector2(360,180)/scale_level)
	var left:=fposmod(src.position.x,360.0)
	var first:=minf(360-left,src.size.x)
	var part:=Rect2(box.position,Vector2(box.size.x*first/src.size.x,box.size.y))
	draw_texture_rect_region(texture,part,Rect2(left,origin.y,first,src.size.y))
	if first<src.size.x:
		draw_texture_rect_region(texture,Rect2(part.end.x,box.position.y,box.size.x-part.size.x,box.size.y),Rect2(0,origin.y,src.size.x-first,src.size.y))
