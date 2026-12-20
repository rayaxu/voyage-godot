extends "res://tests/east_streets_qa.gd"
## Fixed daytime visit per port. Walk the streets with normal pad input, use
## the room's normal to_street action, and verify the saved door and return cell.
func voyage(id:String,_limit:int)->bool:
	pad_mode=true
	active=id
	var checked:=0
	for port in [135,130,136,98,99,94,131,132,133,134,137,138,139,140,141,142,143,144,145]:
		var g:=Game.new()
		g.start_east("ming")
		g._departed=true
		g.court.rank=1
		g.east.step=8
		g.east.choices="00000000"
		g.location=str(Game.TOWN_IDS.find_key(port))
		g.seville_tick=20
		g._forced_entry_cost_ticks=1
		host.game=g
		host.page="play"
		host.street_cell=g.facility_steps()[3]
		host._render()
		await settle(6)
		var town:String=g.location
		var slots:Dictionary=g.facility_steps()
		# Positions saved before the R33 layout revision. Use the same render path
		# as loading a slot, including the blocked Lisbon default at (25,13).
		var before := {99:Vector2i(17,5), 133:Vector2i(8,4), 134:Vector2i(16,5), 136:Vector2i(4,1), 98:Vector2i(17,4)}
		if before.has(port):
			host.street_cell=before[port]
			host._render()
			await settle(6)
			var ui=host.port_ui
			var pos:Vector2i=ui.player_cell()
			if not ui._is_player_street_cell(pos) or (pos != slots[3] and ui._compute_bfs_path(slots[3]).is_empty()):
				return failure("legacy street "+town+str(pos))
			host.street_cell=slots[3]
			host._render()
			await settle(6)
			if host.port_ui.player_cell()!=slots[3]:return failure("valid street moved "+town)
		for slot in slots:
			# The Sakai residence belongs to Joao's final chapter. It is
			# neither the new office nor an always-open public counter.
			if port == 98 and slot == 7:
				if g.facility_open(slot):return failure("story lock absent")
				continue
			if not g.facility_open(slot):
				var wait=g._ticks_until_open(slot)
				if wait<=0:return failure("cannot open "+town+str(slot))
				g.seville_tick=(g.seville_tick+wait)%48
				host._render()
				await settle(6)
			if not await street(slot):return false
			entered+=1
			await settle(5)
			if g.location!=town+"_room" or g._open_facility_slot()!=slot or not g._visit_is_current():
				return failure(str([town,slot,g.location,g.seville_slot,g.door_denied_notice]))
			if not Game.new().restore(JSON.parse_string(JSON.stringify(g.to_save()))):
				return failure("slot load "+str([town,slot]))
			if not g.act("to_street") or g.location!=town or g.facility_return_cell!=slots[slot]:
				return failure("exit "+str([town,slot,g.location,g.facility_return_cell]))
			host.street_cell=g.facility_return_cell
			host._render()
			await settle(6)
			if not is_instance_valid(host.port_ui) or host.port_ui.player_cell()!=slots[slot]:
				return failure("door exit blocked "+town+" "+str(slot))
			checked+=1
		print("WALKED "+town+" ",slots.size()," doors")
	print("PORT_ROUNDS ",checked," entries, strides ",strides)
	return checked==126
