extends SceneTree
const Game=preload("res://joao_opening.gd")
const Cat=preload("res://catalina_story.gd")
const Otto=preload("res://otto_story.gd")
const Ali=preload("res://ali_story.gd")
const Pietro=preload("res://pietro_story.gd")
var failures:=0
var checks:=0
func _initialize():go.call_deferred()
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func go():
	var g=Game.new()
	g.start_ali()
	g.economy.grant_trade_fame(500)
	g.chart.fame=40500
	var ports=[94,122]+range(130,146)
	for p in ports:
		var a=Ali.new()
		a.enter(p,3,g)
		var b=Otto.new()
		b.stage=Otto.MARKET
		b.enter(p,0,g)
		var c=Cat.new()
		c.stage=Cat.FOREIGN_INN
		c.enter(p,1,g)
		var d=Pietro.new()
		d.stage=Pietro.ZIPANG_MESSAGE
		d.enter(p,3,g)
		for instance in [a,b,c,d]:
			var saved=JSON.parse_string(JSON.stringify(instance.save_state()))
			var other=instance.get_script().new()
			var label="%d %s"%[p,instance.scene]
			var field="scene_port" if instance==c else "port"
			expect(not instance.scene.is_empty() and saved[field]==p,label+" trigger")
			expect(other.restore(saved) and other.scene==instance.scene and other.scene_port==p,label+" load")
			for bad in [-2,100,121,123,129,146,999,130.5,"130",null]:
				var broken=saved.duplicate(true)
				broken[field]=bad
				expect(not instance.get_script().new().restore(broken),label+" refused "+str(bad))
			var wrong=saved.duplicate(true)
			wrong.slot=99
			expect(not instance.get_script().new().restore(wrong),label+" slot")
	var tested:=0
	for p in ports:
		g=Game.new()
		g.start_ali()
		g.generate_new_treasure_layout(2222)
		g.seville_tick=18
		for slot in [2,1,3,8,2,6]:
			expect(g.act("door_"+str(slot)),"visit "+str(slot))
			for i in 100:
				if g.ali.scene.is_empty():break
				expect(g.act(g.ali.actions()[0].id),"advance")
			if slot!=6 and g.location.ends_with("_room"):expect(g.act("to_street"),"leave")
		expect(g.company_action("register"),"register")
		expect(g.act("to_street"),"leave guild")
		g.economy.grant_trade_fame(500)
		g.location=Game.TOWN_IDS.find_key(p)
		if not g.facility_steps().has(3):
			print("NO PIER ",p)
			continue
		var ok=g.act("door_3")
		var save=JSON.parse_string(JSON.stringify(g.to_save()))
		var resume=Game.new()
		expect(ok and g.ali.scene=="notice","pier "+str(p))
		if not resume.restore(save):
			expect(false,"game restore "+str(p))
			continue
		expect(resume.ali.scene=="notice" and resume.current_port_id()==p,"active "+str(p))
		expect(resume.act("ali_next") and g.act("ali_next") and resume.ali.save_state()==g.ali.save_state(),"advance "+str(p))
		tested+=1
	# These three fixtures isolate scene restore. The stage and current town
	# are assigned for coverage and are not a continuous voyage.
	for captain in ["otto","catalina","pietro"]:
		for p in ports:
			g=Game.new()
			g.call("start_"+captain)
			g.generate_new_treasure_layout(2222)
			g._active_visit={}
			g._ship=true
			g._commissioned=true
			g._sailors=20
			g.seville_tick=18
			g.location="istanbul_room"
			g.seville_slot=6
			var field="campaign" if captain=="catalina" else captain
			var instance=g.get(field)
			instance.scene=""
			instance.page=0
			instance.scene_port=-1
			instance.scene_slot=-1
			instance.stage={"otto":Otto.MARKET,"catalina":Cat.FOREIGN_INN,"pietro":Pietro.ZIPANG_MESSAGE}[captain]
			if captain=="pietro":g.chart.fame=40500
			var label=captain+" "+str(p)
			expect(g.company_action("register"),label+" register")
			g.location=Game.TOWN_IDS.find_key(p)
			var slot={"otto":0,"catalina":1,"pietro":3}[captain]
			if not g.facility_steps().has(slot):
				expect(p==122 and slot in [0,1],label+" unexpected missing door")
				continue
			expect(g.act("door_"+str(slot)) and not instance.scene.is_empty(),label+" door")
			var save=JSON.parse_string(JSON.stringify(g.to_save()))
			var resumed=Game.new()
			if not resumed.restore(save):
				expect(false,label+" load")
				continue
			var scene=resumed.get(field)
			expect(scene.scene==instance.scene and scene.scene_port==p,label+" location")
			var next_action=g.actions()[0].id
			expect(resumed.act(next_action) and g.act(next_action) and scene.save_state()==instance.save_state(),label+" advance")
			save.seville_slot=8
			expect(not Game.new().restore(save),label+" mismatched slot")
			tested+=1
	expect(tested>=70,"incomplete game restores")
	print("STORY_TOWNS ",checks," checks ",tested," full saves ",failures," failures")
	quit(0 if failures==0 else 1)
