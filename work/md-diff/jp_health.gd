extends SceneTree
const G=preload("res://joao_opening.gd")
const Health=preload("res://sea_health.gd")
const W=preload("res://sailing_weather.gd")
func _initialize()->void:
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var bad:=0
	var ships:=0
	for row in rows:
		var a:Array=row[0]
		var want:Array=row[1]
		var h:=Health.new()
		var rng:=W.new()
		h.rats=bool(int(a[1])&16)
		h.scurvy=bool(int(a[1])&32)
		rng.seed=int(a[5])
		h.advance_day(int(a[0]),int(a[3]),int(a[4]),a[2],rng._roll)
		var flags:=16*int(h.rats)+32*int(h.scurvy)
		var ok:=flags==int(want[0])
		for i in a[6].size():
			var s:Array=a[6][i]
			var crew:=int(s[0])
			var food:=int(s[1])
			if h.rats:food=maxi(0,food-10)
			if h.scurvy:crew=maxi(0,crew-Health.scurvy_losses(int(s[2]),rng._roll(2)))
			ok=ok and crew==int(want[2][i][0]) and food==int(want[2][i][1])
			ships+=1
		if not ok or rng.seed!=int(want[1]):
			bad+=1
			if bad<5:print("DIFF ",a.slice(0,6)," got ",flags," ",rng.seed," want ",want.slice(0,2))
	# Real daily caller. On 30 and 60 the corresponding draw is not made.
	for day in [30,31,60,61,256]:
		var g:=G.new()
		for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
			if not g.act(action):bad+=1
		if day>=60:g.inventory.append(G.Outfitter.CAT)
		g._sea_days=g._departure_day+day-1
		g.sailing_weather.seed=0
		g._consume_sea_days(1,true)
		if (g.sailing_weather.seed!=0)!=(day in [31,61]):
			print("Date mismatch ",day," ",g.sailing_weather.seed)
			bad+=1
	print("JP health ",rows.size()," ships ",ships," integration 5 errors ",bad)
	quit(int(bad>0 or rows.size()!=1152))
