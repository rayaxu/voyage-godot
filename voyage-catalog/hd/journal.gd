extends RefCounted
## Flashback poses mirror the order of the R35 actor sheet. Preserve the
## offsets and sorting in joao_log_tracks, even when the actors overlap.
const Actors=preload("res://hd/performers.json")
const Book=preload("res://hd/artbook.gd")
const Art=preload("res://hd/bank.gd")
const PARTS={
 "wright": "0D",
 "joao": "1U 4L 9D 22R 23r 25l 26d 33u",
 "iberia_woman": "2U 6R 7L 24D",
 "messenger": "3R 10L 11D 12r 13d",
 "quay_hand": "5U 14L 15l 16D",
 "catalina": "8U 18u 19D 27L 28l 30d",
 "iberia_man": "17U 20u 21L",
 "rocco": "29D 31U 32u 37L 39l 41R 44r 47d",
 "enrico": "34U 35u 36R 38r 40L 43l 45D 46d",
 "mekombe": "42R 48L 49D 50d 51U",
 "aksum_king": "52D 53d",
 "sakai_scholar": "54D",
 "antonio": "55R 59D",
 "princess": "56U 57R 58L 60D 61d"
}
static var poses:={}
var plates:={}
var seen={}
var traces:={}
var rounded:=true
var missing:={}
func _init():
	if poses.is_empty():
		for name in PARTS:
			for code in PARTS[name].split(" "):
				var pose:String=code[-1]
				var index=int(code.left(-1))
				var face=pose.to_upper()
				var move=int(face!=pose)
				var column=(0 if face=="D" else (2 if face=="U" else 4))+move
				poses[index]=[name,column,face=="R"]

func base(pad:CanvasItem,sheet:int,box:Rect2)->bool:
	if not Art.on:return false
	if not plates.has(sheet):
		var tex=Book.sample("memo/"+str(sheet))
		if not tex:return false
		plates[sheet]=tex
	pad.draw_texture_rect(plates[sheet],box,false)
	return true

func part(pad:CanvasItem,slot:int,dst:Rect2)->bool:
	if not Art.on or not Art.illustrated_walkers:return false
	if not poses.has(slot):return false
	var pose=poses[slot]
	if not Actors.data.casts.has(pose[0]):
		missing[pose[0]]=true
		return false
	if rounded!=Art.round_walkers:
		rounded=Art.round_walkers
		traces.clear()
	if not traces.has(slot):
		var actor=Art.pose_key(pose[0],Art.round_walkers and bool(pose[2]))
		var pos=int(actor.first)+int(pose[1])
		var all_frames=Art.pose_rects(actor.sheet)
		var patch=Art.atlas(actor.sheet,pos,all_frames)
		if patch==null:return false
		traces[slot]=[patch,float(all_frames[pos][4])]
	var tex:Texture2D=traces[slot][0]
	var x:float=traces[slot][1]
	var flip:bool=pose[2]
	var pos:Vector2=Vector2(dst.get_center().x,dst.end.y)
	var h:float=dst.size.y*(1.26 if slot in [52,53,55,59] else 1.20)
	var w:float=h*tex.get_width()/tex.get_height()
	var rect=Rect2(pos.x-(1.-x if flip else x)*w,pos.y-h,(-w if flip else w),h)
	pad.draw_set_transform(pos-Vector2(0,1),0.,Vector2(1.,.33))
	pad.draw_circle(Vector2.ZERO,h*.27,Color(.06,.039,.02,.28),true,-1.,true)
	pad.draw_set_transform_matrix(Transform2D.IDENTITY)
	pad.draw_texture_rect(tex,rect,false)
	seen[slot]=true
	return true
