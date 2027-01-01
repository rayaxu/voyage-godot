extends RefCounted
## The sailing view follows the eight chart bearings. The combat row has
## dedicated projections for the staggered grid and two broadside studies.
const Art=preload("res://hd/bank.gd")
const SailRig=preload("res://hd/sail_rig.gd")
const Vignettes=preload("res://hd/fleet_plates.json")
const Catalog=preload("res://hd/miniatures.json")
const Masts=preload("res://hd/pennants.json")
const CLASS=preload("res://sailing_weather.gd").LEGACY_CLASSES
const Shaping=preload("res://data/native_shipyard.json")
const SEA_FRAME=256
const FACES=[0.,63.435,116.565,180.,243.435,296.565,90.,270.]
const ARMADA=["md_ship_10","carrack","nao","md_ship_14"]
const NATIONS={"葡萄牙":"nao","西班牙":"md_ship_10","奥斯曼":"md_ship_21","英格兰":"md_ship_14","意大利":"flanders_galley","荷兰":"fluyt","大明":"fuchuan","日本":"md_ship_23"}
static var _names:={}
static var _rectangles:Array=[]
static var _captains:={}
static func resolve(code:String)->String:
	if Catalog.data.has(code):return code
	if code=="cutter":return "md_ship_12"
	if CLASS.has(code):return str(Shaping.data.models[int(CLASS[code])].id)
	if _names.is_empty():
		for key:String in Catalog.data:_names[Catalog.data[key].name]=key
	return _names.get(code,"")
static func fallback(v:Dictionary,usual:="nao")->String:
	var model=resolve(str(v.get("type",v.get("model",v.get("name","")))))
	if model!="":return model
	var size=int(v.get("crew_max",v.get("crew",0)))
	if size>0:
		if size>=300:return "md_ship_21" if v.get("rowing",false) else "md_ship_15"
		if size>=180:return "md_ship_10"
		if size<40:return "caravela_latina"
		return "carrack"
	var other=NATIONS.get(v.get("affiliation",""),usual)
	return other if Catalog.data.has(other) else "nao"
static func known(fleets,contact:Dictionary)->String:
	var id:String=str(contact.get("id",""))
	if fleets==null or id.is_empty():return fallback(contact)
	if fleets._replacement_flagships.has(id):return fallback({"type":fleets._replacement_flagships[id]})
	var profile:Dictionary=fleets._fleets.get(id,{})
	var lead:Dictionary=profile.get("enemy",{})
	if profile.has("world_slot"):
		# A defeated formation can be relaunched with different ships.
		# Old saves only contain a count and recycle the original escorts.
		# Select from the refit before applying the tactical flagship rule.
		var renewal:Dictionary=fleets._reformed.get(id,{})
		var escorts:Array=profile.get("enemy_escorts",[])
		var count:int=int(renewal.get("ships",escorts.size()+1))
		var models:Array=renewal.get("models",[])
		var choices:Array=[]
		var hulls:Array=[]
		for i in count:
			var ship:Dictionary=lead if i==0 or escorts.is_empty() else escorts[(i-1)%escorts.size()]
			if i<models.size():
				ship=ship.merged(fleets.FleetCatalog.encounter_specs(models[i]),true)
				ship.type=models[i]
			choices.append(ship)
			hulls.append(int(ship.get("hull_max",ship.get("hull",1))))
		if not choices.is_empty():lead=choices[fleets.Battle.Form.flagship(hulls)]
	return fallback(lead,fallback(contact))
