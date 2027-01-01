extends RefCounted

static var RULES := preload("res://overseas_registry.gd").rules
const Calendar = preload("res://uw2_core/world_state.gd")
var _indices := PackedByteArray()
var rng_state := randi()
var bulletins: Dictionary = {}


# MD JP $3E4BC. Only domestic rank affects the bottom price. A counter
# is not an acceptance. Without the required skill the player must rebid.
@warning_ignore("integer_division")
static func bid_terms(price: int, bid: int, rank: int, domestic: bool, negotiator: bool, accountant: bool) -> Dictionary:
	if price < 1 or bid < 1 or bid > price: return {}
	var bottom := price * (19 - (rank if domestic else 0)) / 20
	var threshold := price - (price - bottom) / 2
	if bid >= threshold:
		return {"price":bid, "counter":0}
	var step := (threshold - bottom) / 2
	if step == 0:
		return {"price":0, "counter":0}
	var counter := maxi(bottom, price - step)
	return {"price":bottom if negotiator or accountant else 0, "counter":counter}


func _init() -> void:
	for port: Dictionary in RULES.data.ports.slice(0,100):
		_indices.append_array(PackedByteArray(port.rates))

func open_overseas() -> void:
	if _indices.size()>1000:return
	for port: Dictionary in RULES.data.ports.slice(100):
		_indices.append_array(PackedByteArray(port.rates))

func base_percent(port: int,good: int) -> int:
	return 50+_indices[10*port+int(RULES.data.groups[good])]


func bulletin_key(port: int, good: int) -> String:
	return "%d/%d" % [port, good]


func bulletin_text(port: int, good: int) -> String:
	var bulletin: Dictionary = bulletins.get(bulletin_key(port,good),{})
	if bulletin.is_empty(): return ""
	return "%s　%s" % ["涨价" if int(bulletin.shift)>0 else "跌价",bulletin.title]


func effective_percent(port: int, good: int, base: int) -> int:
	var bulletin: Dictionary = bulletins.get(bulletin_key(port, good), {})
	return clampi(base + int(bulletin.get("shift", 0)), 35, 185)


func percent(port: int, good: int) -> int:
	return effective_percent(port, good, base_percent(port, good))


func expire_bulletins(day: int) -> void:
	for key in bulletins.keys():
		if int(bulletins[key].end) <= day: bulletins.erase(key)


func publish_bulletin(port: int, good: int, shift: int, end: int, title: String) -> void:
	bulletins[bulletin_key(port, good)] = {"shift":shift, "end":end, "title":title}


func _restore_bulletins(raw: Variant) -> bool:
	if not raw is Dictionary or raw.size() > 40: return false
	if not raw.is_empty() and _indices.size() == 1000: return false
	for key in raw:
		if not key is String: return false
		var pair: PackedStringArray = key.split("/")
		if pair.size() != 2 or not pair[0].is_valid_int() or not pair[1].is_valid_int(): return false
		var port := pair[0].to_int()
		var good := pair[1].to_int()
		if port < 0 or port >= RULES.data.ports.size() or (port >= 100 and port < 130): return false
		if good < 0 or good >= RULES.data.groups.size() or key != bulletin_key(port, good): return false
		var row: Variant = raw[key]
		if not row is Dictionary or not row.get("title") is String or row.title.length() > 80: return false
		for field in ["shift","end"]:
			var value: Variant = row.get(field)
			if not (value is int or value is float) or not is_finite(value) or value != floor(value): return false
		if absf(row.shift) > 35 or row.end < 0 or row.end > Calendar.MAX_DAYS + 40: return false
	bulletins = raw.duplicate(true)
	return true


## 港口整体物価：十组商品的行情百分数取平均（50–150），用来给港口牌一个真数，
## 而不是写死的 100%。
@warning_ignore("integer_division")
func average_percent(port: int) -> int:
	if port < 0 or port >= RULES.data.ports.size():
		return 100
	var total := 0
	for group in 10:
		total += 50 + _indices[10 * port + group]
	# The JP Lisbon list shows 100% for opening indices summing to 1005.
	return floori(float(total) / 10.0)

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
	if port < 0 or 10 * port + group >= _indices.size(): return base
	return base * (50 + _indices[10 * port + group]) / 100

@warning_ignore("integer_division")
func price(port: int,good: int,buy: bool,commerce: int,exempt: bool) -> int:
	return quoted_at(port,good,buy,commerce,exempt,base_percent(port,good))

