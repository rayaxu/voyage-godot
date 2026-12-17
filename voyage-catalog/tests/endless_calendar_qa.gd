extends "res://tests/merchant_raids_qa.gd"
const Clock=preload("res://uw2_core/world_clock.gd")
const State=preload("res://uw2_core/world_state.gd")

func verify_day(day:int,hero:="joao"):
	var clock=preload("res://uw2_core/new_game.gd").create(hero,1)
	clock.elapsed_days=day
	clock.tick=47
	clock.last_closed_month=Clock.date_after(day).x*12+Clock.date_after(day).y-2
	var advanced=Clock.advance_ticks(clock,1)
	assert(advanced.ok and clock.elapsed_days==day+1 and clock.tick==0)
	var restored=State.new()
	assert(restored.from_dict(JSON.parse_string(JSON.stringify(clock.to_dict()))))
	assert(restored.elapsed_days==day+1)
	var g=voyage()
	g._bank_elapsed_days=day
	var b=g.merchant_board
	b.state.start=day
	g._sea_days=day+1
	g._departure_day=g._sea_days
	var date=g.calendar_date(day)
	assert(date==Clock.date_after(day) and date.x>=1522)
	var offers=g.guild_jobs.available_at(42,date)
	assert(g.guild_jobs.accept_listing(offers.keys()[0],42,date,day,g._guild_deadline()))
	assert(g.guild_jobs.job.day==day)
	g.seville_tick=47
	var h=resume(g)
	assert(h._bank_elapsed_days==day and h._sea_days==day+1)
	assert(h.calendar_date(day)==date and h.guild_jobs.job.day==day)
	h._advance_bank_calendar(3)
	assert(h._bank_elapsed_days==day+3)
	h._consume_sea_days(1)
	assert(h._sea_days==day+2)
	h=resume(h)
	assert(h._bank_elapsed_days==day+3 and h.merchant_board.state.day==3)
	assert(h.calendar_date(day+3)==Clock.date_after(day+3))
	print("DATE ",hero," ",day," ",date," -> ",h.calendar_date(day+3))

func continuous_trade():
	var g=voyage()
	var b=g.merchant_board
	var day=2147483646
	b.state.day=day
	b.state.start=0
	g._bank_elapsed_days=day
	for f in b.state.fleets.values():
		if not f.has("zone"):continue
		f.departure=day-1
		f.due=day+4
		f.ready=day+8
	g=resume(g)
	g._advance_bank_calendar(7)
	assert(g.merchant_board.state.day==day+7)
	g=resume(g)
	assert(g._bank_elapsed_days==day+7)
	assert(g.merchant_board.state.world.issues.size()>0)
	var invalid=encode(g)
	invalid.bank_elapsed_days=-1
	assert(not Game.new().restore(invalid))
	invalid.bank_elapsed_days=State.MAX_DAYS+1
	assert(not Game.new().restore(invalid))
	print("TRADE_CALENDAR_OK")

func run():
	assert(Clock.date_after(0)==Vector3i(1522,5,17))
	assert(Clock.date_after(State.MAX_DAYS).x>2000000000)
	var heroes=preload("res://uw2_core/new_game.gd").STARTS.keys()
	assert(heroes.size()==6)
	for year in [1554,1599,1600,1699,1999,9999]:
		var day=(year-1500)*365-Clock.EPOCH_OFFSET
		while Clock.date_after(day).x<=year:day+=1
		assert(Clock.date_after(day)==Vector3i(year+1,1,1))
		assert(Clock.date_after(day-1)==Vector3i(year,12,31))
		verify_day(day-1,heroes.pop_front())
	for day in [999999,9999999,2147483646,4294967295]:
		verify_day(day)
	continuous_trade()
	print("ENDLESS_OK")
	quit()
