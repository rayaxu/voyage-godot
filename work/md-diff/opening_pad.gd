extends SceneTree
## Observe the actual opening scene. The only gameplay inputs are press and release events.
const PAD := {"j":JOY_BUTTON_A, "k":JOY_BUTTON_B, "start":JOY_BUTTON_START,
	"right":JOY_BUTTON_DPAD_RIGHT,"left":JOY_BUTTON_DPAD_LEFT,
	"up":JOY_BUTTON_DPAD_UP,"down":JOY_BUTTON_DPAD_DOWN}
var out: String
var view
var frames := 0
var surface: Viewport
var native := false
var passage := OS.get_environment("VOYAGE_PASSAGE") == "1"
var deviations: Array = []
var camp_day := -1
var pause_on_weather := OS.get_environment("VOYAGE_ALERT") == "1"


# Archive an unmodified, already-written autosave. There is no save API call
# here. Later continuations have to go through the title screen.
func _archive(key: String) -> void:
	var folder := out.path_join("history").path_join(key)
	for file in DirAccess.get_files_at("user://"):
		if not file.begins_with("joao-auto-") or not file.ends_with(".json"): continue
		DirAccess.make_dir_recursive_absolute(folder)
		var source := ProjectSettings.globalize_path("user://" + file)
		var dest := folder.path_join(file)
		var result := DirAccess.copy_absolute(source,dest)
		if result != OK or FileAccess.get_sha256(source) != FileAccess.get_sha256(dest):
			push_error("Could not archive " + key)



func _popup() -> String:
	return str(view._port_popup.name) if is_instance_valid(view._port_popup) else ""


func _capture_extra(key: String, trigger: String) -> void:
	var id := key + "_extra_" + str(deviations.size())
	RenderingServer.force_draw(false)
	if not native:
		var err := surface.get_texture().get_image().save_png(out.path_join("gd_"+id+".png"))
		assert(err == OK)
	var item := {"id":id,"cause":trigger,"button":"j","hold":5,"frame":frames,"observation":_observe()}
	deviations.append(item)
	print(id," ",trigger," ",frames)
	_send("j",true)
	for i in 5:
		await process_frame
		frames += 1
	_send("j",false)
	await process_frame
	frames += 1


func _weather() -> String:
	if _popup() in ["StormHit","MonthlyPay"]: return _popup()
	if is_instance_valid(view._sea_dialogue) and view.game != null and not view.game.sea_event_active and not view.game.pending_forecast.is_empty():
		return "Forecast"
	return ""


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	Input.set_meta(&"voyage_replay", true)
	_run.call_deferred()

