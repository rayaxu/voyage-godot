extends "res://tests/merchant_rare_events_qa.gd"

const P=Events.Rare.Passages
const Risk=preload("res://convoy_risk.gd")

func transfer(g:Game,target:int)->void:
	Events.depart(g)
	g._advance_bank_calendar(2)
	arrive(g,target,2)

func map_dispute()->void:
	var g:=game_fixture()
	g._advance_bank_calendar(88)
	guaranteed_scene_roll(g,"E19",6)
	arrive(g,33,6)
	check(state(g).pending.is_empty(),"not before map report")
	g.chart.trained=true
	g.seville_tick=20
	check(g.act("door_7") and g.act("sign_map"),"cartography contract")
	g.chart.observe(Vector2(1814,590))
	check(g.act("submit_map") and g.act("to_street"),"turn in measured cells")
	guaranteed_scene_roll(g,"E19",6)
	arrive(g,33,6)
	check(state(g).pending.get("id")=="E19","map dispute at Amsterdam")
	for branch in 2:
		var ship:={"guns":0,"hull":50,"hull_max":50,"ammo":0,"staff":20}
		var base:=clone(g,"first map reload")
		check(not Events.choose(base,"E19",branch,false).is_empty(),"accept chart request")
		base._advance_bank_calendar(31)
		check(Events.choose(base,"E19",0,true).is_empty(),"no payment on time alone")
		transfer(base,32 if branch==0 else 29)
		base=clone(base,"halfway sounding")
		check(Events.choose(base,"E19",1,true).is_empty(),"one port insufficient")
		transfer(base,29 if branch==0 else 32)
		check(P.missing(state(base)).is_empty(),"both passages")
		for reply in 2:
			var h:=clone(base,"two-port record")
			var before:=Risk.exposure(h,ship,"",32,29,10)
			var extra:=Risk.exposure(h,ship,"",0,1,10)
			check(not Events.choose(h,"E19",reply,true).is_empty(),"collect pilot offer")
			h=clone(h,"pilot contract")
			check(Events.choose(h,"E19",reply,true).is_empty(),"single payment")
			var after:=Risk.exposure(h,ship,"",32,29,10)
			check(Risk.exposure(h,ship,"",0,1,10)==extra,"no change Iberia")
			if branch==reply:
				check(before.chance-after.chance==4 and "公图" in after.reason,"shared route protection")
				h._advance_bank_calendar(90)
				check(not P.escort(h,32,29) and not state(h).has("pilot"),"protection expired")
			else:
				var short_leg=clone(h,"same-day crossing")
				var cash:=h.balance
				var sea_days:int=state(short_leg).sailing_days
				Events.depart(short_leg)
				arrive(short_leg,32 if short_leg.current_port_id()==29 else 29,0)
				Events.dock(short_leg,0)
				check(short_leg.balance==cash+180 and state(short_leg).pilot.remaining==2,"single same-day fee")
				check(state(short_leg).sailing_days==sea_days,"no extra day for a short leg")
				short_leg=clone(short_leg,"same-day receipt")
				for target in [33,32,29,33]:
					transfer(h,target)
					Events.dock(h,2)
					h=clone(h,"pilot crossing")
				check(h.balance==cash+540 and not state(h).has("pilot"),"only three paid legs")
	print("CHART_DISPUTE ",failures)

func freight()->void:
	var g:=game_fixture()
	g._advance_bank_calendar(24)
	check(P.incoming(state(g),24).companies==1 and not P.eligible(g,"E20",state(g)),"one actual firm insufficient")
	g._advance_bank_calendar(64)
	var loads:=P.incoming(state(g),88)
	check(loads.companies>=2 and loads.amount>=120,"fresh inbound manifests")
	check(P.incoming(state(g),208).amount==0,"old receipts expire")
	g=clone(g,"NPC receipts survive JSON")
	var saved:=g.to_save()
	saved.merchant_board.world.voyage.spices.values()[0].good=44
	check(not Game.new().restore(saved),"invalid spice receipt")
	guaranteed_scene_roll(g,"E20",6)
	arrive(g,86,6)
	check(state(g).pending.get("id")=="E20","Malacca collects spice receipts")
	for branch in 2:
		var h:=clone(g,"initial letter")
		var center:=86 if branch==0 else 85
		var destination:=85 if branch==0 else 86
		var key:="%d/2"%center
		var commerce:=int(h.economy.port_state(center).commerce)
		var before:=h.market_rates.price(center,2,branch==0,commerce,false)
		check(not Events.choose(h,"E20",branch,false).is_empty(),"choose a trading house")
		var after:=h.market_rates.price(center,2,branch==0,commerce,false)
		check(after<before if branch==0 else after>before,"real pepper price")
		print("SPICE ",center," ",before," -> ",after," ",loads)
		h=clone(h,"new rates and reply")
		h._advance_bank_calendar(24)
		check(not h.market_rates.bulletins.has(key),"discount expires on calendar")
		for reply in 2:
			var k:=clone(h,"spice reply")
			check(not Events.choose(k,"E20",reply,true).is_empty(),"reply spice")
			k=clone(k,"order or local ginger price")
			if reply==0:
				var quote:=Events.order_quote(k,destination,2,45)
				var spot:int=k.market_rates.price(destination,2,false,int(k.economy.port_state(destination).commerce),false)
				var price:=maxi(30 if destination==85 else 12,ceili(spot*1.15))
				check(quote.get("units")==20 and quote.get("gold")==20*price,"twenty crates including freight")
				var signed_order:=clone(k,"partial delivery")
				var partial_quote:=Events.order_quote(signed_order,destination,2,7)
				check(partial_quote.get("gold")==7*price,"partial payout")
				Events.settle_order(signed_order,partial_quote)
				signed_order=clone(signed_order,"thirteen boxes remain")
				check(Events.order_quote(signed_order,destination,2,30).get("gold")==13*price,"remaining payout after save")
				signed_order._advance_bank_calendar(24)
				check(Events.order_quote(signed_order,destination,2,1).is_empty(),"closed after 24 days")
				print("FREIGHT_QUOTE ",destination," spot ",spot," offer ",price," gold ",quote.gold)
				Events.settle_order(k,quote)
				check(Events.order_quote(k,destination,2,45).is_empty(),"no duplicate orders")
			else:
				check(k.market_rates.bulletins.has("%d/5"%destination),"ginger bid")
				k._advance_bank_calendar(18)
				check(not k.market_rates.bulletins.has("%d/5"%destination),"ginger price expires")
	print("SPICE_MARKET ",failures)

func run()->void:
	map_dispute()
	freight()
	print("PASSAGE_EVENTS failures=",failures)
	quit(failures)
