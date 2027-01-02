extends RefCounted
## One depiction per subject. TextureRect retains its actual R35 input, size
## and resource_path. This includes the expression, atlas index and face_code.
const Books=preload("res://hd/artbook.gd")
const Art=preload("res://hd/bank.gd")
const Index=preload("res://hd/likeness.json")
const Rooms=preload("res://hd/rooms.gd")
const CAMEO=preload("res://hd/cameo.gdshader")
const LOW=preload("res://md_story_face.gdshader")
const CHANNELS=preload("res://hd/neighbours.json")
const TAVERN_CAST=preload("res://hd/tavern_cast.json")
const GROUP=&"hd_illustrated"
const KEY=&"hd_current"
const OLD=&"hd_original"
const MODELS="res://art/"
var active=false
var faces:=true
var round_faces:=true
var medium:="c"
var mounted:Node
var tree:SceneTree
var current=""
var subject:={}
var city=""
var stamp=""
static func branded(path:String)->String:
	if path.begins_with("res://port_ui/assets/ui/crest_"):return "crest/"+path.get_file().get_basename().trim_prefix("crest_")
	if path.begins_with("res://port_ui/assets/ui/"):return "ui/"+path.get_file().get_basename()
	if path.begins_with("res://hud/assets/ui/"):return "hud/"+path.get_file().get_basename()
	if path.begins_with("res://interior_ui/assets/ui/"):return "indoors/"+path.get_file().get_basename()
	return ""
static func identity(t:Texture2D)->String:
	if t==null:return ""
	if t.has_meta(&"hd_subject"):return str(t.get_meta(&"hd_subject"))
	if t.has_meta(&"hd_villager"):return "local/"+str(t.get_meta(&"hd_villager"))
	if t.has_meta(&"hd_named") and Art.on and Art.round_faces and Art.illustrated_faces:
		var name_key:=str(t.get_meta(&"hd_named"))
		if Art.ROUND.data.faces.has(name_key):return name_key
	if t.has_meta(&"hd_code"):return "random/%04x"%int(t.get_meta(&"hd_code"))
	if t is AtlasTexture:
		if t.atlas==null:return ""
		var path:String=t.atlas.resource_path
		if path.begins_with("res://port_ui/assets/ui/crest_"):return branded(path)
		match path:
			"res://art/shop_items.png":return "outfit/%02d"%(int(t.region.position.x/32)+10*int(t.region.position.y/32))
			"res://art/officers/eastern_navy.png":
				return "patrol/%02d"%(int(t.region.position.x/40)+3*int(t.region.position.y/48))
			"res://art/officers/guild_senior.png":
				return "guild/%02d"%(int(t.region.position.x/40)+5*int(t.region.position.y/48))
			"res://art/portraits_npc/east_expressions.png","res://art/portraits_npc/east_bonds.png":
				var q=(t.region.get_center()*2./t.atlas.get_size()).floor()
				return path.get_file().get_basename()+"/%02d"%int(q.x+q.y*2)
		return ""
	if not t.resource_path.begins_with(MODELS):return branded(t.resource_path)
	var k=t.resource_path.trim_prefix(MODELS).trim_suffix(".png")
	var subject:String=Index.data.alias.get(k,k)
	return subject
static func captain_key(key:String)->String:
	if not key.begins_with("random/"):return key
	var code=key.get_slice("/",1).hex_to_int()
	return "random/%04x"%(code & 0xf1f8)
static func secondary(key:String,town:String)->String:
	# A familiar shopkeeper keeps the same face when revisiting this town.
	# City, job and station all matter. Never draw random numbers here.
	if not key.begins_with("land/") or town.is_empty():return key
	var ix=key.get_slice("/",2).to_int()
	var port=int(Art.town(town).get("id",0))
	var district=key.get_slice("/",1)
	if ix==11 and district=="swahili":
		# A friar in Sofala, Mozambique and Mombasa, the local steward
		# at the mosque in Massawa. Do not exchange their vestments.
		var keeper="second/swahili/11"
		return keeper if port==74 and Index.data.models.has(keeper) else key
	var mask=int(CHANNELS.data.get(town,0))
	if (mask & (1 << ix))==0:return key
	var other="second/%s/%02d"%[district,ix]
	return other if Index.data.models.has(other) else key
