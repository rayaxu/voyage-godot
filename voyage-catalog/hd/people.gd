extends RefCounted
const Art=preload("res://hd/bank.gd")
const Roster=preload("res://hd/performers.json")
const SpriteBank=preload("res://rpg_stage/actor_sprite_bank.gd")
const Body=preload("res://hd/body.gd")
var nodes:={}
var frame:int=0
var uses:={}
var missing:={}
var misses:int=0
var captain:=""
var local:="ming"
var phase:int=1
const Wardrobe=preload("res://hd/portraits.gd")
const NATIVE={
 "annam":["annam_a15","annam_a08","annam_b00","annam_b05"],
 "ryukyu":["ryukyu_sage","ryukyu_deck","ryukyu_woman","ryukyu_man"],
 "california":["california_sage","california_deck","california_woman","california_man"],
 "ming": [
  "ming_scribe",
  "ming_sailor",
  "ming_matron",
  "ming_trader"
 ],
 "japan": [
  "japan_clerk",
  "japan_artisan",
  "japan_host",
  "japan_captain"
 ],
 "joseon": [
  "joseon_gent",
  "joseon_sailor",
  "joseon_woman",
  "joseon_trader"
 ],
 "iberia": [
  "iberia_sage",
  "iberia_deck",
  "iberia_woman",
  "iberia_man"
 ],
 "adriatic": [
  "adriatic_sage",
  "adriatic_deck",
  "adriatic_woman",
  "adriatic_man"
 ],
 "channel": [
  "channel_sage",
  "channel_deck",
  "channel_woman",
  "channel_man"
 ],
 "hanse": [
  "hanse_sage",
  "hanse_deck",
  "hanse_woman",
  "hanse_man"
 ],
 "nordic": [
  "nordic_sage",
  "nordic_deck",
  "nordic_woman",
  "nordic_man"
 ],
 "aegean": [
  "aegean_sage",
  "aegean_deck",
  "aegean_woman",
  "aegean_man"
 ],
 "ottoman": [
  "ottoman_sage",
  "ottoman_deck",
  "ottoman_woman",
  "ottoman_man"
 ],
 "maghreb": [
  "maghreb_sage",
  "maghreb_deck",
  "maghreb_woman",
  "maghreb_man"
 ],
 "gulf": [
  "gulf_sage",
  "gulf_deck",
  "gulf_woman",
  "gulf_man"
 ],
 "india": [
  "india_sage",
  "india_deck",
  "india_woman",
  "india_man"
 ],
 "malay": [
  "malay_sage",
  "malay_deck",
  "malay_woman",
  "malay_man"
 ],
 "swahili": [
  "swahili_sage",
  "swahili_deck",
  "swahili_woman",
  "swahili_man"
 ],
 "westafrica": [
  "westafrica_sage",
  "westafrica_deck",
  "westafrica_woman",
  "westafrica_man"
 ],
 "caribbean": [
  "caribbean_sage",
  "caribbean_deck",
  "caribbean_woman",
  "caribbean_man"
 ]
}
const ROLE=[
	["scribe","priest","fore","secretary","astrol","guild","messenger","clerk","gat","bank","fortune","reader","scholar","cartographer"],
	["sailor","yard","wright","carpenter","worker","guard","porter","hand","dock","pilot","ferry","wharf","soldier","boat","island","pirate"],
	["serving","waitress","hostess","server","maid","dancer","girl","wife","woman","mother","daughter","barmaid","sister","lady"],
	["vendor","trader","merchant","broker","shipowner","market","bar","server_male","port_officer","publican","proprietor","keeper","host","master","patron","commodore"]
]
func local_key(f:String,id:String,ordinal:int)->String:
	if not NATIVE.has(local):return ""
	var pool:Array=NATIVE[local]
	var assignment:Dictionary={"bartender":3,"host":0,"server":2,"patron":1,"innkeeper":3,"lodger":1,"harbormaster":0,"port_officer":0,"shipwright":1,"trader":3,"guild_clerk":0,"banker":0,"fortune_teller":2}
	if assignment.has(id):return pool[assignment[id]]
	var signature:=id.to_lower()+"/"+f.to_lower()
	for i in [2,1,3,0]:
		for token in ROLE[i]:
			if signature.contains(token):return pool[i]
	return pool[posmod(ordinal,4)]


const Apparel=preload("res://hd/outfits.json")
static func costume_at(place:String,post:String)->String:
	if not Art.round_walkers:
		var before:String=Wardrobe.TAVERN_CAST.data.get(place,{}).get("prior",{}).get(post,"")
		if not before.is_empty():return before
	return Apparel.data.get(place,{}).get(post,"")

