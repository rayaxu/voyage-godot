extends "res://tests/merchant_fronts_qa.gd"

const Bridge=preload("res://uw2_core/runtime_bridge.gd")
const Ming=Game.Court.MING
const Japan=Game.Court.JAPAN

func legacy():
	var g=voyage()
	var saved=encode(g)
	for field in ["standing","royal_gold","royal_ship_stock","royal_ship_models"]:
		saved.diplomacy[field]=saved.diplomacy[field].slice(0,6)
	saved.diplomacy.relations=saved.diplomacy.relations.slice(0,7)
	for i in 7:
		saved.diplomacy.relations[i]=saved.diplomacy.relations[i].slice(0,7)
	saved.diplomacy.standing[2]=77
	saved.merchant_board.overseas_standing={"ming":61,"jp":83}
	var formerly_neutral=g.economy.port_state(98)
	formerly_neutral.protected=false
	formerly_neutral.owner=6
	formerly_neutral.shares=[0,0,0,0,0,0]
	saved.economy.ports["98"]=formerly_neutral
	var old=Game.new()
	assert(old.restore(saved))
	assert(old.diplomacy.standing(Ming)==61 and old.diplomacy.standing(Japan)==83)
	assert(old.diplomacy.standing(2)==77 and old.diplomacy.relation(Ming,Japan)==32)
	assert(old.diplomacy.standing(6)==100 and not old.diplomacy.request_asylum(6,0))
	assert(old.economy.port_state(98).owner==Japan and old.economy.port_state(98).protected)
	assert(resume(old).diplomacy.standing(Ming)==61)

func conflict(captain: String,issuer: int,enemy: int,home: int):
	var g=Game.new()
	g.start_east(captain)
	var b=g.merchant_board
	var r=g.merchant_realm
	var other_home: int=Game.Court.CAPITALS.find_key(enemy)
	assert(g.fleet_flag()==issuer and g.economy.port_state(home).owner==issuer)
	assert(not g.economy.wartime_transfer(home,enemy))
	assert(not g.economy.wartime_transfer(other_home,issuer))
	assert(Raids.FLAGS.find("ming")==Ming and Raids.FLAGS.find("jp")==Japan)
	relation(g,issuer,enemy,17)
	W.friction(b,g,[{"zone":13,"a":"ming_1","b":"jp_1","gap":0,"total":5}],[])
	var war: Dictionary=b.state.world.wars["7:8"]
	assert(war.zone==13 and g.diplomacy.relation(issuer,enemy)==9)
	var contract: String=r.Fronts.key(issuer,war)
	desk(g,home)
	g.court.rank=1
	assert(g._court_issuer()==-1 and not g.act("court_register"))
	g.seville_slot=5
	assert(g._court_issuer()==issuer and g._court_open())
	assert(g.act("court_diplomacy") and g.last_receipt.contains("日本") and g.last_receipt.contains("大明"))
	g.seville_slot=6
	assert(r.can_accept(g,contract))
	assert(r.action(g,"war",contract)!="" and r.hostile(enemy))
	assert(g.realm_port_blocked(other_home))
	var fleet := "merchant/jp_1" if enemy == Japan else "merchant/ming_1"
	assert(r.military_enemy(fleet) and r.victory(fleet)!="" and r.victory(fleet)=="")
	g.seville_slot=5
	g._set_piracy_fame(1100)
	assert(g.act("court_privateer") and g.has_privateer_permit(issuer))
	assert(not g.has_privateer_permit(6))
	g.balance=100000
	assert(g.act("court_permit") and g.has_tax_permit(issuer))
	g.seville_slot=6
	assert(r.action(g,"task","escort")!="")
	g=resume(g)
	assert(g.merchant_realm.state.contract.id==contract and g.fleet_flag()==issuer)
	assert(g.has_tax_permit(issuer) and g.has_privateer_permit(issuer))
	assert(g.merchant_realm.state.contract.victories==[fleet])
	var protected: Dictionary=g.economy.port_state(home)
	var changed: Dictionary=g.economy.save_state()
	tick(g)
	assert(g.economy.port_state(home)==protected and g.economy.save_state()!=changed)
	r=g.merchant_realm
	if issuer==Ming:
		var station: int=r.state.contract.station
		g._set_ship_supply(0,"food",40*g.SUPPLY_SCALE)
		desk(g,station)
		assert(r.action(g,"deliver")!="")
		assert(r.action(g,"task","docket")!="")
		desk(g,home)
		assert(r.action(g,"deliver")!="")
		desk(g,station)
		assert(r.action(g,"task","exchange")!="")
		desk(g,home)
		assert(r.action(g,"deliver")!="" and r.has_peace())
		assert(r.action(g,"peace","funds")!="" and g.diplomacy.relation(issuer,enemy)==50)
	else:
		relation(g,issuer,enemy,50)
		W.sync(g,g._bank_elapsed_days)
	assert(g.merchant_realm.state.contract.is_empty() and not g.realm_port_blocked(other_home))
	assert(g.merchant_board.state.world.issues[0].fronts["7:8"].title.contains("停战"))
	assert(resume(g).merchant_realm.state.cooldown.has(str(enemy)))

func bridge_roundtrip(captain: String):
	var g=Game.new()
	g.start_east(captain)
	g.location="sea"
	var bridge=Bridge.new()
	var state=bridge.sync_from_legacy(g)
	assert(state.nation_id==g.country_id and state.officers.has(state.admiral_id()))
	assert(state.officers.has("yuxi" if captain=="ming" else "asumi"))
	var ports: Dictionary=g.economy._ports.duplicate(true)
	var rates: PackedByteArray=g.market_rates._indices.duplicate()
	assert(bridge.sync_back_to_legacy(g,state))
	assert(g.economy._ports==ports and g.market_rates._indices==rates)
	assert(g.diplomacy.relation(Ming,Japan)==32)

func run():
	legacy()
	print("EAST_LEGACY_DIPLOMACY_OK")
	conflict("ming",Ming,Japan,136)
	conflict("urano",Japan,Ming,98)
	print("EAST_CONFLICTS_FRONTS_OK")
	bridge_roundtrip("ming")
	bridge_roundtrip("urano")
	print("EAST_BRIDGE_OK")
	quit()