static func depicted(key:String)->bool:
	# Illustration settings only affect faces. A book, coin or crest on
	# the same page still uses the rest of the selected edition.
	return key.begins_with("special/") or Index.data.models.has(captain_key(key)) or Art.ROUND.data.faces.has(captain_key(key)) or Art.ROUND.data.get("moods",{}).has(key)
static func sample(key:String):
	key=captain_key(key)
	if Art.portrait_style!="c":
		var alternate=Art.painted_pose(key)
		if alternate!=null:return alternate
	if key.begins_with("scene/") and Art.round_faces and Art.illustrated_faces:
		var pose:Array=Art.ROUND.data.get("moods",{}).get(key,[])
		if pose.size()==2:return Art.atlas(pose[0],int(pose[1]),Art.ROUND.data.page[pose[0]])
		return null
	var cells=Index.data
	if not cells.models.has(key) and not Art.ROUND.data.faces.has(key):return Books.sample(key)
	if not Art.illustrated_faces:return null
	if Art.round_faces and Art.ROUND.data.faces.has(key):
		var pair:Array=Art.ROUND.data.faces[key]
		var card=Art.atlas(pair[0],int(pair[1]),Art.ROUND.data.page[pair[0]])
		if card!=null:return card
	if not cells.models.has(key):return null
	var address:Array=cells.models[key]
	var id:String=address[0]
	var slot:int=address[1]
	if id.contains("/"):
		var atlas=load(MODELS+id+".png")
		var t:=AtlasTexture.new()
		var p= cells.page[id][slot]
		t.atlas=atlas
		t.filter_clip=true
		t.region=Rect2(p[0],p[1],p[2],p[3])
		return t
	return Art.atlas(id,slot,cells.page[id])

func begin(host):
	mounted=host
	tree=host.get_tree()
	active=Art.on
	faces=Art.illustrated_faces
	round_faces=Art.round_faces
	medium=Art.portrait_style
	for node in host.find_children("*","TextureRect",true,false):
		track(node)
	tree.node_added.connect(track)

func track(node):
	if not node is TextureRect or node.has_meta(&"hd_swatch") or node.is_in_group(GROUP) or not is_instance_valid(mounted) or not mounted.is_ancestor_of(node):return
	node.add_to_group(GROUP)
	var repaint=update_one.bind(node)
	if not node.draw.is_connected(repaint):node.draw.connect(repaint)
	if active and node.is_visible_in_tree():update_one(node)

# Some dialogue boxes use the same 40 by 48 slot as lists and icons.
# Enlarge only the rendered speech frame. Measure it after HBox sorting,
# with more room on the left so neither names nor controls move.
const MOUNT=&"folio_mount"
const ZOOM=&"folio_scale"
func dialogue_item(node:TextureRect)->Control:
	if node.name==&"TownCutscenePortrait" and node.get_parent() is PanelContainer:
		return node.get_parent()
	var interior=mounted.get("_interior") if is_instance_valid(mounted) else null
	if is_instance_valid(interior):
		if node==interior._fac_npc_portrait:return interior._fac_portrait_frame
		if node==interior._story_portrait:return interior._story_portrait_frame
	if node.has_meta(&"hd_quayside") and node.get_parent() is HBoxContainer:
		return node
	return null

func fit_frame(box:Control):
	if not is_instance_valid(box) or not box.has_meta(ZOOM):return
	var before:Dictionary=box.get_meta(ZOOM)
	var target:Vector2=Vector2(before.x,box.size.y*.5+before.y)
	if box.pivot_offset!=target:box.pivot_offset=target
	if box.scale!=Vector2(1.25,1.25):box.scale=Vector2(1.25,1.25)

