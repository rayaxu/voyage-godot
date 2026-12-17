extends SceneTree
const Fame:=preload("res://adventure_fame.gd")
const Game:=preload("res://joao_opening.gd")

func _initialize() -> void:
	var samples:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var total:=0
	for patron in Fame.COLLECTORS:
		var paid:=_collector(patron,samples)
		print("collector ",patron," reports ",paid)
		total+=paid
	quit(int(total!=490))

func _collector(patron:int, samples:Dictionary) -> int:
	var game:=Game.new()
	game.location=str(Game.TOWN_IDS.find_key(patron))+"_room"
	game.seville_slot=7
	game.seville_tick=22
	if patron==0:
		game.captain_id="pietro"
		game.pietro.stage=Game.Pietro.LISBON_OFFICE
	var active:=PackedByteArray()
	active.resize(98)
	active.fill(1)
	var ids:=range(130,228)
	if not game.discoveries.restore_state({"layout":"joao","sightings":ids,"findings":ids},active):return 0
	game.collector_port=9 if patron!=9 else 27
	game.collector_contract=true
	if game.act("report_130"):return 0
	if not game.act("sign_collector") or game.collector_port!=patron:
		print("unexpected contract ",game.location," ",game.actions().slice(0,2))
		return 0
	var paid:=0
	for site in Fame.VILLAGES.data:
		var id:=int(site.id)
		var cash:=game.balance
		var fame:=game.adventure_fame
		var ref:Array=samples.report[(int(Fame.COLLECTORS[patron])*101+int(site.importance))*2][1]
		var action:="report_%d"%id
		if not game.act(action) or game.balance-cash!=int(ref[0])-1000 or game.adventure_fame!=mini(50000,fame+int(ref[1])):
			print("payment failed ",id," ",game.last_receipt)
			return paid
		if game.act(action):return -1
		paid+=1
	return paid if game.discoveries.pending_reports().is_empty() else -1
