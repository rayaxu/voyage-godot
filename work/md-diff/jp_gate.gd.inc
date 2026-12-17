# Appended to a disposable copy of the test driver only.
var _barrier_id:=0
var _stopping:=false
func _pair(event:Array) -> void:
	if _stopping or event[3]=="":return
	var base:=OS.get_environment("APPDATA").path_join("gate%05d"%_barrier_id)
	var f:=FileAccess.open(base+".json", FileAccess.WRITE)
	if f==null:
		quit(2)
		return
	var date:Vector3i=view.game.calendar_date(view.game._bank_elapsed_days)
	f.store_string(JSON.stringify([event,Engine.get_process_frames(),view.game.balance,str(view.game.location),view.game.seville_tick,view.game._bank_elapsed_days,
		[view.game._sailors,view.game._water_tenths,view.game._food_tenths,view.game.monthly_wages()],
		[date.x,date.y,date.z]]))
	f.close()
	var ready:=FileAccess.open(base+".ready", FileAccess.WRITE)
	ready.close()
	var start:=Time.get_ticks_msec()
	while not FileAccess.file_exists(base+".go"):
		if FileAccess.file_exists(base+".stop"):
			_stopping=true
			quit(0)
			return
		if Time.get_ticks_msec()-start>120000:
			push_error("JP barrier timed out")
			quit(2)
			return
		OS.delay_msec(4)
	_barrier_id+=1

# Only use a numeric recording ID once the room has stopped at that beat.
# A skip through choreography is not evidence that a line was displayed.
var _observed_room_id:=""
func _recorded_page(role:String) -> bool:
	if role=="joao" and view.game.sea_event_active and is_instance_valid(view._sea_dialogue):
		var step:int=view.game._stowaway_step
		var page_key:="stowaway%d"%step
		if _observed_room_id!=page_key:
			_observed_room_id=page_key
			_pair(["joao","opening",-1,"stowaway",step])
		return true
	var scene:=""
	if role=="joao" and not view.game._departed:
		if view.game.location=="lisbon_room" and view.game.seville_slot==4:
			var greeting:=view.game.visit_greeting()
			var visit_key:=view._facility_greeting_key
			if greeting.is_empty() or visit_key.is_empty() or visit_key[-1]!=greeting.visit_id:return true
			var key:="lodging%d"%int(greeting.visit_id)
			if key!=_observed_room_id:
				_observed_room_id=key
				_pair(["joao","opening",-1,"lisbon_lodging",int(greeting.index)])
			return true
		if view.game.offers_trade_lesson():
			_observe_trade()
			return true
		if view.game.location=="church":
			_observe_church()
			return true
		if view.game.farewell_page>=0:
			var page_id:int=view.game.farewell_page
			if _observed_room_id!="farewell%d"%page_id:
				_observed_room_id="farewell%d"%page_id
				_pair(["joao","opening",-1,"farewell",page_id])
			return true
		# The room animation covers 0061–0067. The street summary
		# reuses 0066–0067 after paying the visit cost.
		if view.game.location=="street" and _observed_room_id=="0067":return true
	if role=="joao" and view.game.location=="inn_intro":
		scene="inn_intro"
	elif role=="joao" and view.game.location=="manor":
		scene="manor"
	elif role=="otto" and view.game.otto.stage==0 and view.game.otto.scene=="" and view.game.current_port_id()==29 and view._facility_slot()==1:
		scene="before_palace_tavern"
	else:
		_observed_room_id=""
		return false
	var stage:=view._live_stage
	if not is_instance_valid(stage) or not stage.is_visible_in_tree() or not stage._beat_announced:return true
	var id:String=stage.current_beat
	if not id.is_valid_int() or _observed_room_id==id or stage.is_motion_busy():return true
	if view._story_beat_target<0 or view._story_beat_target>=view._story_beats.size() or view._story_beats[view._story_beat_target]!=id:return true
	_observed_room_id=id
	var n:=int(id)
	_pair([role,"opening" if role=="joao" else "otto",0,scene,n,[n,n]])
	return true

