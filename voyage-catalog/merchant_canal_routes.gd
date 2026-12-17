extends RefCounted

# Preserve the two local routes used by older ships at sea. Longer sailings
# retain the waterway selected on their day of departure.
const Canals=preload("res://canal_projects.gd")
const Chart=preload("res://canal_chart.gd")
const Harbors=preload("res://md_harbors.gd")
const Pursuit=preload("res://sea_pursuit.gd")
const SERVICE={
	2:[[18,75],[5,75],[18,72],[22,74]],
	3:[[19,77],[16,75],[21,74]],
	10:[[75,18],[72,18],[77,19],[74,22]],
	6:[[47,46],[46,47],[44,46],[51,43],[43,51],[46,44]],
}
static var tracks:={}

static func passage(a:int,b:int,mask:=3)->int:
	return Chart.passage(a,b,mask)

static func path(a:int,b:int,gate:=-1)->Array:
	if gate<0:gate=passage(a,b)
	if gate==0 or passage(a,b,gate)!=gate:return []
	var key:=Vector3i(a,b,gate)
	if tracks.has(key):return tracks[key]
	var points:Array[Vector2i]
	if [a,b] in [[18,75],[75,18],[47,46],[46,47]]:
		var planner:=Pursuit.new()
		planner.terrain.sync_canals(gate)
		var start:=Vector2i(Harbors.berth(a))
		points=planner._find_route(start,Vector2i(Harbors.berth(b)))
		if points.is_empty():return []
		points.append(start)
		points.reverse()
	else:
		points=Chart.trade(a,b,gate)
	if points.size()!=Chart.distance(a,b,gate)+1:return []
	# A bounded cache of active tracks, never a world grid per company.
	if tracks.size()>=96:
		var old:Vector3i=tracks.keys().front()
		tracks.erase(old)
		tracks.erase(Vector3i(old.y,old.x,old.z))
	tracks[key]=points
	var reverse:=points.duplicate()
	reverse.reverse()
	tracks[Vector3i(b,a,gate)]=reverse
	return points

static func active(g,a:int,b:int)->int:
	return passage(a,b,g.canal_mask())

static func lane(zone:int,tick:int,mask:int)->Dictionary:
	if not SERVICE.has(zone) or not mask:return {}
	var phase:=int({2:1,3:2,10:3,6:0}[zone])
	if tick%4!=phase:return {}
	var routes:Array=SERVICE[zone]
	var pair:Array=routes[(tick/4)%routes.size()]
	var a:=int(pair[0])
	var b:=int(pair[1])
	var flag:=passage(a,b,mask)
	if flag==0:return {}
	return {"source":a,"to":b,"distance":Chart.distance(a,b,flag),"passage":flag}

static func pose(a:int,b:int,fraction:float,gate:=-1)->Dictionary:
	var points:=path(a,b,gate)
	if points.size()<2:return {}
	var offset:=clampf(fraction,0,1)*(points.size()-1)
	var i:=mini(floori(offset),points.size()-2)
	var here:=Vector2(points[i])
	var step:=Vector2(points[i+1])-here
	step.x=wrapf(step.x,-1080,1080)
	var pos:=here+step*(offset-i)
	pos.x=wrapf(pos.x,0,2160)
	return {"position":pos,"heading":step}

static func name_at(g,a:int,b:int)->String:
	match active(g,a,b):
		Canals.SUEZ:return "苏伊士运河"
		Canals.PANAMA:return "巴拿马运河"
		3:return "苏伊士、巴拿马两河"
	return ""

static func announced(b,game,before:int,after:int)->void:
	for id in game.canal_projects.deadlines:
		var when:=int(game.canal_projects.deadlines[id])
		if before>=when or after<when:continue
		var project:Dictionary=Canals.PROJECTS[id]
		var ports:=[int(project.port),int(project.other_port)]
		var text:="%s通航。%s与%s之间的商船从下一航次起可走水道。"%[project.name,b.Map.data[ports[0]].name,b.Map.data[ports[1]].name]
		b._note(text)
		b.World.flash(b,game,when,text)
