extends SceneTree
const Game=preload("res://joao_opening.gd")
func _initialize():
	call_deferred("run")
func run():
	_budget()
	_legacy_slots()
	for id in ["ming","urano"]:
		var g=Game.new()
		g.start_east(id)
		g.generate_new_treasure_layout(1011)
		print(id," ",g.current_port_id()," ",g.crew_names," ",g.fleet_flag()," ",g.crew_officer("flagship","accountant")," ",g.facility_steps())
		assert(g.east.ready(g))
		var members=g.officer_roster_snapshot().members
		assert(members.size()==2)
		assert(members[1].skills["会计"] and members[1].role_id=="accountant")
		assert(members[1].portrait_path.begins_with("res://art/portraits_npc/resident_"))
		var slot=JSON.parse_string(JSON.stringify(g.to_save()))
		var h=Game.new()
		assert(h.restore(slot),"opening save "+id)
		assert(h.crew_officer("flagship","accountant") in ["asumi","yuxi"])
		print("LOADED ",h.crew_names)
		assert(h.east.finish(h,0))
		if id=="ming":
			assert(h.act("door_2") and h.east.finish(h,0))
			assert(h.act("to_street"))
		assert(h.act("door_3"),"pier")
		assert(h.act("sail"),"sail")
		assert(h.act("confirm_sail"),"confirm")
		assert(h.is_at_sea())
		assert(Game.new().restore(JSON.parse_string(JSON.stringify(h.to_save()))))
		print("VOYAGE ",id)
	var ming=Game.new()
	ming.start_east("ming")
	assert(ming.merchant_board.label("self")=="长风商会")
	ming._departed=true
	ming.location="port_86"
	ming.east.step=10
	ming.east.armada=true
	ming.east.choices="0".repeat(10)
	assert(not ming.assign_crew_officer("flagship","vice","lin_zhiyuan"))
	assert(ming.east.encounter(ming)=="ming_rescue" and ming.east.finish(ming,0))
	assert(ming.crew_names.count("林致远")==1)
	assert(ming.assign_crew_officer("flagship","vice","lin_zhiyuan"))
	var saved=JSON.parse_string(JSON.stringify(ming.to_save()))
	var premature=saved.duplicate(true)
	premature.east.step=10
	premature.east.choices="0".repeat(10)
	assert(not Game.new().restore(premature))
	var loaded=Game.new()
	assert(loaded.restore(saved))
	assert(loaded.merchant_board.label("self")=="长风商会")
	assert(loaded.crew_officer("flagship","vice")=="lin_zhiyuan")
	var officer=loaded.officer_roster_snapshot().members.filter(func(row):return row.id=="lin_zhiyuan")
	assert(officer.size()==1 and officer[0].attrs["航海术"]==94 and officer[0].role_id=="vice")
	assert(loaded.east.encounter(loaded)=="ming_xudong")
	var battle=preload("res://east_conflict.gd").new()
	battle.setup(loaded,"ming_xudong")
	var refit=battle._profile(battle._plan())
	assert(refit.player.hull>=150 and refit.player.tactics.leadership>=91)
	assert(refit.player_escorts.any(func(ship):return ship.name=="李美华船队"))
	battle.free()
	print("OFFICER_OK 林致远")
	print("EAST_OK")
	quit()

func _legacy_slots()->void:
	var east:=Game.East.new()
	for id:String in ["ming","urano"]:
		var ming:=id=="ming"
		var count:=17 if ming else 16
		for n in count+1:
			var old:={"step":n,"choices":"0".repeat(n)}
			if ming and n>=12:old.armada=true
			if not ming and n>=11:old.turnabout={"leg":6,"partner":1}
			if n==count:old.bonds="1011010" if ming else "101010"
			east=Game.East.new()
			assert(east.restore(id,JSON.parse_string(JSON.stringify(old))),id+str(n))
			assert(east.complete(id)==(n==count))
			if n==count:assert(not east.bonds.closing(id).is_empty())
			if ming and n>=12 and n<count:assert(east.step==10 and east.armada)
			if not ming and n>=11:assert(east.turnabout.partner==1)
			if not ming and n==8:assert(east.step==7 and east.first_choice==0)
			var copy:=Game.East.new()
			assert(copy.restore(id,JSON.parse_string(JSON.stringify(east.save_state()))))
			assert(east.save_state()==copy.save_state())
	for leg in range(1,7):
		var old:={"step":10,"choices":"0000000000","turnabout":{"leg":leg,"partner":-1 if leg<4 else 1}}
		east=Game.East.new()
		assert(east.restore("urano",old))
		assert(east.step==[0,9,9,9,10,10,11][leg])
		assert(old.has("turnabout") and not old.has("edition"))
	east=Game.East.new()
	assert(east.restore("ming",{"step":12,"choices":"000000000001","london_due":true}))
	assert(east.step==9 and east.choices[8]=="1" and not east.armada)
	assert(not Game.East.new().restore("urano",{"step":12,"choices":"0".repeat(12),"turnabout":{"leg":2,"partner":0}}))
	print("LEGACY_OK 35 chapter boundaries, 6 return legs, London, invalid save")

