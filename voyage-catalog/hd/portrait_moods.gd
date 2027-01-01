extends RefCounted
## Illustration direction only. No dialogue text, authored pixel poses,
## choice indices, animation clock or state in a save depend on this table.
const CUES=preload("res://hd/portrait_cues.json")
static func resolve(scene:Dictionary,index:int,speaker:String,action:String)->String:
	if scene.has("bond_index") or scene.get("return_visit",false):return ""
	var chapter:String=scene.get("voyage_key","")
	if chapter.is_empty():return ""
	var section:="/before" if scene.get("approach",false) else ("/extra" if scene.get("second_port",false) else "/main")
	var beat:Array=CUES.data.get(chapter+section,{}).get(str(index),[])
	if beat.size()!=3 or beat[0]!=speaker or beat[1]!=action:return ""
	return beat[2]