var _church_index:={}
func _observe_church()->void:
	const Player=preload("res://story_player.gd")
	const Dialogue=preload("res://joao_dialogue.gd")
	var layer:=view._interior
	if not is_instance_valid(layer) or not is_instance_valid(layer._story_text_lbl) or not layer._story_text_lbl.is_visible_in_tree():return
	if _church_index.is_empty():
		var data:Dictionary=Dialogue.MAP.data.modules.opening
		var names:Array=view.game.player_names
		for key in ["church_first_visit","church_gift","church_accept","church_donate","church_decline"]:
			for part in data.scenes[key]:
				for row:Dictionary in Player.span_records("joao",part,names[0],names[1],{},data.speaker_aliases):
					var token:=Player.dialogue_with_line_breaks(row.text)
					if _church_index.has(token) and _church_index[token]!=int(row.id):
						_church_index[token]=-1
					else:_church_index[token]=int(row.id)
	var n:int=_church_index.get(layer._story_pages._text,-1)
	if n<0 or _observed_room_id=="church%d"%n:return
	_observed_room_id="church%d"%n
	_pair(["joao","opening",-1,"church",n,[n,n]])

var _entry_words:Array=[]
func _enable_entry_replay()->void:
	var path:=OS.get_environment("APPDATA").path_join("entry-seeds.json")
	if not FileAccess.file_exists(path):return
	_entry_words=JSON.parse_string(FileAccess.get_file_as_string(path))
	if view.game==null:view.initial_facility_seed_source=_input_word
	else:view.game.facility_seed_source=_input_word

func _input_word(slot:int,tick:int)->int:
	if _entry_words.is_empty():
		push_error("No random input for this door")
		return 0
	var word:=int(_entry_words.pop_front())
	print("JP_ENTRY ",JSON.stringify([slot,tick,view.game.facility_entry_cost(word)]))
	return word

var _trade_index:={}
func _observe_trade()->void:
	const Player=preload("res://story_player.gd")
	var layer:=view._interior
	if not is_instance_valid(layer) or not is_instance_valid(layer._story_text_lbl) or not layer._story_text_lbl.is_visible_in_tree():return
	if _trade_index.is_empty():
		for row:Dictionary in view._trade_lesson_pages(149,178):
			var token:=Player.dialogue_with_line_breaks(row.text)
			_trade_index[token]=-1 if _trade_index.has(token) else int(row.id)
	var n:int=_trade_index.get(layer._story_pages._text,-1)
	if n<0 or _observed_room_id=="trade%d"%n:return
	_observed_room_id="trade%d"%n
	_pair(["joao","opening",-1,"trade_lesson",n,[n,n]])

func _observe_stowaway()->bool:
	if not await _press_action("sail") or not await _press_action("confirm_sail"): return false
	for frame in 2500:
		if is_instance_valid(view._sea_dialogue):
			if not await _drain_story():return false
			if view.game._stowaway_step==view.game.STOWAWAY_JOINED:
				if not FileAccess.file_exists(OS.get_environment("APPDATA").path_join("lisbon-return.txt")):return true
				return await _stowaway_return()
		await process_frame
	return _expect(false,"Stowaway did not appear at sea")

func _stowaway_return()->bool:
	var g=view.game
	var helm=view.sea
	print("JP_STOWAWAY ",[g._bank_elapsed_days,g.seville_tick,helm._ship])
	# After the last page JP has 18 neutral half-hours before the
	# command menu opens, then 10 after cancel. No clock writes.
	var start:int=g._bank_elapsed_days*48+g.seville_tick
	for frame in 280:
		if g._bank_elapsed_days*48+g.seville_tick-start>=28:break
		await process_frame
	if not _expect(g.seville_tick==28,"Missed the return helm input"):return false
	helm.set_gamepad_course(Vector2.RIGHT)
	for frame in 140:
		var confirm:=view.find_child("ConfirmPortDock",true,false) as Button
		if _usable(confirm):
			helm.set_gamepad_course(Vector2.ZERO)
			if not await _press(confirm,"Lisbon landing"):return false
			if not await _enter(1):return false
			print("JP_LISBON ",[g.location,g.current_port_id(),g.seville_slot,g.seville_tick,g._bank_elapsed_days])
			_pair(["joao","arrival",-1,"_landing",0,g.current_port_id(),Game._room_slot(g.location,g.seville_slot)])
			await process_frame
			return true
		await process_frame
	return _expect(false,"No confirmation after steering toward Lisbon")