func _run() -> void:
	var actions = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("actions.json")))
	assert(actions is Array)
	native = OS.get_cmdline_user_args().has("native")
	if native:
		surface = root
		if change_scene_to_file("res://opening.tscn") != OK:
			quit(4)
			return
		await scene_changed
		view = current_scene
	else:
		surface = SubViewport.new()
		surface.size = Vector2i(960,540)
		surface.gui_embed_subwindows = true
		surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(surface)
		view = load("res://opening.tscn").instantiate()
		surface.add_child(view)
		# Only the offscreen pass needs an explicit controller presentation.
		view.md_ui.switch(true)
	await process_frame
	var guided := OS.get_environment("VOYAGE_WAYPOINTS") == "1"
	var live := OS.get_environment("VOYAGE_STEP") == "1"
	var cursor := 0
	var weather_hold := false
	while true:
		if cursor == actions.size():
			if not live: break
			# Freeze at a checkpoint, with every button released. Simulated
			# time only advances via the normal fixed-fps scene loop.
			var ready := out.path_join("ready")
			var marker := FileAccess.open(ready,FileAccess.WRITE)
			marker.store_string(str(cursor))
			marker.close()
			var more := out.path_join("append")
			for n in 18000:
				if FileAccess.file_exists(more) or FileAccess.file_exists(out.path_join("stop")): break
				OS.delay_msec(100)
			DirAccess.remove_absolute(ready)
			if not FileAccess.file_exists(more): break
			var extended = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("actions.json")))
			if not extended is Array or extended.size() <= cursor or extended.slice(0,cursor) != actions:
				push_error("Already played instructions changed")
				break
			weather_hold = false
			actions = extended
			DirAccess.remove_absolute(more)
		var row = actions[cursor]
		cursor += 1
		var key := str(row.gd)
		deviations = []
		var omitted := ""
		if weather_hold:
			omitted = "上一段出现天气提示，本批剩余输入已取消"
			key = "-"
		elif passage:
			if row.id == "guineaCamp" and view.game != null: camp_day = view.game._sea_days
			# In a passage run only, acknowledge visible unscheduled reports.
			# The four extra MD storm actions have no counterpart in calm seas.
			if row.id in ["clouds","rushPort","stormReply","stormDock"] and _popup() == "PortDockConfirm":
				omitted = "日版风暴处置，Godot 已显示靠港确认"
			if row.id in ["guineaWarn","guineaStorm","abidjanClouds","abidjanHit"] and _weather() == "":
				omitted = "无对应风暴提示"
			if row.id == "guineaSafe" and "总算熬过" not in str(_observe().labels):
				omitted = "岸上未出现风暴结束提示"
			if row.id in ["abidjanHarbor","abidjanMoor"] and _popup() == "PortDockConfirm":
				omitted = "无风暴，已显示靠港确认"
			if row.id == "abidjanLevel" and _popup() == "ArrivalNotice":
				omitted = "当前没有升级页"
			if str(row.id).begins_with("helmLesson") and row.id != "helmLesson12" and _observe().focus_text == "出航":
				omitted = "港务官已显示出航，未出现操舵教程"
			if row.id == "payJune" and _popup() != "MonthlyPay":
				omitted = "尚未出现发薪提示"
			if row.id in ["enterCeuta","ceutaOfficer"] and _popup() == "ArrivalNotice":
				omitted = "当前没有升级页"
			if row.id in ["ceutaEntry","enterSeville","madeiraArrive","santaArrive","arguinEntry","bathurstEntry","bissauEntry","abidjanEntry","jorgeEntry"]:
				while _popup() == "NavigationPromotion" and deviations.size() < 6:
					await _capture_extra(row.id, "NavigationPromotion")
			if omitted != "": key = "-"
		var chord := key.ends_with("+j")
		if chord: key = key.get_slice("+",0)
		if key != "-": _send(key,true)
		for i in (int(row.hold) if omitted == "" else 0):
			if chord and i == 4: _send("j",true)
			await process_frame
			frames += 1
		if chord: _send("j",false)
		if key != "-": _send(key,false)
		var cue: bool = guided and row.id in ["resumeSea","westStrait","crossChannel","towardCeuta","atStrait","ceutaWest","westMadeira", "payJune", "islandSouth", "madeiraSight", "madeiraClose",
			"southSanta","santaDiscovery","santaCoast","arguinSouth","arguinWest","arguinRun","arguinNews","arguinBay",
			"arguinNorth","bathurstSouth","bathurstNorth","bathurstEast","bissauSouth","bissauEast","bissauSeen","guineaSouth","guineaEast","guineaReturn","guineaDueEast","guineaTry","guineaNight","guineaDown","abidjanEast","abidjanBelow","abidjanNorth","abidjanLook","jorgeSouth","jorgeEast","jorgeSeen","jorgeBelow"]
		var waited := 0
		if row.id in ["resumeSea","guineaNight"] and not passage: cue = false
		if omitted != "": cue = false
		var reached := false
		for i in (0 if omitted != "" else ((4200 if row.id == "guineaNight" else 1500) if cue else int(row.wait))):
			await process_frame
			frames += 1
			waited += 1
			if passage and view.page == "play" and is_instance_valid(view.sea) and deviations.size() < 5:
				var trigger := _weather()
				if live and pause_on_weather and trigger in ["Forecast", "StormHit"]:
					weather_hold = true
					break
				if trigger != "" and not (trigger == "MonthlyPay" and row.id in ["westAtlantic","westMadeira"]):
					await _capture_extra(row.id, trigger)
			if cue:
				reached = _at_cue(row.id)
				if reached: break

		RenderingServer.force_draw(false)
		if not native:
			var screen := surface.get_texture().get_image()
			if screen == null or screen.is_empty() or screen.save_png(out.path_join("gd_"+row.id+".png")) != OK:
				push_error("Missing GPU capture")
				quit(2)
				return
		var f := FileAccess.open(out.path_join("gd_"+row.id+".json"), FileAccess.WRITE)
		var observation := _observe()
		observation["popup"] = str(view._port_popup.name) if is_instance_valid(view._port_popup) else ""
		observation["actual_wait"] = waited
		if passage:
			observation["extras"] = deviations
			observation["omitted"] = omitted
		if cue: observation["cue_reached"] = reached
		f.store_string(JSON.stringify(observation))
		f.close()
		if row.id in ["enterLisbon","sailCheck","enterSeville","ceutaEntry","madeiraArrive","santaArrive","arguinEntry","bathurstEntry","bissauEntry","guineaAccept","abidjanEntry","jorgeEntry","jorgeLeaveYard","jorgeTradeExit","luandaEntry","congoSail","angolaSail","namibiaSail","capeEntry","capeHouse","khoiSail","returnEntry","homeEntry","homeLisbonStreet","franceEntry","franceAnimal","rationBack","zeroBack","intoAtlantic","lowrationBack","margaritaTown","turtleDone","surgeDone","turtleLoad","caribbeanReturn","missing15","crownInnNoise","crownRescue","revealDoor","guardExit","trialCourt","princeReturn","codOcean","codList","andReturn","newReturn","havSW","shelterReturn"] and view.game != null:
			_archive(row.id)
		print(row.id, " ", frames)
		if observation.get("suspended",false):
			push_error("Background focus loss suspended sailing at "+row.id)
			break
		if passage and ((cue and not reached) or (view.game != null and view.game.voyage_lost and row.id != "readGame")):
			print("Playback stopped at ",row.id," (", "lost" if view.game.voyage_lost else "missed cue", ")")
			break
	# All captures are complete. Let the dummy mixer release the last stream
	# before destroying the scene and tearing down the audio server.
	for player in view.find_children("*","AudioStreamPlayer",true,false):
		player.stop()
	view.music.stop()
	OS.delay_msec(100)
	if native:
		unload_current_scene()
	else:
		surface.queue_free()
	view = null
	OS.delay_msec(50)
	await process_frame
	await process_frame
	quit()

