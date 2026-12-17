extends SceneTree

const Rules = preload("guild_rules.gd")

const Market = preload("res://port_market.gd")

func _trade_for_unlock(market: RefCounted, good: String, units: int) -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/expansion.json")).entries.ports
	var source := {}
	var buyer := {}
	var offer := {}
	var bid := {}
	for p in entries:
		for row in p.get("market", []):
			if row.good == good:
				source = p
				offer = row
		for row in p.get("imports", []):
			if row.good == good and int(row.quota) > int(bid.get("quota", 0)):
				buyer = p
				bid = row
	assert(not source.is_empty() and not buyer.is_empty() and source.id != buyer.id)
	while market.sales_total(good) < units:
		assert(market.dock(source))
		assert(market.wait_for_market(source.id))
		var n := mini(mini(12, int(offer.stock)), mini(int(bid.quota), units - market.sales_total(good)))
		assert(n > 0)
		for i in n:
			assert(market.buy(source.id, offer))
		assert(market.dock(buyer))
		for i in n:
			assert(market.sell(buyer.id, bid))

func _initialize() -> void:
	var root := str(get_script().resource_path).get_base_dir()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "/八国商会.json"))
	var regions: Array = JSON.parse_string(FileAccess.get_file_as_string(root + "/商会海区.json"))
	var ids := {}
	for zone in regions:
		for p in zone.ports:
			assert(not ids.has(int(p.id)))
			ids[int(p.id)] = zone.id
	assert(ids.size() == 116)
	var companies := {}
	var names := {}
	var counts := {}
	var candidates := 0
	for c in d.companies:
		assert(not companies.has(c.id))
		companies[c.id] = c
		counts[c.id] = 0
		assert(ids[int(c.home_id)] in c.regions)
	for p in d.officers:
		assert(not names.has(p.name))
		names[p.name] = true
		assert(p.abilities.size() == 8)
		counts[p.company] += 1
		var ctx := {"company":p.company,"free_to_leave":true,"protected":false,"has_replacement":true,"already_hired":false,"first":true,"own":35,"rival":15,"distinct_routes":int(p.proof) if p.proof>2 else 2}
		assert(Rules.can_introduce(p,ctx) == p.transfer)
		if p.transfer:
			candidates += 1
		ctx.rival = 16
		assert(not Rules.can_introduce(p,ctx))
		ctx.partner_jobs = int(p.backup_referrals)
		assert(Rules.can_introduce(p,ctx) == p.transfer)
		ctx.cooldown_days_left = 1
		assert(not Rules.can_introduce(p,ctx))
		ctx.cooldown_days_left = 0
		ctx.protected = true
		assert(not Rules.can_introduce(p,ctx))
	for n in counts.values():
		assert(n in [4,5])
	assert(names.size()==88 and candidates==68 and counts.size()==20)
	var quoted := 0
	for s in d.variants:
		var y := int(s.yard_id)
		var level := int(s.build_level)
		assert(companies[s.company].ship == s.id)
		assert(Rules.quote(s, {}, y, level).is_empty())
		for event in ["cooperation","wartime_delivery","senior_joined"]:
			var rec := {"visited":[y],"firms":{},"achievements":{}}
			rec.firms[s.company] = {}
			rec.firms[s.company][event] = true
			rec.achievements[s.id] = int(s.qty)-1
			assert(not Rules.missing(s,rec).is_empty())
			rec.achievements[s.id] += 1
			var q := Rules.quote(s,rec,y,level)
			assert(not q.is_empty(),str(s.name))
			assert(q.price==int(s.teak_price) and q.days==int(s.initial_days) and q.hold==int(s.hold))
			assert(Rules.quote(s,rec,y+1,level).is_empty())
			assert(Rules.quote(s,rec,y,int(s.industry)-1).is_empty())
			rec.achievements.clear()
			rec.chairs=[int(s.home_region)]
			assert(Rules.missing(s,rec).is_empty())
			assert(not Rules.quote(s,{"licenses":[s.id]},y,level).is_empty())
			quoted += 1
	var yards := 0
	for s in d.existing:
		for y in s.yards:
			var level := int(y.industry)+50*int(y.steps)
			var sale: Dictionary = s.get("sales",{})
			assert(Rules.legacy_available(s,y.key,level,sale))
			assert(not Rules.legacy_available(s,y.key,int(s.industry)-1,sale))
			for k in sale:
				var shortfall := sale.duplicate()
				shortfall[k] -= 1
				assert(not Rules.legacy_available(s,y.key,level,shortfall))
			var market := Market.new()
			market.balance = 1000000
			for k in sale:
				_trade_for_unlock(market, k, int(sale[k]))
			assert(market.dock({"id":y.key,"trade_region":"test"}))
			for i in int(y.steps):
				assert(market.invest_industry(y.key))
			assert(market.order_ship(y.key, s.id))
			assert(not market.collect_ship(y.key))
			assert(market.wait_for_construction(y.key))
			assert(market.collect_ship(y.key))
			if not sale.is_empty():
				assert(not market.order_ship(y.key,s.id))
			yards += 1
	assert(quoted==60 and d.existing.size()==14)
	print("GUILD_OK ports=",ids.size()," firms=",companies.size()," roster=",names.size()," eligible=",candidates," quotes=",quoted," existing_yards=",yards)
	quit()
