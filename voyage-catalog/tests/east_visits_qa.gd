extends "res://tests/merchant_raids_qa.gd"

const Visits := preload("res://east_visits.gd")

func dock(g, port:int) -> void:
	g.location=str(Game.TOWN_IDS.find_key(port))
	g.seville_slot=-1
	g.seville_tick=20

func ready_original(g,id:String) -> void:
	match id:
		"joao":g.nagasaki.stage=Game.Nagasaki.COMPLETE
		"ali":g.ali.stage=Game.Ali.REPAY_VENICE
		"pietro":g.pietro.stage=Game.Pietro.MEDAL_OFFER
		"ernst":g.ernst.stage=Game.Ernst.SURVEYING
		"catalina":g.campaign.stage=Game.Catalina.WARRANT
		"otto":g.otto.stage=Game.Otto.ROYAL_ORDER

func originals() -> void:
	for id in Visits.RECORDS:
		var g=voyage()
		g.captain_id=id
		var record:Dictionary=Visits.RECORDS[id]
		dock(g,record.port)
		assert(Visits.entry(g).is_empty(),id+" visible ahead of main story")
		ready_original(g,id)
		assert(Visits.entry(g).id==id)
		g.nagasaki.scene="request"
		assert(Visits.entry(g).is_empty(),id+" interrupts original event")
		g.nagasaki.scene=""
		var standing: int=g.diplomacy.standing(Game.Court.JAPAN if id=="catalina" else Game.Court.MING)
		assert(not Visits.complete(g,id,0).is_empty())
		assert(Visits.history(g).size()==1)
		assert(Visits.entry(g).is_empty() and Visits.complete(g,id,1).is_empty())
		assert(g.east.meetings["visit/"+id]==0)
		assert(g.diplomacy.standing(Game.Court.JAPAN if id=="catalina" else Game.Court.MING)>standing)
	print("SIX_OPTIONAL_VISITS_OK")

func reciprocal() -> void:
	var g:=Game.new()
	g.start_east("ming")
	dock(g,99)
	assert(Visits.entry(g).is_empty())
	g.east.step=4
	g.east.choices="0000"
	for id in Visits.RECORDS:
		var record:Dictionary=Visits.RECORDS[id]
		dock(g,record.port)
		var visit:=Visits.entry(g)
		assert(visit.id==id and visit.lines.size()==record.lines.size()+1)
		assert(not Visits.complete(g,id,1).is_empty())
		g=resume(g)
		assert(Visits.entry(g).is_empty() and g.east.meetings["visit/"+id]==1)
	assert(Visits.history(g).size()==6)
	var japan:=Game.new()
	japan.start_east("urano")
	dock(japan,1)
	assert(Visits.entry(japan).is_empty())
	japan.east.step=5
	japan.east.choices="00000"
	assert(Visits.entry(japan).id=="catalina")
	japan.merchant_board.state.start=-1
	assert(Visits.entry(japan).is_empty())
	print("RECIPROCAL_SAVE_DEDUP_OK")

func panel() -> void:
	var g:=Game.new()
	g.start_east("ming")
	dock(g,29)
	var view:=View.new()
	view.game=g
	view.page="play"
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view._open_voyage_log()
	await process_frame
	var button:=view._port_popup.find_child("EastVisitButton",true,false) as Button
	assert(button!=null)
	button.pressed.emit()
	await process_frame
	assert(is_instance_valid(view._east_visit_layer) and not is_instance_valid(view._port_popup))
	var escape:=InputEventAction.new()
	escape.action=&"ui_cancel"
	escape.pressed=true
	view._input(escape)
	await process_frame
	assert(not is_instance_valid(view._east_visit_layer) and g.east.meetings.is_empty())
	button=view._port_popup.find_child("EastVisitButton",true,false) as Button
	assert(button!=null)
	button.pressed.emit()
	await process_frame
	var stage=view._east_visit_layer.get_child(0)
	assert(stage.name=="EastStage" and stage.room!=null)
	for line in stage.scene.lines.size()-1:
		stage.next()
	stage._choose(1)
	stage.next()
	await process_frame
	assert(not is_instance_valid(view._east_visit_layer))
	assert(view._port_popup.name=="VoyageLogPanel")
	assert(view._port_popup.find_child("EastVisitButton",true,false)==null)
	assert(g.east.meetings["visit/otto"]==1)
	view.queue_free()
	await process_frame
	print("VISIT_FULL_SCREEN_OK")

func run():
	originals()
	reciprocal()
	await panel()
	quit()
