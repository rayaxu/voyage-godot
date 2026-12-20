extends SceneTree

const Weather = preload("res://sailing_weather.gd")
var count := 0
var wrong := 0
var total := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if not args.is_empty() else ""
	assert(Weather.storm_balance)
	_compare(false)
	_compare(true)
	quit(int(total != (6 if folder.is_empty() else 1536) or wrong>0))

func _compare(balanced: bool) -> void:
	Weather.storm_balance=balanced
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if not args.is_empty() else ""
	var initial := total
	var before := count
	var wind_only_routes := 0
	for flag in ([0] if balanced else [0,16]):
		for start in [16,27]:
			var path := folder.path_join("gate_%d_%d.json" % [flag,start])
			var rows: Array
			if folder.is_empty():
				rows = [_sample(flag, start)]
			else:
				rows = JSON.parse_string(FileAccess.get_file_as_string(path))
			var bad := wrong
			var warned := 0
			var hurt := 0
			var lost := 0
			for row in rows:
				var g := Weather.new()
				g.seed = int(row[1])
				if flag or balanced:
					g.begin_day(1, 16)
				g.begin_passage(1, start)
				g.advance(Vector2(954,402),8,48+start,64,0,1522)
				var hull := 90
				var warning := false
				var exited := false
				var wind_only := false
				for i in row[4].size():
					var pos := Vector2(maxi(916,954-int((i+1)*0.75)) if row[3] else 954,402)
					var now: int = 49+start+i
					# Moving samples sail west into a safe sector at tick 26.
					# Compare RNG up to that point. Ordinary wind then resumes
					# the inn clock, while active storms stay on the 4h clock.
					var safe := not Weather.storm_risk(pos,8,1522)
					var wind_tick := balanced and safe and not g.storm and now<96
					if wind_tick: exited=true
					var change := g.advance(pos,8,now,64,0,1522)
					if balanced and (g.last_weather_tick==now) != (wind_tick or now%8==0):
						print("BAD CLOCK ",now," at ",pos)
						wrong+=1
						break
					if change == "hit":
						g.storm_animation_roll()
						hull = maxi(0,hull-g.damage(5,70,true))
						if hull>0: g.finish_storm_phase(pos,8,64,0,1522)
					if g.storm_pending: warning=true
					var e: Array = row[4][i]
					var phase := 1 if g.storm else (2 if g.calm else (3 if g.fog else 0))
					var expect := int(e[1]) & 15
					count += 1
					if exited and g.seed!=int(e[0]): wind_only=true
					if (not exited and g.seed!=int(e[0])) or hull!=int(e[2]) or phase!=expect or g.storm_pending!=((int(e[1])&65)==65):
						if wrong-bad<2:print("MISMATCH ",flag," ",start, " ", int(row[1])," tick ",i+1," jp ",e," godot ",g.seed," ",hull," ",phase," ",change)
						wrong+=1
						break
				wind_only_routes+=int(wind_only)
				warned+=int(warning)
				hurt+=int(hull<90)
				lost+=int(hull==0)
				total+=1
			print("DAY_START ",flag," PORT ",start," rows ",rows.size()," storm ",warned," hit ",hurt," sunk ",lost," mismatch ",wrong-bad)
	print("BALANCED_VS_JP_NORMAL " if balanced else "NAGASAKI_JP ",total-initial," routes ",count-before," ticks, wind RNG diverged after exit ",wind_only_routes," routes, ",wrong," errors")


# Four compact JP traces for CI. Record only ticks at which the weather
# state changed. An external capture directory enables the full matrix.
func _sample(flag: int, start: int) -> Array:
	var changes: Dictionary = {}
	var duration := 96
	match [flag, start]:
		[0, 16]:
			duration = 96
			changes = {
				0: [478754643, 0, 90],
				7: [1139144111, 0, 90],
				15: [3785768395, 0, 90],
				23: [658846717, 0, 90],
				31: [884347641, 0, 90],
				39: [2579228085, 0, 90],
				47: [3145600151, 65, 90],
				55: [4088403565, 129, 82],
				63: [1019522153, 129, 74],
				71: [2853057530, 129, 66],
				79: [2991357857, 1, 57],
				87: [3060900020, 1, 48],
				95: [2403530531, 1, 39],
			}
		[0, 27]:
			duration = 96
			changes = {
				0: [478754643, 0, 90],
				4: [1139144111, 0, 90],
				12: [3785768395, 0, 90],
				20: [658846717, 0, 90],
				28: [884347641, 0, 90],
				36: [2579228085, 0, 90],
				44: [3145600151, 65, 90],
				52: [4088403565, 129, 82],
				60: [1019522153, 129, 74],
				68: [1765703083, 1, 66],
				76: [3506148806, 1, 58],
				84: [1860310048, 0, 49],
				92: [2485408332, 0, 49],
			}
		[16, 16]:
			duration = 17
			changes = {
				0: [1139144111, 0, 90],
				1: [3785768395, 0, 90],
				2: [658846717, 0, 90],
				3: [884347641, 0, 90],
				4: [2579228085, 0, 90],
				5: [3145600151, 65, 90],
				6: [4088403565, 129, 82],
				7: [1019522153, 129, 74],
				8: [2853057530, 129, 66],
				9: [1999096840, 129, 57],
				10: [1284535517, 129, 49],
				11: [2403530531, 129, 41],
				12: [3879985791, 129, 32],
				13: [391275157, 129, 24],
				14: [1077815195, 129, 16],
				15: [152608484, 129, 8],
				16: [3000134146, 129, 0],
			}
		[16, 27]:
			duration = 17
			changes = {
				0: [1139144111, 0, 90],
				1: [3785768395, 0, 90],
				2: [658846717, 0, 90],
				3: [884347641, 0, 90],
				4: [2579228085, 0, 90],
				5: [3145600151, 65, 90],
				6: [4088403565, 129, 82],
				7: [1019522153, 129, 74],
				8: [2853057530, 129, 66],
				9: [1999096840, 129, 57],
				10: [1284535517, 129, 49],
				11: [2403530531, 129, 41],
				12: [3879985791, 129, 32],
				13: [391275157, 129, 24],
				14: [1077815195, 129, 16],
				15: [152608484, 129, 8],
				16: [3000134146, 129, 0],
			}

	var ticks := []
	for index in duration:
		ticks.append(changes[index] if changes.has(index) else ticks.back())
	return [flag, 1593191972, start, false, ticks]