static func merchant(v:Dictionary,game)->String:
	var explicit=resolve(str(v.get("type","")))
	if explicit!="":return explicit
	var id:String=str(v.get("id","")).trim_prefix("merchant/")
	if game!=null and game.merchant_board!=null:
		var board=game.merchant_board
		if id.begins_with("living/"):
			var living=resolve(board.World.Living.chart_model(board,id))
			if not living.is_empty():return living
		var record:Dictionary=board.state.fleets.get(id,{})
		if record.has("zone") and record.has("departure") and record.has("id"):
			var merchant_lead=resolve(board.Raids.chart_model(board,record))
			if not merchant_lead.is_empty():return merchant_lead
		var keys=record.get("ships",[])
		if keys is Array and not keys.is_empty():
			var k=keys.front()
			var wanted=resolve(str(k)) if k is String else (resolve(str(k.get("type",k.get("model","")))) if k is Dictionary else "")
			if wanted!="":return wanted
	var type_by_flag={"pt":"nao","es":"carrack","ot":"md_ship_11","en":"hansa_cog","it":"md_ship_03","nl":"fluyt","ming":"guangchuan","jp":"red_seal"}
	return type_by_flag.get(id.get_slice("_",0),"md_ship_06")
static func heading(dir:Vector2)->int:
	if dir==Vector2.ZERO:return 0
	return posmod(roundi(atan2(dir.x,-dir.y)/(.25*PI)),8)
static func frame(model:String,index:int)->Texture2D:
	var key=resolve(model)
	if not key:return null
	if _rectangles.is_empty():
		for i in 16:_rectangles.append([SEA_FRAME*(i%8),SEA_FRAME*(i/8),SEA_FRAME,SEA_FRAME])
	return Art.atlas("sloop_"+key,index,_rectangles)
# Each rowing strip is rendered from the rigid hull and 12 articulated oar
# poses at the original course camera. Pivot values are in strip pixels,
# so switching to the moving model preserves the exact waterline.
const Rowing=preload("res://hd/rowing.json")
static var _motion_cells:Array=[]
static var record_rowing:=false
static var visits:Dictionary={}
static var headings_seen:Dictionary={}
static func stroke(model:String,index:int,seconds:float)->int:
	if seconds<0. or index<0 or index>=14 or not Rowing.data.models.has(model):return -1
	var shift:float=0. if index>=8 else int(Catalog.data[model].hull)*.041
	var period:float=1.23 if index<8 else .798
	return posmod(floori((seconds+shift)*int(Rowing.data.phases)/period),int(Rowing.data.phases))
static func animated(model:String,index:int,phase:int)->Texture2D:
	if phase<0 or phase>=int(Rowing.data.phases) or index<0 or index>=14 or not Rowing.data.models.has(model):return null
	var cell=int(Rowing.data.cell)
	var count=int(Rowing.data.phases)
	if _motion_cells.is_empty():
		for row in int(Rowing.data.directions):
			for u in count:_motion_cells.append([u*cell,row*cell,cell,cell])
	if record_rowing:
		var cache=model+"/"+str(index)
		visits[cache]=int(visits.get(cache,0))|(1<<phase)
	return Art.atlas("sweep_"+model,index*count+phase,_motion_cells)
static func plate(model:String)->Texture2D:
	var key=resolve(model)
	if not key:return null
	var t:Texture2D
	var record:Array=Vignettes.data.models.get(key,[])
	if not record.is_empty():
		t=Art.atlas(record[0],record[1],Vignettes.data.page[record[0]])
		if t:t.set_meta("paint",true)
	if t==null:t=Art.load_sheet("dock_"+key)
	if t:t.set_meta("hd_model",key)
	return preload("res://hd/decal_process.gd").select_plate(key,t)
static func size_class(model:String) ->float:
	var v=float(Catalog.data.get(model,{}).get("size",280))
	return clampf(.908+.086*log(v/225.),.791,1.071)
static func under(c:CanvasItem,p:Vector2,along:Vector2,span:float,alpha:float=1.):
	# Keep the shadow in the waterline plane. A transformed draw_circle
	# uses scale before rotation on some compatibility drivers.
	var contour=PackedVector2Array()
	var across=along.orthogonal()
	for i in 30:
		var theta=TAU*float(i)/30.
		var w=sin(theta)*.166*(1.-.36*cos(theta))
		contour.append(p+span*(along*.449*cos(theta)+across*w+Vector2(.018,.017)))
	c.draw_colored_polygon(contour,Color(.032,.141,.143,.472*alpha))
	var inner=PackedVector2Array()
	for i in range(-5,6):
		inner.append(contour[posmod(i,30)]+along*span*.022)
	c.draw_polyline(inner,Color(.715,.935,.951,.138*alpha),maxf(1.0,span*.021),true)
