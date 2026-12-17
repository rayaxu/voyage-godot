extends "res://tests/captain_route_base.gd"
## Venice collections via the ordinary guild, guild bank and debtor actions.
var jobs:=0

func inn()->bool:
	if not await enter(4):return false
	return g.act("inn_stay") or fail("sleep")

func debt(target:int)->bool:
	for attempt in 200:
		if g.adventure_fame>=target:
			return checkpoint("achieved"+str(target))
		if not await one_job():return false
		if jobs%10==0 and not checkpoint("debt"+str(jobs)):return false
	return fail("fame stalled")

# Earn the remainder from actual collections. A bank visit may be
# refused or a borrower may move. Never inject fame or fix the calendar.
func job_fame()->int:
	return g.piracy_fame if active in ["otto","catalina"] else g.adventure_fame

func job_range(day:int)->int:
	return 100 if day<6 else 190

func one_job()->bool:
	for day in 100:
		if g._guild_listings(13).has("debt"):
			if not await enter(6):return false
			if "guild_job_list_debt" in action_keys():
				if not g.act("guild_job_list_debt"):return fail("register debt")
				break
		if not await inn():return false
	if g.guild_jobs.job.is_empty():return fail("no debt")
	var origin=Vector2i(Game.Harbors.berth(13))
	var borrower=-1
	for day in 120:
		if not await enter(8):return false
		var terms=g._guild_terms(g.guild_jobs.job)
		var dest=int(terms.destination)
		if dest>=0 and dest!=0 and "guild_job_start" in action_keys():
			var berth=Vector2i(Game.Harbors.berth(dest))
			var limit=job_range(day)
			if dest==13 or (finder.distance(origin,berth)<limit and finder._find_route(origin,berth).size() in range(1,limit)):
				if not g.act("guild_job_start"):return fail("start")
				borrower=g.guild_jobs.job.borrower
				break
		if not await inn():return false
	if borrower<0:return fail("missing debt")
	for visit_index in 25:
		var person=g.recruit_roster.officer_whereabouts(borrower)
		var port=int(person.get("port",-1))
		if port!=-1:
			if port!=g.current_port_id() and not await navigate(port):return false
			if not await enter(int(person.facility)):return false
			if "guild_job_deliver" in action_keys():
				if not g.act("guild_job_deliver"):return fail("deliver")
				break
		if not await inn():return false
	if g.guild_jobs.job.phase!=Game.GuildJobs.CLAIM:return fail("no claimant "+str(g.guild_jobs.job))
	if g.current_port_id()!=13 and not await navigate(13):return false
	if not await enter(8):return false
	var old=job_fame()
	if not g.act("guild_job_claim"):return fail("claim")
	jobs+=1
	note("JOB %d fame %d (+%d)"%[jobs,job_fame(),job_fame()-old])
	if g._flagship_hull()<mini(56,g._flagship_hull_max()):
		if not await enter(2) or not g.fleet_yard_service("flagship","repair"):return fail("repairs")
	return true
