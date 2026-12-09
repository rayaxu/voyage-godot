extends SceneTree

const Contacts = preload("res://sea_fleet_encounters.gd")
const Battle = preload("res://naval_battle.gd")

func _initialize() -> void:
	var fleets := [{"id":"test-a","position":[10,10],"enemy":{"cell":[4,3],"hull":1}},
		{"id":"test-b","position":[10,10],"enemy":{"cell":[4,3],"hull":1}}]
	var before := Contacts.new(fleets).save_state()
	before.rebuild_seed = 1251
	var seeds := {}
	var results := {}
	for day in [1,2]:
		for id in ["test-a","test-b"]:
			var last := {}
			for attempt in 2:
				var contacts := Contacts.new(fleets)
				if not contacts.restore_state(JSON.parse_string(JSON.stringify(before))):
					quit(1)
					return
				var battle := contacts.begin(id,Vector2(10,10),day,{"cell":[4,4],"hull":40,"crew":20,"guns":10,"ammo":3})
				if battle==null or not battle.act("fire_0"):
					quit(1)
					return
				var seed_value: int = battle.save_state().duel_seed
				var resumed := Battle.new()
				if not resumed.restore_state(JSON.parse_string(JSON.stringify(battle.save_state()))):
					quit(1)
					return
				var actual := battle.claim_settlement()
				if actual!=resumed.claim_settlement() or (attempt==1 and actual!=last):
					printerr("Settlement differs after replay of ",id," day ",day)
					quit(1)
					return
				last = actual
				seeds[seed_value] = true
				results[actual.diplomacy_rolls] = true
	print("Distinct battle seeds ",seeds.size(),", diplomatic draws ",results.size())
	quit(int(seeds.size()!=4 or results.size()<2))
