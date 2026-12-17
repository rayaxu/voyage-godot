extends "res://tests/merchant_rare_events_qa.gd"
# Calendar / arrival sample. No RNG injection, seen flags, forced letters,
# price edits or time rewinds. Routes and elapsed passage days are supplied.
const TRIPS:=[
	[[130,2],[94,2],[130,3],[99,6],[131,1],[94,6],[85,27],[86,9],[85,10],[86,8],[130,15],[94,2]],
	[[122,64],[46,17],[122,18],[46,16],[122,17],[46,18]],
	[[85,25],[86,7],[88,6],[86,7],[85,7],[86,8],[82,9],[85,3]],
]
var tally:={}
var visits:=0
var followups:=0

func sample(id:String,number:int)->bool:
	var g:=Game.new()
	g.start_east(id)
	g.market_rates.rng_state=52021+number
	var ports:Array=TRIPS[number]
	var steps:=0
	var letters:=0
	var fresh:={}
	var last_long:=-500
	var last_short:=-500
	var ages:={}
	var new_market:=-101
	var trends:=0
	while g._bank_elapsed_days<1100:
		var leg:Array=ports[steps%ports.size()]
		var destination:int=leg[0]
		var days:int=leg[1]
		if steps>=ports.size() and destination==122 and days==64:days=18
		if g.current_port_id()==destination:
			steps+=1
			continue
		Events.depart(g)
		g.merchant_realm.depart(g.current_port_id())
		g.location="sea"
		g._active_visit={}
		g.seville_slot=-1
		g.regional_id=-1
		g._departed=true
		g._departure_day=g._sea_days
		g._advance_bank_calendar(days)
		g._sea_days+=days
		assert(g.dock_foreign(str(Game.TOWN_IDS.find_key(destination))),str(destination))
		steps+=1
		visits+=1
		var book:=state(g)
		var now:int=g._bank_elapsed_days
		if book.market_day>new_market and book.market_day>=0:
			assert(book.market_day-new_market>=36)
			new_market=book.market_day
			trends+=1
		var new_today:String=book.pending.get("id","")
		if new_today!="":
			assert(book.pending.day==now)
			var long:bool=not Events._entry(new_today).follow.is_empty()
			assert(now-int(ages.get(new_today,-361))>=360)
			if long:
				assert(now-last_long>=30)
				last_long=now
			else:
				assert(book.sailing_days-last_short>=8)
				last_short=book.sailing_days
			ages[new_today]=now
			if Events.Rare.ROWS.has(new_today):assert(not fresh.has(new_today))
			fresh[new_today]=int(fresh.get(new_today,0))+1
			tally[new_today]=int(tally.get(new_today,0))+1
		for mail in Events.inbox(g):
			if not mail.ready:continue
			if mail.letter:
				if not Events.choice_issue(g,mail.id,mail.lead,true).is_empty():continue
				letters+=1
				followups+=1
			assert(not Events.choose(g,mail.id,(steps+number)%2,mail.letter).is_empty(),mail.id)
		assert(book.pending.is_empty())
		assert(book.letters.size()<=2 and book.orders.size()<=6)
		var safety:=str(book.seen)
		Events.dock(g,days)
		assert(safety==str(book.seen) and book.pending.is_empty())
		if steps%13==0:g=clone(g,"season day "+str(now))
	g=clone(g,"final season")
	assert(trends>0)
	print("VISITS ",id," circuit ",number," days ",g._bank_elapsed_days," legs ",steps," events ",fresh," replies ",letters," trends ",trends)
	return true

func run()->void:
	for id in ["ming","urano"]:
		for i in TRIPS.size():
			if not sample(id,i):failures+=1
	for tag in ["E05","E08","E09","E11","E13","E16","E20"]:
		check(tally.has(tag),"no arrivals for "+tag)
	print("FREQUENCY legs=",visits," replies=",followups," events=",tally," failures=",failures)
	quit(failures)
