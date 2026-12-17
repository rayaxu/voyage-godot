extends SceneTree
## Visits must not depend on other scenes, on the number of save previews,
## or on the random state of a different game loaded in this process.
const Game:=preload("res://joao_opening.gd")

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var count:=0
	var seen:={}
	for initial in [0,1,129174,129207,0x7fffffff,0xffffffff]:
		var g:=Game.new()
		g.start_east("urano")
		g.generate_new_treasure_layout(initial)
		var old:=g.to_save()
		assert(not old.has("facility_word"))
		var word:int=initial
		for i in 64:
			var door:=i%10
			if i%8==0:
				var copy:=Game.new()
				assert(copy.restore(JSON.parse_string(JSON.stringify(g.to_save()))))
				g=copy
			var tick:=g.seville_tick
			assert(g._draw_facility_cost(door)==Game.facility_entry_cost(word))
			word=(word*1103515245+12345)&0xffffffff
			seen[1+((word>>16)&32767)%3]=true
			assert(g._facility_word==word and g.seville_tick==tick)
			count+=1
		g._forced_entry_cost_ticks=2
		assert(g._draw_facility_cost(2)==2 and g._facility_word==word)
		g._forced_entry_cost_ticks=-1
		g.facility_seed_source=func(_s,_t):return 923
		assert(g._draw_facility_cost(6)==Game.facility_entry_cost(923) and g._facility_word==word)
		g.facility_seed_source=Callable()
		assert(g.restore(old) and g._facility_word==-1)
		assert(g._draw_facility_cost(1)==Game.facility_entry_cost(initial))
		for bad in [-1,1.2,0x100000000,true,{},null,"0"]:
			var broken:=old.duplicate()
			broken.facility_word=bad
			assert(not Game.new().restore(broken))
	assert(seen.size()==3)
	# Leave the same door in two separate games, interrupting just one
	# sequence with unrelated draws and constructing unused save readers.
	var a:=Game.new()
	a.start_east("urano")
	a.generate_new_treasure_layout(51822)
	a.location="port_131"
	a.seville_tick=18
	var b:=Game.new()
	assert(b.restore(JSON.parse_string(JSON.stringify(a.to_save()))))
	for i in 12:
		var k:=3
		a.seville_tick=18
		b.seville_tick=18
		assert(a.act("door_"+str(k)))
		for j in i+1:randi()
		var reader:=Game.new()
		assert(reader.restore(JSON.parse_string(JSON.stringify(b.to_save()))))
		b=reader
		assert(b.act("door_"+str(k)))
		assert(a._active_visit.entry_cost==b._active_visit.entry_cost)
		assert(a.act("to_street") and b.act("to_street"))
		assert(a.seville_tick==b.seville_tick)
	print("VISIT_STREAM_OK draws ",count," doors 12 legacy 6 invalid 42")
	quit()
