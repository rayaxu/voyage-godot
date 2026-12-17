# External weather and player orders only. This runs on a disposable test driver.
var _chart_taken := false
var _renewed := false
func _weather_passage(port: int, back:=false) -> bool:
	var path:=OS.get_environment("APPDATA").path_join("weather_input.json")
	if (_chart_taken and not back) or not FileAccess.file_exists(path):return true
	var request:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	var tag:="JP_BACK" if back else "JP_AUTO"
	if back:
		if not request.has("return_trip"):return true
		request=request.return_trip
	_renewed=false
	_chart_taken=true
	var g=view.game
	var start:int=g._bank_elapsed_days*48+g.seville_tick
	print(tag+"_BEGIN ",[port,start,g._water_tenths,g.can_navigate_to_port(),view.sea._ship])
	if not _expect(g.can_navigate_to_port(),"Missing navigation officer"):return false
	for frame in 2400:
		if g._bank_elapsed_days*48+g.seville_tick-start>=int(request.neutral):break
		await process_frame
	if g._bank_elapsed_days*48+g.seville_tick-start!=int(request.neutral):return false
	var sea=view.sea
	sea._sail_to_port(int(request.get("first",port)))
	var base:int=g._bank_elapsed_days*48+g.seville_tick
	var previous:=-1
	for frame in 6500:
		var i:int=g._bank_elapsed_days*48+g.seville_tick-base
		if not g.is_at_sea():
			print(tag+"_END ",[g.current_port_id(),i,g._bank_elapsed_days,g.seville_tick,g._water_tenths,g._food_tenths])
			return _expect(g.current_port_id()==port,"Wrong harbor")
		if not is_instance_valid(sea):
			if not await _sea_dialogues():return false
			sea=view.sea
			if not _expect(is_instance_valid(sea),"Missing sea after scene"):return false
			continue
		if i!=previous:
			print(tag+"_STEP ",JSON.stringify([i,sea._ship.x,sea._ship.y,g.seville_tick,g._water_tenths]))
			previous=i
		if i>=request.wind.size():
			if not _expect(i<request.wind.size()+120,"Order did not reach destination"):return false
		else:
			var w:Array=request.wind[i]
			g.sailing_weather.direction=int(w[0])>>3
			g.sailing_weather.strength=int(w[0])&7
			g.sailing_weather.current=int(w[1])
			g.sailing_weather.last_weather_tick=g._bank_elapsed_days*48+g.seville_tick
		if i==int(request.get("renew_at",-1)) and not sea.dialogue_paused:
			if not _renewed:
				sea._sail_to_port(port)
				print("JP_RENEW ",sea.ship_state())
				_renewed=true
		if not sea._sailing_to_point and not sea.dialogue_paused:
			return _expect(false,"Chart order cancelled")
		if sea.dialogue_paused and not await _sea_dialogues():return false
		await process_frame
	return _expect(false,"Auto navigation timeout")
