extends SceneTree
# Isolate the calendar and stores from route choice. Only elapsed time is supplied
# after departure. Never feed the expected crew, remaining stocks or date back in.
const G := preload("res://joao_opening.gd")
var failures := 0

func check(ok: bool, details: Array) -> void:
	if not ok:
		failures += 1
		print("FAIL ",details)

func setup(hero: String) -> G:
	var g := G.new()
	if hero != "joao": g.call("start_"+hero)
	g._active_visit = {}
	g.campaign.scene = ""
	g._ship = true
	g._commissioned = true
	g._enrico = hero == "joao"
	if hero=="ali": g.ali.stage = G.Ali.SUBSCRIPTIONS
	if hero=="otto": g.otto.stage = G.Otto.SCOUT
	g.configure_campaign_flagship("coastal_caravel")
	return g

func read_case(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var fees := {}
	var watches := 0
	var voyages := 0
	var arrivals := 0
	var days := 0
	for hero: String in ["joao","ali","ernst","pietro","otto","catalina"]:
		var data: Dictionary = read_case(folder.path_join(hero+".json"))
		var fee := 0
		for slot in data.roster: fee += int(slot[1])
		fees[hero] = fee
		var g := setup(hero)
		check(g.monthly_wages()==fee,[hero,"salary",g.monthly_wages(),fee])
		for b: Dictionary in data.legs:
			# This fixture tests the accounting between conversations.
			if hero=="otto":
				g.otto.scene = ""
				g.otto.stage = [G.Otto.SCOUT,G.Otto.LAUNCH,G.Otto.FIRST_BATTLE][data.legs.find(b)]
			if hero=="catalina": g.campaign.stage = G.Catalina.BRIEFING
			var pre: Dictionary = b.before
			var post: Dictionary = b.get("arrived",b.get("underway"))
			var port := int(pre.port)
			var town := "square" if port==0 else str(G.TOWN_IDS.find_key(port))
			g.location = "pier" if port==0 else town+"_room"
			g.seville_slot = 3
			g.seville_tick = int(pre.tick)
			g._sailors = int(pre.crew)
			g._water_tenths = int(pre.water)
			g._food_tenths = int(pre.food)
			g.balance = int(pre.cash)
			var start_day := g._bank_elapsed_days
			var cost := G.facility_entry_cost(int(b.door.seed))
			g._begin_facility_visit(3,town,cost)
			check(g.at_supply_pier() and g.current_port_id()==port and g._visit_is_current(),[hero,"pier",port,g.location])
			check(cost==int(b.door.cost) and int(pre.rates[0])==100 and int(pre.rates[1])==100,[hero,"door or rates",cost,pre.rates])
			g._depart()
			check(g.is_at_sea() and g._water_tenths==int(b.issued.water) and g._food_tenths==int(b.issued.food)
				and g._bank_elapsed_days==start_day and g.seville_tick==int(pre.tick)+cost,
				[hero,"departure",g._water_tenths,g._food_tenths,g.seville_tick,b.issued.water])
			var elapsed := 48*int(post.days)+int(post.tick)-int(pre.tick)-int(b.door.cost)
			var dialogue := ""
			if hero=="catalina": dialogue = "briefing"
			if hero=="otto": dialogue = ["scout","launch",""][data.legs.find(b)]
			if not dialogue.is_empty():
				var first := 48-g.seville_tick
				check(not g._midnight_dialogue(),[hero,"immediate",dialogue])
				g.pass_sea_ticks(first-1)
				check(not g._midnight_dialogue() and g.seville_tick==47,[hero,"early",dialogue])
				g.pass_sea_ticks(1)
				var story = g.campaign if hero=="catalina" else g.otto
				check(story.scene==dialogue and g.seville_tick==0 and g._bank_elapsed_days==start_day+1,
					[hero,"midnight",dialogue,story.scene])
				g.pass_sea_ticks(49)
				check(g.seville_tick==0 and g._bank_elapsed_days==start_day+1,[hero,"pause",dialogue])
				for line in 80:
					if story.scene.is_empty(): break
					story.advance("",g)
				check(story.scene.is_empty(),[hero,"not dismissed",dialogue])
				elapsed -= first
				watches += 1
			g.pass_sea_ticks(elapsed)
			days += int(post.days)
			check(g._bank_elapsed_days-start_day==int(post.days) and g.seville_tick==int(post.tick)
				and g._water_tenths==int(post.water) and g._food_tenths==int(post.food) and g._sailors==int(post.crew) and g.balance==int(post.cash) and not g._midnight_dialogue(),
				[hero,"at sea",g._bank_elapsed_days-start_day,g.seville_tick,g._water_tenths,g._food_tenths,post.water])
			voyages += 1
			if b.has("docked"):
				g._enter_harbor("pier" if int(post.port)==0 else str(G.TOWN_IDS.find_key(int(post.port)))+"_room")
				check(g.seville_tick==int(b.docked.tick) and g._bank_elapsed_days-start_day==int(post.days)
					and g.current_port_id()==int(post.port) and g._water_tenths==int(b.docked.water)
					and g._food_tenths==int(b.docked.food),[hero,"arrival",g.seville_tick,g.current_port_id()])
				arrivals += 1
	for hero: String in ["catalina","otto"]:
		var bulk := setup(hero)
		if hero=="catalina": bulk.campaign.stage = G.Catalina.BRIEFING
		bulk.location = "sea"
		bulk._sailors = 20
		bulk._water_tenths = 200
		bulk._food_tenths = 200
		bulk.seville_tick = 47
		bulk.pass_sea_ticks(140)
		check(bulk._midnight_dialogue() and bulk.seville_tick==0 and bulk._water_tenths==179
			and bulk._bank_elapsed_days==1,[hero,"skipped across story pause"])
	var pay: Array = read_case(folder.path_join("pay.json"))
	for row in pay:
		var g := setup(row[0])
		# Payroll is independent of the first-watch story pause.
		if row[0]=="otto": g.otto.stage = G.Otto.SEVILLE
		g.location = "sea"
		g.balance = int(row[1])
		g._bank_elapsed_days = 13
		g.seville_tick = 47
		g._sailors = 20
		g._water_tenths = 1000
		g._food_tenths = 1000
		g.pass_sea_ticks(1)
		check(g.balance==int(row[1]) and g.payroll_notice.is_empty(),["early",row,g.balance])
		g.pass_sea_ticks(48)
		check(g.balance==int(row[2]) and not g.payroll_notice.is_empty()
			and g.calendar_date(g._bank_elapsed_days)==Vector3i(1522,6,1),["rollover",row,g.balance,g.payroll_notice])
		g.pass_sea_ticks(48)
		check(g.balance==int(row[2]),["repeat",row,g.balance])
	print("First watches ",watches," passages ",voyages," arrivals ",arrivals," midnights ",days," payroll ",pay.size()," fees ",fees," failures ",failures)
	quit(int(failures>0))
