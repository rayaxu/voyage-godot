extends SceneTree
const AI := preload("res://jp_battle_ai.gd")
const Gains := preload("res://fleet_contacts_catalog.gd")
const XP := preload("res://voyage_experience.gd")
const Damage := preload("res://jp_battle_damage.gd")
const Motion := preload("res://jp_sea_motion.gd")
const Fame := preload("res://adventure_fame.gd")
const Game := preload("res://joao_opening.gd")
var errors := 0

func unit(a: Array) -> Dictionary:
	var ship := {"cell":Vector2i(a[0],a[1]),"ratings":[0,a[7],a[7],a[7],a[7]]}
	for i in ["face","mode","momentum","ammo","reach","contact","crew","hull","cap","level","skill","rudder","speed"].size():
		var k: String = ["face","mode","momentum","ammo","reach","contact","crew","hull","cap","level","skill","rudder","speed"][i]
		ship[k] = int(a[i+2])
	return ship

func vessel(row:Array, lead:bool) -> Dictionary:
	var ship := {"stock":30,"contact":Damage.contact(row[9],row[7],lead),"ratings":[0]}
	for index in 5:
		if index: ship.ratings.append((11-index)*int(row[11]))
	var fields := ["crew","hull","hull_max","rudder","speed","guns","troops","combat","leadership","sword","gunner"]
	for i in fields.size(): ship[fields[i]]=int(row[i])
	return ship

func _water(cell:Vector2i,x:int,y:int,bits:int) -> bool:
	var offset := cell-Vector2i(x,y)+Vector2i.ONE
	for dx in 2:
		for dy in 2:
			if bits & (1<<((offset.y+dy)*4+offset.x+dx)): return false
	return true

