extends SceneTree
## Recorded opening duel snapshots, two independent hands with six inputs
## apiece. Take the seed on the last frame before the hand changes.
## Empty enemy card means an identical refill, where slot identity was
## ambiguous. The entire six-card hand is still checked. No save is imported into
## the campaign. These are single exchanges, not twelve consecutive turns.
const Duel=preload("res://joao_yard_duel.gd")
const Deck=preload("res://uw2_core/combat/deck_duel_engine.gd")
const View=preload("res://naval_battle_view.gd")
const CASES=[
	[0,[[0,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]],[1,4],100,579826690,0,113,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[2,8],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]]],
	[0,[[0,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]],[1,4],100,2347162403,1,100,[[0,0],[1,3],[1,6],[2,7],[0,5],[2,7]],[0,8],[[0,7],[2,8],[1,3],[2,1],[1,0],[2,1]]],
	[0,[[0,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]],[1,4],100,1152345360,2,100,[[0,0],[1,4],[1,2],[2,7],[0,5],[2,7]],[2,8],[[0,8],[0,8],[1,3],[2,1],[1,0],[2,1]]],
	[0,[[0,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]],[1,4],100,1165744101,3,113,[[0,0],[1,4],[1,6],[0,6],[0,5],[2,7]],[0,8],[[0,2],[2,8],[1,3],[2,1],[1,0],[2,1]]],
	[0,[[0,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]],[1,4],100,3105336202,4,121,[[0,0],[1,4],[1,6],[2,7],[2,3],[2,7]],[0,8],[[1,1],[2,8],[1,3],[2,1],[1,0],[2,1]]],
	[0,[[0,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]],[1,4],100,2861676233,5,113,[[0,0],[1,4],[1,6],[2,7],[0,5],[1,8]],[0,8],[[0,6],[2,8],[1,3],[2,1],[1,0],[2,1]]],
	[1,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]],[2,8],113,1878050871,0,30,[[2,0],[1,4],[1,6],[2,7],[0,5],[2,7]],[2,6],[[0,8],[0,3],[1,3],[2,1],[1,0],[2,1]]],
	[1,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]],[2,8],113,2034984652,1,57,[[0,5],[2,2],[1,6],[2,7],[0,5],[2,7]],[1,3],[[0,8],[2,6],[1,0],[2,1],[1,0],[2,1]]],
	[1,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]],[2,8],113,2773923170,2,64,[[0,5],[1,4],[0,2],[2,7],[0,5],[2,7]],[],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]]],
	[1,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]],[2,8],113,3920916847,3,113,[[0,5],[1,4],[1,6],[0,5],[0,5],[2,7]],[2,6],[[0,8],[2,8],[1,3],[2,1],[1,0],[2,1]]],
	[1,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]],[2,8],113,1157684698,4,13,[[0,5],[1,4],[1,6],[2,7],[0,3],[2,7]],[1,3],[[0,8],[2,6],[2,7],[2,1],[1,0],[2,1]]],
	[1,[[0,5],[1,4],[1,6],[2,7],[0,5],[2,7]],[[0,8],[2,6],[1,3],[2,1],[1,0],[2,1]],[2,8],113,2935201885,5,113,[[0,5],[1,4],[1,6],[2,7],[0,5],[1,0]],[2,6],[[0,8],[0,7],[1,3],[2,1],[1,0],[2,1]]]
]
var checks:=0
var errors:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		errors+=1
		print("BAD ",what)