# Draw under the hull so the contact dark and the bubbles disappear into its
# actual waterline. The bow and the two tapering fans use the same bearing
# as the eight ship sprites. Moored vessels only have the soft inner ring.
static func water_contact(c:CanvasItem, pin:Vector2, d:Vector2, length:float, t:float, own:bool, moving:bool, night:float):
	var cross=d.orthogonal()
	var travel=length*(.79 if absf(d.y)>.999 else .955)
	var fullness=length*(.193 if absf(d.x)<.01 else .165)
	var fade=(1.-night*.63)*(.88 if own else .78)
	var phase=sin(t*2.6)
	var rim=PackedVector2Array()
	for j in 25:
		var a=TAU*float(j)/24.
		var u=cos(a)
		rim.append(d*(travel*.46*u)+cross*(fullness*sin(a)*(1.-u*.34)))
	for k in [1.34,1.20,1.09,.99]:
		var points=PackedVector2Array()
		for j in 24:
			points.append(pin+rim[j]*k+length*Vector2(.017,.031)*k)
		c.draw_colored_polygon(points,Color(.006,.062,.141,.096 if k>1.23 else .215))
	for side in [-1.,1.]:
		var wash=PackedVector2Array()
		var foam=PackedVector2Array()
		var silt=PackedColorArray()
		var ivory=PackedColorArray()
		for j in 24:
			var f=j/23.
			var wave=sin(9.7*f-3.8*t+.5*side)+.41*sin(22.1*f-4.6*t+side)
			var open=.019+f*(.509-.358*f)
			var a=pin+travel*d*(.475-.897*f)
			var b=length*(open+.006*wave+.007*phase)
			var taper=sin(PI*f)
			var spray=sin(96.3*f-6.7*t+1.46*side)*sin(21.3*f-1.86*t)
			var lift=clampf(.514+.245*wave+.431*spray,.04,1.)
			var ring=a+cross*side*b+Vector2.DOWN*.019*length
			wash.append(ring)
			silt.append(Color(.172,.668,.798,(.65+.23*wave)*fade*taper))
			if moving:
				var plume=(.009+.021*f+.087*f*f+.011*wave+.012*spray)*length
				var spindrift=ring+cross*side*plume
				if lift>.54 and f<.64 and f>.045:
					var bead=spindrift+cross*side*(.016+.016*spray)*length
					c.draw_circle(bead,maxf(.37,length*.0095*lift),Color(.721,.896,.877,.61*fade*lift),true,-1.,true)
				foam.append(spindrift)
				ivory.append(Color(.854,.965,.933,fade*lift*(.89+.28*taper)*(1.-smoothstep(.38,.99,f))))
		c.draw_polyline_colors(wash,silt,maxf(1.2,length*.052),true)
		if moving:c.draw_polyline_colors(foam,ivory,maxf(.86,length*.019),true)
# A CanvasItem draw command stores only the texture RID. Keep the ship
# atlases it uses alive even when more types are visible than fit in the
# shared LRU. The previous pass lets the cache reuse an evicted atlas while
# the list of ships is being rebuilt. No references back to the canvas.
class ChartPages:
	var visible := {}
	var prior := {}
	func begin_draw():
		prior.clear()
		var spare = prior
		prior = visible
		visible = spare
	func release():
		prior.clear()
		visible.clear()

static func _keep_chart_page(canvas:CanvasItem, name:String, texture:Texture2D):
	var pages:ChartPages
	if canvas.has_meta(&"_voyage_chart_pages"):
		pages = canvas.get_meta(&"_voyage_chart_pages")
	else:
		pages = ChartPages.new()
		canvas.set_meta(&"_voyage_chart_pages", pages)
		canvas.draw.connect(pages.begin_draw)
		canvas.tree_exited.connect(pages.release)
	pages.visible[name] = texture

