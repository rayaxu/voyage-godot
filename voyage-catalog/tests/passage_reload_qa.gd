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
	if not label.begins_with("sea_"):return
	if stop_test and not label.begins_with("sea_0004_"):return
	biggest=maxi(biggest,FileAccess.get_file_as_bytes(file).size())
	var record=JSON.parse_string(FileAccess.get_file_as_string(file))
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
