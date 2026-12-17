extends SceneTree
# Run with the --manor JSONL from jp_event_entries.py.
const G := preload("res://joao_opening.gd")
const M := G.Massawa
const STAGES := [M.AL_TIP, M.AL_TIP, M.MASSAWA_ARRIVAL, M.FIRST_AUDIENCE, M.PIETRO_PLAN,
	M.PIETRO_REQUEST, M.RETURN_AUDIENCE, M.SIEGE_RUMOR, M.CATALINA_TRUCE,
	M.READY_FOR_BATTLE, M.BATTLE, M.BATTLE, M.PIETRO_DELIVERY, M.CORONATION, M.FAREWELL]
var failed := 0
var checks := 0
var messages := {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failed += 1

func fixture(n: int) -> G:
	var g := G.new()
	g.location = "square"
	g._commissioned = true
	g._visited_mother = true
	g._departed = true
	g._tavern_gift = true
	g.tavern_seen = true
	g.seville_tick = 24
	g.crown.stage = 6
	g.pursuit.stage = 14
	g.massawa.stage = STAGES[n]
	g.massawa.al_tip_armed = n == 1
	if n >= 7:
		g.massawa.massawa_return_month = 0
		g.massawa.return_met = true
	g.massawa.battles_completed = 2 if n >= 12 else int(n >= 10)
	g.massawa.battle_active = n == 11
	if n == 13: g.inventory.append("圣者之杖")
	g.balance = 4500
	return g

func visit(g: G, key: String) -> void:
	var m := g.massawa
	var before := m.save_state()
	var start := g.balance
	var bonus := key == "home-13"
	var ids: Array = messages[key]
	var observed := []
	for i in 50:
		if m.scene.is_empty(): break
		var id := m.script_message_id()
		check(not id.is_empty(), key + " missing message")
		# The Chinese UI splits some JP messages across consecutive pages.
		if observed.is_empty() or observed.back() != int(id): observed.append(int(id))
		check(m.restore(JSON.parse_string(JSON.stringify(m.save_state()))), key + " restore %d" % i)
		check(m.script_message_id() == id, key + " restored msg " + id)
		check(g.act("massawa_next"), key + " advance")
		check(g.balance == start + (10000 if bonus and i >= 2 else 0), key + " cash page %d" % i)
	check(observed == ids, key + " JP %s observed %s" % [ids,observed])
	check(m.scene.is_empty() and not m.battle_active, key + " exit")
	if key == "home-5":
		check(m.stage == M.RETURN_AUDIENCE, "request progresses")
	elif key in ["massawa-7-1", "massawa-7-3"]:
		check(m.stage == M.DEFENSE_AUDIENCE, key + " audience available")
	elif key == "massawa-7-7":
		check(m.stage == M.CATALINA_TRUCE, key + " truce")
	elif key == "massawa-8-3":
		check(m.stage == M.READY_FOR_BATTLE, key + " departure")
	elif key in ["massawa-12-1","massawa-12-3"]:
		check(m.stage == M.CORONATION and "圣者之杖" in g.inventory, key + " staff")
	elif key == "massawa-13-7":
		check(m.stage == M.FAREWELL and "王家宝冠" in g.inventory and "圣者之杖" not in g.inventory, key + " crown")
	else:
		before.scene = ""
		check(m.save_state() == before, key + " side visit preserved main quest")
	if bonus: check("圣者之杖" in g.inventory, "staff retained")

func _initialize() -> void:
	var path := OS.get_cmdline_user_args()[0]
	for line in FileAccess.get_file_as_string(path.get_basename() + ".phases").split("\n", false):
		var row: Array = JSON.parse_string(line)
		messages[row[0]] = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var row: Array = JSON.parse_string(line)
		messages[row[0]].append(int(row[7]))
	check(messages.size() == 36, "expected 36 JP probes")
	for n in STAGES.size():
		var g := fixture(n)
		var key := "home-%d" % n
		if n in [11,14]:
			check(messages[key].is_empty() and not g.massawa.enter(0,7,0,0,1524,1,1,true), key + " silent")
			continue
		check(g.act("home") and g.location == "home", key + " door")
		visit(g, key)
		if n == 13:
			for amount in [14500,99999500,100009500]:
				g.balance = amount
				g.location = "square"
				check(g.act("home"), "reenter")
				visit(g, key)
	for n in range(7,14):
		for slot in [1,3,7]:
			var key := "massawa-%d-%d" % [n,slot]
			var g := fixture(n)
			g.location = "massawa_room"
			g.seville_slot = slot
			g._check_massawa_entry()
			if messages[key].is_empty():
				check(g.massawa.scene.is_empty() and g.massawa.stage == STAGES[n], key + " silent")
			else: visit(g, key)
	var king := fixture(12)
	var tampered := king.massawa.save_state()
	tampered.scene = "manor_secret"
	check(not king.massawa.restore(tampered), "reject secret at wrong stage")
	print("Manor checks: ", checks, " failed: ", failed)
	quit(int(failed != 0))
