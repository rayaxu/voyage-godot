extends SceneTree
const Sea=preload("res://lisbon_sea.gd")
const G=preload("res://joao_opening.gd")
const Motion=preload("res://jp_sea_motion.gd")
func _initialize(): call_deferred("run")
func run():
	for name in ["pietro","catalina","otto","otto-return"]:
		var h:String=name.get_slice("-",0)
		var back:bool=name=="otto-return"
		var base=get_script().resource_path.get_base_dir()
		var order=JSON.parse_string(FileAccess.get_file_as_string(base.path_join("jp_prefixes/"+h+"/weather_input.json")))
		if back:order=order.return_trip
		var wind:Array=order.wind
		var exp=JSON.parse_string(FileAccess.get_file_as_string(base.path_join("jp_passage_cases/"+name+"-positions.json")))
		var g:=G.new()
		g.call("start_"+h)
		g._ship=true
		g._commissioned=true
		g._sailors=150 if back else (120 if h=="catalina" else 20)
		g.configure_campaign_flagship("bacchus" if back else ("rebellion" if h=="catalina" else "coastal_caravel"))
		if h=="catalina":
			g.cargo["31"]=10
		if back or h=="catalina":
			g._fleet_ammo=50
			g._yard_fittings["flagship"]={"gun_kind":"culverin"}
		var sea:=Sea.new()
		sea.voyage_model=g
		root.add_child(sea)
		sea.set_physics_process(false)
		sea._ship=G.Harbors.berth(1 if h=="catalina" or back else (29 if h=="otto" else 8))
		if back:
			sea.depart_from("seville",[1,142,374,32,56])
		var docked:=[false]
		sea.returned_to_lisbon.connect(func():docked[0]=true)
		sea.arrived.connect(func(port):docked[0]=port=="seville")
		var port:=1 if h=="otto" else 0
		begin(sea,int(order.get("first",port)))
		sea._raise_sails()
		var loads:=0
		for i in wind.size():
			if i==int(order.get("renew_at",-1)):begin(sea,port)
			var weather=int(wind[i][0])
			g.sailing_weather.direction=weather>>3
			g.sailing_weather.strength=weather&7
			g.sailing_weather.current=int(wind[i][1])
			g._water_tenths=(758-121*int(i/48)) if h=="catalina" else (158-21*int((i+1)/48))
			# Isolated kinematics only. The full campaign driver tests depletion.
			if h=="otto":g._water_tenths=(1698-151*int(i/48)) if back else (179-21*int((i+37)/48))
			g._food_tenths=g._water_tenths
			for j in 8:
				sea._step_chart_order(1.0/60.0)
				if j==3 and i%7==2:
					var saved=JSON.parse_string(JSON.stringify(sea.ship_state()))
					sea._cancel_destination()
					if not sea.restore_ship(saved) or sea._chart_course==null:
						print("FAIL restore ",h," ",i," ",saved)
						quit(1)
						return
					loads+=1
			var r=exp[i+1]
			if Motion.encode(sea._ship)!=Vector4i(r[0],r[1],r[2],r[3]) or docked[0]!=(i==wind.size()-1):
				print("FAIL motion ",h," ",i," ",sea.ship_state()," expected ",r," docked ",docked)
				quit(1)
				return
		print(name," positions ",wind.size()," mid-pulse restores ",loads)
		sea.free()
	quit()

func begin(sea:Sea,port:int):
	sea._destination=G.Harbors.berth(port)
	sea._auto_dock_port_id=port
	sea._sailing_to_point=true
	sea._start_chart_order(port,sea._destination)
