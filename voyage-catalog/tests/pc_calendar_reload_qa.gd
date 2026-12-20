extends "res://tests/merchant_decade_qa.gd"
# A run with periodic save/load must have the same future as an uninterrupted one.
# Six calendar offsets at Lisbon and two East Asia starts. No player input.
var samples:=0

func difference(a:Variant,b:Variant,path:String)->String:
	if a==b:return ""
	if a is Dictionary and b is Dictionary:
		for key in a:
			if not b.has(key):return path+" missing "+key
			if a[key]!=b[key]:return difference(a[key],b[key],path+"."+key)
		for key in b:
			if not a.has(key):return path+" added "+key
	if a is Array and b is Array:
		for k in mini(a.size(),b.size()):
			if a[k]!=b[k]:return difference(a[k],b[k],path+"[%d]"%k)
		return path+" sizes %d != %d"%[a.size(),b.size()]
	return path+" "+str(a).left(100)+" != "+str(b).left(100)

func observe(offset:int,days:int)->bool:
	var control=game_start(offset)
	control.market_rates.rng_state=184197+offset
	var candidate=Game.new()
	var label:String=CAPTAINS[offset]
	if not candidate.restore(encode(control)):
		push_error(label+" starting save")
		return false
	var elapsed:=0
	var event_count:=0
	var periods:=[1,2,5,12,13,7,1,3,17,9]
	var k:=0
	while elapsed<days:
		var step:=mini(days-elapsed,periods[k%periods.size()])
		elapsed+=step
		k+=1
		control._advance_bank_calendar(step)
		candidate._advance_bank_calendar(step)
		var left=encode(control)
		var right=encode(candidate)
		if left!=right:
			push_error(label+" day %d "%elapsed+difference(left,right,"save"))
			return false
		if not candidate.merchant_board.state.world.living.fleets.is_empty():event_count+=1
		candidate=Game.new()
		if not candidate.restore(right):
			push_error(label+" could not restore on day "+str(elapsed))
			return false
		samples+=1
	print("RELOAD ",label," ",elapsed," days, ",k," checks, ",event_count," active")
	return true

func run():
	var days:=365
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--days="):days=clampi(int(arg.get_slice("=",1)),1,36500)
	var errors:=0
	for n in CAPTAINS.size():
		if not observe(n,days):errors+=1
	print("CALENDAR_RELOAD ",samples," errors ",errors)
	quit(1 if errors else 0)