func resize_talk(node:TextureRect,enable:bool):
	var box:Control=node.get_meta(MOUNT) if node.has_meta(MOUNT) else null
	if enable and not is_instance_valid(box):
		box=dialogue_item(node)
		if not is_instance_valid(box) or not box.get_parent() is HBoxContainer:return
		var interior=mounted.get("_interior") if is_instance_valid(mounted) else null
		var counter:bool=is_instance_valid(interior) and box==interior._fac_portrait_frame
		var cx:float=32.0 if counter else (26.0 if node==box else 31.0)
		box.set_meta(ZOOM,{"pivot":box.pivot_offset,"scale":box.scale,"x":cx,"y":-2. if counter else 0.})
		node.set_meta(MOUNT,box)
		var sync_box=fit_frame.bind(box)
		box.get_parent().sort_children.connect(sync_box)
		box.resized.connect(sync_box)
	if not is_instance_valid(box):return
	if enable:
		fit_frame(box)
		return
	var old:Dictionary=box.get_meta(ZOOM)
	var follow=fit_frame.bind(box)
	if is_instance_valid(box.get_parent()) and box.get_parent().is_connected(&"sort_children",follow):
		box.get_parent().disconnect(&"sort_children",follow)
	if box.resized.is_connected(follow):box.resized.disconnect(follow)
	box.remove_meta(ZOOM)
	node.remove_meta(MOUNT)
	box.pivot_offset=old.pivot
	box.scale=old.scale

# FaceSlot centres MD images at an integer pixel pitch. A shader can draw
# a full-size picture even when its underlying texture is still 40 by 48.
static func fit_ledger(node:TextureRect,painted:bool):
	if node.has_meta(&"ledger_portrait_fit"):
		var update:Callable=node.get_meta(&"ledger_portrait_fit")
		if update.is_valid():update.call(painted)

func restore(node:TextureRect):
	if node.has_meta(MOUNT):resize_talk(node,false)
	if node.has_meta(OLD):
		fit_ledger(node,false)
		var prior:Dictionary=node.get_meta(OLD)
		if node.material is ShaderMaterial and node.material.shader==CAMEO:node.material=prior.mat
		node.remove_meta(OLD)
		node.remove_meta(KEY)

func release():
	if is_instance_valid(tree) and tree.node_added.is_connected(track):
		tree.node_added.disconnect(track)
	if is_instance_valid(mounted) and mounted.is_inside_tree():
		for node in tree.get_nodes_in_group(GROUP):
			if not mounted.is_ancestor_of(node):continue
			restore(node)
			var cb=update_one.bind(node)
			if node.draw.is_connected(cb):node.draw.disconnect(cb)
			node.remove_from_group(GROUP)
	mounted=null
	tree=null

# Spoken role IDs come from character_portraits.gd. Numbering follows the
# district sheet. Dedicated characters, expressions, family, naval officers
# and named traders always retain their own paintings.
const TRADES={
	"market_master":0, "tavern_keeper":1, "shipwright":2,
	"harbormaster":3, "banker":4, "outfitter":5, "guild_elder":6,
	"innkeeper_woman":7, "sailor":8, "server":9, "guard":10,
	"monk":11, "abbot":11, "priest":11, "mosque_keeper":11,
	"townswoman":12, "townsfolk":13, "townsfolk_sakai":13, "innkeeper":13, "tavern_patron":13,
	"pirate":14, "pirate_chief":14, "patron":14, "scholar":15,
	"house_steward":15, "palace_attendant":15
}
static func locale(town:String)->String:
	# The two Annam ports reuse a map family with Ming. Their visual
	# district follows the F10 itinerary and leaves the map identity alone.
	if town in ["port_96","port_97"]:return "annam"
	if town=="port_122":return "california"
	if town=="port_138":return "ryukyu"
	if not Art.TOWNS.data.has(town):return ""
	return Art.TOWNS.data[town].get("region","")
