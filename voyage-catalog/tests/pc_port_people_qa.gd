extends "res://tests/r10_menus_rooms_qa.gd"

const People := preload("res://port_people.gd")
const Faces := preload("res://character_portraits.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Bank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Names := ["fuzhou", "hakata", "jepo", "cebu", "tidore", "ningbo", "yingtian",
	"suzhou", "shuri", "hanseong", "guangzhou", "plymouth", "larochelle", "manila", "zanzibar", "safi"]

func _run() -> void:
	create_timer(100.0, true, false, true).timeout.connect(func(): quit(2))
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960,540)
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://port-people-qa"
	_view.md_ui.switch(true)
	await _settle()
	var native := Faces.for_person("交易所主人")
	for i in 16:
		var town := "port_%d" % (130+i)
		var game := _fixture(town + "_room")
		game.economy.open_overseas()
		game.market_rates.open_overseas()
		game.discoveries.overseas_enabled = true
		game.merchant_board.bind_market(game.economy, game.market_rates)
		game.merchant_board.start(0)
		game.seville_slot = 0
		await _mount(game)
		await _finish_entry()
		var face := Faces.for_person("交易所主人", "joao", town)
		var scene := _view._live_stage
		var label: String = _view._interior._fac_npc_name.text
		_view._facility_npc_interacted("trader", {}, scene)
		_view.md_ui._market_stock()
		var actor := _view.md_ui.market_order._actor("交易所老板")
		_check(game.current_port_id() == 130+i and People.family(town) != "", Names[i] + " town resolved")
		_check(label.begins_with("交易所") and _view._interior._fac_npc_portrait.texture == face and actor.image == face and face != native, Names[i] + " header and trading portrait")
		_check(scene._actors.has("trader") and scene._actors.trader.sprite_id == People.sprite_id(town,"market_master")
			and scene._actors.trader.sprite.texture != null, Names[i] + " indoor trader sprite")
		for slot in range(1,12):
			var setup := Choreography.facility_setup(slot, town)
			for npc: Dictionary in setup.npc_spots:
				var cast: Dictionary = People.ROOM_CAST.get(People.family(town),{})
				var regional: bool = npc.sprite_id in cast.values() or npc.sprite_id.begins_with("local:"+town+":")
				_check(Bank.has_actor(npc.sprite_id) and (regional or npc.sprite_id == "abbot"),
					Names[i] + " slot %d actor %s" % [slot,npc.id])
	var faces := {}
	for town in ["port_136", "sakai"]:
		for role in ["银行职员", "造船厂老板", "港务官", "旅馆老板", "方丈", "宫门侍卫" if town == "port_136" else "奉行所与力"]:
			var local := Faces.for_person(role, "ming", town)
			_check(local != null and local.get_size() == Vector2(40,48), town + " " + role)
			_check(not faces.has(local) or role == "方丈", town + " distinct face " + role)
			faces[local] = role
	for town: String in People.MARKET_HOSTS:
		var choice: Array = People.MARKET_HOSTS[town]
		var face := load("res://art/portraits_npc/resident_%02d.png" % choice[0])
		for who in ["交易所老板", "交易所掌柜", "交易所主人"]:
			_check(Faces.for_person(who, "ming", town) == face, town + " real local market portrait " + who)
		_check(Bank.has_actor(choice[1]), town + " regional market actor")
	_check(Faces.for_person("交易所主人", "ming", "port_130") == preload("res://art/portraits_npc/resident_17.png")
		and People.sprite_id("port_130", "market_master") == "street_broker", "Fuzhou broker")
	_check(Faces.for_person("交易所主人", "ming", "port_135") == preload("res://art/portraits_npc/resident_16.png")
		and People.sprite_id("port_135", "market_master") == "street_scribe", "Ningbo clerk")
	_check(Faces.for_person("交易所主人", "ming", "lisbon") == native, "Lisbon keeps its own host")
	for town in ["port_94", "port_95", "nagasaki", "port_135", "port_138", "port_139"]:
		var game := _fixture(town + "_room")
		game.seville_slot = 10
		await _mount(game)
		await _finish_entry()
		var stage := _view._live_stage
		var face := Faces.for_person("方丈", "", town)
		_check(stage._actors.has("abbot") and stage._actors.abbot.sprite.texture != null
			and not stage._actors.has("priest"), town + " Buddhist room cast")
		_check(_view._interior._fac_npc_portrait.texture == face and _view._interior._fac_npc_name.text == "方丈",
			town + " abbot portrait")
		_view._facility_npc_interacted("abbot", {}, stage)
		_check(_view._interior._fac_npc_portrait.texture == face and _view._interior._fac_npc_name.text == "方丈",
			town + " abbot greeting remains after interaction")
		var backdrop := stage._backdrop.texture.get_image()
		_check(backdrop.get_region(Rect2i(98,8,28,24)).get_data() != preload("res://art/rooms/church.png").get_image().get_region(Rect2i(98,8,28,24)).get_data(),
			town + " altar replaced")
	_check(Choreography.facility_setup(10, "lisbon").room_id == "church"
		and Choreography.facility_setup(10, "istanbul").room_id == "mosque", "original styles")
	_finish()
