extends SceneTree

const Game := preload("res://joao_opening.gd")
const Weather := preload("res://sailing_weather.gd")

func _initialize() -> void:
	var g := Game.new()
	g._ship = true
	g._commissioned = true
	g.configure_campaign_flagship("coastal_caravel")
	g._sailors = 20
	g._water_tenths = 58
	g._food_tenths = 58
	g.sailing_weather.direction = 0
	g.sailing_weather.strength = 3
	g.sailing_weather.current = 0
	g.voyage_experience.navigation = 1
	var counts := []
	for i in 8:
		counts.append(floori(1.5*g.sailing_knots(i)))
	print("Lisbon ",counts, " skill ",g.sailing_captain_profile())
	var ok := counts == [28,36,36,31,25,31,36,36]
	g.sailing_weather.current = 34
	var saved := g.sailing_weather.save_state()
	var restored := Weather.new()
	ok = ok and restored.restore(saved) and restored.current == 34
	saved.erase("current")
	ok = ok and restored.restore(saved) and restored.current == -1
	saved.current = 64
	ok = ok and not restored.restore(saved)
	var sea := preload("res://lisbon_sea.gd").new()
	sea.voyage_model = g
	sea._heading = Vector2.RIGHT
	g.sailing_weather.current = 0
	print("full sail: ", sea.current_knots(), " knots, ", sea._sailing_speed(Vector2.RIGHT), " cells/sec")
	ok = ok and sea.current_knots() == 12 and is_equal_approx(sea._sailing_speed(Vector2.RIGHT),4.5)
	g.camp_cell = Vector2i(10,10)
	ok = ok and sea.current_knots() == 0
	g.camp_cell = Game.NO_CAMP
	sea.sail_level = 0
	ok = ok and sea.current_knots() == 0
	sea.free()
	var front := Weather.new()
	front.period = 0
	front.seed = 1
	front.storm = true
	front.storm_pending = true
	var place := Vector2(936,360)
	var old := front.save_state()
	old.erase("storm_pending")
	old.erase("hazard_day")
	ok = ok and restored.restore(old) and not restored.storm_pending
	ok = ok and restored.restore(front.save_state()) and restored.storm_pending
	for tick in [8,16,24,32,40,48]:
		for item in [front,restored]:
			item.advance(place,4,tick,40,0)
			item.storm_animation_roll()
			item.damage(1,75,true)
			item.finish_storm_phase(place,4,40,0)
		ok = ok and front.save_state() == restored.save_state()
		if tick < 48: ok = ok and front.storm and front.hazard_day == 0
		ok = ok and restored.restore(front.save_state())
	var battle_ok := _battle_resume()
	print("battle resume ",battle_ok)
	ok = ok and battle_ok
	print("integration ",ok)
	quit(0 if ok else 1)

func _battle_resume() -> bool:
	var battle := Game.NavalBattle.new({"mode":"fleet", "duel_seed":17, "settlement_power":0,
		"player":{"cell":[7,9],"crew":20,"guns":8,"ammo":5,"hull":27},
		"enemy":{"cell":[7,7],"crew":12,"guns":0,"ammo":0,"hull":2,"hull_max":4}})
	if not battle.act("fire_0"): return false
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(battle.save_state()))
	var resumed := Game.NavalBattle.new()
	if not resumed.restore_state(snapshot): return false
	if not resumed.act("fire_0") or not battle.act("fire_0"): return false
	var receipt := resumed.claim_settlement()
	if receipt.is_empty() or receipt != battle.claim_settlement() or not resumed.claim_settlement().is_empty(): return false
	if receipt.attack_awards != [20,60] or receipt.combat_experience != 80: return false
	var g := Game.new()
	g.sailing_weather.seed = 1
	g.apply_campaign_ship_damage(receipt)
	var growth := g.voyage_experience
	if growth.combat != 2 or growth.combat_xp != 50 or growth.combat_bonus.max() == 0: return false
	var saved: Dictionary = JSON.parse_string(JSON.stringify(growth.save_state()))
	var restored := Game.VoyageExperience.new()
	if not restored.restore(saved) or restored.combat_bonus != growth.combat_bonus: return false
	saved.erase("combat_bonus")
	if not restored.restore(saved) or restored.combat_bonus.max() != 0: return false
	snapshot.attack_awards = [200]
	if resumed.restore_state(snapshot): return false
	snapshot.erase("attack_awards")
	return resumed.restore_state(snapshot)
