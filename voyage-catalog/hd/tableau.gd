extends Control
## Painted fallback stills for pre-stage saves, and the common weather/message deck.
## Live RPG stages always own their actors. This layer neither drives a story
## step nor changes speaker data, navigation, or the current portrait.
const Art=preload("res://hd/bank.gd")
const Sea=preload("res://hd/ocean.gd")
const Actors=preload("res://hd/performers.json")
const Body=preload("res://hd/body.gd")
const BASE={
	"massawa_sortie":"deck",
	"lisbon_family":"lisbon_family",
	"lisbon_trial":"lisbon_trial",
	"lisbon_reward":"lisbon_reward",
	"yard_encounter":"yard_encounter",
	"pier":"pier"
}
# Foot coordinates in the 240-wide MD plate space. Keep the speaking
# actors apart, including those originally clipped by the camera.
const CAST={
	"deck":[["$hand",87.,117.,4,true,17.5],["$mate",153.,117.,4,false,17.5],["$captain",120.,109.,2,false,19.2]],
	"lisbon_family":[["mother",120.,23.,0,false,19.4],["alberto",137.,35.,4,false,20.],["joao",120.,55.,2,false,21.],["antonio",120.,103.,2,false,20.]],
	"lisbon_trial":[["leon",102.,47.,0,false,18.6],["king",120.,45.,0,false,19.4],["martinez",137.,47.,0,false,19.],["alberto",110.,67.,2,false,19.8],["royal_escort",141.,67.,4,false,20.],["joao",120.,93.,2,false,21.5]],
	"lisbon_reward":[["leon",120.,27.,0,false,19.],["mother",104.,46.,4,true,19.3],["joao",120.,64.,2,false,21.],["alberto",120.,121.,2,false,19.7]],
	"yard_encounter":[["wright",118.,75.,0,false,21.4],["quay_hand",17.,111.,4,true,19.6],["domingo",34.,111.,4,true,20.],["antonio",53.,111.,4,false,21.3],["joao",118.,109.,4,false,22.4],["channel_deck",34.,129.,2,false,19.7]],
	"pier":[["iberia_sage",120.,111.,0,false,21.6],["$captain",120.,200.,2,false,23.]]
}
const ALTERNATE={"alberto":"enrico","mother":"iberia_woman","domingo":"messenger","martinez":"duke_ferreiro"}
const ORIGINS={"ming":"ming_sailor","urano":"japan_artisan","otto":"channel_deck","ali":"ottoman_deck","ernst":"hanse_deck","joao":"iberia_deck","catalina":"iberia_deck","pietro":"adriatic_deck"}
const MATES={"ming":"yuxi","urano":"sumi","otto":"matthew","joao":"rocco","catalina":"franco","ali":"salim","ernst":"staten","pietro":"camillo"}
var source:TextureRect
var paper:Texture2D
var paint:Texture2D
var surface
var plate:=""
var captain:=""
var roster:Array=[]
var phase:int=1
var seabed:=false
var aspect:=Vector2.ZERO
var frame:=Rect2()
var map_scale:=1.
var watcher:WeakRef
var stamp:=""
func attach(view:TextureRect,kind:String,game):
	plate=BASE.get(kind,"")
	if plate.is_empty():return
	name="HDStoryPainting"
	source=view
	paper=source.texture
	captain=str(game.captain_id)
	if not ORIGINS.has(captain):captain="joao"
	watcher=weakref(game)
	seabed=plate=="deck"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents=true
	view.add_child(self)
	view.move_child(self,0)
	if seabed:
		surface=Sea.new()
		surface.mount(self,true)
	aspect=Vector2(240.,219.55) if plate=="pier" else paper.get_size()
	source.resized.connect(_layout)
	_layout()
	_sync()
func _layout():
	if not is_instance_valid(source):return
	size=source.size.ceil()
	var both=size/aspect
	map_scale=minf(both.x,both.y)
	if map_scale<=0:return
	# Preserve the central group regardless of the containing control's
	# fill mode. Place new artwork in its own protected inner rect.
	frame=Rect2((size-aspect*map_scale)*.5,aspect*map_scale)
	if seabed:surface.frame(Rect2(Vector2.ZERO,size),Rect2(Vector2(38.,-33.)-frame.position*.098/map_scale,size*.098/map_scale),0)
	stamp=""
	queue_redraw()
