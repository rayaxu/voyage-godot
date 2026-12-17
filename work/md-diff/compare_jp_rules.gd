extends SceneTree
# The expected side is collected by jp_rule_oracle.py from the original 68000 routines.
const W = preload("res://sailing_weather.gd")
const Market = preload("res://market_rates.gd")
const R = preload("res://sea_rations.gd")
var errors := 0

func _initialize() -> void:
	var cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var market := Market.new()
	var game := preload("res://joao_opening.gd").new()
	game._ship = true
	game._commissioned = true
	game.configure_campaign_flagship("coastal_caravel")
	game.location = "regional_pier"
	var economy := preload("res://economy.gd").new()
	var duel := preload("res://joao_yard_duel.gd").new(1)
	for suite in ["speed", "weather", "rations", "prices", "bids", "repairs", "investment", "training", "duels", "discovery", "orders", "hazards", "dial", "checkout", "months", "battle_growth"]:
		var failed := 0
		assert(not cases[suite].is_empty())
		for row in cases[suite]:
			var actual: Array
			var expected: Array
			if suite == "speed":
				var a: Array = row[0]
				var profiles: Array[Dictionary] = []
				var masses := []
				for s in row[1]:
					var p := W.fittings("", {"native_index": int(s.model)})
					p.minimum_watch = p.crew
					p.merge(s,true)
					var used := int(s.water/10) + int(s.food/10) + int(s.ammo+s.material+s.boxes)
					var mass := W.sailing_load(used,int(s.crew),int(s.guns),int(s.gun))
					masses.append(mass)
					p.load_percent = W.load_percent(mass, int(p.berth_capacity))
					profiles.append(p)
				var knots := W.fleet_knots(int(a[1]),int(a[2]),int(a[0]),profiles,int(a[3])*8+int(a[4]))
				actual = [masses, W.movement_units(knots)]
				expected = [row[2],row[3]]
			elif suite == "weather":
				var a: Array = row[0]
				var model := W.new()
				model.period = 0
				model.seed = int(a[3])
				model.advance(Vector2(a[0],a[1]),int(a[2]),8,int(a[4]),int(a[5]))
				actual = [model.direction * 8 + model.strength, model.current, 1 if model.storm else 2 if model.calm else 3 if model.fog else 0,model.seed]
				expected = row[1]
			elif suite == "prices":
				actual = [market.price_at(int(row[0]),int(row[1]),row[2],1000,row[3],int(row[4]))]
				expected = [row[5]]
			elif suite == "bids":
				var terms := Market.bid_terms(int(row[0]),int(row[1]),int(row[2]),row[3],row[4]==1,row[4]==2)
				actual = [terms.counter,terms.price]
				expected = [row[5],row[6]]
			elif suite == "months":
				actual = _settle_month(row)
				expected = [row[2],row[3]]
			elif suite == "battle_growth":
				actual = _grow(row[0])
				expected = row[1]
			elif suite == "checkout":
				var a: Array = row[0]
				var port := int(a[0])
				var id := int(a[1])
				var buy: bool = a[2]
				var count := int(a[6])
				game.regional_id = port
				game.economy._ports[port].commerce = int(a[3])
				for i in 10: game.market_rates._indices[10*port+i] = int(a[4])-50
				game.cargo.clear()
				game.balance = int(a[5])
				if not buy: game.cargo[str(id)] = count
				var plan := game._plan_trade(id,buy,count,0,game.balance,game._trade_rate_snapshot(port))
				game._settle_quote(id,buy,count,plan)
				actual = [game.balance,game.cargo.get(str(id),0),Array(game.market_rates._indices.slice(port*10,port*10+10))]
				expected = row[1]
			elif suite == "dial":
				actual = [W.compass_knots(int(row[0]),row[1] != 0)]
				expected = [row[2]]
			elif suite == "orders":
				var yard := preload("res://shipyard.gd")
				var model: Dictionary = yard._native.models[int(row[0])]
				var build := yard.campaign_build(model.id,yard.CAMPAIGN_MATERIALS.keys()[int(row[1])])
				actual = [build.price,build.hull,yard.delivery_days(build.duration,row[2])]
				expected = row.slice(3)
			elif suite == "hazards":
				actual = _hazard(row[0])
				expected = row[1]
			elif suite == "repairs":
				actual = [preload("res://fleet_shipyard.gd").repair_price(row[0],row[1],row[2])]
				expected = [row[3]]
			elif suite == "investment":
				economy._ports.clear()
				economy.configure_port(0,6,row[0],300,false,row[3])
				actual = economy.quote_investment(0,row[1],"commerce",row[2],50000).port.shares
				# The MD carries six shares. Verify all six and require the
				# reserved, Ming and Japan slots to stay zero in this fixture.
				assert(row[4].size()==6)
				expected = row[4].duplicate()
				expected.append_array([0,0,0])
			elif suite == "training":
				actual = _arrive(row)
				expected = [row[3],row[4]]
			elif suite == "duels":
				var attacker := {"strength":row[1][0],"fencing":row[1][1],"family":row[1][2],"weapon":row[1][3]}
				var defender := {"strength":row[2][0],"fencing":row[2][1],"armor":row[2][2]}
				duel._rng = int(row[0])
				var damage := duel._damage(attacker,defender,row[3],row[4])
				actual = [damage,duel._rng]
				expected = [row[5],row[6]]
			elif suite == "discovery":
				actual = [int(preload("res://adventure_fame.gd").can_find(row[0],row[1],row[2],row[3]))]
				expected = [row[4]]
			else:
				var ships: Array[Dictionary] = []
				ships.assign(row[0].duplicate(true))
				R.issue(ships,row[1],row[2])
				actual = []
				for s in ships:
					actual.append([s.crew,s.morale,s.food,s.water])
				expected = row[3]
			if not _equal(actual, expected):
				if failed < 2: print(suite," input ",JSON.stringify(row).left(440)," expected ",expected," got ",actual)
				failed += 1
		print(suite, " checked ",cases[suite].size()," mismatches ",failed)
		errors += failed
	quit(int(errors > 0))

