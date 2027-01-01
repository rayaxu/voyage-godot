extends RefCounted
## One key per floorplan. Shared buildings can have local dressings, but
## all foot positions and the Stage's own navigation stay in source pixels.
const Art=preload("res://hd/bank.gd")
const Registry=preload("res://hd/interiors.json")
const Seats=preload("res://hd/shoulders.json")
const Bridge=preload("res://port_ui_bridge.gd")
# These paintings share the exact stage geometry of the two original rooms.
# The numbered port and its actual key must both match. location() alone can
# fall back to Lisbon when a new port doesn't yet have a town sheet.
const FERREIRO={"manor":"room_ferreiro","manor_foyer":"room_ferreiro_foyer"}
const ROOM=preload("res://hd/room.gdshader")
const EAST=["ming","joseon","japan"]
const ISLAM=["gulf","ottoman","maghreb"]
const LEGACY={"market":0,"tavern":1,"shipyard":2,"pier":3,"inn":4,"guild":6,"temple":10}
# Plank top is an ellipse behind the customer's shoulders. These
# are centre x, rear y, radius and jug overhang in old stage units.
const RIMS={
	"room_adriatic_tavern":Vector4(193,68.25,8.78,0),
	"room_aegean_tavern":Vector4(194,67.5,8.63,0.33),
	"room_channel_tavern":Vector4(194.35,67.98,8.66,0.32),
	"room_edo_tavern":Vector4(196.13,70.82,8.38,1.03),
	"room_gulf_tavern":Vector4(194.15,67.89,8.82,0.22),
	"room_hanse_tavern":Vector4(194.38,67.6,8.7,0.27),
	"room_india_tavern":Vector4(194,67.84,8.55,0.3),
	"room_islam_tavern":Vector4(196,69.37,8.7,5.03),
	"room_joseon_tavern":Vector4(194.35,68.17,8.64,1.02),
	"room_maghreb_tavern":Vector4(194.2,67.83,8.72,0.27),
	"room_malay_tavern":Vector4(194.32,67.95,8.66,0.34),
	"room_nordic_tavern":Vector4(193.74,67.93,8.8,0.2),
	"room_ryukyu_tavern":Vector4(193.5,68.08,8.57,0.31),
	"room_swahili_tavern":Vector4(193.7,68,8.71,0.16),
	"room_tavern":Vector4(193.1,67.95,8.58,0.27),
	"room_westafrica_tavern":Vector4(193.88,67.52,8.71,0.23),
	"tavern":Vector4(192.58,71.11,8.79,1.47)
}
# Rear edges of round tables in the inn. The guest actor is named lodger.
const INN_RIMS={
	"inn":Vector4(210.25,53.02,8.45,0),
	"room_adriatic_inn":Vector4(210.5,52.35,8.85,0),
	"room_aegean_inn":Vector4(210.5,52.6,9.1,0),
	"room_california_inn":Vector4(209.75,52.35,8.6,0),
	"room_channel_inn":Vector4(210.25,52.85,8.6,0),
	"room_gulf_inn":Vector4(211.5,52.1,8.85,0),
	"room_hanse_inn":Vector4(211.0,52.1,8.6,0),
	"room_india_inn":Vector4(211.0,52.1,8.85,0),
	"room_inn":Vector4(210.75,52.35,8.6,0),
	"room_islam_inn":Vector4(208.92,53.08,8.35,0),
	"room_japan_inn":Vector4(210.5,52.1,8.85,0),
	"room_joseon_inn":Vector4(210.5,52.1,8.6,0),
	"room_maghreb_inn":Vector4(210.25,52.6,8.35,0),
	"room_malay_inn":Vector4(210.5,52.1,8.35,0),
	"room_nordic_inn":Vector4(210.75,51.85,9.35,0),
	"room_ryukyu_inn":Vector4(210.25,52.85,9.6,0),
	"room_swahili_inn":Vector4(210.75,51.6,9.85,0),
	"room_westafrica_inn":Vector4(210.5,52.6,9.1,0)
}
const COUNTERS={
	"room_madeira_pier":{"port_officer":85.85},
	"room_adriatic_inn":{"innkeeper":134.75},
	"room_california_inn":{"innkeeper":134.9},
	"room_gulf_inn":{"innkeeper":135.55},
	"room_hanse_inn":{"innkeeper":134.9},
	"room_inn":{"innkeeper":135.6},
	"room_islam_inn":{"innkeeper":135.7},
	"room_maghreb_inn":{"innkeeper":134.8},
	"room_malay_inn":{"innkeeper":134.45},
	"room_nordic_inn":{"innkeeper":135.6},
	"room_swahili_inn":{"innkeeper":135.15},
	"room_adriatic_fortune_teller":{"fortune_teller":114.55},
	"room_adriatic_market":{"trader":87.5},
	"room_adriatic_seville_pier":{"port_officer":85},
	"room_aegean_ceuta_pier":{"port_officer":97.3},
	"room_aegean_fortune_teller":{"fortune_teller":114.55},
	"room_aegean_inn":{"innkeeper":134.9},
	"room_aegean_seville_pier":{"port_officer":85.4},
	"room_barcelona_tavern":{"bartender":83.7,"server":83.7},
	"room_basra_inn":{"innkeeper":117.45},
	"room_basra_tavern":{"bartender":69.8},
	"room_california_cod_pier":{"port_officer":86.7},
	"room_caribbean_fortune_teller":{"fortune_teller":114.55},
	"room_cartagena_shipyard":{"shipwright":103.7},
	"room_cayenne_inn":{"innkeeper":103.1,"lodger":103.1},
	"room_cayenne_tavern":{"bartender":86.5},
	"room_ceuta_pier":{"port_officer":97.3},
	"room_channel_fortune_teller":{"fortune_teller":114.55},
	"room_channel_inn":{"innkeeper":134.6},
	"room_channel_seville_pier":{"port_officer":84.8},
	"room_edo_bank":{"banker":113.1},
	"room_fortune_teller":{"fortune_teller":114.55},
	"room_gulf_ceuta_pier":{"port_officer":97.25},
	"room_gulf_fortune_teller":{"fortune_teller":114.55},
	"room_gulf_mosque":{"imam":66.4},
	"room_hanse_fortune_teller":{"fortune_teller":114.55},
	"room_hanse_seville_pier":{"port_officer":85.1},
	"room_hanse_shipyard":{"shipwright":103.15},
	"room_iberia_ceuta_pier":{"port_officer":97.8},
	"room_india_fortune_teller":{"fortune_teller":114.55},
	"room_india_inn":{"innkeeper":134.8},
	"room_india_shipyard":{"shipwright":102.7},
	"room_islam_market":{"trader":87.35},
	"room_islam_shipyard":{"shipwright":103},
	"room_islam_shop":{"shopkeeper":87.75},
	"room_japan_inn":{"innkeeper":135.5},
	"room_jorge_shipyard":{"shipwright":118.2},
	"room_joseon_inn":{"innkeeper":135.2},
	"room_maghreb_ceuta_pier":{"port_officer":96.4},
	"room_maghreb_fortune_teller":{"fortune_teller":114.55},
	"room_maghreb_market":{"trader":87.6},
	"room_maghreb_mosque":{"imam":66},
	"room_malay_cod_pier":{"port_officer":86.5},
	"room_malay_fortune_teller":{"fortune_teller":114.55},
	"room_ming_cod_pier":{"port_officer":86.5},
	"room_ming_fortune_teller":{"fortune_teller":114.55},
	"room_mosque":{"imam":66},
	"room_nagasaki_market":{"trader":86.8},
	"room_nordic_fortune_teller":{"fortune_teller":114.55},
	"room_nordic_seville_pier":{"port_officer":85.2},
	"room_orient_bank":{"banker":114.7},
	"room_ottoman_fortune_teller":{"fortune_teller":114.55},
	"room_quanzhou_pier":{"port_officer":54.5},
	"room_ryukyu_inn":{"innkeeper":135},
	"room_sakai_inn":{"innkeeper":102.5},
	"room_seville_pier":{"port_officer":84.9},
	"room_swahili_basra_inn":{"innkeeper":117.45},
	"room_swahili_basra_tavern":{"bartender":69.8},
	"room_swahili_ceuta_pier":{"port_officer":97.5},
	"room_swahili_fortune_teller":{"fortune_teller":114.55},
	"room_swahili_jorge_shipyard":{"shipwright":118.2},
	"room_swahili_madeira_pier":{"port_officer":85.6},
	"room_swahili_mosque":{"imam":66.2},
	"room_westafrica_fortune_teller":{"fortune_teller":114.55},
	"room_westafrica_inn":{"innkeeper":135},
	"room_westafrica_jorge_market":{"trader":150.8},
	"room_westafrica_jorge_shipyard":{"shipwright":118.2},
	"room_westafrica_madeira_pier":{"port_officer":85.5},
	"temple":{"abbot":55.3},
	# Upper edge in lobby coordinates, measured for each guild.
	"room_guild":{"guild_clerk":70.3},
	"room_islam_guild":{"guild_clerk":68.1},
	"room_maghreb_guild":{"guild_clerk":70.1},
	"room_adriatic_guild":{"guild_clerk":70.1},
	"room_aegean_guild":{"guild_clerk":71},
	"room_channel_guild":{"guild_clerk":70.6},
	"room_hanse_guild":{"guild_clerk":67.8},
	"room_nordic_guild":{"guild_clerk":70.3},
	"room_caribbean_guild":{"guild_clerk":70.6},
	"room_westafrica_guild":{"guild_clerk":70.3},
	"room_swahili_guild":{"guild_clerk":71},
	"room_gulf_guild":{"guild_clerk":71},
	"room_india_guild":{"guild_clerk":70.6},
	"room_malay_guild":{"guild_clerk":70.6},
	"room_edo_guild":{"guild_clerk":70.6},
	"room_joseon_guild":{"guild_clerk":70.3},
	"room_ryukyu_guild":{"guild_clerk":70.6},
	"pier":{"port_officer":83.8},
	"inn":{"innkeeper":134.4},
	"room_bank":{"banker":116.6},
	"room_tavern":{"carlota":69.3,"lucia":69.3,"host":69.3,"server":69.3,"patron":67.0},
	"room_church":{"priest":52.5}
}
static func location(game)->String:
	var where:String=Bridge.port_id(game)
	if Art.TOWNS.data.has(where):return where
	var num:int=game.current_port_id()
	var other:String="port_%02d"%num
	if Art.TOWNS.data.has(other):return other
	return "lisbon"
