extends RefCounted
# The same initial voyage profiles as a real departure. Advance only the idle
# ticks preceding the first helm input. No ROM PC or movement output is used.
const Sea:=preload("res://lisbon_sea.gd")
const G:=preload("res://joao_opening.gd")

# At a counter reload the sampled MD calendar can still be in the
# preceding update. The idle clock in Godot has already consumed the
# elapsed frames. first_sea.state starts at tick 28, two frames in.
static func idle_clock(row:Dictionary)->int:
	if int(row.phase)!=8:return int(row.tick)
	return posmod(28+floori((float(row.idle)+2.0)/8.0),48)

static func attach(sea:Sea, initial_tick:int, countdown:int, prior:Sea=null, winds:Array=[]) -> bool:
	sea.regular_fleets=G.FleetContacts.new()
	if prior!=null:
		var saved=JSON.parse_string(JSON.stringify(prior.regular_fleets.save_state()))
		if not sea.regular_fleets.restore_state(saved):return false
	else:
		sea.regular_fleets.first_joao_departure(1)
		# The long idle probes can cross midnight before the first input.
		var start:=preload("res://jp_scroll_clock.gd").new()
		start.start(8-countdown,initial_tick,true)
		var idle_ticks:=posmod(start.tick-28,48)
		for i in idle_ticks:
			var wind:=int(winds[i]) if i<winds.size() else 13
			sea.regular_fleets.sail_ticks(28+i,1,Vector2i(sea._ship.floor()),wind)
	sea.time_at_anchor.connect(func(ticks:int):
		var weather:=sea.voyage_model.sailing_weather
		sea.advance_fleet_clock(sea.regular_fleets,sea._scroll_clock.tick-1,ticks,(weather.direction<<3)|weather.strength))
	return true