static func chart(c:CanvasItem,model:String,at:Vector2,cell:Vector2,helm:Vector2,t:float,hero:bool=false,weather:int=0,underway:bool=false,ambient:Color=Color.WHITE,night:float=0.,pennant:Color=Color.TRANSPARENT,wind:Vector2=Vector2.ZERO,pull:float=1.,old_drawing:bool=false)->void:
	var key=resolve(model)
	if key=="":key="nao"
	var angle=heading(helm)
	var tick=stroke(key,angle,t) if underway else -1
	var rig:Dictionary={} if old_drawing else SailRig.select_page(key,angle,tick)
	var painted:=not rig.is_empty()
	var tex:Texture2D
	var active:=false
	if painted:
		if record_rowing and hero:
			var record=key+"/"+str(angle)
			headings_seen[record]=int(headings_seen.get(record,0))+1
		tex=rig.body
		_keep_chart_page(c, rig.page, rig.body.atlas)
		active=rig.active
		if record_rowing and active:
			var label=key+"/"+str(angle)
			visits[label]=int(visits.get(label,0))|(1<<tick)
	else:
		tex=animated(key,angle,tick) if tick>=0 else null
		active=tex!=null
		if not active:tex=frame(key,angle)
	if tex==null:return
	var dir=Vector2.UP.rotated(PI*.25*angle)
	var size=cell.y*(2.51 if hero else 2.06)*size_class(key)
	var wave=t*(2.13 if weather!=2 else 3.14)+(.0 if hero else .64*int(Catalog.data[key].hull))
	var fall=sin(wave)*size*(.009 if weather!=2 else .026)
	var roll=cos(wave*.716)*(.009 if weather!=2 else .031)
	var scale:float
	var origin:Vector2
	if painted:
		var pivot:Array=rig.spec.pin
		scale=size/float(rig.spec.span)
		origin=Vector2(pivot[0],pivot[1])
	else:
		var row=Rowing.data.models[key].frames[angle] if active else Catalog.data[key].frames[angle]
		scale=size/float(row[2])*.1
		origin=Vector2(row[0],row[1])
	# Index is the sprite's waterline, not the top of its bounding box.
	var shift=dir*size*.027
	var center=at if painted else at+shift
	var softer=Art.is_open_water(Art.ocean) and weather!=2
	if painted:
		SailRig.shoal(c,rig,center+Vector2.DOWN*fall,origin,scale,roll,angle,wave*.47,underway,night,hero,pull)
	elif softer:water_contact(c,center,dir,size,wave*.47,hero,underway,night)
	else:under(c,center,dir,size*(.78 if angle%4==0 else 1.))
	var tone=Color.WHITE
	if weather==1:tone=Color(.829,.925,.983)
	if weather==2:tone=Color(.713,.785,.871)
	if not hero:tone=tone.darkened(.079)
	tone*=Color.WHITE.lerp(ambient,.49 if hero else .72)
	if hero and underway and not softer and not painted:
		var a=dir.orthogonal()
		for i in [-1.,1.]:
			var foam=PackedVector2Array()
			var glaze=PackedColorArray()
			for j in 12:
				var f=j/11.
				var x=f*.704-.271
				var r=.166-.138*pow(f,3.)+.012*sin(t*3.+f*7.)+.009*cos(t*5.+f*11.+i*5.)
				glaze.append(Color(.862,.97,.992, (.567+.276*sin(t*2.75+f*13.+i*6.))*(1.-absf(f-.605)) ))
				foam.append(center+(dir*x+a*r*i)*size)
			c.draw_polyline_colors(foam,glaze,maxf(.7,size*.021),true)
	if painted and active and rig.spec.get("behind",false):
		SailRig.stroke(c,rig,center+Vector2.DOWN*fall,origin,dir,scale,roll,tone,tick,night,pull,true)
	c.draw_set_transform(center+Vector2.DOWN*fall,roll,Vector2.ONE*scale)
	c.draw_texture(tex,-origin,tone)
	c.draw_set_transform(Vector2.ZERO)
	if painted and active:
		SailRig.stroke(c,rig,center+Vector2.DOWN*fall,origin,dir,scale,roll,tone,tick,night,pull)
	if pennant.a>0. and (painted or Masts.data.has(key)):
		# Attach the existing company colour to this hull's actual mast.
		# Mast coordinates are relative to the rowing and sailing waterlines.
		var hook_:Array=rig.spec.mast if painted else Masts.data[key][angle]
		var local=Vector2(hook_[0],hook_[1])
		local=(local-origin)*scale if painted else local*size
		var mast:Vector2=center+Vector2.DOWN*fall+local.rotated(roll)
		streamer(c,mast,size,pennant,wind,t)
	if night>.06:
		# Small stern lantern. Subpixel motion follows the same waterline.
		var hook=center-dir*(size*.29)+Vector2(0.,fall-.117*size)
		var flare=night*(.888+.054*sin(3.*t+wave))
		for j in 3:
			c.draw_circle(hook,size*(.043+.027*j),Color(1.,.55,.158,flare*(.162-.042*j)),true,-1.,true)
		c.draw_circle(hook,maxf(.54,size*.0187),Color(.997,.916,.664,flare),true,-1.,true)