static func identify(stage)->String:
	if stage._room.is_empty():return ""
	var name:String=str(stage._room.get("texture","")).get_file().get_basename()
	if name=="church" and (stage._actors.has("abbot") or stage._backdrop.texture.resource_path.is_empty()):
		return "temple"
	return name
static func district(key:String)->String:
	if key=="port_122":return "california"
	if key=="port_138":return "ryukyu"
	return str(Art.town(key).get("region","iberia"))
static func counter(key:String)->Dictionary:
	if key=="tavern":return COUNTERS.room_tavern
	if COUNTERS.has(key):return COUNTERS[key]
	if key.begins_with("room_"):
		var bits=key.trim_prefix("room_").split("_",false,1)
		if bits.size()==2 and bits[0] in ["orient","islam","edo","iberia","channel","adriatic","hanse","aegean","maghreb","gulf","nordic","malay","ming","joseon","ryukyu","india","westafrica","swahili","california","japan","caribbean","ottoman"]:
			return COUNTERS.get("room_"+bits[1],{})
	return {}
static func stage_asset(game,place:String,name:String)->String:
	if FERREIRO.has(name) and place=="lisbon" and game.current_port_id()==0 and Bridge.port_id(game)=="lisbon":
		return FERREIRO[name]
	return asset_for(district(place),name)