func _sync():
	var use_hd=Art.on and Art.illustrated_walkers and is_instance_valid(source) and source.texture==paper and map_scale>0.
	if not use_hd:
		visible=false
		return
	if not paint:paint=Art.load_sheet("tableau_"+plate)
	visible=paint!=null
	if not visible:return
	var g=watcher.get_ref()
	var status=0
	var scene=""
	var page=0
	if g:
		if seabed:
			status=2 if g.sailing_weather.storm and not g.sailing_weather.storm_pending else 1 if g.sailing_weather.fog==g.SailingWeather.FOG_ACTIVE else 0
		elif g.crown:
			scene=g.crown.scene
			page=g.crown.page
	if seabed and status!=surface.gale:surface.frame(surface.extent,surface.window,status)
	var now=plate+str(Art.walk_index())+str(Art.period)+scene+str(page)+str(status)
	if now==stamp:return
	stamp=now
	phase=Art.period if Art.period>=0 else 1
	var light=Art.tint(phase)
	if not seabed:light=light.lerp(Color.WHITE,.717)
	if status==2:light*=Color(.74,.79,.852)
	elif status==1:light*=Color(.862,.922,.97)
	var people=CAST[plate].duplicate(true)
	if plate=="yard_encounter" and scene=="rescue":
		if page>=6:people=people.filter(func(e):return not e[0] in ["antonio","quay_hand","channel_deck"])
		if page<18:people.append(["catalina",84.,121.,4,page>=6,21.5])
	if plate=="lisbon_family" and scene=="to_court":people=people.filter(func(e):return e[0]!="antonio")
	if plate=="lisbon_trial" and scene=="guard":people=[["royal_escort",110.,94.,4,true,21.],["joao",130.,105.,4,false,22.]]
	if plate=="lisbon_reward" and scene in ["reward","retire","continue_sailing"]:people=people.filter(func(e):return e[0]!="alberto")
	people.sort_custom(func(a,b):return a[2]<b[2])
	while roster.size()>people.size():
		var old=roster.pop_back()
		old.hide()
		old.queue_free()
	for i in people.size():
		var v=people[i]
		var who:String=v[0]
		if who=="$captain":who=captain
		if who=="$mate":who=MATES[captain]
		if who=="$hand":who=ORIGINS[captain]
		if not Actors.data.casts.has(who):who=ALTERNATE.get(who,"iberia_man")
		if not Actors.data.casts.has(who):
			visible=false
			stamp=""
			return
		var entry=Art.pose_key(who,Art.round_walkers and bool(v[4]))
		var poses=Art.pose_rects(entry.sheet)
		var pose=int(entry.first)+int(v[3])
		var tex=Art.atlas(entry.sheet,pose,poses)
		if not tex:continue
		if roster.size()<=i:
			var child=Body.new()
			add_child(child)
			roster.append(child)
		var figure=roster[i]
		figure.silhouette=who
		figure.image_number=pose
		figure.position=frame.position+Vector2(v[1],v[2])*map_scale
		figure.scale=Vector2.ONE*map_scale
		figure.show_pose(tex,Vector2.ZERO,v[5],poses[pose][4],v[4],light,true)
	modulate=Color.WHITE
	queue_redraw()
func _process(_delta):
	_sync()
func _draw():
	if not paint or not visible:return
	var light=Art.tint(phase)
	if not seabed:
		light=light.lerp(Color.WHITE,.717)
		draw_rect(Rect2(Vector2.ZERO,size),Color("100e0f"))
	elif surface.gale==2:light*=Color(.74,.79,.852)
	elif surface.gale==1:light*=Color(.862,.922,.97)
	if plate=="lisbon_reward":
		# Crop to the silhouettes of the round towers at the two sides.
		draw_texture_rect_region(paint,Rect2(frame.position+Vector2(frame.size.x*.177,0),frame.size*Vector2(.646,1.)),Rect2(paint.get_size()*Vector2(.177,0.),paint.get_size()*Vector2(.646,1.)),light)
	elif plate=="yard_encounter":
		var step=frame.size*Vector2(.278,.127)
		var area=paint.get_size()
		draw_texture_rect_region(paint,Rect2(frame.position+Vector2(0.,step.y),frame.size-Vector2(0.,step.y)),Rect2(Vector2(0.,area.y*.127),area*Vector2(1.,.873)),light)
		draw_texture_rect_region(paint,Rect2(frame.position+Vector2(step.x,0.),Vector2(frame.size.x-step.x,step.y)),Rect2(Vector2(area.x*.278,0),area*Vector2(.722,.127)),light)
	else:draw_texture_rect(paint,frame,false,light)
