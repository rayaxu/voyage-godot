extends RefCounted
## Parallel journal. Main scene numbers and their choice offsets never move.
const BOOK=preload("res://data/east_bonds.json")
var path:=""

func restore(id:String,chapter:int,raw:Variant,second:=false)->bool:
	if not raw is String or raw.length()>BOOK.data.get(id,[]).size():return false
	for n in raw.length():
		if BOOK.data[id][n].step==chapter and BOOK.data[id][n].get("part",false) and not second:return false
		if raw[n] not in ["0","1"] or int(BOOK.data[id][n].step)>chapter:return false
	path=raw
	return true

func pending(g)->bool:
	if g.east.Armada.ready(g):return false
	var story:Array=BOOK.data.get(g.captain_id,[])
	if path.length()>=story.size() or not g.east.ready(g):return false
	var next:Dictionary=story[path.length()]
	return next.step<g.east.step or (next.step==g.east.step and (not next.get("part",false) or g.east.first_choice>=0))

func scene_data(g)->Dictionary:
	if not pending(g):return {}
	var story:Array=BOOK.data[g.captain_id]
	var s:Dictionary=story[path.length()].duplicate(true)
	s.bond_index=path.length()
	s.bond_key=g.captain_id+"_b"+str(int(s.step))
	if s.get("part",false):s.bond_key+="_return"
	s.flashback=int(s.step)<g.east.step
	var chapter:Dictionary=g.east.BOOK.data[g.captain_id][int(s.step)]
	s.port=int(chapter.continuation.port if s.get("part",false) else chapter.port)
	var memory:={}
	for i in path.length():memory[int(story[i].step)]=int(path[i])
	for lines in [s.lines,s.after[0],s.after[1]]:
		for line in lines:
			var body:String=line[2]
			if body.begins_with("#"):
				var n:=1
				while n<body.length() and body[n].is_valid_int():n+=1
				var at:=int(body.substr(1,n-1))
				line[2]=body.substr(n).split("/")[memory[at]]
	return s

func finish(g,index:int,choice:int)->bool:
	if index!=path.length() or choice not in [0,1] or not pending(g):return false
	path+=str(choice)
	return true

func notes(id:String)->Array[String]:
	var entries:Array[String]=[]
	for n in path.length():
		var s:Dictionary=BOOK.data[id][n]
		entries.append("· %s　%s"%[s.title,s.results[int(path[n])]])
	return entries

func closing(id:String)->String:
	if path.is_empty() or path.length()!=BOOK.data.get(id,[]).size():return ""
	var together:=path[-2]=="0"
	var first:=path[-1]=="0"
	if id=="ming":
		var vow:="沈棠敲起竹拍，\n光缙接了下半句。" if together else "隔海寄来的新词，\n落款仍是故友。"
		return vow+("\n榆桥酒肆的梁上，\n又挂起了旧竹拍。" if first else "\n过路人把这支曲，\n唱到了万里之外。")
	var vow:="牙买加的南窗下，\n两人安了家。" if together else "寄给伊内斯的信，\n仍以老友相称。"
	return vow+("\n灯罩的旧布，\n成了潮簿的封皮。" if first else "\n第二册潮簿，\n送到了湾北。")