static func streamer(c:CanvasItem,mast:Vector2,size:float,dye:Color,wind:Vector2,t:float):
	var ink:=Color("#37251e")
	var w:=clampf(size*.19,6.,11.)
	var head:=mast-Vector2(0.,w*.77)
	var side:=-1. if wind.x<-.01 else 1.
	var stretch:=w*(.86+.14*minf(wind.length(),1.))
	var ripple:=sin(t*4.5+mast.y*.002)*.055
	var fly:=Vector2(stretch*side,w*(clampf(wind.y*.10,-.16,.16)+ripple))
	var hem:=Vector2(0.,w*.53)
	var cloth:=PackedVector2Array([head,head+fly,head+fly*.68+hem*.50,head+fly+hem,head+hem])
	c.draw_line(mast+Vector2.DOWN*.55,head+Vector2.UP*.3,ink,1.18,true)
	c.draw_colored_polygon(cloth,dye)
	cloth.append(head)
	c.draw_polyline(cloth,ink,.68,true)
	c.draw_line(head+Vector2(.3*side,.57),head+fly*.72+Vector2.DOWN*.57,dye.lightened(.47),.77,true)
static func tactical(c:CanvasItem,key:String,side:int,centre:Vector2,pitch:float,friendly:bool,selected:bool,targeted:bool,rowing_seconds:float=-1.):
	var i=8+posmod(side,6)
	var rec=Catalog.data[key]
	var tick=stroke(key,i,rowing_seconds)
	var img=animated(key,i,tick) if tick>=0 else null
	var moving=img!=null
	if not moving:img=frame(key,i)
	var span=pitch*clampf(.963*size_class(key),.86,.984)
	var push=Vector2.UP.rotated(deg_to_rad(FACES[side%6]))
	var ground=centre+Vector2.DOWN*span*.082
	var row=Rowing.data.models[key].frames[i] if moving else rec.frames[i]
	var off=Vector2(row[0],row[1])
	var q=span*.1/float(row[2])
	var tint=Color("9cdeee") if friendly else Color("ffd1ad")
	if selected or targeted:
		c.draw_arc(centre,pitch*.465,0.,TAU,48,Color(.031,.089,.118,.71),3.6,true)
		c.draw_arc(centre,pitch*.466,0.,TAU,48,Color("fff1a9") if selected else Color("ffa380"),1.72,true)
	under(c,ground,push,span)
	c.draw_texture_rect(img,Rect2(ground-off*q,Vector2.ONE*(int(Rowing.data.cell) if moving else SEA_FRAME)*q),false)
	# A thin pennon identifies the bow even with a lateen sail.
	var port=push.orthogonal()
	var m=centre+push*pitch*.43
	var points=PackedVector2Array([m+pitch*.065*push,m+pitch*.076*port,m-pitch*.023*push,m-pitch*.076*port])
	c.draw_colored_polygon(points,tint)
	c.draw_polyline(PackedVector2Array([points[1],points[0],points[3]]),Color("21394c"),.84,true)
