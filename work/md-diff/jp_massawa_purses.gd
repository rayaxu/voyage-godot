extends SceneTree
const G:=preload("res://joao_opening.gd")
const Bridge:=preload("res://uw2_core/runtime_bridge.gd")
const AI:=preload("res://uw2_core/fleet_ai.gd")
func _initialize()->void:
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var g:=G.new()
	var errors:=0
	var samples:=0
	var observed:=0
	for row:Array in rows:
		var incomes:Array[int]=[]
		incomes.assign(row[2])
		var first:=G.FleetContacts.new()
		first.advance_month(30,incomes)
		var next:=G.FleetContacts.new()
		if not next.restore_state(JSON.parse_string(JSON.stringify(first.save_state()))):errors+=1
		next.set_live_clock(30,24,42,0)
		var world:=next.navigation_at(30,24,42)
		var slot:=int(row[1])
		var fleet:Dictionary=world.ai_fleets["md-%02d"%slot]
		if int(fleet.get("dock_revenue",-1))!=incomes[2] or fleet.mode=="reserved":
			print("bad fleet ",slot," ",fleet.mode," ",fleet.nation," ",fleet.get("dock_revenue",-1))
			errors+=1
		g.massawa.defense_group=slot-25
		fleet.treasury=int(row[3])
		fleet.loot_item=int(row[4][0])
		var profile:=g.massawa.defense_from_fleets(world.ai_fleets)
		if profile.gold!=(int(row[3])+1)*100 or profile.loot_item!=int(row[4][0]):errors+=1
		observed+=1
		for draw:Array in row[5]:
			fleet.dock_items=row[4].duplicate()
			world.rng.ai=int(draw[0])
			AI.stock_departure(world,fleet,int(fleet.get("dock_revenue",0)))
			profile=g.massawa.defense_from_fleets(world.ai_fleets)
			if profile.gold!=(int(draw[1])+1)*100 or world.rng.ai!=int(draw[2]) or profile.loot_item!=int(draw[3][0]):
				if samples<3:print("bad ",draw," ",profile.gold," ",world.rng.ai," ",fleet.dock_items)
				errors+=1
			for i in 4:
				if int(fleet.dock_items[i])!=int(draw[3][i]):errors+=1
			samples+=1
	var contacts:=g.fleet_contacts
	contacts.set_live_clock(0,24,42,0)
	var world:=contacts.navigation_at(0,24,42)
	var fleet:Dictionary=world.ai_fleets["md-29"]
	print("opening revenues ",contacts._dock_revenues," fleet ",fleet.get("dock_revenue",-1))
	if int(fleet.get("dock_revenue",0))<=0:errors+=1
	var incomes:Array[int]=[]
	incomes.assign(rows[0][2])
	contacts.advance_month(30,incomes)
	var saved=JSON.parse_string(JSON.stringify(contacts.save_state()))
	if not contacts.restore_state(saved):errors+=1
	saved.dock_revenues[2]=-1
	if contacts.restore_state(saved):errors+=1
	saved.dock_revenues[2]=800001
	if contacts.restore_state(saved):errors+=1
	saved.erase("dock_revenues")
	saved.navigation.fleets["md-29"].erase("dock_revenue")
	var legacy:=G.new()
	if not legacy.fleet_contacts.restore_state(saved) or legacy.fleet_contacts.navigation_at(0,24,42).ai_fleets["md-29"].get("dock_revenue",0)!=1340:errors+=1
	world=contacts.navigation_at(0,24,42)
	fleet=world.ai_fleets["md-29"]
	fleet.mode="docked"
	fleet.port_id=2
	fleet.dock_days=1
	contacts.navigation_at(1,24,42)
	print("departure ",fleet.mode," purse ",fleet.treasury)
	if fleet.mode=="docked" or int(fleet.treasury) not in [135,136,137]:errors+=1
	g._bank_elapsed_days=1
	g.seville_tick=24
	var bridge:=Bridge.new()
	var projected:=bridge.sync_from_legacy(g)
	var enemy:=g.massawa.defense_from_fleets(projected.ai_fleets)
	if enemy.gold!=(fleet.treasury+1)*100 or enemy.loot_item!=fleet.loot_item:errors+=1
	print("slot 29 projected prize ",enemy.gold," item ",enemy.loot_item)
	print("JP snapshots ",observed," resupply ",samples," errors ",errors)
	quit(int(samples!=480 or observed!=20 or errors!=0))