# Optional waypoint comparison: let the ship sail under its existing orders
# until the player would see a report or the next turn. Never write ship state.
func _at_cue(key: String) -> bool:
	if not is_instance_valid(view.sea): return false
	var pos: Vector2 = view.sea.ship_position()
	var popup := str(view._port_popup.name) if is_instance_valid(view._port_popup) else ""
	match key:
		"resumeSea": return view.game.seville_tick >= 15 and _popup() == ""
		"westStrait": return pos.x <= 132.11
		"crossChannel": return pos.y >= 382.0
		"towardCeuta": return popup == "SightingReport" or pos.x >= 139
		"atStrait": return popup == "SightingReport"
		"ceutaWest": return pos.x <= 146.1
		"westMadeira": return popup == "MonthlyPay" or (passage and pos.x <= 76.13)
		"payJune": return popup == "" and pos.x <= 76.13
		"islandSouth": return popup == "SightingReport"
		"madeiraSight": return popup == "" and pos.y >= 400.0
		"madeiraClose": return popup == "" and pos.y >= 402.0
		"southSanta","arguinRun","bathurstEast": return popup == "SightingReport"
		"santaDiscovery": return popup == "" and pos.y >= 435.0
		"santaCoast": return popup == "" and pos.y >= 438.0
		"arguinSouth": return pos.y >= 469.0
		"arguinWest": return pos.x <= 68.0
		"arguinNews": return popup == "" and pos.y >= 494.0
		"arguinBay": return pos.y >= 497.0
		"arguinNorth": return pos.y <= 494.09 and pos.y > 492
		"guineaSouth": return pos.y >= 583
		"guineaEast": return pos.x >= 94
		"guineaReturn": return pos.x >= 99
		"guineaDueEast": return pos.x >= 102
		"guineaTry": return pos.x >= 103
		"guineaNight":
			if not passage: return false
			var shore: Node = view.sea.get_node_or_null("ShoreCamp")
			return is_instance_valid(shore) and (not shore._waiting or (not view.game.sailing_weather.storm and view.game._sea_days - camp_day >= 2 and view.game.seville_tick >= 26))
		"guineaDown": return pos.y >= 605
		"jorgeSouth": return pos.y >= 599
		"jorgeEast": return popup == "SightingReport"
		"jorgeSeen": return popup == "" and pos.x >= 161
		"jorgeBelow": return pos.x >= 162
		"abidjanEast": return pos.x >= 144 or popup == "SightingReport"
		"abidjanBelow": return pos.x >= 148 or popup == "SightingReport"
		"abidjanNorth","abidjanLook": return popup == "SightingReport"
		"bissauSouth": return pos.y >= 548.0
		"bissauEast": return popup == "SightingReport"
		"bissauSeen": return popup == "" and pos.x >= 76.0
		"bathurstSouth": return pos.y >= 543.0
		"bathurstNorth": return pos.y <= 538.09 and pos.y > 536
	return false