static func asset_for(region:String,name:String)->String:
	if Registry.data.has(region+"_"+name):return "room_"+region+"_"+name
	if region=="ryukyu":region="japan"
	if name=="temple":return "temple"
	if region in EAST:
		if region=="japan" and Registry.data.has("edo_"+name):return "room_edo_"+name
		if Registry.data.has("orient_"+name):return "room_orient_"+name
		if LEGACY.has(name):return name
	if region in ISLAM and Registry.data.has("islam_"+name):return "room_islam_"+name
	if Registry.data.has(name):return "room_"+name

	return ""
static func box(key:String)->Vector4:
	if key=="room_ferreiro":key="room_manor"
	elif key=="room_ferreiro_foyer":key="room_manor_foyer"
	if not key.begins_with("room_"):
		var v=Seats.data.get(key,{}).get("frame",[0.,0.,1.,1.])
		return Vector4(v[0],v[1],v[2],v[3])
	var clip:Array=Registry.data.get(key.trim_prefix("room_"),[0.,0.,1.,1.])
	return Vector4(clip[0],clip[1],clip[2],clip[3])
static func mat(key:String):
	var paint=Art.load_sheet(key)
	if not paint:return null
	var m:=ShaderMaterial.new()
	m.shader=ROOM
	m.set_shader_parameter("window",box(key))
	m.set_shader_parameter("painted",paint)
	if key=="room_cayenne_tavern":m.set_shader_parameter("open_shutters",true)
	var seat=Seats.data.get(key,{})
	if seat.has("arch"):
		for word in ["arch","art"]:
			var v=seat[word]
			m.set_shader_parameter(word,Vector3(v[0],v[1],v[2]))
	return m