const CROWD={
	6:[2,1],7:[0,0],8:[5,3],10:[0,3],11:[6,0],12:[12,2],13:[8,1],
	15:[8,1],16:[15,0],17:[5,3],18:[3,1],19:[7,2],21:[13,1],
	22:[3,0],23:[12,2],24:[8,1],25:[5,0],26:[5,3],27:[12,2],
	28:[0,3],29:[12,2],30:[2,0],31:[3,1]
}
static func citizen_slot(number:int,town:String)->int:
	if not CROWD.has(number):return -1
	if number==30 and locale(town)=="malay":return 3
	if number==18 and locale(town)=="ryukyu":return 0
	return CROWD[number][0]
static func body_slot(number:int,town:String)->int:
	if not CROWD.has(number):return -1
	if number==18 and locale(town)=="ryukyu":return 0
	if number==30 and locale(town)=="malay":return 0
	return CROWD[number][1]
static func follow(key:String,town:String)->String:
	if not key.begins_with("portraits_npc/resident_"):return key
	var land=locale(town)
	if land.is_empty():return key
	var n=key.trim_prefix("portraits_npc/resident_").to_int()
	var i=citizen_slot(n,town)
	if i<0:return key
	# The East Asian brokerage plaques keep their distinct counter faces.
	if land=="ming" and n in [16,17,18]:
		if (town=="port_137" and n==16) or (town=="port_140" and n==17):i=0
		else:return key
	if land=="japan" and n in [6,19]:return key
	var named="land/%s/%02d"%[land,i]
	return named if Index.data.models.has(named) else key
static func costume(key:String,town:String)->String:
	if key=="portraits_npc/fortune_teller" and Index.data.models.has("oracle/"+town):return "oracle/"+town
	# A street resident and the market desk can share their pixel slot.
	# Quayside conversations are resolved earlier by destination().
	if town in ["port_96","port_97"]:
		if key==("portraits_npc/resident_18" if town=="port_96" else "portraits_npc/resident_16"):return "land/annam/00"
		if key==("tavern/00" if town=="port_96" else "tavern/01"):return "land/annam/01"
	if key.begins_with("portraits_npc/resident_"):return follow(key,town)
	var task:=""
	var fallback:= -1
	if key.begins_with("local/"):
		var who=key.trim_prefix("local/")
		if not who.begins_with(":"):town=who.get_slice(":",0)
		task=who.get_slice(":",1)
		# R35's generated portrait is masculine unless explicitly a hostess.
		fallback=13
	elif key.begins_with("portraits_npc/"):
		task=key.trim_prefix("portraits_npc/")
	elif (key=="tavern/01" and town=="port_137") or (key=="tavern/06" and town=="port_131"):
		task="tavern_keeper"
	elif key=="desk/08" and (locale(town) in ["joseon","japan","ryukyu"] or town in ["port_130","port_137","port_140","port_96","port_97"]):
		task="abbot"
	elif key.begins_with("desk/") and town in ["port_130","port_137","port_140","port_96","port_97","port_131","port_139"]:
		# In a second same-culture harbour, use the regional counterpart
		# of a shared R35 desk slot. Keep real sovereigns and aides separate.
		var clerk={
			"desk/00":"banker","desk/01":"shipwright","desk/03":"guild_elder","desk/02":"guard","desk/06":"guard",
			"desk/09":"innkeeper_woman","desk/10":"harbormaster","desk/11":"outfitter",
			"desk/04":"guild_elder","desk/05":"shipwright","desk/13":"innkeeper_woman",
			"desk/14":"harbormaster","desk/12":"guild_elder"
		}
		if not clerk.has(key):return key
		task=clerk[key]
	elif key.begins_with("desk/") and locale(town) in ["joseon","ryukyu"]:
		# Hosts in these ports share R35 counter numbers with Ming stores.
		# Keep the requested role but give them local working dress.
		var borrowed={"desk/00":"banker","desk/01":"shipwright","desk/09":"innkeeper_woman","desk/11":"outfitter"}
		if not borrowed.has(key):return key
		task=borrowed[key]
	else:return key
	var index:int=TRADES.get(task,fallback)
	if index<0:return key
	var land=locale(town)
	if land.is_empty():return key
	var id="land/%s/%02d"%[land,index]
	return id if Index.data.models.has(id) else key
