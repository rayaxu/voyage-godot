extends "res://tests/campaign_banks_qa.gd"
## Replay a short leg twice, once uninterrupted and once from an intermediate
## manual save. Only open-water captures from an actual passage are used.
## Keep the existing ordered course. Stop on the first prompt or landfall.
func sailing()->bool:
	return is_instance_valid(host.sea) and host.game.is_at_sea() and not host.sea.dialogue_paused and not host.game.voyage_lost and not host.game.has_reached_ending()

# First steps can lead straight into an encounter. In that case cut at
# the original frame and verify the arrival of the same prompt separately.
var stop_test:bool="--stop-at-third" in OS.get_cmdline_user_args()

func trace(frames:int,probe:=false)->Array:
	var rows:=[]
	for frame in frames:
		if not sailing():break
		var sea=host.sea
		if probe and stop_test and frame==3:sea.stop_sailing()
		sea._physics_process(1.0/60.0)
		var g=host.game
		# Compare exactly the precision available to a slot reader.
		var nav:String=JSON.stringify(sea.ship_state()) if sea==host.sea else "landfall"
		rows.append([nav,g._bank_elapsed_days,g.seville_tick,g.balance,g.location,g._flagship_hull(),sailing()])
	return rows

func verify(file:String)->void:
	label=file.get_file()
	if stop_test and not label.begins_with("sea_0004_"):return
	var normal := label.begins_with("sea_")
	if not normal and "--incidents" not in OS.get_cmdline_user_args():return
	var record=JSON.parse_string(FileAccess.get_file_as_string(file))
	if not record is Dictionary or not record.get("sea") is Dictionary:
		check(false,"invalid capture")
		return
	if not normal and record.sea.is_empty():return
	biggest=maxi(biggest,FileAccess.get_file_as_bytes(file).size())
	# Fight saves can retain a prior under_way flag. The encounter freezes
	# the helm until combat is over. Never simulate movement through it.
	if not normal and ("fight_" in label or "regular_" in label):
		var fault:String=await replay_encounter(record)
		check(fault.is_empty(),fault)
		if fault.is_empty():full_checks+=1
		checked+=1
		afloat+=1
		return
	if not (record is Dictionary and record.has("sea") and record.sea.get("under_way",false)):
		check(false,"missing order")
		return
	if not host.slots.write("manual",record.game,record.sea):
		check(false,"opening slot write")
		return
	var old=host.game
	host._load_slot("manual")
	if host.game==old or not sailing():
		check(false,"opening slot load")
		return
	host.sea.set_physics_process(false)
	var offset:int=38 if stop_test else 1+(checked*37)%61
	var lead:=trace(offset)
	if not sailing():
		var original:Dictionary=JSON.parse_string(JSON.stringify(host.game.to_save()))
		old=host.game
		host._load_slot("manual")
		if host.game==old or not sailing():
			check(false,"reload before prompt")
			return
		host.sea.set_physics_process(false)
		var replay:=trace(offset)
		check(not lead.is_empty() and lead==replay and not sailing(),"first prompt")
		compare("game",original,JSON.parse_string(JSON.stringify(host.game.to_save())))
		if host.game.captain_id=="catalina" and label.begins_with("sea_0000_3_") and host.game._bank_elapsed_days==1:
			check(host.game.campaign.scene=="briefing" and host.game.campaign.page==0,"briefing")
			print("FIRST_BRIEFING ",host.game.campaign.scene," page ",host.game.campaign.page," tick ",host.game.seville_tick)
		checked+=1
		full_checks+=1
		afloat+=1
		print("PROMPT_REPLAY ",label," frames ",lead.size()," matched ",lead==replay)
		await process_frame
		return
	if not host._save("manual"):
		check(false,"mid-leg save")
		return
	var pos:Vector2=host.sea._ship
	var before_day:int=host.game._bank_elapsed_days
	var straight:=trace(240,true)
	var after:Dictionary=JSON.parse_string(JSON.stringify(host.game.to_save()))
	old=host.game
	host._load_slot("manual")
	if host.game==old or not sailing():
		check(false,"resume slot load")
		return
	host.sea.set_physics_process(false)
	check(host.sea._ship==pos,"cut position")
	var again:=trace(240,true)
	var clean:bool=straight==again and not straight.is_empty()
	check(clean,"trace mismatch, lengths "+str([straight.size(),again.size()]))
	if not clean:
		for i in mini(straight.size(),again.size()):
			if straight[i][1]!=again[i][1] or straight[i][2]!=again[i][2]:
				print("TIME_DIFFERENCE ",label," frame ",i+1," day/tick ",straight[i].slice(1,3)," resumed ",again[i].slice(1,3))
				break
		for i in mini(straight.size(),again.size()):
			if straight[i]!=again[i]:
				print("FRAME_DIFFERENCE ",label," ",i+1," ",straight[i]," ",again[i])
				break
	compare("game",after,JSON.parse_string(JSON.stringify(host.game.to_save())))
	print("PASSAGE_CUT ",label," offset ",offset," frames ",straight.size()," moved ",(is_instance_valid(host.sea) and pos!=host.sea._ship)," days ",host.game._bank_elapsed_days-before_day," clean ",clean)
	checked+=1
	full_checks+=1
	afloat+=1
	await process_frame
	await process_frame


