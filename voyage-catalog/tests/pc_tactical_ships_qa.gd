extends SceneTree
## Only battle-map tokens. The yard and the player's fleet book have individual pictures.
const Icons := preload("res://md_battle_tiles.gd")
const Base := preload("res://data/native_shipyard.json")
const Regional := preload("res://regional_ships.gd")
const Probe := preload("res://tests/jp_interception_qa.gd")
const STOCK_GROUPS := [[0,1,2,3,4,5,6,7,8,9,11,12,13,14,17],[10,15,16],[18,19,21,23,24],[20,22]]
var checks := 0
var failure := 0
var rows := []
var frames := {}

func expect(ok: bool, note: String) -> void:
	checks += 1
	if ok: return
	failure += 1
	if failure < 8: push_error(note)

func _initialize() -> void:
	var names := {}
	var counts := [0,0,0,0]
	for family in STOCK_GROUPS.size():
		for slot in STOCK_GROUPS[family]:
			var m: Dictionary = Base.data.models[slot]
			expect(Icons.family(m.id)==family, "MD class %d" % slot)
			names[m.id] = m.name
			register(m, "md", names, counts)
	print("MD stock counts ",counts)
	for id: String in Regional.entries:
		var spec: Dictionary = Regional.entries[id]
		names[id]=spec.name
		if spec.has("base_id"):
			expect(Icons.family(id)==Icons.family(spec.base_id),"campaign variant diverges from parent "+id+" "+spec.name)
		register(spec,"special" if spec.has("base_id") else "regional",names,counts)
	expect(rows.size()==74,"full stock and local catalogue")
	expect(frames.size()==48,"8 sides/groups with 6 directions")
	for id: String in Icons.ALIASES:
		expect(Icons.family(id)==Icons.family(Base.data.models[Icons.ALIASES[id]].id),"legacy "+id)
	for slot in range(1,11):
		for friend in [false,true]:
			var flag := Icons.number(slot,friend)
			expect(flag!=null and flag.get_size()==Vector2(8,8),"number "+str(slot))
	expect(Icons.number(0,false)==null and Icons.number(11,true)==null,"out of range falls back")
	expect(Icons.hull("unknown",2,true)==null and Icons.hull("barcha",6,true)==null,"unsupported name/facing")
	var before := Probe.make_battle()
	var snapshot := before.snapshot()
	var fleet: Array = snapshot.player_fleet + snapshot.enemy_fleet
	for i in fleet.size():
		var key := str(fleet[i].type)
		print("DEPLOY ",i," ",key," class ",Icons.family(key)," face ",snapshot.courses[i])
		expect(Icons.family(key)>=0 and snapshot.courses[i] in range(6),"assigned "+key)
	var saved := JSON.parse_string(JSON.stringify(before.save_state())) as Dictionary
	var after := Probe.make_battle()
	expect(after.restore_state(saved) and after.snapshot().courses==snapshot.courses,"directions carried over")
	if "--images" in OS.get_cmdline_user_args():
		var file := FileAccess.open("user://tactical.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(rows))
		file.close()
		for key: String in frames:
			var image: Image = frames[key]
			expect(image.save_png("user://"+key+".png")==OK, "write "+key)
		var water: Image = Icons.sea().get_image()
		expect(water.save_png("user://waves.png")==OK, "surface")
	print("TACTICAL_SHIPS ",rows.size()," groups ",counts," headings ",frames.size()," ",checks," checks FAILURES: ",failure)
	quit(0 if failure==0 else 1)


func register(m: Dictionary, source: String, names: Dictionary, totals: Array) -> void:
	var index := Icons.family(m.id)
	if index<0 or index>3:
		expect(false,"unknown "+m.id)
		return
	totals[index] += 1
	expect(Icons.family(m.name)==index,"names "+m.name)
	rows.append([m.id,m.name,index,source,names.get(m.get("base_id",""),"")])
	for friend in [true,false]:
		for face in 6:
			var image := Icons.hull(m.id,face,friend).get_image()
			var rect := image.get_used_rect()
			var tag := "class_%d_%s_%d"%[index,"ally" if friend else "enemy",face]
			expect(image.get_size()==Vector2i(16,16) and rect.size.x>=9 and rect.size.y>=9,"silhouette "+m.name+" "+tag+" "+str(rect))
			if frames.has(tag):
				expect(frames[tag].get_data()==image.get_data(),"same plate "+m.name+" "+tag)
			else:frames[tag]=image