static func bounds(t:Texture2D):
	if t is AtlasTexture and t.atlas:
		var dim=t.atlas.get_size()
		return Rect2(t.region.position/dim,t.region.size/dim)
	return Rect2(0,0,1,1)
static func span(r:Rect2):
	return Vector4(r.position.x,r.position.y,r.size.x,r.size.y)

# The low three bits select one of the eight collar/coat variants on
# the matching base sheet. The 48 swatches belong to those six sheets.
const DYES=[
	["1b6fcb","214b82","e0dfdb","d18b33","a69c93","2498d9","c34e22","94261b"],
	["a02923","a86e38","207add","e5ad53","e9eeee","7bc9fa","16467a","993628"],
	["2e91ca","1c344d","784320","c63c23","e38e2f","5789ae","234d79","9e6a31"],
	["2370b1","c02d22","d1a056","68c4ed","0a365e","947047","275281","5ba1c6"],
	["4597d3","c3482e","f0ebdd","bdb9b5","87a2b4","962b19","274673","204e89"],
	["96dffc","1c548a","427cb3","d6964b","a83625","a8a9a8","245996","176eb9"]
]
static func dye(code:int)->Vector3:
	var gradation=clampi((code >> 12)-8,0,5)
	var pigment=Color(DYES[gradation][code & 7])
	return Vector3(pigment.r,pigment.g,pigment.b)

# A stage guest using an old resident slot keeps the same face on tour.
const PERFORMERS={"sailor":"dramatis/oldhand","magistrate":"dramatis/magistrate","yangxin":"member/f5_crew_128"}
# R35 shares some numerical portrait IDs with people behind shop counters.
# The appearance table is keyed by town and local job, not by texture.
const STREET=preload("res://hd/pedestrians.json")
static func pedestrian(town:String,number:int)->Dictionary:
	return STREET.data.get(town,{}).get(str(number),{})

static func destination(node:TextureRect,k:String,town:String)->String:
	# Only portraits explicitly stamped by the court are eligible. A guard
	# or a visiting monarch can use the same source picture.
	if Art.on and Art.round_faces and Art.illustrated_faces and Art.portrait_style=="f":
		var issuer:String=node.get_meta(&"hd_counter_role","") if node.has_meta(&"hd_counter_role") else ""
		if issuer=="court_08" or issuer=="court_33":return "special/"+issuer
	if node.has_meta(&"hd_script_role"):
		if Art.illustrated_faces and Art.round_faces and node.has_meta(&"hd_portrait_mood"):
			var mood:String=node.get_meta(&"hd_portrait_mood")
			if not mood.is_empty() and (Art.ROUND.data.get("moods",{}).has(mood) or Art.ROUND.data.faces.has(mood)):return mood
		var id:String=PERFORMERS.get(node.get_meta(&"hd_script_role"),"")
		if Art.illustrated_faces and Art.round_faces and Art.ROUND.data.faces.has(id):return id
		return k
	if Art.on and Art.round_faces and Art.illustrated_faces and node.has_meta(&"hd_counter_role"):
		# Ceuta and Stockholm each have their own Anna. Name alone is ambiguous.
		var role:String=node.get_meta(&"hd_counter_role")
		var face:String=TAVERN_CAST.data.get(town,{}).get("portraits",{}).get(role,"")
		if Art.ROUND.data.faces.has(face):return face
	if Art.on and Art.round_faces and Art.illustrated_faces and node.has_meta(&"hd_quayside") and k.begins_with("portraits_npc/resident_"):
		var resident=pedestrian(str(node.get_meta(&"hd_quayside")),k.right(2).to_int())
		var ink:String=resident.get("head","")
		if Art.ROUND.data.faces.has(ink):return ink
	return secondary(costume(k,town),town)

