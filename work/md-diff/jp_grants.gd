extends SceneTree
# Controlled facilities, not standalone campaign clears.
const G=preload("res://joao_opening.gd")
var total:=0
var failed:=0
func check(b:bool,why:String)->bool:
	total+=1
	if not b:
		print("FAIL ",why)
		failed+=1
	return b

func _initialize()->void:
	for row in [["ernst",7,"contract",15,5000],["otto",5,"commission",25,300],
			["pietro",7,"sponsor",14,5000],["ali",1,"tavern",9,1000],["ali",8,"bank",3,1000]]:
		visit(row)
	print("Grant checks ",total," failures ",failed)
	quit(int(failed!=0))

func visit(row:Array)->void:
	var g:=G.new()
	var hero:String=row[0]
	var scene:String=row[2]
	g.call("start_"+hero)
	g.seville_tick=24
	if hero=="ali":
		g.ali.stage=G.Ali.SUBSCRIPTIONS
		g._commissioned=true
	elif hero=="pietro":
		g.pietro.stage=G.Pietro.SPONSOR
		g._ship=true
		g._commissioned=true
		g._departed=true
		g.location=str(G.TOWN_IDS.find_key(0))
		g._sailors=20
	var slot:int=row[1]
	if not check(g.act("door_%d"%slot) and g.get(hero).scene==scene,"entry "+scene+" "+g.location):return
	var grant:int=row[4]
	for i in 45:
		var story:Variant=g.get(hero)
		if story.scene.is_empty():break
		var pos:String=scene+" "+str(i)
		var expected:=grant if i>=int(row[3]) else 0
		if scene=="bank" and i>=12:expected+=1000
		check(story.page==i and g.balance==expected,pos+" cash "+str(g.balance))
		var data:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
		var copy:=G.new()
		if not check(copy.restore(data),pos+" restore"):return
		if i==int(row[3]) and hero!="ali":
			var bad:=data.duplicate(true)
			bad[hero].page=0
			check(not G.new().restore(bad),pos+" premature credit")
		if i==int(row[3])+1 and scene in ["contract","sponsor","bank"]:
			var legacy:=data.duplicate(true)
			legacy[hero].page-=1
			legacy[hero].erase(scene+"_split")
			legacy.erase("opening_grant_paid")
			if hero!="ali":legacy.balance=0
			var old:=G.new()
			check(old.restore(legacy) and old.get(hero).page==i,pos+" old page")
			for n in 30:
				if old.get(hero).scene.is_empty():break
				if not old.act(hero+"_next"):break
			check(old.balance==(grant*2 if scene=="bank" else grant),pos+" legacy receipt")
		if not check(copy.balance==g.balance and copy.get(hero).page==i and copy.act(hero+"_next"),pos+" next"):return
		g=copy
	check(g.balance==(grant*2 if scene=="bank" else grant) and not g._opening_grant_paid and g.get(hero).scene=="",scene+" settled")
