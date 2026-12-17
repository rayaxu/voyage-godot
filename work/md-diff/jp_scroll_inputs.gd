extends SceneTree
const TestFleets:=preload("jp_clock_fleets.gd")
const Game:=preload("res://joao_opening.gd")
const Sea:=preload("res://lisbon_sea.gd")
const Motion:=preload("res://jp_sea_motion.gd")
func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	if rows.size()!=144:
		quit(2)
		return
	var game:=Game.new()
	game._ship=true
	game._commissioned=true
	game.configure_campaign_flagship("coastal_caravel")
	game._sailors=20
	game._water_tenths=58
	game._food_tenths=58
	var total:=0
	var cold:=0
	var initial_errors:=0
	var backup_errors:=0
	var checked:=0
	# Optional trace of both sets of transitions for timing diagnostics.
	# No expected row is used as input to the Godot clock.
	var traces: Array = []
	var dump := OS.get_cmdline_user_args().size() > 1
	var per_dir:=[0,0,0,0,0,0,0,0]
	for row:Dictionary in rows:
		var sea:=Sea.new()
		sea.voyage_model=game
		root.add_child(sea)
		sea.set_physics_process(false)
		sea.md_interface=true
		var direction:int=row.heading
		var axis:=Vector2(Motion.DIR[direction])
		var start:Array=row.position
		sea._ship=Motion.position(Vector4i(start[0],start[1],start[2],start[3]))
		game.seville_tick=TestFleets.idle_clock(row)
		var phase:int=row.phase
		sea._anchor_seconds=(8-phase)/60.0
		TestFleets.attach(sea,game.seville_tick,phase,null,row.get("idle_winds",[]))
		var last_got := Vector4i(start[0],start[1],start[2],start[3])
		var last_rom := last_got
		var trace := {"idle":row.idle, "heading":direction, "rom":[], "godot":[]}
		var errors:=0
		var first_move:=-1
		var first_rom:=-1
		var copy:Sea
		for f in 360:
			var input:Array=row.weather[f]
			game.sailing_weather.direction=int(input[0])>>3
			game.sailing_weather.strength=int(input[0])&7
			game.sailing_weather.current=int(input[1])
			sea._step_helm(axis,1.0/60.0)
			var got:=Motion.encode(sea._ship)
			if row.idle==0:
				if is_instance_valid(copy):
					copy._step_helm(axis,1.0/60.0)
					if Motion.encode(copy._ship)!=got:backup_errors+=1
				if f in [2,13,16,30,100,165,225,305]:
					if is_instance_valid(copy):copy.free()
					copy=Sea.new()
					copy.voyage_model=game
					copy.md_interface=true
					root.add_child(copy)
					copy.set_physics_process(false)
					if not TestFleets.attach(copy,0,0,sea):backup_errors+=1
					if not copy.restore_ship(JSON.parse_string(JSON.stringify(sea.ship_state()))):backup_errors+=1
			var wanted:Array=row.expected[f]
			if first_move<0 and got!=Vector4i(start[0],start[1],start[2],start[3]):first_move=f
			if first_rom<0 and wanted!=start:first_rom=f
			var rom := Vector4i(wanted[0],wanted[1],wanted[2],wanted[3])
			if got != rom: errors += 1
			if dump:
				if rom != last_rom: trace.rom.append([f+1,rom.x,rom.y,rom.z,rom.w,input[0],input[1]])
				if got != last_got: trace.godot.append([f+1,got.x,got.y,got.z,got.w,input[0],input[1]])
				last_rom = rom
				last_got = got
		if dump:
			trace["errors"] = errors
			traces.append(trace)
		if first_move!=first_rom:cold+=1
		if is_instance_valid(copy):copy.free()
		sea.free()
		if row.idle==0:
			initial_errors+=errors
			print("initial dir ",direction," errors ",errors)
		else:
			total+=errors
			per_dir[direction]+=errors
		checked+=1
	if dump:
		var file := FileAccess.open(OS.get_cmdline_user_args()[1],FileAccess.WRITE)
		if file == null:
			push_error("Cannot write timing trace")
			quit(2)
			return
		file.store_string(JSON.stringify(traces))
		file.close()
	print("starts ",checked," first movement errors ",cold," reload errors ",backup_errors)
	print("holdout 48960 errors ",total," by direction ",per_dir)
	quit(int(initial_errors+total+cold+backup_errors!=0))