func update_one(node:TextureRect):
	if node.has_meta(&"hd_choice"):return
	if not is_instance_valid(node) or node.is_queued_for_deletion():return
	if not active or node.texture==null or not node.is_visible_in_tree():
		restore(node)
		return
	var mat=node.material
	var last_log:=node.has_meta(&"hd_last_log")
	# Only the final journal page supplies our own sepia base material.
	# Leave every other custom shader alone and retain this one for pixel mode.
	if not last_log and mat and (not mat is ShaderMaterial or mat.shader not in [CAMEO,LOW]):
		restore(node)
		return
	var source=node.texture
	var k=identity(source)
	if k.is_empty() and node.has_meta(&"hd_chart_maker"):
		k=str(node.get_meta(&"hd_chart_maker"))
	if k.is_empty():
		restore(node)
		return
	var id:String=destination(node,k,city)
	if not Art.illustrated_faces and depicted(id):
		restore(node)
		return
	if node.has_meta(MOUNT):fit_frame(node.get_meta(MOUNT))
	if node.has_meta(KEY) and mat and mat.shader==CAMEO and node.get_meta(KEY)==id and node.get_meta(OLD).get("round",false)==Art.round_faces and node.get_meta(OLD).get("medium","")==Art.portrait_style and node.get_meta(OLD).src==source and node.get_meta(OLD).get("size",Vector2.ZERO)==node.size:
		return
	var picture=sample(id)
	if picture==null:
		restore(node)
		return
	if mat and mat.shader==CAMEO:
		node.get_meta(OLD).src=source
	else:
		node.set_meta(OLD,{"src":source,"mat":mat})
		mat=ShaderMaterial.new()
		mat.shader=CAMEO
		node.material=mat
	# Story guests may carry the 3-bit uniform selector (Franco is
	# 0x91dc, drawn from 0x91d8). Frame the base illustration just like
	# sample() does and leave the original code intact for coat dye.
	resize_talk(node,Art.round_faces and Art.illustrated_faces and (Art.ROUND.data.faces.has(captain_key(id)) or id.begins_with("special/")))
	fit_ledger(node,Art.round_faces and Art.illustrated_faces and depicted(id))
	node.set_meta(KEY,id)
	node.get_meta(OLD).size=node.size
	node.get_meta(OLD)["round"]=Art.round_faces
	node.get_meta(OLD)["medium"]=Art.portrait_style
	mat.set_shader_parameter("paint",picture.atlas if picture is AtlasTexture else picture)
	var uv=bounds(picture)
	# Square source cells used for eastern residents need a centred bust
	# crop of the new illustration. Keep the crown in-frame when cropping.
	var native=source.get_size().aspect()
	var painted=picture.get_size().aspect()
	var inside:=Vector2.ONE
	# KEEP_ASPECT_CENTERED sizes by the unpainted square source. Recover
	# the available height in the 40x48 counter and 56x64 play frames.
	# Only painted actors use the latter; the original sprite stays intact.
	var fit:=Vector2.ZERO
	var scene_card:bool=Art.round_faces and node.has_meta(&"hd_script_role") and node.size.is_equal_approx(Vector2(56,64))
	if node.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED and not node.has_meta(&"hd_duelist") and depicted(id) and node.size.x>0. and node.size.y>0.:
		var target:=node.size.aspect()
		if (scene_card or absf(target-5./6.)<.034) and absf(native-1.)<.012 and absf(painted-5./6.)<.09:
			fit=Vector2(node.size.y*.5,native/target-1.)
			native=target
			if scene_card and painted<target:
				inside.x=native/painted
				native=painted
	# The square skill slots also hold the 24x16 propulsion tile. Use the
	# full slot here only, leaving the narrow fleet readout untouched.
	if id=="token/sail" and node.name==&"Skill_sail" and node.size.y>0.:
		var cell_aspect:float=node.size.aspect()
		fit=Vector2(node.size.y*.5,native/cell_aspect-1.)
		native=cell_aspect
	var level_emblem:bool=id in ["token/nav_lv","token/battle_lv"]
	mat.set_shader_parameter("level_emblem",level_emblem)
	if level_emblem:native*=.5
	mat.set_shader_parameter("extend_frame",fit)
	# The eastern event player positions its portrait manually. Enlarge
	# around its fixed center; labels, reply hitboxes and native settings
	# remain at the authored coordinates.
	mat.set_shader_parameter("story_grow",.25 if scene_card and depicted(id) else 0.)
	if node.has_meta(&"hd_duelist") and depicted(id):
		# A duellist's square eastern source is wider than the old European
		# portrait slot. Inset its new 5:6 artwork without cropping its jaw.
		inside.x=maxf(1.,native*6./5.)
		native/=inside.x
	elif Books.Assets.data.fit.get(Books.Assets.data.alias.get(id,id),"")=="inscribe":
		inside=Vector2(maxf(1.,native/painted),maxf(1.,painted/native))
	mat.set_shader_parameter("inscribed",inside)
	var outfit=k.get_slice("/",1).hex_to_int() if k.begins_with("random/") else -1
	mat.set_shader_parameter("last_log",last_log)
	mat.set_shader_parameter("outfit",outfit)
	# Flag individual commissioned bases in the same manifest as the new atlas.
	mat.set_shader_parameter("b_cobalt_coat",outfit>=0 and Art.round_faces and Art.portrait_style=="f" and Art.VOLUME.data.coats.has(captain_key(id)))
	if outfit>=0:mat.set_shader_parameter("dye",dye(outfit))
	if depicted(id) and absf(native-painted)>.043:
		if native>painted:
			var trimmed=uv.size.y*painted/native
			uv.position.y+=(uv.size.y-trimmed)*.075
			uv.size.y=trimmed
		else:
			var trimmed=uv.size.x*native/painted
			uv.position.x+=(uv.size.x-trimmed)*.50
			uv.size.x=trimmed
	mat.set_shader_parameter("stroke",span(uv))
	mat.set_shader_parameter("source_bounds",span(bounds(source)))