func _equal(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for index in a.size():
			if not _equal(a[index], b[index]): return false
		return true
	return a == b

func _arrive(row: Array) -> Array:
	var growth := preload("res://voyage_experience.gd").new()
	growth.navigation = int(row[2][0][0])
	growth.navigation_xp = int(row[2][0][1])
	var members: Array[Dictionary] = []
	for i in row[2].size():
		var info: Array = row[2][i]
		var stats := {"航海等级":int(info[0])}
		for k in 4: stats[growth.SKILLS[k]] = int(info[2][k])
		members.append({"id":str(i),"name":str(i),"admiral":i==0,"full_rate":i in [0,2,3],"stats":stats})
		growth.crew_training[str(i)] = {"level":int(info[0]),"xp":int(info[1]),"bonus":[0,0,0,0]}
	growth.award_passage(int(row[0]),members,int(row[1]))
	var after := []
	for member in members:
		var record: Dictionary = growth.crew_training[member.id]
		var stats: Dictionary = growth.officer_record(member).stats
		var attrs := []
		for k in growth.SKILLS: attrs.append(stats[k])
		after.append([record.level,record.xp,attrs])
	return [after,growth.training_seed]

func _hazard(a: Array) -> Array:
	var weather := W.new()
	var place := Vector2(a[2],a[3])
	weather.period = 0
	weather.direction = 1
	weather.strength = 3
	weather.seed = int(a[4])
	weather.storm = a[0] == 1
	if a[0] == 2: weather.calm = W.CALM_FORECAST if a[1]==64 else W.BECALMED
	if a[0] == 3: weather.fog = W.FOG_FORECAST if a[1]==64 else W.FOG_ACTIVE
	weather.storm_pending = weather.storm and a[1] == 64
	weather.hazard_day = 0 if a[1]==128 else -1
	var points := 0
	var result := weather.advance(place,4,8,40,0)
	if result == "hit":
		weather.storm_animation_roll()
		if not a[8]:
			points = weather.damage(int(a[5]),int(a[6]),a[7])
		weather.finish_storm_phase(place,4,40,0)
	return [weather.direction*8+weather.strength,weather.current,1 if weather.storm else 2 if weather.calm else 3 if weather.fog else 0,weather.seed,points]

func _settle_month(row: Array) -> Array:
	var economy := preload("res://economy.gd").new()
	var rates := Market.new()
	rates.rng_state = int(row[0])
	for i in 100:
		var port: Dictionary = economy._ports[i]
		var pair: Array = row[1][i]
		port.commerce = int(pair[0][0])
		port.commerce_pending = int(pair[0][1])
		port.industry = int(pair[0][2])
		port.industry_pending = int(pair[0][3])
		for k in 10: rates._indices[10*i+k] = int(pair[1][k])
	economy.settle_month()
	rates.settle_month()
	var after := []
	for i in 100:
		var port: Dictionary = economy._ports[i]
		after.append([[port.commerce,port.commerce_pending,port.industry,port.industry_pending],
			Array(rates._indices.slice(10*i,10*i+10))])
	return [after,rates.rng_state]


func _grow(a: Array) -> Array:
	var model := preload("res://voyage_experience.gd").new()
	model.combat = int(a[0])
	model.combat_xp = int(a[1])
	model.award_attacks(a[3],a[2],int(a[4]))
	var attrs := []
	for i in 6: attrs.append(int(a[2][i])+model.combat_bonus[i])
	return [model.combat,model.combat_xp,attrs,model.training_seed]
