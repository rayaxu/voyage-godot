extends SceneTree
const Game=preload("res://joao_opening.gd")
const Stage=preload("res://east_stage.gd")
var got:=-1

func _initialize():
	run.call_deferred()

func checkpoint(g,context:String):
	var copy=Game.new()
	if not copy.restore(JSON.parse_string(JSON.stringify(g.to_save()))):
		push_error("RESTORE "+context+" at "+g.location)
		quit(1)
		return g
	assert(copy.east.step==g.east.step and copy.east.choices==g.east.choices)
	return copy

func run():
	for id in ["ming","urano"]:
		for option in [0,1]:
			var g=Game.new()
			g.start_east(id)
			g.generate_new_treasure_layout(251)
			var names={}
			var scenes=0
			var lines=0
			var fights=0
			while not g.has_reached_ending():
				var s:Dictionary=g.east.current(g)
				var port=int(s.port)
				if g.location.ends_with("_room"):
					assert(g.act("back") or g.act("to_street"))
				if g.current_port_id()!=port:
					assert(not g.east.ready(g))
					# Only the passage between ports is replaced. Run the actual departure and harbor handlers.
					g.seville_tick=18
					if not g.at_supply_pier():
						assert(g.act("door_3"),"pier "+g.location)
					g._water_tenths=160
					g._food_tenths=160
					assert(g.act("sail"),"sail "+g.location)
					assert(g.act("confirm_sail"),"confirm "+g.location)
					assert(g.is_at_sea())
					var docked:bool=g.dock_regional(port) if port in Game.REGIONAL_PIERS else g.dock_foreign(str(Game.TOWN_IDS.find_key(port)))
					assert(docked,"dock "+str(port))
				if s.has("slot"):
					if g.location=="regional_pier":assert(g.act("enter_harbor_town"))
					g.seville_tick=20
					assert(not g.east.ready(g))
					assert(g.act("door_"+str(int(s.slot))),"enter "+s.hint)
				if s.get("battle", "") == "ming1":
					g.balance=Game.East.MING_FIRST_BATTLE_GOLD
					assert(g.east.finish_muster(g))
				g=checkpoint(g,id+"/"+str(g.east.step))
				if s.get("battle","")=="ming1":assert(g.east.begin_escort(g))
				assert(g.east.ready(g),"event "+str(g.east.step)+" "+g.location)
				if g.east.bonds.pending(g):
					var episode:Dictionary=g.east.bonds.scene_data(g)
					var personal:=Stage.new()
					personal.setup(episode)
					root.add_child(personal)
					for i in episode.lines.size()-1:personal.next()
					assert(personal.deciding)
					personal._choose(option)
					for i in episode.after[option].size()+1:personal.next()
					assert(personal.index==personal.scene.lines.size())
					personal.free()
					assert(g.east.bonds.finish(g,episode.bond_index,option))
					g=checkpoint(g,id+"/bond"+str(g.east.step))
					assert(g.east.ready(g) and not g.east.bonds.pending(g))
				if g.east.encounter(g)!="":fights+=1
				s=g.east.scene_data(g)
				names[s.title.get_slice("　",0)]=true
				var stage=Stage.new()
				stage.setup(s)
				got=-1
				stage.finished.connect(func(choice):got=choice)
				root.add_child(stage)
				scenes+=1
				for j in s.lines.size():
					assert(stage.index==j)
					assert(stage.face.texture!=null and stage.room!=null)
					assert(not stage.text.text.begins_with("#"))
					stage._process(.55)
					lines+=1
					if j==s.lines.size()-1 and s.has("options"):
						stage._choose(option)
					stage.next()
				if s.has("after"):
					for follow in s.after[option].size():stage.next()
				assert(got== (option if s.has("options") else 0))
				stage.free()
				assert(g.east.finish(g,got))
				if g.east.deferred:
					g=checkpoint(g,"free voyage")
					assert(not g.east.ready(g) and g.east.sign_pending)
					var legacy=g.east.save_state()
					legacy.erase("sign_pending")
					var old=Game.East.new()
					assert(old.restore(id,legacy) and old.deferred and old.sign_pending)
					legacy.sign_pending=false
					assert(not old.restore(id,legacy))
					g.seville_tick=18
					assert(g.act("door_3") if not g.at_supply_pier() else true)
					assert(g.act("sail") and g.act("confirm_sail"))
					assert(g.dock_regional(50))
					assert(g.east.ready(g))
					g=checkpoint(g,"second visit")
					assert(g.east.sign_pending and not g.east.deferred)
					var again=g.east.scene_data(g)
					assert(again.lines.size()==9 and again.lines[0][2].contains("低头"))
					assert(g.east.finish(g,0) and not g.east.sign_pending)
				print("CUE ",id," ",g.east.step," @",port)
			g=checkpoint(g,id+"/epilogue")
			assert(g.has_reached_ending() and names.size()==(13 if id=="ming" else 14) and fights==5)
			assert(not g.east.bonds.closing(id).is_empty())
			print("LINE_OK ",id," choice ",option," scenes ",scenes," lines ",lines," battle gates ",fights)
	print("EAST_ROUTES_OK")
	quit()