static func assignment(place:String,post:String)->String:
	var key=costume_at(place,post)
	if Roster.data.casts.has(key):return key
	# Some R35 innkeepers use slot 07 (female) in a district portrait page.
	# Do not silently replace the figure with the default male proprietor.
	var region=Wardrobe.locale(place)
	if post=="innkeeper" and key.ends_with("07") and NATIVE.has(region):
		return NATIVE[region][2]
	return ""

const COURT=["iberia","adriatic","channel","hanse","nordic","aegean","caribbean"]
const CAPITALS={"king_henry_viii":"king","second_throne_occupant":"queen","royal_escort":"royal_escort","royal_escort_right":"royal_escort"}
const FIXED={"barcelona_server":"adriatic_woman","istanbul_server":"ottoman_woman","abbot":"abbot"}
# These assignments substitute only visual keys. Keep the dialogue, staging,
# position and trigger ID from the court currently being visited.
func official(id:String)->String:
	var post=""
	match id:
		"king_henry_viii":post="monarch"
		"second_throne_occupant":post="attendant"
		"royal_escort","royal_escort_right":post="guard"
		"priest","imam":
			var mission=local if id=="imam" else {"hanse":"hanse","nordic":"hanse","adriatic":"adriatic","aegean":"adriatic","channel":"channel"}.get(local,"" if local=="iberia" else "overseas")
			return "chaplain_"+str(mission) if mission!="" else ""
	if post.is_empty():return ""
	var area="castile" if Art.locality=="seville" and post!="guard" else local
	return area+"_"+post
func resolve(f:String,id:String,num:int,street:bool)->String:
	if id=="captain" or id=="player":return captain
	if f=="nanjing_keeper" or f=="kyoto_envoy":return f
	if street and num>=0 and NATIVE.has(local):
		if f=="street_island":return NATIVE[local][2]
		return local_key(f,id,num)
	if CAPITALS.has(id) or id in ["priest","imam"]:
		var pick=official(id)
		if not pick.is_empty() and Roster.data.casts.has(pick):return pick
	if CAPITALS.has(id):
		if local in COURT and Roster.data.casts.has(CAPITALS[id]):return CAPITALS[id]
		if local=="ottoman" and id=="king_henry_viii":return "ottoman_sage"
		if local=="ottoman" and id=="second_throne_occupant":return "ottoman_man"
		return NATIVE[local][1]
	if id=="priest" and Roster.data.casts.has(id):return id
	if id=="imam" and NATIVE.has(local):return NATIVE[local][0]
	if id=="fortune_teller":return local_key(f,id,num)
	if FIXED.has(id):return FIXED[id]
	var fitted=assignment(Art.locality,id)
	if fitted!="":return fitted
	if id=="guard" and local in COURT and Roster.data.casts.has("royal_escort"):return "royal_escort"
	if id=="bartender" and f=="basra_host":return NATIVE[local][3]
	if id=="safa" or f=="safa":
		if Roster.data.casts.has("safa"):return "safa"
		return "gulf_woman"
	if Roster.data.casts.has(id):return id
	if Roster.data.casts.has(f):return f
	if f=="king" and id!="king_henry_viii":return NATIVE[local][0]
	return local_key(f,id,num)