# Round a temporary trend away from the ordinary whole-gold quote, down to
# one gold. Never unlock a missing listing, a closed shop or a 140% specialty.
func quoted_at(port:int,good:int,buy:bool,commerce:int,exempt:bool,base:int)->int:
	var rate:=effective_percent(port,good,base)
	var current:=price_at(port,good,buy,commerce,exempt,rate)
	if rate==base:return current
	if buy and rate>=140 and int(RULES.data.ports[port].special)==good:return 0
	var regular:=price_at(port,good,buy,commerce,exempt,base)
	if regular<=0:return current
	if rate>base:return maxi(current,regular+1)
	return maxi(1,mini(current,regular-1))

@warning_ignore("integer_division")
func price_at(port: int,good: int,buy: bool,commerce: int,exempt: bool,rate: int) -> int:
	if good>=46 and _indices.size()==1000:return 0
	var rules: Dictionary=RULES.data.ports[port]
	if buy:
		var offer: Array=rules.offers.get(str(good),[])
		if _indices.size()>1000:
			offer=preload("res://data/overseas.json").data.regional_buy.get(str(port),{}).get(str(good),offer)
		if offer.is_empty() or commerce<int(offer[0]):return 0
		# The native buy list withholds only the local specialty at 140%.
		if int(rules.special)==good and rate>=140:return 0
		var ask:=int(preload("res://voyage_rules.gd").quotes.get(port*256+good*2+1,offer[1]))
		var net:=ask*rate/100
		return net if exempt else net*12/10
	var custom:=int(preload("res://voyage_rules.gd").quotes.get(port*256+good*2,0))
	if custom>0:return custom*rate/100
	if int(rules.special)==good:
		return int(rules.special_base)*rate/200
	var base:=int(rules.sales[good])
	if _indices.size()>1000:
		base=int(preload("res://data/overseas.json").data.regional_sell.get(str(port),{}).get(str(good),base))
	return base*rate/100

@warning_ignore("integer_division")
func trade_effect(port: int,good: int,buying: bool,quantity: int,unit_price: int,commerce: int,rate: int) -> Vector2i:
	var value:=quantity*unit_price
	var direction:=1 if buying else -1
	var category:=clampi(rate+direction*mini(10,value/(commerce+500)),50,150)
	if not buying:
		value=quantity*quoted_at(port,good,false,commerce,false,category)
	return Vector2i(category,direction*mini(3,value/1000))

func record_trade(port: int,good: int,buying: bool,quantity: int,unit_price: int,commerce: int) -> void:
	var effect:=trade_effect(port,good,buying,quantity,unit_price,commerce,base_percent(port,good))
	var index:=port*10+int(RULES.data.groups[good])
	_indices[index]=effect.x-50
	if effect.y!=0:
		for i in range(port*10,port*10+10):
			_indices[i]=clampi(_indices[i]+effect.y,0,100)

## $30DF4. Ten independent draws when a developing port reaches 150.
func open_market(port_id: int) -> void:
	for i in range(10 * port_id, 10 * port_id + 10):
		rng_state = (rng_state * 0x41C64E6D + 0x3039) & 0xffffffff
		_indices[i] = mini(100, _indices[i] + 10 + (((rng_state >> 16) & 32767) % 5))


func settle_month() -> void:
	var original_seed:=rng_state
	for i in _indices.size():
		if i==1000:original_seed=rng_state
		rng_state=(rng_state*0x41C64E6D+0x3039)&0xffffffff
		var delta:=1+(((rng_state>>16)&32767)%5)
		_indices[i]+=-delta if _indices[i]>50 else delta

	if _indices.size()>1000:rng_state=original_seed

func save_state() -> Dictionary:
	var out := {"rates":_indices.hex_encode(),"rng":rng_state}
	if not bulletins.is_empty(): out["bulletins"] = bulletins.duplicate(true)
	return out

func restore(data: Variant) -> bool:
	if not data is Dictionary:return false
	var encoded: Variant=data.get("rates")
	var rng: Variant=data.get("rng")
	if not encoded is String:return false
	if encoded.length()==2920:open_overseas()
	if encoded.length()!=_indices.size()*2:return false
	if encoded.begins_with("+") or encoded.begins_with("-") or not encoded.is_valid_hex_number(false): return false
	if not (rng is int or rng is float) or not is_finite(rng) or rng!=floor(rng) or rng<0 or rng>0xffffffff:return false
	var rates: PackedByteArray=encoded.hex_decode()
	if rates.size() != _indices.size(): return false
	for value in rates:
		if value>100:return false
	if not _restore_bulletins(data.get("bulletins", {})): return false
	_indices=rates
	rng_state=int(rng)
	return true