func _initialize():
	legacy_midfight()
	for row in CASES:
		one_exchange(row)
	for defend in [false,true]:
		for i in 36:
			paired_hand(10931+i,defend)
	for entry in [
		["win","enemy_escaped","敌方旗舰已撤离"],["win","enemy_withdrew","敌方旗舰已撤离"],
		["loss","duel_loss","单挑落败，我军投降"],["win","surrender","敌军已投降"],
		["loss","surrender","我军已投降"],["win","flagship_sunk","敌方旗舰沉没"],
		["loss","flagship_sunk","我方旗舰沉没"],["draw","sunset","日落休战"],
		["retreat","edge","我方舰队已撤离"],["win","admiral_duel","单挑获胜，敌军投降"],
		["loss","admiral_duel","单挑落败，我军投降"],["win","enemy_surrendered","敌军已投降"],
		["win","fleet_defeated","我方获胜"],["loss","flagship_boarded","我方旗舰已失去战力"],
		["loss","flagship_disabled","我方旗舰已失去战力"]]:
		check(View.settlement_text({"result":entry[0],"resolution":entry[1]})==entry[2],str(entry))
	print("DUEL_CARDS ",checks," checks ",errors," failures")
	quit(0 if not errors else 2)

func legacy_midfight():
	var record=Duel.new(0).save_state()
	var row=CASES[0]
	record.erase("advance_hit_rng")
	record.player=row[1].duplicate(true)
	record.opponent=row[2].duplicate(true)
	record.opponent_card=row[3].duplicate()
	record.rng=row[5]
	var legacy=Duel.new(4)
	check(legacy.restore_state(JSON.parse_string(JSON.stringify(record))),"legacy save")
	check(legacy.choose(0),"legacy choice")
	var continued=legacy.save_state()
	check(not continued.advance_hit_rng,"legacy sequence preserved")
	check(continued.score==113 and continued.rng==2827046149,"legacy next draw "+str(continued.rng))
	var again=Duel.new(5)
	check(again.restore_state(continued) and not again.save_state().advance_hit_rng,"legacy resave")
	record.advance_hit_rng="false"
	check(not again.restore_state(record),"reject invalid timing flag")

func one_exchange(row:Array):
	var fight=Duel.new(0)
	# Feed only the state required for a single decision. The MD trace has no
	# previously rendered exchange, unlike a Godot save after the first turn.
	fight._step=row[0]
	fight._player=row[1].duplicate(true)
	fight._opponent=row[2].duplicate(true)
	fight._opponent_card=row[3].duplicate()
	fight._score=row[4]
	fight._rng=row[5]
	var key="%d/%d"%[row[0],row[6]]
	check(fight.choose(row[6]),"pick "+key)
	var result=fight.save_state()
	check(result.score==row[7],"score "+key+" actual "+str(result.score))
	check(result.player==row[8],"refill "+key)
	if not row[9].is_empty():
		check(result.opponent_card==row[9],"enemy "+key)
	check(result.opponent==row[10],"CPU refill "+key)
	var saved=Duel.new(0)
	check(saved.restore_state(JSON.parse_string(JSON.stringify(result))),"reload "+key)
	check(saved.snapshot().cards==fight.snapshot().cards,"reload cards "+key)
	check(saved.choose(2) and fight.choose(2) and saved.save_state()==fight.save_state(),"continuation "+key)

func paired_hand(sample:int,defend:bool):
	# Compare equal ratings, including the same effective combat skill.
	# Deck duels may finish sooner due to stamina. Stop at the first outcome.
	var rules={"player_defends_first":defend,"draw_at_limit":true}
	var fight=Duel.new(sample,{"equipped_weapon":"波刃剑","armor":40},"generic",100,Duel.HAYREDDIN,rules)
	var deck=Deck.from_fighters({"id":"ours","courage":82,"fencing":1,"weapon_id":12,"armor_id":19},
		{"id":"rival","courage":93,"fencing":32,"weapon_id":12,"armor_id":19},sample,rules)
	for i in 20:
		var a=fight.snapshot()
		var b=deck.snapshot()
		if not a.result.is_empty() or not b.outcome.is_empty():break
		check(a.phase==b.phase,"phase")
		for j in 6:
			check(a.cards[j].action==b.cards[j].action and a.cards[j].value==b.cards[j].value,"card")
		var pick=(sample+i)%6
		check(fight.choose(pick) and deck.select_card(pick).ok,"valid action")
		check(fight.snapshot().joao_score==deck.snapshot().player_balance,"balance "+str(sample))