func _send(key: String, pressed: bool) -> void:
	if key == "enter":
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = pressed
		if native: Input.parse_input_event(event)
		else: surface.push_input(event,true)
	else:
		var event := InputEventJoypadButton.new()
		event.device = 31
		event.button_index = PAD[key]
		event.pressed = pressed
		if native: Input.parse_input_event(event)
		else: surface.push_input(event,true)

func _observe() -> Dictionary:
	var focus := surface.gui_get_focus_owner()
	var labels := []
	for node in view.find_children("*","Control",true,false):
		if (node is Label or node is Button or node is RichTextLabel) and node.is_visible_in_tree() and not node.text.is_empty():
			labels.append(node.text)
	var r := {"devices":Input.get_connected_joypads().size(), "frame":frames, "page":view.page, "labels":labels, "controller_ui":view.md_ui.enabled,
		"focus":str(focus.get_path()) if focus else "", "focus_text":focus.text if focus is Button else ""}
	if view.page=="play" and view.game!=null:
		var g=view.game
		r.merge({"location":g.location,"port":g.current_port_id(),"cash":g.balance, "tick":g.seville_tick,
			"date":g.calendar_text(),"crew":g._fleet_crew_count(),
			"items":g.inventory,"has_ship":g._ship,"morale":g.crew_morale.get("flagship",100),"leadership":g.captain_attribute(0),"food":g.ship_supply(0,"food"),"water":g.ship_supply(0,"water")})
		r["rations"] = g.sea_ration_percent.duplicate()
		r["accountant"] = g.crew_officer("flagship","accountant")
		r["vice"] = g.crew_officer("flagship","vice")
		r["escorts"] = []
		for escort: Dictionary in g.fleet_prizes:
			r.escorts.append({"id":escort.id,"name":escort.name,"model":escort.type,"hands":escort.staff,
				"captain":g.crew_officer(escort.id,"captain"),"hull":escort.hull,"hold":g._escort_capacity(escort),
				"guns":escort.guns,"morale":g.crew_morale.get(escort.id,100)})
		if is_instance_valid(view.sea):
			r["ship"] = [view.sea._ship.x, view.sea._ship.y]
			r["route"] = str(view.sea._route)
			r["suspended"] = view.sea._application_suspended
			r["paused"] = view.sea.dialogue_paused
			r["grace"] = view.sea.departure_grace
			r["sailing_event"] = g.sea_event_active
			r["weather"] = g.pending_forecast
			r["adventure"] = g.adventure_fame
			r["health"] = g.sea_health.save_state()
			r["nav_level"] = g.voyage_experience.navigation
			r["heading"] = str(view.sea._heading)
			r["order"] = str(view.sea._ordered_course)
			r["sail_level"] = view.sea.sail_level
			r["wind"] = [g.sailing_weather.direction,g.sailing_weather.strength]
			r["knots"] = g.sailing_knots(g.SailingWeather.heading(view.sea._heading))
		r["camp"] = str(g.camp_cell)
		r["stowaway"] = g._stowaway_step
		r["members"] = g.crew_names
		r["training"] = g.voyage_experience.save_state()
		r["adventure"] = g.adventure_fame
		r["discoveries"] = g.discoveries.export_state()
		if g._ship:
			r["manifest"] = g.ship_manifest(0)
			r["flagship"] = [g._flagship_hull(), g._flagship_hull_max(), g.sailing_weather.rudder_wear, g.sailing_weather.propulsion_wear]
			if not g.trading_port().is_empty():
				r["prices"] = g.market_goods()
		if is_instance_valid(view._port_popup):
			r["arrival_port"] = view._port_popup.get_meta("arrival_port_id",-1)
		r["enrico"] = g._enrico
		r["church_gift"] = g._church_gift
		if is_instance_valid(view._live_stage):
			var stage = view._live_stage
			r["room_cell"] = str(stage.actor_cell(stage.PLAYER)) if stage.has_actor(stage.PLAYER) else ""
		if is_instance_valid(view.port_ui):
			var cell: Vector2i = view.port_ui.player_cell()
			r["cell"]=[cell.x, cell.y]
			r["town_cutscene"]=view.port_ui.is_cutscene_active()
			r["motion"]=view.port_ui.is_cutscene_motion_busy()
	return r
