extends RefCounted

# These paths were measured against the same 2 x 2 hull mask as the player.
# Do not allocate MD commander slots or truncate nearby contacts.
const Ocean = preload("res://ocean_routes.gd")
const Canals=preload("res://merchant_canal_routes.gd")
const NAVAL_TRACKS=preload("res://data/eastern_patrol_tracks.json")
const TRACKS=preload("res://data/merchant_tracks.json")
const Terrain=preload("res://lisbon_terrain.gd")
var terrain:=Terrain.new()
var _legacy:={}

func _path(a:int,b:int) -> Array:
	var key:="%d-%d"%[a,b]
	if TRACKS.data.has(key):return TRACKS.data[key]
	if NAVAL_TRACKS.data.has(key):return NAVAL_TRACKS.data[key]
	if not _legacy.has(key):
		var harbors=preload("res://md_harbors.gd")
		var start:=Vector2i(harbors.berth(a))
		var points:=preload("res://sea_pursuit.gd").new()._find_route(start,Vector2i(harbors.berth(b)))
		points.append(start)
		points.reverse()
		_legacy[key]=points
	return _legacy[key]

func _point(pair) -> Vector2:
	return Vector2(pair[0],pair[1])

func _pose(f:Dictionary,now:float) -> Dictionary:
	if f.has("ocean"):return Ocean.pose(f,now)
	var reverse: bool = f.get("kind", "") == "expedition" and not TRACKS.data.has("%d-%d" % [int(f.source), int(f.to)])
	var path: Array
	if reverse:
		path = TRACKS.data.get("%d-%d" % [int(f.to), int(f.source)], [])
	else:
		path = Canals.path(f.source,f.to,f.passage) if f.has("passage") else _path(f.source,f.to)
	if path.size()<2:return {}
	var back:bool=now>=f.due
	var depart:int=f.get("departure",maxi(0,int(f.due)-(int(f.ready)-int(f.due))))
	var progress:float=(now-f.due)/maxf(1,f.ready-f.due) if back else (now-depart)/maxf(1,f.due-depart)
	var along_reverse: bool = back != reverse
	var offset:=clampf(1.0-progress if along_reverse else progress,0.0,1.0)*(path.size()-1)
	var at:=mini(path.size()-2,floori(offset))
	var a:=_point(path[at])
	var b:=_point(path[at+1])
	var delta:=Vector2(wrapf(b.x-a.x,-1080,1080),b.y-a.y)
	var pos:=a+delta*(offset-at)
	pos.x=wrapf(pos.x,0,2160)
	if not terrain.is_water_at(pos):pos=a
	return {"position":pos,"heading":delta.normalized()*(-1 if along_reverse else 1)}

func movements(game,subtick:float=0.0) -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	if game==null:return result
	var board=game.merchant_board
	if game.has_method("canal_mask"):terrain.sync_canals(game.canal_mask())
	var now:float=float(board.state.day)+(game.seville_tick+clampf(subtick,0,1))/48.0
	for f in board.state.fleets.values():
		if not f.has("zone") or now>=f.ready:continue
		var pose:=_pose(f,now)
		if pose.is_empty():continue
		pose.id="merchant/"+str(f.get("slot",f.id))
		pose.name=board.fleet_label(f)+" · "+str(board.registry[f.captain].name)
		pose.encounterable=not f.get("engaged",false)
		result.append(pose)
	if board.active():result.append_array(board.World.Living.movements(game,self,now))
	var convoys=game.get("trade_convoys")
	if convoys!=null:
		for leg in convoys.movements():
			if not leg.has("position"):continue
			var label: String=leg.name if leg.guard.is_empty() else "%s · %s护航"%[leg.name,leg.guard]
			result.append({"id":"convoy/"+leg.ship_id,"name":label,"position":leg.position,"type":leg.type,
				"heading":leg.heading,"own":true,"encounterable":false})
	return result