const HOME_PORT={
	"ming":"port_94","urano":"port_131","joao":"lisbon","catalina":"seville",
	"ernst":"port_33","pietro":"port_08","otto":"port_29","ali":"istanbul"
}
func cruise(game):
	# The cabin boy on watch sails with the captain. At sea there is no
	# town behind the canvas. Never default a Chinese crew to Lisbon.
	city=HOME_PORT.get(game.captain_id,"lisbon")
	for name in ["chart_gables","chart_shore","parchment"]:Art.load_sheet(name)
	var who=secondary(costume("portraits_npc/sailor",city),city)
	if Art.illustrated_faces and Index.data.models.has(who):sample(who)

func refresh(game):
	var changed=active!=Art.on or faces!=Art.illustrated_faces or round_faces!=Art.round_faces or medium!=Art.portrait_style
	round_faces=Art.round_faces
	medium=Art.portrait_style
	faces=Art.illustrated_faces
	if active!=Art.on:active=Art.on
	var here=str(game.location)+":"+str(game.captain_id) if game else ""
	if here!=stamp or changed:
		var previous=city
		if game and game.is_at_sea():
			if active:cruise(game)
			else:city=HOME_PORT.get(game.captain_id,"lisbon")
		else:city=Rooms.location(game) if game else ""
		changed=changed or previous!=city
		stamp=here
	if not changed:return
	for node in tree.get_nodes_in_group(GROUP):
		if mounted.is_ancestor_of(node):
			if node.has_meta(&"hd_choice"):node._refresh()
			else:update_one(node)
	# A character can remain in a scrolled roster without another draw
	# signal. Restore the palette for square regional faces immediately.
	if (not active or not faces) and mounted._pixels:mounted._pixels._refresh_faces()
