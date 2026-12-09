extends SceneTree

const Opening = preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Pass an Ali checkpoint with no escorts")
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var game := Opening.new()
	if not game.restore(record.game) or not game.fleet_prizes.is_empty():
		quit(1)
		return
	game.location = "sea"
	game._departed = true
	game.sailing_weather.storm = true
	game.sailing_weather.period = -1
	game.sailing_weather.seed = 1234
	for index in 3:
		var id := "escort-%d" % index
		var vessel := {"id":id,"type":"nao","hull":40 if index==1 else 1,"hull_max":40,
			"movement":2,"cell":[2,3],"crew":1,"crew_max":32,"guns":4,"ammo":5,
			"gun_kind":"culverin","cargo":{"33":index+1}}
		if not game.receive_prize(vessel) or not game.set_crew_watch(id,20,60):
			printerr("Could not stage escort ",id)
			quit(1)
			return
		game._set_escort_crew(game.fleet_prizes[index],1)
	var before: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	var expected := {}
	for attempt in 2:
		var replay := Opening.new()
		if not replay.restore(before):
			printerr("Unable to restore the fleet before the storm")
			quit(1)
			return
		replay.update_sailing_weather(Vector2(145,382))
		if replay.fleet_prizes.size()!=1 or replay.voyage_lost:
			printerr("Expected two lost escorts, got ",replay.weather_notice)
			quit(1)
			return
		var saved: Dictionary = JSON.parse_string(JSON.stringify(replay.to_save()))
		if replay._yard_fittings.has("escort-0") or replay._yard_fittings.has("escort-2"):
			printerr("Sunken vessel fittings remained in the live fleet")
			quit(1)
			return
		var after := Opening.new()
		if not after.restore(saved):
			printerr("Unable to restore after the storm")
			quit(1)
			return
		after.update_sailing_weather(Vector2(145,382))
		if JSON.parse_string(JSON.stringify(after.to_save()))!=saved:
			printerr("Duplicate storm damage after reloading the same weather period")
			quit(1)
			return
		var survivor := after.fleet_prizes[0]
		if survivor.id!="escort-1" or survivor.cargo!={"33":2} or survivor.gun_kind!="culverin" or after.crew_watch(survivor.id)!=[20,60,20] or after._yard_fittings.has("escort-0") or after._yard_fittings.has("escort-2"):
			printerr("Vessel state mixed after losses")
			quit(1)
			return
		if attempt==1 and saved!=expected:
			printerr("Replay from identical storm state diverged")
			quit(1)
			return
		expected = saved
		print("Survivor ",survivor.id,", hull ",survivor.hull,"/",survivor.hull_max,", copper ",survivor.cargo["33"])
	quit()
