extends SceneTree
# Supply the --otto trace with its native phase and balance log.
const Game := preload("res://joao_opening.gd")
const O := Game.Otto
var errors := 0
var pages := 0

func check(ok: bool, context: String) -> void:
	if not ok:
		push_error(context)
		errors += 1

# The Japanese flag byte distinguishes the tavern, audience, and guild entries.
func phase(data: Array, port_slot: int) -> int:
	match int(data[0]):
		2:
			if data[1] == 0: return O.FIVE_THOUSAND
			if data[2] == 1: return O.MEETING
			return O.GHOST if port_slot == 3 else O.MARKET
		3: return O.INTELLIGENCE
		4:
			if data[1] == 0: return O.REPORT
			if data[1] == 2: return O.ARMADA_ONE
			return O.ROYAL_ORDER if data[2] == 0 else O.GUILD
	return -1

func visit(row: Array, ids: Array) -> void:
	var name: String = row[0]
	var fields := name.split("-")
	var g := Game.new()
	g.start_otto()
	var o := g.otto
	var meeting := fields[0] == "meeting"
	var port := 27 if meeting else int(fields[3])
	var slot := 1 if meeting else int(fields[4])
	o.scene = ""
	o.stage = phase(row[1],slot)
	g.seville_tick = int(fields[1]) if meeting else 24
	g.balance = int(row[4][0][1])
	if meeting:
		o.meeting_port = port
		o.due = g._bank_elapsed_days * 48 + 28
	else:
		g._set_piracy_fame(int(fields[5]))
		check(g.piracy_fame == int(fields[5]), name + " initial fame")
	o.enter(port,slot,g)
	var observed := []
	for i in 70:
		if o.scene.is_empty(): break
		var id := o.script_message_id()
		check(not id.is_empty(), name + " missing ID")
		observed.append(int(id))
		var state := JSON.parse_string(JSON.stringify(o.save_state())) as Dictionary
		check(o.restore(state) and o.script_message_id() == id, name + " reload " + id)
		pages += 1
		check(g.act(o.actions(g.balance)[0].id), name + " advance " + id)
	check(o.scene.is_empty() and ids == observed, name + " expected %s got %s" % [ids, observed])
	var want := phase(row[2],slot)
	# Godot splits the post-ghost phase in two. The JP flags remain 2/1/0.
	if row[2][0] == 2 and row[2][1] == 1 and row[2][2] == 0 and slot == 1: want = O.GHOST
	if row[2][0] == 2 and row[2][1] == 1 and row[2][2] == 0 and slot == 3: want = O.MARKET
	check(o.stage == want, name + " stage %d vs %d" % [o.stage,want])
	if row[2][0] == 3 and row[2][1] == 1: check(o.informed, name + " heard offer")
	check(g.balance == int(row[4].back()[1]), name + " payment")

func _initialize() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var phases := FileAccess.get_file_as_string(path.get_basename()+".phases").split("\n",false)
	var messages := {}
	for line in FileAccess.get_file_as_string(path).split("\n",false):
		var msg: Array = JSON.parse_string(line)
		if not messages.has(msg[0]): messages[msg[0]] = []
		messages[msg[0]].append(int(msg[7]))
	check(phases.size()==20, "expected 20 native Otto entries")
	for line in phases:
		var row: Array = JSON.parse_string(line)
		var ids: Array = messages.get(row[0],[])
		check(ids.size() == int(row[3]), str(row[0]) + " incomplete trace")
		visit(row,ids)
	print("Otto entries ", phases.size(), " pages ", pages, " failures ", errors)
	quit(int(errors != 0))
