extends SceneTree
## Quanzhou's captain can stop just short of the column of the port officer.
const Stage=preload("res://rpg_stage/rpg_stage.gd")
var talks:=0

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var stage:=Stage.new()
	root.add_child(stage)
	stage.play_facility_entry("quanzhou_pier","ming",[],false,true)
	await process_frame
	stage.skip_active_walk()
	await process_frame
	stage.npc_interacted.connect(func(id,_info):
		assert(id=="port_officer")
		talks+=1)
	var captain=stage._actors["captain"]
	var origin:=Vector2(7,5)
	var faults:=0
	for controller in [true,false]:
		stage.controller_walk=controller
		for delta in [Vector2.ZERO,Vector2(-.00003,0),Vector2(.00003,0),Vector2(0,.00003),Vector2(0,-.00003),Vector2(.02,.02)]:
			captain.cell=origin+delta
			captain.facing="up"
			var before:=talks
			if not stage._confirm_free_walk() or captain.cell!=origin or talks!=before+1:
				print("MISSED ",controller," ",captain.cell)
				faults+=1
		for pos in [Vector2(6,5),Vector2(8,5),Vector2(6.9,5),Vector2(7,5.04),Vector2(7,6),Vector2(7,7),Vector2(7,8),Vector2(6.99997,5)]:
			captain.cell=pos
			captain.facing="down" if pos.x>6.99 and pos.x<7 else "up"
			var before:=talks
			if stage._confirm_free_walk() or talks!=before or captain.cell!=pos:
				print("OUT_OF_RANGE ",pos)
				faults+=1
	stage.free()
	print("COUNTER_ALIGN ",talks," of 12 accepted, 16 negatives, faults ",faults)
	quit(0 if faults==0 else 2)
