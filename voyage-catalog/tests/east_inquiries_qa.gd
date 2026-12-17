extends "res://tests/east_atlas_qa.gd"
const Play=preload("res://east_stage.gd")
var selection:=-1
func _run()->void:
	for file in Visits.Inquiries.FILES:
		var f:Dictionary=Visits.Inquiries.FILES[file]
		for pick in 2:
			var g:=setup_leg(f.captain,f.first-1)
			g.location="regional_pier"
			g.regional_id=f.port
			assert(Visits.entry(g).is_empty())
			g.east.step+=1
			g.east.choices+="0"
			g.east.choices[1 if file=="warehouse" else 2]=str(pick)
			var s:=Visits.entry(g)
			assert(s.id==file)
			var stage:=Play.new()
			selection=-1
			stage.setup(s)
			stage.finished.connect(func(i):selection=i)
			root.add_child(stage)
			for i in s.lines.size()-1:stage.next()
			assert(stage.deciding)
			stage._choose(pick)
			assert(stage.debrief and stage.text.text==s.after[pick][0][2])
			for i in s.after[pick].size():stage.next()
			assert(not stage.debrief and stage.text.text==f.results[pick])
			stage.next()
			stage.free()
			assert(selection==pick)
			assert(not Visits.complete(g,file,pick).is_empty())
			assert(Visits.complete(g,file,1-pick).is_empty())
			assert(Visits.Inquiries.FILES[file].lines.size()==10 and s.lines.size()+s.after[pick].size()==14)
			g=checkpoint(g)
			assert(Visits.history(g).size()==1 and Visits.entry(g).is_empty())
			var incorrect=Game.East.new()
			assert(not incorrect.restore("joao",{"step":0,"choices":"","meetings":g.east.meetings}))
			if file=="warehouse":
				for variant in 2:
					g.east.step=10
					g.east.armada=true
					g.east.choices="0".repeat(8)+str(variant)+"0"
					var c:=Conflict.new()
					c.setup(g,"ming_rescue")
					root.add_child(c)
					c._start()
					var battle=c._model
					assert(battle.config.transports[0][4]==(2 if pick==0 else 3))
					assert(battle.config.transports[2][5]==(4 if pick==0 else 5))
					for n in 100:
						if not battle._result.is_empty():break
						assert(battle.act(_play(battle,"ming_rescue")))
					assert(battle._result=="win" and battle.cleared==3)
					c.free()
			else:
				g.east.step=13
				g.east.choices+="0"
				assert(("旧契" if pick==0 else "五家") in g.east.scene_data(g).lines[3][2])
			print("FILE_SAVED ",file," ",pick)
	print("EAST_INQUIRIES_OK")
	quit()
