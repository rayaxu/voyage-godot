extends SceneTree
const Game = preload("res://joao_opening.gd")
const Ships = preload("res://regional_ships.gd")
const Yard = preload("res://shipyard.gd")
const Art = preload("res://ship_art.gd")
const Weather = preload("res://sailing_weather.gd")
const YardPanel = preload("res://interior_ui/scripts/shipyard_menu_panel.gd")
const CoreBattle = preload("res://uw2_core/combat/hex_battle_engine.gd")
const CoreSea = preload("res://uw2_core/sea/sea_voyage.gd")
const Damage = preload("res://jp_battle_damage.gd")

func _initialize():
	run.call_deferred()

func run():
	var group: Array[Dictionary]=[]
	for p in [90,70,50]:
		group.append({"oared":false,"wind_class":2,"propulsion":p,"crew":20,"navigation_watch":50,"minimum_watch":10,"load_percent":80,"navigation_level":0,"navigation_skill":75,"rudder":80})
	# Native sailing scores are twice the displayed knots in this example.
	for i in 3:
		var score=Weather.fleet_knots(0,3,0,[group[i]],-1)
		assert(Weather.compass_knots(Weather.movement_units(score),false)==[9,7,5][i])
	assert(Weather.fleet_knots(0,3,0,group,-1)==10)
	group.remove_at(2)
	assert(Weather.fleet_knots(0,3,0,group,-1)==14)
	group.remove_at(1)
	assert(Weather.fleet_knots(0,3,0,group,-1)==18)
	print("SLOWEST_OK 10 / 14 / 18")
	var game=Game.new()
	game.location="square"
	game.seville_tick=18
	game._forced_entry_cost_ticks=1
	game._commissioned=true
	game._ship=true
	game._enrico=true
	game._tavern_gift=true
	game._visited_mother=true
	game._sailors=20
	game._water_tenths=100
	game._food_tenths=100
	game.balance=150000
	assert(game.act("yard"))
	var original=game.shipyard_menu_snapshot()
	assert(original.available and original.regional_mode==0)
	assert(not game._local_plans(0,770).has("survey_nao"))
	var old=game.to_save()
	old.erase("regional_mode")
	assert(Game.new().restore(old),"original")
	assert(game.apply_shipyard_menu_action("regional_mode",{}))
	assert(game._local_plans(0,770).has("survey_nao") and not game._local_plans(0,770).has("variant_pt_1"))
	assert(game.apply_shipyard_menu_action("regional_mode",{}))
	var panel=YardPanel.new()
	root.add_child(panel)
	panel.populate(game.shipyard_menu_snapshot())
	panel._open_category("build")
	panel._select_item("variant_pt_1")
	assert(panel.find_child("RegionalMode",true,false)!=null)
	assert(panel._action_id=="fleet_yard_build_variant_pt_1")
	print("PANEL_OK ",panel._payload)
	assert(game.apply_shipyard_menu_action(panel._action_id,panel._payload))
	assert(game.balance==97500)
	panel.queue_free()
	var next=Game.new()
	assert(next.restore(JSON.parse_string(JSON.stringify(game.to_save()))),"pending")
	assert(next.regional_mode==2)
	assert(next.apply_shipyard_menu_action("fleet_yard_wait",{}))
	assert(next.apply_shipyard_menu_action("fleet_yard_collect",{}))
	assert(next.fleet_prizes.size()==1 and next.fleet_prizes[0].type=="variant_pt_1")
	assert(not next._local_plans(0,770).has("variant_pt_1"))
	var back=Game.new()
	assert(back.restore(JSON.parse_string(JSON.stringify(next.to_save()))),"delivered")
	print("DELIVERY_OK ",back.fleet_prizes[0].type)
	back.location="pier"
	assert(back.moor_ship(0))
	assert(not back._local_plans(0,770).has("variant_pt_1"))
	assert(back.unmoor_ship(0))
	back._set_escort_crew(back.fleet_prizes[0],1)
	back.sailing_weather.direction=0
	back.sailing_weather.strength=4
	back.sailing_weather.current=-1
	var mixed=back.sailing_knots(0)
	assert(back.moor_ship(0))
	var solo=back.sailing_knots(0)
	assert(solo>mixed)
	print("MOOR_OK ",mixed," -> ",solo)
	assert(back.unmoor_ship(0))
	back._promote_escort(0)
	assert(back.campaign_flagship_profile().type=="variant_pt_1")
	assert(not back._local_plans(0,770).has("variant_pt_1"))
	var restored=Game.new()
	assert(restored.restore(JSON.parse_string(JSON.stringify(back.to_save()))),"promoted")
	var protected_hits=0
	for turn in [1,2,3,4]:
		var hits=[]
		for model in ["md_ship_20","variant_it_2"]:
			var battle=Game.NavalBattle.new({"mode":"fleet","duel_seed":42,
				"player":{"type":model,"hull":100,"crew":120,"cell":[7,9]},
				"enemy":{"type":"md_ship_10","crew":300,"guns":85,"ammo":10,"cell":[5,9],
				"tactics":{"leadership":95,"combat":55,"troops":85,"sword":75,"gunner":1}}})
			battle._turn=turn+1
			battle._fire(battle._enemy,battle._player)
			hits.append(100-battle._player.hull)
		print("ROUND ",turn," ",hits)
		assert(hits[1]==hits[0]-(floori(hits[0]/5.0) if turn<=3 else 0))
		if hits[1]<hits[0]:protected_hits+=1
	assert(protected_hits==3)
	assert(not game._local_plans(2,1000).has("golden_horn"))
	game.guild_jobs.job={"kind":"hunt","phase":Game.GuildJobs.ACTIVE,"deadline":100,"late":false}
	assert(game._guild_job_action("cancel_hunt"))
	assert(not game._local_plans(2,1000).has("golden_horn"))
	game.guild_jobs.job={"kind":"hunt","phase":Game.GuildJobs.ACTIVE,"deadline":100,"late":false}
	assert(game.guild_jobs.record_pirate_victory(10))
	assert(game._guild_job_action("claim"))
	var proof=Game.new()
	assert(proof.restore(JSON.parse_string(JSON.stringify(game.to_save()))))
	assert(proof._local_plans(2,950).has("golden_horn"))
	for id in ["nao","variant_es_1"]:
		var courier=Game.new()
		courier._fleet_class=id
		courier.guild_jobs.job={"kind":"transport","phase":Game.GuildJobs.CLAIM,"deadline":100,"late":false}
		assert(courier._guild_job_action("claim"))
		assert(courier.balance==(1100 if id=="variant_es_1" else 1000))
	print("HUNT_AND_TRANSPORT_OK")
	assert(not game._local_plans(2,949).has("golden_horn"))
	assert(game._local_plans(2,950).has("golden_horn"))
	assert(not game._local_plans(0,1000).has("golden_horn"))
	var survivors=[]
	for id in ["md_ship_20","golden_horn"]:
		var battle=Game.NavalBattle.new({"mode":"fleet","duel_seed":42,"player":{"type":id,"crew":300},
			"enemy":{"type":"md_ship_10","crew":300,"tactics":{"leadership":90,"combat":50,"sword":80,"troops":90,"base_contact":80}}})
		battle._board(battle._enemy,battle._player)
		survivors.append(300-battle._player.crew)
	print("GOLDEN_HORN ",survivors)
	assert(survivors[0]>=7 and survivors[1]==survivors[0]-floori(survivors[0]*0.15))
	var catalog=preload("res://catalog_view.gd").new()
	root.add_child(catalog)
	catalog._show_category(6)
	print("RECORDS ",catalog._records.size())
	assert(catalog._records.size()==74)
	for index in catalog._records.size():catalog._show_item(index)
	catalog.queue_free()
	var count:=0
	for h in Ships.entries.values():
		var id:String=h.id
		var port:=int(h.yards[0].id)
		port=Ships.OFFICES.get(port,port)
		assert(id in game._local_plans(port,1000) or id=="variant_pt_1",id)
		var spec=Yard.campaign_build(id)
		assert(spec.price==h.price and spec.hold==h.hold and spec.volume==spec.hold+spec.crew+spec.guns,id)
		var weather=Weather.fittings(id,spec)
		assert(weather.wind_class==h.rig and weather.crew==h.minimum_crew,id)
		var a=Art.plate(id)
		var b=Art.battle_plate(id)
		assert(a!=null and b!=null and a.get_size()==Vector2(512,384) and b.get_size()==Vector2(32,32),id)
		var contract=Yard.new()
		assert(contract.order(str(port),id,0,60,"teak",{"crew":h.minimum_crew,"gunports":0}))
		var saved=Yard.new()
		assert(saved.restore_campaign_contracts(JSON.parse_string(JSON.stringify(contract.save_campaign_contracts()))))
		var built=Yard.ordered_ship(saved.contract(str(port)))
		assert(built.hold==h.hold+mini(int(h.get("convertible_berths",1000)),h.base_crew-h.minimum_crew)+h.base_guns,id)
		count+=1
	assert(count==49)
	print("ART_AND_ORDER_OK ",count)
	quit()
