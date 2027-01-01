extends RefCounted

const LOW_MORALE := 20

# MD JP $42A7A, $307EC, $308A6. Each supply is issued separately. Even a
# partial serving counts, and food losses affect the subsequent water demand.
@warning_ignore("integer_division")
static func daily_amount(crew: int, rate: int, camped: bool, frugal:=false, cook:=0) -> int:
	var demand:=crew * rate / (200 if camped else 100) + 1
	var factor:=preload("res://voyage_rules.gd").integer("规则/ration/camp",100) if camped else preload("res://voyage_rules.gd").integer("规则/ration/sail",100)
	return with_cook(roundi(provision_cost(demand,frugal)*factor/100.0),cook)

static func with_cook(amount:int, cook:int)->int:
	return maxi(1,roundi(float(amount)*(100-cook)/100.0)) if amount>0 and cook>0 else amount

@warning_ignore("integer_division")
static func provision_cost(amount:int,frugal:bool)->int:
	# Red Coral saves provisions without reducing the ration or its morale.
	return (amount*4+4)/5 if frugal else amount


static func issue(ships: Array[Dictionary], rates: Dictionary, camped: bool, frugal:=false, cook:=0) -> void:
	for kind: String in ["food", "water"]:
		var rate := int(rates[kind])
		for ship in ships:
			var source := ship
			if ship[kind] == 0:
				for candidate in ships:
					if candidate[kind] > 0:
						source = candidate
						break
			var demand := daily_amount(int(ship.crew), rate, camped, frugal, cook)
			if source[kind] > 0:
				source[kind] = maxi(0, int(source[kind]) - demand)
				# $305D2 and $306BC use the supplying skipper and ship.
				var strain := 100 - floori(float(source.leader) / 5.0) - rate
				source.morale = clampi(int(source.morale) - int(strain / (5.0 if strain > 0 else 10.0)), 0, 100)
			else:
				ship[kind + "_missing"] = demand
				ship.morale = maxi(0, int(ship.morale) - preload("res://voyage_rules.gd").integer("规则/ration/morale",16))
			# JP $306A4/$3078E test the supplier alone. $3057A reads the
			# recipient, divides signed toward zero, then takes an UNSIGNED
			# 16-bit minimum ($756C). Preserve this even for high morale.
			if source.morale < LOW_MORALE:
				@warning_ignore("integer_division")
				var lost := (int(ship.crew) * (LOW_MORALE - int(ship.morale)) / 100 + 1) & 0xffff
				ship.crew = maxi(0, int(ship.crew) - lost)