func _initialize() -> void:
	var suites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var pos := Vector4i(1000,512,0,0)
	var g := Game.new()
	g._ship=true
	g._commissioned=true
	g.configure_campaign_flagship("coastal_caravel")
	g._sailors=20
	g._water_tenths=58
	g._food_tenths=58
	for suite in suites:
		var fails:=0
		for idx in suites[suite].size():
			var row = suites[suite][idx]
			var a: Array = row[0]
			var result := []
			match suite:
				"loot":
					var mode:=int(a[1])
					var available:=Gains.can_take_loot(20 if mode==3 else 19,mode!=2,128 if mode==1 else 0)
					result=[Gains.victory_gold(int(a[0])),9 if available else (3 if mode==3 else 255)]
				"cadence":
					var weather:=Game.SailingWeather.new()
					weather.begin_passage(5,int(a[0]))
					var now:=240+int(a[1])
					weather.period=(now-1)/8
					weather.last_weather_tick=now-1
					result=[int(weather.weather_due(now))]
					weather.advance(Vector2(118,358),4,now,100,10)
					var saved:=Game.SailingWeather.new()
					if not saved.restore(weather.save_state()) or saved.weather_due(now) or not saved.weather_due(288):
						result=[-1]
					saved.advance(Vector2(118,358),4,288,100,10)
					if saved.weather_due(289): result=[-2]
				"assist":
					var leader:Array=a[1][0]
					var stats:={"leadership":int(leader[1]),"sword":int(leader[2]),"combat":int(leader[3]),"gunner":int(int(leader[4])!=0)}
					var aides:=[]
					if int(a[0])==0:
						for person in a[1].slice(1):
							if int(person[0]) in [3,5]:
								aides.append({"skills":int(person[4]),"stats":{"统率力":person[1],"剑术":person[2],"战斗等级":person[3]}})
					Damage.assist(stats,aides)
					result=[stats.leadership,stats.sword,stats.combat,stats.gunner]
				"pending":
					var model:=Fame.new()
					for k in a.size():
						if int(a[k])&128: model._inactive[k+130]=true
						if int(a[k])&32: model._findings[k+130]=true
						if int(a[k])&16: model._reported[k+130]=true
					model._layout="joao"
					for entry in model.pending_reports(): result.append(entry.id)
				"battery":
					var key:String=["","cannon","demi_cannon","cannon_pedro","culverin","demi_culverin","saker","special"][int(a[2])]
					var gun:Dictionary=Game.FleetYard.CANNONS.get(key,{"range":5,"power":20} if key=="special" else {"range":0,"power":0})
					result=Damage.ratings(gun.power,gun.range)+[gun.range,Damage.contact(a[3],a[4],bool(a[0]) or bool(a[1]))]
				"order": result = AI.order(a[0],a[1],a[2],a[3],bool(a[4]))
				"result": result = [AI.outcome(a[0],a[1],a[2],a[3])]
				"plan": result = AI.new().plan(a[0].map(unit),a[1].map(unit),a[2],a[3],a[4])
				"target": result = AI.choose(unit(a[0]),a[1].map(unit),a[2])
				"fire","board":
					var rng := Damage.new(a[0])
					var first := vessel(a[2][0],true)
					var second := vessel(a[2][1],false)
					if suite=="board": rng.board(first,second)
					else: rng.fire(first,second,a[1])
					result=[first.crew,second.crew,second.hull,second.hull_max,second.rudder,second.speed,rng.state]
				"voyage":
					g.sailing_weather.direction=int(a[1])>>3
					g.sailing_weather.strength=int(a[1])&7
					g.sailing_weather.current=int(a[2])
					var units := Game.SailingWeather.movement_units(g.sailing_knots(a[0]))
					var step := Motion.steer(pos,a[0],units,_water.bind(pos.x,pos.y,int(a[3])))
					if step!=Motion.BLOCKED: pos=step
					result=[pos.x,pos.y,pos.z,pos.w,units]
				"coast":
					var own:Array=a[0].map(unit)
					var enemies:Array=a[1].map(unit)
					var actor:Dictionary=own[int(a[2])]
					if own[0].crew*10<=own[0].cap*4 or own[0].hull<=40: actor.mode|=8
					var blocked:Dictionary={}
					for k in a[5]:blocked[AI.coords(k)]=true
					var ai:=AI.new()
					result=ai.plan(own,enemies,a[2],a[3],a[4],blocked)
					result.append(int((int(ai.mask.get(result[0],0))&128)!=0))
				"motion":
					var input := Vector4i(a[0],a[1],a[2],a[3])
					var after := Motion.pulse(input,a[4],a[5],_water.bind(int(a[0]),int(a[1]),int(a[6])))
					var blocked := after == Motion.BLOCKED
					if blocked: after=input
					result=[after.x,after.y,after.z,after.w,int(blocked)]
				"reputation":
					var base := Game.FleetCatalog.piracy_fame_for_level(a[3])
					result=[mini(50000,int(a[4])+Game.Diplomacy.battle_fame(base,a[0],a[2],bool(a[1])))]
				"report":
					var pay := Fame.reward(a[0],a[1],a[3])
					result=[int(a[2])+Game.receivable_cash(a[2],pay.gold),int(a[3])+int(pay.fame),16]
				"bonus":
					var seed := int(a[0])
					var roster := []
					for lv in a[3]:
						var xp := XP.new()
						xp.combat=int(lv)
						var stats := [65,65,65,65,65,65]
						if int(a[1])%2==0:
							xp.award_attacks([floori(a[2]/5)],stats,seed)
							seed=xp.training_seed
						for j in 6: stats[j]+=int(xp.combat_bonus[j])
						roster.append([xp.combat,xp.combat_xp,stats])
					result=[roster,seed]
				_: assert(false)
			if not _equal(result,row[1]):
				if fails<3: print(suite," #",idx," ",row[0].slice(2,5)," expected ",row[1]," got ",result)
				fails+=1
		print(suite," checked ",suites[suite].size()," mismatches ",fails)
		errors+=fails
	quit(int(errors!=0))

func _equal(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for index in a.size():
			if not _equal(a[index], b[index]): return false
		return true
	return a == b

