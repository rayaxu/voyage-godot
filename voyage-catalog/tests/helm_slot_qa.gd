extends "res://tests/long_canal_qa.gd"
## The save menu must not turn a stopped or half-speed ship back to full sail.
func _run():
	var tested:=0
	for level in 3:
		for mode in ["drift","held","ordered","course","canal"]:
			if level==0 and mode!="drift":continue
			var game:=navigator()
			var sea:=new_ship(game)
			sea._ship=Game.Harbors.berth(0)
			sea.sail_level=level
			match mode:
				"held":sea.set_gamepad_course(Vector2.LEFT)
				"ordered":sea._ordered_course=Vector2.LEFT
				"course":sea._sail_to_port(1)
				"canal":sea._sail_to_port(85)
			if mode in ["course","canal"]:
				assert(sea._sailing_to_point and sea._canal_order==(mode=="canal"))
			var record:Dictionary=JSON.parse_string(JSON.stringify(sea.ship_state()))
			var resumed:=new_ship(game)
			if not resumed.restore_ship(record) or resumed.sail_level!=level:
				push_error(str([level,mode,resumed.sail_level]))
				quit(1)
				return
			assert(resumed._ship==sea._ship and resumed._ordered_course==sea._ordered_course)
			assert(resumed._gamepad_course.is_zero_approx())
			assert(resumed._sailing_to_point==sea._sailing_to_point)
			assert(resumed._auto_dock_port_id==sea._auto_dock_port_id)
			assert(resumed._canal_order==sea._canal_order)
			assert(JSON.parse_string(JSON.stringify(resumed.ship_state()))==record,str([record,resumed.ship_state()]))
			for bad in [-1,3,0.5,null,"1",true,[],{}]:
				var damaged:=record.duplicate(true)
				damaged.sail_level=bad
				assert(not resumed.restore_ship(damaged))
			if mode in ["ordered","course","canal"]:
				var anchored:=record.duplicate(true)
				anchored.sail_level=0
				assert(not resumed.restore_ship(anchored))
			if mode in ["held","ordered"]:
				assert(record.pending_launch and resumed._scroll_clock==null)
				for frame in 60:
					sea._step_md_clock(Vector2.LEFT,1.0/60.0)
					resumed._step_md_clock(Vector2.LEFT,1.0/60.0)
					assert(sea._ship==resumed._ship and sea._scroll_clock.save()==resumed._scroll_clock.save())
				record.erase("pending_launch")
			record.erase("sail_level")
			assert(resumed.restore_ship(record) and resumed.sail_level==2)
			if mode in ["held","ordered"]:assert(resumed._scroll_clock!=null and not resumed._scroll_clock.launching)
			sea.free()
			resumed.free()
			tested+=1
	print("HELM_SLOT_OK ",tested," sail and heading combinations, invalid and legacy banks")
	quit()