func paint(actor, key:String, facing:String, tick:float, interior:bool, protagonist:bool=false,pose_frame:int=-2,rate:float=14.981,desk:String=""):
	if not is_instance_valid(actor) or not actor.visible or actor.texture==null:return
	if not Roster.data.casts.has(key):
		if not key.is_empty():missing[key]=true
		misses+=1
		return
	# Hand-inked reverse profiles for non-mirrorable marks and headwear.
	# Tang pins her camellia over the right ear, as in both dialogue cels.
	var handed=key=="tang"
	# The Annam server's front cel already has the flower on her right.
	# Only the viewing side of her profile changes, never the buttoning or the bun.
	var clear_left=handed or key=="annam_b09"
	var item:Dictionary=Art.pose_key(key,facing==("left" if clear_left else "right"))
	var fixed=(interior and facing=="down" and not protagonist and tick<=0. and pose_frame<=0 and Roster.data.stationary.has(desk))
	# Counter-only cels never replace an actor who needs to move, turn
	# or take part in a scripted performance. Keep their full set in reserve.
	if fixed:
		item=Art.desk_key(desk)
		key=desk
	var horizontal:bool=facing in ["left","right"]
	var pass_num:int=floori(tick*rate)%4 if tick>0. else -1
	if pose_frame>=-1:pass_num=pose_frame%4 if pose_frame>=0 else -1
	var go:bool=pass_num in [1,3]
	var other_boot:=pass_num==3 and not horizontal and Art.round_walkers and Art.ROUND.data.stride.has(key)
	if other_boot:item=Art.pose_key(key,false,true)
	var pos:int=int(item.first)+(4 if horizontal else (2 if facing=="up" else 0))+int(go)
	var tex_name:String=item.sheet
	var frames:Array=Art.pose_rects(tex_name)
	var spr:=Art.atlas(tex_name,pos,frames)
	if spr==null:return
	var child
	var tint:Color=actor.self_modulate
	if not nodes.has(actor):
		child=Body.new()
		child.name="HandPainted"
		child.use_parent_material=true
		child.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		actor.add_child(child,false,Node.INTERNAL_MODE_BACK)
		nodes[actor]={"sprite":child,"stamp":0,"color":tint}
	else:child=nodes[actor].sprite
	nodes[actor].stamp=frame
	if tint.a>.0:
		nodes[actor].color=tint
		actor.self_modulate=Color(tint,0.)
	else:tint=nodes[actor].color
	var height:float=(16.87 if protagonist else 16.16) if interior else (35.8 if protagonist else 33.8)
	if key in ["sumi","japan_host","ming_matron","joseon_woman"]:height*=.952
	if key=="otto":height*=1.028
	var foot:Vector2=Vector2.ZERO if interior else actor.size*Vector2(.5,1.)
	if interior: tint*=Art.tint(phase).lerp(Color.WHITE,.7)
	var flip:bool=facing=="right" if horizontal else (((pass_num==3) and not other_boot)!=handed)
	child.silhouette=key
	child.image_number=pos
	child.show_pose(spr,foot,height+(.13 if go else 0.),float(frames[pos][4]),flip,tint,interior,-1,int(frames[pos][5]),handed and not horizontal)
	uses[key]=true
func _revert(actor):
	var child=nodes[actor].sprite
	if is_instance_valid(child):
		child.hide()
		child.queue_free()
	if is_instance_valid(actor):actor.self_modulate=nodes[actor].color
	nodes.erase(actor)
func dispose():
	for actor in nodes.keys():_revert(actor)
func update(host, street, stage, daylight):
	phase=daylight
	frame+=1
	captain=str(host.game.captain_id)
	Art.captain=captain
	local=Wardrobe.locale(Art.locality)
	if not NATIVE.has(local):local="iberia"
	if is_instance_valid(street):
		var u=street
		paint(u._player_sprite,captain,u.player_dir,u.walk_anim_t,false,true,-2,float(u._walk_animation.get("fps",SpriteBank.get_fps(captain))))
		for i in mini(u.npcs.size(),u._npc_nodes.size()):
			var f:String=str(u.npcs[i].get("walker",""))
			var role=resolve(f,"",i,true)
			var path=str(u.npcs[i].get("portrait","")).get_file().get_basename()
			if path.begins_with("resident_"):
				var slot=Wardrobe.body_slot(path.trim_prefix("resident_").to_int(),Art.locality)
				if slot>=0:role=NATIVE[local][slot]
				var fitted=assignment(Art.locality,str(path.trim_prefix("resident_").to_int()))
				if fitted!="":role=fitted
				if Art.round_walkers:
					var person:=Wardrobe.pedestrian(str(u.port_id),path.right(2).to_int())
					var option:String=person.get("body","")
					if Art.ROUND.data.casts.has(option):role=option
			paint(u._npc_nodes[i],role,u._npc_dirs[i],u._npc_anim_times[i],false,false,-2,SpriteBank.get_fps(f))
		for id in u._cutscene_actors:
			var actor=u._cutscene_actors[id]
			var t:float=0.
			if u._cutscene_walks.has(id):t=u._cutscene_walks[id].elapsed
			paint(actor.node,resolve(actor.sprite_id,id,-1,false),actor.facing,t,false,false,-2,SpriteBank.get_fps(actor.sprite_id))
	if is_instance_valid(stage):
		var index:int=0
		for id in stage._actors:
			var row=stage._actors[id]
			var desk=costume_at(Art.locality,id) if not FIXED.has(id) else ""
			paint(row.sprite,resolve(str(row.sprite_id),id,index,false),row.facing,row.walk_time,true,id=="captain",row.pose_frame,14.981,desk)
			index+=1
	for actor in nodes.keys():
		if nodes[actor].stamp!=frame or not is_instance_valid(actor):_revert(actor)
