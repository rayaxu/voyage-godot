extends SceneTree
const TestFleets:=preload("jp_clock_fleets.gd")
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Motion := preload("res://jp_sea_motion.gd")
func _initialize() -> void:
	call_deferred("_run")

func decode(row:Array) -> Vector4i:
	return Vector4i(row[0],row[1],row[2],row[3])

# $5256A has returned and the camera is scrolling. $284BE increments
# the half-hour counter only after $52750 returns. Do not count it twice.
func motion_phase(frame:Array) -> int:
	var pc:=int(frame[11])
	var scrolling:bool=pc>=0x5285a and pc<=0x529d4
	return int(frame[10])+int(scrolling or pc==0x284be)

func _run() -> void:
	var runs:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	if runs.size()!=8 or runs.any(func(track):return track.size()!=361 or track[0].size()!=13 or track.slice(1).any(func(row):return row.size()!=12)):
		push_error("Expected eight 360-frame captures including FF:A95B and 68000 PC.")
		quit(2)
		return
	var g:=Game.new()
	g._ship=true
	g._commissioned=true
	g.configure_campaign_flagship("coastal_caravel")
	g._sailors=20
	g._water_tenths=58
	g._food_tenths=58
	var errors:=0
	for i in 8:
		var sea:=Sea.new()
		root.add_child(sea)
		sea.set_physics_process(false)
		sea.voyage_model=g
		sea.sail_level=2
		sea.md_interface=true
		var track:Array=runs[i]
		# Initial countdown and half-hour are part of the input snapshot.
		# No subsequent countdown or 68000 PC is provided to the independent run.
		g.seville_tick=int(track[0][10])
		sea._anchor_seconds=(8-int(track[0][12]))/60.0
		var previous:=decode(track[0])
		sea._ship=Motion.position(previous)
		TestFleets.attach(sea,g.seville_tick,int(track[0][12]))
		var clock:=0
		var moved:=0
		var wrong:=0
		var speed:=0
		var first:=0
		var simulated:=previous
		var driven:=Sea.new()
		root.add_child(driven)
		driven.set_physics_process(false)
		driven.voyage_model=g
		driven.sail_level=2
		driven.md_interface=true
		driven._ship=sea._ship
		var synced:=previous
		var tick_errors:=0
		var ticks:=0
		for f in range(1,track.size()):
			var frame:Array=track[f]
			var observed:=decode(frame)
			g.sailing_weather.direction=int(frame[8])>>3
			g.sailing_weather.strength=int(frame[8])&7
			g.sailing_weather.current=int(frame[9])
			# FF:A95B is written after the movement subroutine. Its daily reset is not a step.
			var raw:=Game.SailingWeather.movement_units(g.sailing_knots(i))
			if motion_phase(frame)>motion_phase(track[f-1]):
				ticks+=1
				driven._pulse_helm(Vector2(Motion.DIR[i]))
				synced=Motion.encode(driven.ship_position())
			if synced!=observed:
				if tick_errors==0: print("clock diff ",i," ",f," ",synced," expected ",observed," speed ",raw,"/",frame[5])
				tick_errors+=1
			sea._step_helm(Vector2(Motion.DIR[i]),1.0/60.0)
			if Motion.encode(sea.ship_position())!=observed:
				clock+=1
				if first==0:first=f
			if previous!=observed:
				moved+=1
				if raw!=int(frame[5]):speed+=1
				var dest:=Motion.steer(simulated,i,raw,sea._terrain.is_water)
				if dest!=Motion.BLOCKED:simulated=dest
				if simulated!=observed:
					if wrong==0: print("first motion diff ",i," ",f," ",previous," ",observed," vs ",simulated," units ",raw,"/",frame[5])
					wrong+=1
			previous=observed
		print(i," ticks=",ticks," tick_diff=",tick_errors," steps=",moved," motion_diff=",wrong," speed_diff=",speed," frame_diff=",clock," first_frame=",first)
		errors+=wrong+clock+speed+tick_errors
		sea.free()
		driven.free()
	quit(int(errors!=0))
