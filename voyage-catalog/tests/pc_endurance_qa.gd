extends "res://tests/resident_trade_qa.gd"
# Calendar stress and legacy migration only. Does not represent a played campaign.
const Slots=preload("res://opening_slots.gd")
var cycles:=0
func run():
	var days:=365*30
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--years="):days=365*clampi(int(opt.get_slice("=",1)),1,120)
	var slots=Slots.new()
	slots.directory="user://endurance_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(slots.directory)
	for policy in Manager.Office.POLICIES:
		var g=make_game()
		g.market_rates.rng_state=184197
		var who:String=g.recruit_roster.officers()[0].id
		assert(g.trade_convoys.station(g,"old-hauler",who,10000,"old-guard",false,policy).is_empty())
		for n in 900:g.notes.plot(Vector2(posmod(n,360)*6,360))
		assert(g.notes.trail.size()==768 and g.notes.circuits==2)
		var peak:=0
		var previous:=0
		for year in range(1,days/365+1):
			g._advance_bank_calendar(365)
			var f:Dictionary=g.trade_convoys.snapshot()[0]
			assert(f.branch.policy==policy and f.voyages>=previous and f.branch.routes.size()<=24)
			previous=f.voyages
			var cash:=0
			var trips:=0
			for row in f.branch.years.values():
				cash+=int(row.net)
				trips+=int(row.voyages)
			assert(cash==f.net and trips==f.voyages)
			var data:Dictionary=g.to_save()
			var size:=JSON.stringify(data).to_utf8_buffer().size()
			peak=maxi(peak,size)
			assert(slots.write("year",data,{}))
			var copy=Game.new()
			var bank:Dictionary=slots.candidates("year").front()
			if not copy.restore(bank.game):
				push_error("%s year %d did not reload"%[policy,year])
				quit(1)
				return
			var state:Dictionary=copy.trade_convoys.snapshot()[0]
			assert(state.net==cash and state.voyages==trips and state.branch.policy==policy)
			assert(JSON.stringify(copy.notes.save())==JSON.stringify(g.notes.save()))
			g=copy
			cycles+=1
			if year%10==0:print("ANNUAL ",policy," ",year," years, ",trips," voyages, net ",cash," peak ",peak)
	print("PC_ENDURANCE_OK years checked ",cycles)
	quit()