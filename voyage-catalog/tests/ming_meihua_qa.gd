extends SceneTree

const Game := preload("res://joao_opening.gd")
const Faces := preload("res://character_portraits.gd")
const MEIHUA := "meihua"


func _initialize() -> void:
	create_timer(45.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.start_east("ming", true)
	assert(_member(game).is_empty())
	assert(game.east.finish(game, 0))
	assert(game.act("door_2") and game.east.finish(game, 0))
	assert(game._ship and game.east.step == 1)
	assert(_member(game).role_id == "reserve")
	assert(game.crew_officer("flagship", "vice").is_empty())
	assert(game.crew_officer("flagship", "accountant") == "yuxi")
	assert(_member(game).portrait_path.ends_with("resident_04.png"))
	assert(Faces.is_portrait(Faces.for_person("李美华")))
	var legacy := _save(game)
	legacy.east.erase("edition")
	game = _load(legacy)
	assert(game.crew_names.count("李美华") == 1 and _member(game).role_id == "reserve")
	assert(game.apply_officer_action("assign_crew_officer", {"officer_id": MEIHUA, "post": "vice"}))
	assert(_member(game).role_id == "vice")
	game = _load(_save(game))
	assert(game.crew_officer("flagship", "vice") == MEIHUA and game.crew_names.count("李美华") == 1)

	# Reach the Ningbo handoff from a saved near-coast journey.
	assert(game.act("to_street"))
	game._departed = true
	var coast := _save(game)
	coast.east.step = 4
	coast.east.choices = "0000"
	coast.location = "port_135"
	game = _load(coast)
	assert(game.act("door_6") and game.east.finish(game, 0))
	assert(game.east.first_choice == 0 and _member(game).role_id == "vice")
	game = _load(_save(game))
	assert(game.act("to_street"))
	game.location = "port_136"
	# The guild no longer doubles as Yingtian's palace.
	assert(game.act("door_6") and not game.east.ready(game))
	assert(game.act("to_street") and _member(game).role_id == "vice")
	assert(game.act("door_5") and game.east.ready(game))
	var farewell := _save(game)
	assert(game.east.finish(game, 0))
	assert(game.east.step == 5 and _member(game).is_empty())
	assert(not game._officer_aboard(MEIHUA) and game.crew_officer("flagship", "vice").is_empty())
	assert(not game.assign_crew_officer("flagship", "vice", MEIHUA))
	assert(game.crew_officer("flagship", "accountant") == "yuxi")
	game = _load(_save(game))
	assert(_member(game).is_empty())

	# If the player gave her a ship, only her appointment ends.
	game = _load(farewell)
	assert(game.receive_prize({"id": "meihua-escort", "type": "caravela_latina", "name": "归帆号",
		"cell": [1, 1], "hull": 22, "hull_max": 24, "crew": 5, "crew_max": 40, "guns": 2,
		"ammo": 3, "movement": 3, "cargo": {}, "water_tenths": 100, "food_tenths": 100}))
	var vessel: Dictionary = game.fleet_prizes[0].duplicate(true)
	assert(game.assign_crew_officer(vessel.id, "captain", MEIHUA))
	assert(game.assign_crew_officer("flagship", "vice", "yuxi"))
	assert(game.east.finish(game, 0))
	assert(game.crew_officer("flagship", "vice") == "yuxi")
	assert(game.crew_officer(vessel.id, "captain").is_empty())
	assert(game.fleet_prizes == [vessel])
	game = _load(_save(game))
	assert(game.fleet_prizes == [vessel] and game.crew_officer("flagship", "vice") == "yuxi")

	for chapter in [5, 8, 9, 10, 11, 12, 13]:
		var later := _save(game)
		later.east.step = chapter
		later.east.choices = "0".repeat(chapter)
		if chapter >= 10:
			later.east.armada = true
		var restored := _load(later)
		assert(_member(restored).is_empty() and restored.crew_officer("flagship", "vice") == "yuxi")
		if chapter == 11:
			var battle := preload("res://east_conflict.gd").new()
			battle.setup(restored, "ming_xudong")
			var rules := battle._profile(battle._plan())
			assert(rules.player_escorts.any(func(ship): return ship.name == "李美华船队"))
			battle.free()
		assert(not restored.assign_crew_officer("flagship", "vice", MEIHUA))
	var japanese := Game.new()
	japanese.start_east("urano")
	assert(_member(japanese).is_empty())
	print("MEIHUA_OK coastal roster, vice appointment, legacy saves, shore handoff, retained hull, returning ally, ending")
	quit()


func _member(game: Game) -> Dictionary:
	var members: Array = game.officer_roster_snapshot().members.filter(func(row): return row.id == MEIHUA)
	assert(members.size() <= 1)
	return {} if members.is_empty() else members[0]


func _save(game: Game) -> Dictionary:
	return JSON.parse_string(JSON.stringify(game.to_save()))


func _load(data: Dictionary) -> Game:
	var restored := Game.new()
	assert(restored.restore(data), "restore chapter %s" % data.east.step)
	return restored
