extends RefCounted

const RULES = preload("res://data/md_market_rules.json")
var _indices := PackedByteArray()
var rng_state := randi()

func _init() -> void:
	for port: Dictionary in RULES.data.ports:
		_indices.append_array(PackedByteArray(port.rates))

func percent(port: int,good: int) -> int:
	return 50+_indices[10*port+int(RULES.data.groups[good])]


## 港口整体物価：十组商品的行情百分数取平均（50–150），用来给港口牌一个真数，
## 而不是写死的 100%。
@warning_ignore("integer_division")
func average_percent(port: int) -> int:
	if port < 0 or port >= RULES.data.ports.size():
		return 100
	var total := 0
	for group in 10:
		total += 50 + _indices[10 * port + group]
	return roundi(float(total) / 10.0)

@warning_ignore("integer_division")
func provision_price(port: int, kind: String) -> int:
	var base: int
	var group := 2
	match kind:
		"food": base = 20
		"ammo": base = 120
		"materials":
			base = 90
			group = 9
		_: return 0
	if port >= RULES.data.ports.size(): return base
	return base * (50 + _indices[10 * port + group]) / 100

@warning_ignore("integer_division")
func price(port: int,good: int,buy: bool,commerce: int,exempt: bool) -> int:
	return price_at(port,good,buy,commerce,exempt,percent(port,good))

@warning_ignore("integer_division")
func price_at(port: int,good: int,buy: bool,commerce: int,exempt: bool,rate: int) -> int:
	var rules: Dictionary=RULES.data.ports[port]
	if buy:
		var offer: Array=rules.offers.get(str(good),[])
		if offer.is_empty() or commerce<int(offer[0]):return 0
		# The native buy list withholds only the local specialty at 140%.
		if int(rules.special)==good and rate>=140:return 0
		var net:=int(offer[1])*rate/100
		return net if exempt else net*12/10
	if int(rules.special)==good:
		return int(rules.special_base)*rate/200
	return int(rules.sales[good])*rate/100

@warning_ignore("integer_division")
func trade_effect(port: int,good: int,buying: bool,quantity: int,unit_price: int,commerce: int,rate: int) -> Vector2i:
	var value:=quantity*unit_price
	var direction:=1 if buying else -1
	var category:=clampi(rate+direction*mini(10,value/(commerce+500)),50,150)
	if not buying:
		value=quantity*price_at(port,good,false,commerce,false,category)
	return Vector2i(category,direction*mini(3,value/1000))

func record_trade(port: int,good: int,buying: bool,quantity: int,unit_price: int,commerce: int) -> void:
	var effect:=trade_effect(port,good,buying,quantity,unit_price,commerce,percent(port,good))
	var index:=port*10+int(RULES.data.groups[good])
	_indices[index]=effect.x-50
	if effect.y!=0:
		for i in range(port*10,port*10+10):
			_indices[i]=clampi(_indices[i]+effect.y,0,100)

func settle_month() -> void:
	for i in _indices.size():
		rng_state=(rng_state*0x41C64E6D+0x3039)&0xffffffff
		var delta:=1+(((rng_state>>16)&32767)%5)
		_indices[i]+=-delta if _indices[i]>50 else delta

func save_state() -> Dictionary:
	return {"rates":_indices.hex_encode(),"rng":rng_state}

func restore(data: Variant) -> bool:
	if not data is Dictionary:return false
	var encoded: Variant=data.get("rates")
	var rng: Variant=data.get("rng")
	if not encoded is String or encoded.length() != _indices.size() * 2: return false
	if encoded.begins_with("+") or encoded.begins_with("-") or not encoded.is_valid_hex_number(false): return false
	if not (rng is int or rng is float) or not is_finite(rng) or rng!=floor(rng) or rng<0 or rng>0xffffffff:return false
	var rates: PackedByteArray=encoded.hex_decode()
	if rates.size() != _indices.size(): return false
	for value in rates:
		if value>100:return false
	_indices=rates
	rng_state=int(rng)
	return true