func _speech(line:Array)->void:
	var who:String=line[0]
	var body:String=line[2]
	for word in ["咱","今儿","昨儿","哪儿","瞧","好嘛","好家伙","劳驾","教他","厂里头","我娘","自个儿","块儿","点儿","会儿"]:
		assert(word not in body,body)
	if who in ["阿里","约翰","洛克","奥托","卡特琳娜","恩斯特","皮耶特罗","伊内斯","米拉姆","领舟人"]:
		assert("一文" not in body and "银子" not in body and "掌柜" not in body,body)
	if who in ["阿澄","浦野新八郎","椎名宗景","奉行"]:
		assert("爹" not in body and "娘" not in body.replace("姑娘","") and "掌柜" not in body,body)
	if who=="阿里":assert("银" not in body,body)
	if "三道回针" in body:assert(who=="阿澄",body)

func _count(scene:Dictionary)->int:
	var total:=0
	for group:Array in [scene.get("before",[]),scene.lines]:
		total+=group.size()
		for line:Array in group:_speech(line)
	var extra:=0
	for branch:Array in scene.get("after",[]):
		extra=maxi(extra,branch.size())
		for line:Array in branch:_speech(line)
	return total+extra

func _budget()->void:
	for kind in ["wake","bounty","witness"]:
		var count:=_count(Game.East.Pursuit.scene(kind,false,0))+_count(Game.East.Pursuit.scene(kind,true,0))
		assert(count>=8 and count<=14)
	for kind in ["shoal","drift"]:
		assert(_count(Game.East.Fieldwork.story(kind))==8)
	for id:String in ["ming","urano"]:
		var book:Array=Game.East.BOOK.data[id]
		assert(book.size()==(13 if id=="ming" else 14))
		var counts:=[]
		var bonds:=[]
		for n in book.size():
			var scene:Dictionary=book[n]
			var count:=_count(scene)
			if scene.has("muster"):
				assert(scene.muster.port==scene.port and scene.muster.room=="quanzhou_pier")
				assert(_count(scene.muster)==7)
			if scene.has("continuation"):count+=_count(scene.continuation)
			var key:=id+str(n)
			# Count both ports and both sides of each fight. Check the revised beats individually.
			var revised:={"ming3":[17,9,0],"urano3":[16,6,0],"ming7":[0,16,0],"ming8":[0,18,0],"urano5":[0,17,0],"urano9":[0,19,0],"ming0":[0,11,21],"ming4":[0,12,7],"ming5":[0,19,0],"ming10":[21,9,0],"ming11":[8,10,0],"ming12":[0,14,8],"urano0":[0,19,0],"urano8":[4,12,0],"urano10":[14,14,0],"urano12":[0,4,13]}
			if key=="ming12":
				assert(scene.continuation.appointments.size()==2)
				for offer:Array in scene.continuation.appointments:
					assert(offer.size()==4)
					for line:Array in offer:_speech(line)
			if revised.has(key):
				assert([scene.get("before",[]).size(),scene.lines.size(),_count(scene.continuation) if scene.has("continuation") else 0]==revised[key],key)
			else:
				assert(count>=8 and count<=(20 if key in ["ming9","urano4","urano13"] else 14),key)
			counts.append(count)
		for scene:Dictionary in preload("res://east_bonds.gd").BOOK.data[id]:
			assert(scene.step<book.size())
			if scene.get("part",false):assert(book[scene.step].has("continuation"))
			var count:=_count(scene)
			assert(count>=8 and count<=14)
			bonds.append(count)
		print("LINES ",id," ",counts," bonds ",bonds)
