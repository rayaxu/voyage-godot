extends RefCounted
## Price the risk once on departure. The calendar consumes no campaign RNG draws.
static func exposure(game, ship: Dictionary, officer: String, source: int, to: int, days: int, guard: Dictionary={}) -> Dictionary:
	var board = game.merchant_board
	var a: int = board.region(source)
	var b: int = board.region(to)
	var feud := 0
	var hostile := false
	for id in board.firms:
		var firm: Dictionary = board.firms[id]
		if not board.World.enters(board,id,a,board.state.world) and not board.World.enters(board,id,b,board.state.world):continue
		feud=maxi(feud,board.Raids.heat(board,id))
		if game.merchant_realm.hostile(board.Raids.FLAGS.find(firm.flag)):hostile=true
	var risk := 5+mini(9,days)+int(a!=b)*3
	var reason := "常规航路"
	if hostile:
		risk+=9
		reason="战区"
	if feud>=2:
		risk+=5
		reason+=" · 私掠活动"
	var ability := 0
	for person in game.recruit_roster.officers()+board.officers():
		if person.id==officer:
			var stats: Dictionary=person.get("stats",{})
			ability=mini(6,floori((2*int(stats.get("战斗等级",0))+int(stats.get("航海等级",0)))/14.0))
			break
	var protected_by := armament(ship)+ability
	if not guard.is_empty():protected_by+=4+armament(guard)
	var chance := clampi(risk-protected_by,1,30)
	if not guard.is_empty():chance=maxi(1,ceili(chance*0.6))
	if board.Voyage.Rare.Passages.escort(game,source,to):
		chance=maxi(1,chance-4)
		reason+=" · 公图"
	var relief:int=board.Voyage.Calls.watch(game,source,to)
	if relief>0:
		chance=maxi(1,chance-relief)
		reason+=" · 领航"
	return {"chance":chance,"reason":reason,"hostile":hostile}

static func armament(ship: Dictionary) -> int:
	var battery := mini(int(ship.guns),mini(int(ship.ammo),int(ship.staff)))
	var quality := clampf(float(ship.hull)/maxf(1,ship.hull_max),0,1)
	return mini(8,floori((battery/4.0+int(ship.staff)/30.0)*quality))

static func _cargo(f: Dictionary) -> Dictionary:
	return f.branch.manifest if f.has("branch") else f.ship.cargo

static func prepare(game, fleet: Dictionary) -> void:
	fleet.hazard={}
	if _cargo(fleet).is_empty():return
	var guard: Dictionary=fleet.get("guard",{}).get("ship",{})
	var h:=exposure(game,fleet.ship,fleet.officer,fleet.source,fleet.to,fleet.duration,guard)
	var key: String="%s|%d|%d|%d|%d"%[fleet.ship.id,game._bank_elapsed_days,fleet.source,fleet.to,fleet.voyages]
	h.roll=key.hash()%100
	h.percent=(key+"loss").hash()%16+15
	if not guard.is_empty(): h.percent=ceili(h.percent*0.5)
	fleet.hazard=h

static func resolve(game, fleet: Dictionary) -> void:
	var h: Dictionary=fleet.get("hazard",{})
	fleet.hazard={}
	if h.is_empty() or h.roll>=h.chance or _cargo(fleet).is_empty():return
	var key: String=_cargo(fleet).keys()[0]
	var boxes := int(_cargo(fleet)[key])
	# Round down the hard cap. Single-box lots cannot disappear off screen.
	var lost := mini(floori(boxes*0.30),maxi(1,roundi(boxes*h.percent/100.0)))
	if lost==0:return
	_cargo(fleet)[key]=boxes-lost
	var note: String="%s遇袭，损失 %d / %d 箱%s"%[h.reason,lost,boxes,game.MARKET_DATA.data.names[int(key)]]
	fleet.last_loss="第 %d 日 · %s。"%[int(game._bank_elapsed_days)+1,note]
	if game.merchant_board.active():game.merchant_board._note("%s在%s外海%s。"%[fleet.ship.name,game._snapshot_port_name(fleet.to),note])
	# Keep the full purchase cost. Only the survivors will be sold and count as exports.

static func valid(row: Dictionary) -> bool:
	var h: Variant = row.get("hazard",{})
	if not h is Dictionary or not row.get("last_loss","") is String or row.get("last_loss","").length()>120:return false
	if h.is_empty():return true
	if row.state!="sailing" or _cargo(row).is_empty() or not h.get("reason") is String or h.reason.length()>30:return false
	for k in ["roll","chance","percent"]:
		if typeof(h.get(k)) not in [TYPE_INT,TYPE_FLOAT] or h[k]!=int(h[k]):return false
	return h.roll>=0 and h.roll<100 and h.chance>=1 and h.chance<=30 and h.percent>=8 and h.percent<=30
