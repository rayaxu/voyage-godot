extends SceneTree
const Game = preload("res://joao_opening.gd")
const XP = preload("res://voyage_experience.gd")
var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",label)
		failures += 1

func _initialize() -> void:
	var g := Game.new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier"]:
		_check(g.act(action),action)
	var roster: Dictionary = g.officer_roster_snapshot()
	var mate: Array = roster.members.filter(func(row): return row.id == "md_crew_069")
	if mate.is_empty():
		printerr("FAIL Rocco missing")
		quit(2)
		return
	_check(roster.members[0].nav_xp==0 and roster.members[0].combat_xp==0,"Joao starts at zero XP")
	_check(mate[0].nav_lv==30 and mate[0].nav_xp==200 and mate[0].combat_lv==32 and mate[0].combat_xp==310,"Rocco at Lisbon")
	var officer: Dictionary
	for row in g.fleet_officers():
		if row.id == "md_crew_069": officer=row
	var growth = g.voyage_experience
	_check(growth.INITIAL_XP.data.size()==114, "fixed slots")
	_check(growth.officer_xp("md_random_069")==Vector2i.ZERO,"no inherited XP on slot reuse")
	_check(growth.officer_xp("md_crew_079")==Vector2i(300,80),"Piri Reis initial XP")
	_check(growth.officer_xp("md_crew_072")==Vector2i(140,20),"second story crew")
	var training: Array[Dictionary] = [{"admiral":false,"full_rate":true,"id":officer.id,"stats":officer.stats,"name":officer.name}]
	growth.award_passage(3,training,123)
	growth.award_officer(officer,[11,16],123)
	_check(growth.officer_xp(officer.id)==Vector2i(218,337),"first voyage and first battle add to initial values")
	var save := g.to_save()
	var copy := Game.new()
	_check(copy.restore(JSON.parse_string(JSON.stringify(save))),"real roster save reload")
	var resumed = copy.voyage_experience
	_check(resumed.officer_xp(officer.id)==Vector2i(218,337),"XP restored")
	resumed.award_passage(2,training,123)
	resumed.award_officer(officer,[5],123)
	_check(resumed.officer_xp(officer.id)==Vector2i(226,342),"no double credit after reload")
	var old: Dictionary = resumed.save_state()
	old.crew_combat[officer.id].xp=0
	old.crew_training[officer.id].xp=0
	var legacy := XP.new()
	_check(legacy.restore(old) and legacy.officer_xp(officer.id)==Vector2i.ZERO,"existing zeroes take priority over initial XP")
	for key in XP.START:
		var state := XP.new(key)
		var initial: Array = XP.START[key]
		_check([state.navigation,state.combat,state.navigation_xp,state.combat_xp]==initial,"captain "+key)
	print("OFFICER XP ",checks," checks ",failures," failures")
	quit(1 if failures else 0)
