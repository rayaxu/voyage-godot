extends SceneTree
const Game=preload("res://joao_opening.gd")
const Stage=preload("res://east_stage.gd")
const Ending=preload("res://epilogue_view.gd")
var readings:=0
func _initialize():
	run.call_deferred()

func _dock(g,step:int,part:=false)->void:
	g.east.step=step
	g.east.armada=g.captain_id=="ming" and step>=10
	g.east.first_choice=0 if part else -1
	g.east.choices="0".repeat(step)
	g._departed=true
	var scene:Dictionary=g.east.current(g)
	g.regional_id=int(scene.port)
	g.location="regional_pier"
	if g.regional_id==0:g.location="street"
	if scene.has("slot"):
		g.location=str(Game.TOWN_IDS.find_key(g.regional_id))+"_room"
		g.seville_slot=int(scene.slot)
		g.seville_tick=20
	g.east.ming_briefed=false
	g.east.ming_sortie=false
	if scene.get("battle","")=="ming1":
		g.balance=30000
		assert(g.east.finish_muster(g) and g.east.begin_escort(g))
	assert(g.east.ready(g))

func _reading(g,s:Dictionary,pick:int)->void:
	for lines in [s.lines,s.after[pick]]:
		for z in lines:
			assert(not z[2].begins_with("#") and not "/" in z[2])
			assert(Stage.ROLES.has(z[0]) and z[2].length()<=36)
			readings+=1
	assert(g.east.bonds.finish(g,s.bond_index,pick))
	assert(not g.east.bonds.finish(g,s.bond_index,pick))

func paths(id:String)->void:
	var g:=Game.new()
	g.start_east(id)
	var story:Array=g.east.bonds.BOOK.data[id]
	var endings:={}
	for n in 1<<story.size():
		g.east.bonds.path=""
		for j in story.size():
			_dock(g,story[j].step,story[j].get("part",false))
			assert(g.east.bonds.pending(g))
			var scene:Dictionary=g.east.bonds.scene_data(g)
			assert(scene.bond_index==j and not scene.flashback)
			_reading(g,scene,(n>>j)&1)
			assert(g.east.bonds.notes(id).size()==j+1)
			assert(not g.east.bonds.pending(g))
			var next:=Game.East.new()
			assert(next.restore(id,JSON.parse_string(JSON.stringify(g.east.save_state()))))
			assert(next.bonds.path==g.east.bonds.path)
			var prior=next.save_state()
			prior.bonds+="1"
			assert(not Game.East.new().restore(id,prior))
		var outcome:String=g.east.bonds.closing(id)
		assert(not outcome.is_empty())
		endings[outcome]=true
	assert(endings.size()==4)
	for closing in endings:
		var panel:=Ending.new()
		panel.captain=id
		panel.closing=closing
		root.add_child(panel)
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel.skip_scene()
		panel.advance(10)
		assert(not panel.portrait.visible and panel.caption.text!=closing)
		panel.skip_scene()
		panel.advance(6)
		assert(panel.portrait.visible and panel.portrait.texture and panel.caption.text==closing)
		assert(panel.portrait.get_rect().end.x<panel.caption.position.x and panel.caption.position.y>0)
		panel.skip_scene()
		assert(panel.seconds==78 and not panel.portrait.visible and not panel.caption.visible)
		panel.free()
	var legacy=g.east.save_state()
	legacy.erase("bonds")
	assert(g.east.restore(id,legacy))
	for i in story.size():
		var s:Dictionary=g.east.bonds.scene_data(g)
		assert(s.flashback==(story[i].step<g.east.step))
		_reading(g,s,1)
	assert(not g.east.bonds.pending(g))
	print("BONDS ",id," ",1<<story.size()," paths, ",endings.size()," endings")

func blocking(id:String)->void:
	var g:=Game.new()
	g.start_east(id)
	var count:=0
	for pick in 2:
		g.east.bonds.path=""
		var checkpoints:=[]
		for step in g.east.BOOK.data[id].size():
			checkpoints.append([step,false])
			if g.east.BOOK.data[id][step].has("continuation"):checkpoints.append([step,true])
		for point in checkpoints:
			_dock(g,point[0],point[1])
			var stages:=[g.east.scene_data(g)]
			if not g.east.encounter(g).is_empty():stages.append(g.east.approach(g))
			if g.east.bonds.pending(g):
				var act=g.east.bonds.scene_data(g)
				stages.append(act)
				_reading(g,act,pick)
			for s in stages:
				var panel:=Stage.new()
				panel.setup(s)
				root.add_child(panel)
				while panel.index<panel.scene.lines.size():
					panel._process(1.7)
					assert(panel.room and panel.face.texture)
					if s.get("alt_faces",[]).any(func(k):return int(k)==panel.index):
						assert(panel.face.texture is AtlasTexture and panel.face.texture.atlas.resource_path.ends_with("east_expressions.png"),panel.speaker+" "+panel.text.text)
					if panel.place=="rain" and panel.scene.get("port",-1)==50:assert(panel.water.canoe)
					if panel.place in Stage.SEAS:
						assert(panel.actors.is_empty())
					else:
						assert(Stage.MARKS.has(panel.place))
						assert(panel.actors.size()<=Stage.MARKS[panel.place].size())
						for key in panel.actors:
							var p:Vector2=panel.actors[key].pos
							if panel.deciding:assert(p.y<panel.choice_y or p.y-32>panel.choice_y+81,"covered "+panel.place)
							var local:Vector2=(p-Vector2(480,221)+panel.room.get_size())/2
							assert(local.x>=8 and local.y>=16 and local.x<panel.room.get_width()-8 and local.y<panel.room.get_height()-1,"outside "+panel.place+" "+str(local))
							for peer in panel.actors:
								if peer!=key:assert(p.distance_to(panel.actors[peer].pos)>=32,"overlap "+panel.place)
						if panel.place=="lantern":
							assert(panel.water.boats.is_empty())
							assert(panel.lamp_cue>=0)
							assert(panel.lift==(0.0 if panel.index<panel.lamp_cue else 1.0))
						if panel.place=="tavern" and s.has("bond_index") and s.step in [6,8]:
							assert(not panel.actors.has("李光缙"))
					count+=1
					if panel.deciding:panel._choose(pick)
					else:panel.next()
				panel.free()
	print("BLOCKING ",id," ",count," cues")

func run()->void:
	for id in ["ming","urano"]:
		paths(id)
		blocking(id)
	print("EAST_BONDS_OK ",readings)
	quit()
