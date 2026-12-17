extends SceneTree
const W=preload("res://sailing_weather.gd")
func _initialize()->void:
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var bad:=0
	var count:=0
	var events:={}
	for row in rows:
		var a:Array=row[0]
		var year:=int(a[8]) if a.size()>8 else 0
		var pos:=Vector2(a[0],a[1])
		var weather:=W.new()
		weather.period=0
		weather.direction=1
		weather.strength=3
		weather.seed=int(a[3])
		var hp:=90
		var t:=0
		for expected in row[1]:
			t+=8
			var event:=weather.advance(pos,int(a[2]),t,int(a[4]),int(a[5]),year)
			events[event]=int(events.get(event,0))+1
			var damage:=0
			if event=="hit":
				weather.storm_animation_roll()
				if not a[7]:damage=weather.damage(24,70,a[6])
				damage=mini(hp,damage)
				hp-=damage
				if hp>0:weather.finish_storm_phase(pos,int(a[2]),int(a[4]),int(a[5]),year)
			var kind:=1 if weather.storm else 2 if weather.calm else 3 if weather.fog else 0
			if weather.storm_pending or weather.calm==W.CALM_FORECAST or weather.fog==W.FOG_FORECAST:kind|=64
			elif kind and weather.hazard_day==floori(t/48.0):kind|=128
			var got:=[weather.direction*8+weather.strength,weather.current,kind,weather.seed,damage]
			var want:=Array(expected).map(func(n):return int(n))
			count+=1
			if got!=want:
				bad+=1
				if bad<=5:print("DIFF ",a," ",t," ",event," ",got," vs ",want)
			var next:=W.new()
			if not next.restore(JSON.parse_string(JSON.stringify(weather.save_state()))):
				bad+=1
			weather=next
	# Exercise the actual loss branch with a one-point flagship.
	var g:=preload("res://joao_opening.gd").new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
		if not g.act(action):bad+=1
	g._fleet_hull=1
	var storm:=g.sailing_weather
	storm.storm=true
	storm.period=0
	storm.seed=1948478570
	g.seville_tick=40
	g.update_sailing_weather(Vector2(936,360))
	if not g.voyage_lost or g._flagship_hull()!=0 or storm.seed!=759381047:
		print("Loss mismatch ",g.voyage_lost," ",g._flagship_hull()," ",storm.seed)
		bad+=1
	print("JP chained weather ",rows.size()," runs ",count," updates ",events," mismatches ",bad)
	var calendar_cases:=rows.size()==60 and rows.all(func(row):return row[0].size()==9)
	if calendar_cases:
		quit(int(bad>0 or count!=1080))
	else:
		quit(int(bad>0 or rows.size()!=256 or count<4000))