# Exercise a loaded battle through the input path, including the first
# choice in Otto’s duel. Reload the result of the command a second time.
func settle(frames:=5) -> void:
	for i in frames: await process_frame
func pad(button:JoyButton) -> void:
	for down in [true,false]:
		var ev:=InputEventJoypadButton.new()
		ev.device=42
		ev.pressed=down
		ev.button_index=button
		root.push_input(ev,true)
	await settle(3)
func choose(button) -> bool:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:return false
	button.grab_focus()
	await settle(1)
	if root.gui_get_focus_owner()!=button:return false
	await pad(JOY_BUTTON_B)
	return true
func replay_encounter(data:Dictionary) -> String:
	if not host.slots.write("manual",data.game,data.sea):return "write failed"
	var last=host.game
	host._load_slot("manual")
	await settle()
	var g=host.game
	if last==g or g.captain_id!=data.game.captain_id:return "restore failed"
	if not is_instance_valid(host.sea) or not host.sea.dialogue_paused:return "unpaused"
	var chart=host.md_ui.battle
	if not is_instance_valid(chart) or not chart.is_visible_in_tree():return "missing chart"
	var model=chart._battle
	var before=model.save_state().duplicate(true)
	var xy=host.sea.ship_position()
	var time=g.seville_tick
	if chart.is_cursor_active():await pad(JOY_BUTTON_A)
	if not await choose(chart._command_tabs.get_node("InformationTab")):return "inspect unavailable"
	if not is_instance_valid(chart._inspection):return "inspection"
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await pad(JOY_BUTTON_A)
	if model.save_state()!=before or xy!=host.sea.ship_position() or time!=g.seville_tick:return "inspection drift"
	if chart._state.get("challenge",false):
		if not await choose(chart._command_tabs.get_node("AttackTab")):return "challenge options"
		var reply=chart.find_child("decline_challenge",true,false)
		if not await choose(reply):return "cannot decline"
		print("DECLINE ",label)
		await settle(6)
		chart=host.md_ui.battle
		if not is_instance_valid(chart):return "missing chart after challenge"
		if chart.is_cursor_active():await pad(JOY_BUTTON_A)
	if not chart.presenting():
		if not await choose(chart._command_tabs.get_node("TacticsTab")):return "tactics"
		if not await choose(chart.find_child("hold",true,false)):return "no hold"
	if not chart.presenting():return "playback"
	var events=chart._presentation.events.size()
	for t in 4000:
		if not is_instance_valid(chart) or not chart.presenting():break
		await process_frame
	await settle(4)
	if is_instance_valid(chart) and chart.presenting():return "locked"
	var next=host.md_ui.battle
	if not is_instance_valid(next):return "no second chart"
	var after=next._battle.save_state()
	if after==before or host.sea.ship_position()!=xy:return "action did not advance or sea drift"
	if not host._save("manual"):return "second save"
	var old=host.game
	host._load_slot("manual")
	await settle()
	var restored=host.md_ui.battle
	if host.game==old or not is_instance_valid(restored) or not is_instance_valid(host.sea) or not host.sea.dialogue_paused:return "reload failed"
	if JSON.stringify(restored._battle.save_state(),"",true)!=JSON.stringify(after,"",true):return "changed battle"
	print("TURN_OK ",label," events ",events," turn ",after.get("turn",-1)," paused ",host.sea.dialogue_paused)
	return ""
