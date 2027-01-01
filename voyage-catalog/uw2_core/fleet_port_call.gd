extends RefCounted
## The visiting captain spends fleet funds, in hundreds of coins. Keep the
## actual port record and its ten indices separate from the player's purse.
const Catalog := preload("res://uw2_core/catalog.gd")

## JP $57CAC after the last day in port. Split the treasury before the
## influence calculation, even if both investment queues are already full.
@warning_ignore("integer_division")
static func invest(port: Dictionary, side: int, funds: int) -> int:
	if funds < 2 or port.get("protected", false): return funds
	var half := funds / 2
	var priority := "commerce_pending" if port.commerce < port.industry else "industry_pending"
	if port[priority] == 50000:
		priority = "commerce_pending" if priority == "industry_pending" else "industry_pending"
	port[priority] = mini(50000, port[priority] + half * 100)
	var left := funds - half
	var shares: Array = port.shares
	var gain := mini(100 - int(shares[side]), left * 6 / 10)
	shares[side] += gain
	# Reduce rivals by one point each in slot order. Include the two new
	# countries when a player has brought one of them into a legacy harbor.
	while gain > 0:
		var before := gain
		for peer in shares.size():
			if peer == side or peer == 6 or shares[peer] <= 0: continue
			shares[peer] -= 1
			gain -= 1
			if gain == 0: break
		if gain == before: break
	return left


## JP $57EB4. A shipment uses the regional wholesale table, with a
## quantity cap of 1,000. The price index is expressed as 50..150%.
@warning_ignore("integer_division")
static func buy(port_id: int, indices: Array, funds: int, draw: Callable) -> Dictionary:
	var rules: Dictionary = Catalog.MARKET_RULES.data
	var good := 10 + int(draw.call(16))
	var group := int(rules.groups[good])
	var price := int(rules.ports[port_id].sales[good]) * int(indices[group]) / 100
	if price <= 0 or funds * 100 < price: return {}
	# $57F9C calls $756C. It compares the low words as unsigned, even
	# when the full quotient exceeds 65535 on a low-priced cargo.
	var count := mini(1000, (funds * 100 / price) & 0xffff)
	indices[group] = mini(150, int(indices[group]) + 3 + int(draw.call(3)))
	return {"good":good, "quantity":count, "cost":count * price / 100}


## JP $57B94. Returning cargo lowers the indices at the home port first.
static func unload(good: int, indices: Array, draw: Callable) -> void:
	var group := int(Catalog.MARKET_RULES.data.groups[good])
	for i in 10:
		indices[i] = maxi(50, int(indices[i]) - int(draw.call(3)) - (2 if i == group else 0))
