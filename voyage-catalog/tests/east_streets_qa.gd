extends "res://tests/east_continuous_qa.gd"
## Same itinerary, physically take each street to each door with a virtual
## D-pad. Store transactions and provisions still call the regular game actions.
var cancelled:=false
var entered:int=0
var waits:int=0
var strides:int=0
var deferred:=0

const DIR_KEYS={Vector2i.LEFT:JOY_BUTTON_DPAD_LEFT,Vector2i.RIGHT:JOY_BUTTON_DPAD_RIGHT,Vector2i.UP:JOY_BUTTON_DPAD_UP,Vector2i.DOWN:JOY_BUTTON_DPAD_DOWN}
func direction(d:Vector2i,pressed:bool):
	var e:=InputEventJoypadButton.new()
	e.device=7
	e.button_index=DIR_KEYS[d]
	e.pressed=pressed
	root.push_input(e,true)
	if pressed:pad_presses+=1

func street(slot:int)->bool:
	await process_frame
	var u=host.port_ui
	var pad=host.get_node("VoyageGamepad")
	if not is_instance_valid(u) or not pad._walking():return failure("not on foot")
	var entry:Dictionary
	for b in u.buildings:
		if int(b.get("rom_slot",-1))==slot:entry=b
	if entry.is_empty():return failure("no entrance "+str(slot))
	var route:Array=u._compute_bfs_path(entry.approach_cell)
	if route.is_empty():return failure("no path")
	note("WALK "+str(u.player_cell())+" to "+str(entry.approach_cell)+" "+entry.title)
	# Pedestrians reserve both ends of their current stride. Walk a real
	# detour or wait for the street to clear, without moving any NPC.
	var retries := 0
	while u.player_cell() != entry.approach_cell:
		if route.is_empty() or u._pedestrian_occupies(u._cell_at(route[0])):
			retries += 1
			if retries > 120:
				return failure("street blocked "+str([u.player_cell(),entry.approach_cell]))
			route = u._compute_bfs_path(entry.approach_cell, true)
			if route.is_empty():
				await settle(12)
				if not is_instance_valid(u) or not pad._walking(): return failure("left street while waiting")
				continue
		var cell:Vector2i=u._cell_at(route.pop_front())
		var d:Vector2i=cell-u.player_cell()
		if d==Vector2i.ZERO:continue
		if not d in DIR_KEYS or not pad._walking():return failure("unexpected step "+str(d))
		strides+=1
		direction(d,true)
		await process_frame
		direction(d,false)
		if u.player_cell()!=cell and not u._pad_goal.is_finite() and u._pedestrian_occupies(cell):
			route.clear()
			continue
		# A step takes longer than 14 frames at 120 Hz. Stop on arrival.
		for i in 60:
			if not is_instance_valid(u) or not u.is_visible_in_tree():return failure("door too soon "+str(d))
			if u.player_cell()==cell and not u._pad_goal.is_finite():break
			await process_frame
		if u.player_cell()!=cell or u._pad_goal.is_finite():
			return failure("no movement "+str([u.player_cell(),cell,u.player_pos,pad.held,u._pad_goal]))
	if entered<8 or slot in [6,7]:await snap("door_"+str(entered)+"_"+str(host.game.current_port_id())+"_"+str(slot))
	# Release only after a full input poll, also when a screenshot ended at frame_post_draw.
	await process_frame
	var step:Vector2i=entry.door_cell-entry.approach_cell
	direction(step,true)
	await process_frame
	direction(step,false)
	await settle(5)
	return true


func enter(slot:int)->bool:
	if not (active in Game.East.IDS) and not "--streets" in OS.get_cmdline_user_args():return await super.enter(slot)
	var g=host.game
	if not (active in Game.East.IDS) and g._open_facility_slot()!=slot:
		# The older story readers advance via Game.act. Paint the resulting
		# room before sending the next controller input. No relocation.
		host._render()
	await settle(4)
	if g._open_facility_slot()==slot:return true
	if not is_instance_valid(host.port_ui) or not host.get_node("VoyageGamepad")._walking():
		for i in 5:
			if is_instance_valid(host.port_ui) and host.get_node("VoyageGamepad")._walking():break
			if is_instance_valid(host._live_stage) and not host._facility_arrived:
				for j in 360:
					if not is_instance_valid(host._live_stage) or host._facility_arrived:break
					await process_frame
			if i>1:note("BACK "+str(i)+" "+g.location)
			await press_button(JOY_BUTTON_B)
			await settle(8)
	if not is_instance_valid(host.port_ui):return failure("no town")
	if g.location=="regional_pier" and g.regional_id==Game.Harbors.SANTA_BARBARA and slot!=3:
		if not await street(7) or g.location!=Game.Harbors.SANTA_TOWN:return failure("settlement path")
		note("PATH quay to settlement")
	if not await street(slot):return false
	if is_instance_valid(host._port_popup) and host._port_popup.name=="WaitForDoor":
		var when:int=g._bank_elapsed_days*Game.DAY_TICKS+g.seville_tick
		var opens:int=when+g._ticks_until_open(slot)
		if root.gui_get_focus_owner()!=host._port_popup.find_child("ReturnToStreet",true,false):return failure("wait default")
		if not cancelled:
			await press_button(JOY_BUTTON_B)
			if is_instance_valid(host._port_popup) or when!=g._bank_elapsed_days*Game.DAY_TICKS+g.seville_tick:return failure("cancel wait")
			if not await street(slot):return false
			if not is_instance_valid(host._port_popup) or host._port_popup.name!="WaitForDoor":return failure("reopen wait prompt")
			cancelled=true
		waits+=1
		note("WAIT "+str(slot)+" until "+str(opens))
		await snap("wait_"+str(g.current_port_id())+"_"+str(slot))
		if not await pad_choose(host._port_popup.find_child("WaitUntilOpen",true,false)):return failure("wait")
		if g._bank_elapsed_days*Game.DAY_TICKS+g.seville_tick!=opens:return failure("opening time")
	for i in 130:
		if g._open_facility_slot()==slot or is_instance_valid(host._east_page):break
		await process_frame
	if g._open_facility_slot()!=slot and not is_instance_valid(host._east_page):
		return failure("unavailable "+str(slot))
	entered+=1
	note("ARRIVED slot "+str(slot))
	return true

func watch(panel,label:String,pick:int)->void:
	var pending:String=host._after_east_receipt
	await super.watch(panel,label,pick)
	if not pending.is_empty() and not is_instance_valid(host._east_page) and not is_instance_valid(host._epilogue):
		assert(host.notice==pending and host._after_east_receipt.is_empty(),label+" missing message")
		note("DEFERRED "+pending)
		deferred+=1

func voyage(id:String,limit:int)->bool:
	pad_mode=true
	if not await super.voyage(id,limit):return false
	print("STREETS ",id," doors ",entered," waits ",waits," strides ",strides," cancel ",cancelled," deferred ",deferred)
	return entered>25 and waits>0 and cancelled and strides>100
