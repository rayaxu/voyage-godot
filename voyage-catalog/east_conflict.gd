extends Control

signal finished
signal chart_ready(chart: Control)

const Battle = preload("res://naval_battle.gd")
const Chart = preload("res://naval_battle_view.gd")
const Interior = preload("res://interior_ui/scripts/interior_ui_theme.gd")

const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
const Pursuit=preload("res://east_pursuit.gd")
const PROBES := ["ming_fuzhou_clash","urano_fuzhou_clash"]
const NAGASAKI := ["ming5","urano_nagasaki"]
const NAGASAKI_PLAN := {
	"title":"长崎外海 · 追捕假船","brief":"冒旗的货船正朝外海逃走。两位船长合力拦住它，救回船民。","manifest":"冒牌货船 · 假印与旗帜","goal":"在假船驶过东缘前迫使它停船。","limit":13,
	"player":[20,12],"hostiles":[["冒牌货船",[23,11],60,49,12],["接应护卫",[19,8],42,27,13]],"transports":[]}
const SCENES := {
	"ming_fuzhou_clash":{"title":"福州海口 · 狭路相逢","brief":"片羽丸拒绝验舱。逼停对船，切勿击沉。","manifest":"白羽旗 · 片羽丸","goal":"试探三回合，接舷或耐久过低即停。","limit":3,
		"player":[13,9],"hostiles":[["片羽丸",[21,10],96,75,14]],"transports":[]},
	"urano_fuzhou_clash":{"title":"福州海口 · 刀兵初见","brief":"长风号逼近。守住妹妹和舱里的十七人。","manifest":"泉州 · 长风号","goal":"试探三回合，接舷或耐久过低即停。","limit":3,
		"player":[21,10],"hostiles":[["长风号",[13,9],108,86,16]],"transports":[]},
	"ming_xudong":{"title":"东海外海 · 决战许栋","brief":"长风号依伦敦船图改装。林致远认出了许栋的座船，李美华带队接应。","manifest":"双屿 · 许栋与西洋炮舰","goal":"迫使许栋的旗舰降旗。","limit":18,
		"player":[14,12],"hostiles":[["许栋座船",[14,8],118,81,36],["双屿左舰",[10,8],88,62,24],["双屿右舰",[22,10],88,62,24],["沧溟快船",[23,6],55,43,16]],"transports":[]},
	"urano_vargas":{"title":"牙买加外海 · 白羽船约","brief":"巴尔加斯截住了从哈瓦那来的商船。护住白羽旗，迫使黑帆船队退出海湾。","manifest":"黑帆 · 巴尔加斯海盗船队","goal":"击败巴尔加斯，让两港船户进湾。","limit":16,
		"player":[14,12],"hostiles":[["巴尔加斯旗舰",[16,10],91,78,28],["海盗快船",[9,7],61,48,18],["黑帆僚舰",[22,11],58,46,16]],"transports":[]},
	"urano10":{"title":"马六甲 · 奇袭群鸦丸","brief":"宗景三队共三十艘。两队暂时收旗，十艘本队尚在港外。群鸦丸整修未毕，耐久仅半。前三回合外围八艘尚未应战。",
		"manifest":"宗景本队 · 铁甲船二艘、安宅船四艘、关船四艘","goal":"在其余两队赶回前击败群鸦丸。","limit":15,
		"player":[15,12],"hostiles":[["群鸦丸",[15,10],22],["黑潮丸",[19,8],22],
			["安宅船一",[11,7],23],["安宅船二",[14,5],23],["安宅船三",[17,5],23],["安宅船四",[21,6],23],
			["关船一",[7,12],24],["关船二",[9,9],24],["关船三",[22,10],24],["关船四",[24,13],24]],"transports":[]},
	"ming1": {"title":"闽江口 · 救援粮船","brief":"出港的粮船被快艇截住。护住粮船，让它驶过海图北缘。","manifest":"粮船 · 谷物 40 箱","goal":"保证粮船驶入北边的安全水域。","limit":16,
		"player":[13,7],"hostiles":[["截粮快艇",[12,4],41,39,12],["浅水快艇",[17,6],34,26,8]],"transports":[["闽江粮船",[14,8],67,49,2,1,{"13":40}]]},
	"ming5":NAGASAKI_PLAN,
	"urano_nagasaki":NAGASAKI_PLAN,
	"ming_rescue":{"title":"马六甲外海 · 绝境救援","brief":"陈老五追杀林致远。击退追兵，护送三批船民往北脱险。","manifest":"林致远 · 粮船、客船和渔船","goal":"击败陈老五，并护送三批船全部驶过北缘。","limit":22,
		"player":[14,7],"hostiles":[["陈老五座船",[11,5],56,42,21],["外海游击舰",[19,6],54,40,17],["迂回快艇",[20,12],36,24,8]],
		"transports":[["先行粮船",[13,8],78,57,2,1,{"13":48}],["林致远的客船",[15,10],74,55,2,3,{}],["殿后渔船",[17,12],72,50,2,5,{"12":20}]]},
	"urano9": {"title":"古里外海 · 引开追舰","brief":"粮船和渔船要趁潮离港。驾驶片羽丸把敌舰引往东面，从东缘脱身。","manifest":"掩护对象 · 离港粮船和渔船","goal":"牵制至少四回合，从东缘撤离，或击退全部追舰。","limit":18,
		"player":[21,13],"hostiles":[["东路追舰",[23,10],58,51,20],["西路追舰",[18,12],48,44,16]],"transports":[]}
}

class Encounter extends Battle:
	var boarded:=false

	func _board(attacker:Dictionary,defender:Dictionary)->void:
		if kind in PROBES:
			boarded=true
			turn_log.action("board",attacker,defender)
			return
		super._board(attacker,defender)

	func _fire(attacker:Dictionary,defender:Dictionary)->void:
		super._fire(attacker,defender)
		if kind in PROBES:
			defender.hull_max=maxi(1,defender.hull_max)
			defender.hull=maxi(1,defender.hull)
			defender.crew=maxi(1,defender.crew)
			if fx_events.back().kind=="sinking":fx_events.back().kind="splash"
			if not turn_log.events.is_empty():
				turn_log.events.pop_back()
				turn_log.action("fire",attacker,defender)

	var kind: String
	var config: Dictionary
	var transports: Array[String] = []
	var cleared := 0
	var enemy_attention := 0
	var closing_turn := 0
	var drawn_fire := ""
	var covering_ship: Dictionary = {}
	var went_on_offense := false

	func _init(scene_id: String, setup_data: Dictionary, profile: Dictionary) -> void:
		super(profile)
		kind = scene_id
		config = setup_data
		for wave in config.transports: transports.append(str(wave[0]))
		_log = config.goal

	func _fleet_actions() -> Array[Dictionary]:
		var commands := super._fleet_actions()
		var friendly := _fleet(true)
		return commands.filter(func(row):
			if row.id.begins_with("ship_"):
				var ship:Dictionary=friendly[int(row.id.get_slice("_",1))]
				return ship.id!="otto-patrol" and str(ship.name) not in transports
			if row.id=="retreat" and Pursuit.PLANS.has(kind):
				if not _west_exit():return false
				row.label="驶出西口"
			if row.id == "retreat" and kind == "urano9" and _player.cell.x == WIDTH-1:
				row.label = "进东面外海" if _can_leave_east() else "提前撤出"
			return true)

	func _west_exit()->bool:
		return kind in ["wake","witness"] and _player.cell.x==0

	func act(action_id: String) -> bool:
		if action_id=="retreat" and _west_exit() and not _choose_heading and _result.is_empty():
			_end("win","片羽丸冲过西口，追船落到了帆影之外。")
			return true
		if kind == "urano9" and action_id == "retreat" and _player.cell.x == WIDTH-1 and _can_leave_east() and _result.is_empty() and not _choose_heading:
			_end("win","粮船和渔船已脱离巡逻线，片羽丸进入外海。")
			return true
		if (action_id.begins_with("fire_") or action_id.begins_with("board_") or action_id.begins_with("head_")) and actions().any(func(row):return row.id==action_id):
			covering_ship = _fleet(true)[_active_ship]
			if not action_id.begins_with("head_"): went_on_offense = true
			if action_id.begins_with("fire_"):
				drawn_fire = str(_fleet(false)[int(action_id.get_slice("_",1))].id)
		return super.act(action_id)

	func _can_leave_east() -> bool:
		return enemy_attention >= 4 or not _fleet(false).any(_alive)

	func _update_result() -> void:
		if not _result.is_empty(): return
		if kind in PROBES:
			if boarded or closing_turn>=config.limit or mini(_player.hull,_enemy.hull)<=45:
				_end("win","舱下传来孩子的哭声。两船停手，李光缙独自登船。")
				_resolution="parley"
			return
		if not _alive(_player):
			_end("loss","旗舰失去战力，本次遭遇未能完成。")
			return
		cleared = 0
		for ship in _player_escorts:
			if ship.name not in transports: continue
			if ship.get("escaped",false): cleared += 1
			elif not _alive(ship):
				_end("loss","%s失去战力，护送未能完成。"%ship.name)
				return
		if kind in ["ming_xudong","urano_vargas"] and not _alive(_enemy):
			_end("win","许栋的将旗落水，长风商栈解围。" if kind=="ming_xudong" else "黑帆降下。巴尔加斯答应当众立约。")
		elif not transports.is_empty() and cleared == transports.size() and (kind!="ming_rescue" or not _alive(_enemy)):
			_end("win","%d 批货船全部进入安全水域。"%cleared)
		elif kind=="urano10" and not _alive(_enemy):
			_end("win","群鸦丸的将旗落了。外围各船纷纷收桨。")
		elif kind in NAGASAKI and not _alive(_enemy):
			if _enemy.get("escaped",false): _end("loss","假船溜出外海，巡船失去了它的踪影。")
			else: _end("win","假船停航。巡船截获了假印和舱单。")
		elif kind == "urano9" and went_on_offense and not _fleet(false).any(_alive):
			_end("win","追舰已被击退，粮船和渔船扬帆离开古里。")
		elif kind=="wake" and went_on_offense and not _fleet(false).any(_alive):
			_end("win","两条追船都停了橹。片羽丸不再逗留。")
		elif kind in ["bounty","witness"] and not _alive(_enemy):
			_end("win","铜锣落了水，船主交出了赏格。" if kind=="bounty" else "拦路船降了帆，片羽丸驶出了包围。")
		elif closing_turn >= int(config.limit):
			_end("loss","潮水已转，本次遭遇的航行窗口关闭。")

	func _end(result: String, message: String) -> void:
		_result = result
		_resolution = "fleet_defeated" if result == "win" else "escaped"
		_log = message

	# Story allies and escorted civilians do not displace the player's own ships.
	# Story combat is temporary and never serialized as a normal fleet save.
	func _escort_profiles(raw: Array, friendly: bool, occupied: Dictionary, fleet_limit := FLEET_LIMIT) -> Array[Dictionary]:
		return super._escort_profiles(raw, friendly, occupied, Battlefield.PLAYER_LIMIT if friendly else fleet_limit)

	func _can_assist(ship: Dictionary) -> bool:
		# The escorted ships have a route and timing of their own. Otto is
		# holding a pursuer off the stern until his scripted withdrawal.
		return ship.id != "otto-patrol" and ship.name not in transports

	func _enemy_fleet_turn() -> void:
		closing_turn += 1
		if kind == "urano9" and _fleet(false).any(func(vessel): return _alive(vessel) and _distance(vessel.cell,_player.cell) <= 7):
			enemy_attention += 1
		for ship in _fleet(false):
			if not _alive(ship): continue
			if kind=="urano10" and closing_turn<=3 and ship.type!="md_ship_22":continue
			if kind in NAGASAKI and is_same(ship,_enemy):
				if closing_turn % 2 == 0:
					var origin: Vector2i = ship.cell
					ship.cell = _sail_around(ship.cell,DIRECTIONS.move_east,1,_occupied_except(ship))
					turn_log.straight(ship,origin,2)
					if ship.cell.x == WIDTH-1:
						ship.escaped = true
						turn_log.action("leave",ship)
						continue
				if ship.ammo > 0 and _distance(ship.cell,_player.cell) <= _fire_range(ship):
					_fire(ship,_player)
				continue
			# Otto pins the stern pursuer for three turns. Neither vessel
			# is removed from the battle, and the other captain remains free.
			if kind=="witness" and ship.id=="east-enemy-1" and closing_turn<=3:
				for ally in _player_escorts:
					if ally.id=="otto-patrol": turn_log.action("cover",ally)
				_log+=" 奥托的巡舰截住了跟梢船。"
				continue
			_intercept(ship)
		if kind=="witness" and closing_turn==3:
			for ally in _player_escorts:
				if ally.id=="otto-patrol":
					ally.escaped=true
					turn_log.action("leave",ally)
		for ship in _player_escorts:
			if not _alive(ship) or ship.name not in transports: continue
			var wave: Array = config.transports[transports.find(ship.name)]
			if closing_turn < int(wave[5]): continue
			var risk: bool = _fleet(false).any(func(enemy):return _alive(enemy) and _distance(ship.cell,enemy.cell)<=5)
			if risk and (covering_ship.is_empty() or not _alive(covering_ship) or _distance(ship.cell,covering_ship.cell)>7):
				_log += " %s发现敌帆，等候近处军舰掩护。"%ship.name
				continue
			var start: Vector2i = ship.cell
			ship.cell = _sail_around(ship.cell,DIRECTIONS.move_north,int(ship.movement),_occupied_except(ship))
			turn_log.straight(ship,start,0)
			if ship.cell.y==0:
				ship.escaped = true
				turn_log.action("leave",ship)
				_log += " %s已从北缘离开。"%ship.name
		drawn_fire = ""
		covering_ship = {}

	func _intercept(ship: Dictionary) -> void:
		if not _alive(_player): return
		var target: Dictionary = _player
		if kind in ["urano10","ming_xudong"] and not is_same(ship,_enemy):
			for ally in _player_escorts:
				if _alive(ally) and _distance(ship.cell,ally.cell)<_distance(ship.cell,target.cell):target=ally
		if _distance(ship.cell,_player.cell) > BOARD_RANGE and ship.id != drawn_fire and not transports.is_empty():
			var nearest := 5
			for cargo in _player_escorts:
				if cargo.name not in transports or not _alive(cargo): continue
				var toward := _distance(ship.cell,cargo.cell)
				if toward < nearest:
					nearest = toward
					target = cargo
		var gun_range := _fire_range(ship) if ship.ammo>0 and ship.guns>0 else 0
		var gap := _distance(ship.cell,target.cell)
		if gap > maxi(BOARD_RANGE,gun_range):
			var best: Vector2i = ship.cell
			var heading := -1
			var blocked := _occupied_except(ship)
			for direction: Vector2i in DIRECTIONS.values():
				var candidate := _sail_around(ship.cell,direction,int(ship.movement),blocked)
				if _distance(candidate,target.cell) < _distance(best,target.cell):
					best = candidate
					heading = DIRECTIONS.values().find(direction)
			var origin: Vector2i = ship.cell
			ship.cell = best
			turn_log.straight(ship,origin,heading)
			gap = _distance(ship.cell,target.cell)
		if gap <= BOARD_RANGE:
			_board(ship,target)
			_log += " %s接舷%s。"%[ship.name,target.name]
		elif gap <= gun_range:
			_fire(ship,target)
			_log += " %s炮击%s。"%[ship.name,target.name]

	func progress_text() -> String:
		if kind in PROBES:return "试探 %d / 3　接舷即停"%closing_turn
		if kind in ["ming_xudong","urano_vargas"]:return "%s　耐久 %d　余 %d 回合"%[_enemy.name,_enemy.hull,config.limit-closing_turn]
		if kind=="urano10":
			var message:="奇袭还剩 %d 回合"%(3-closing_turn) if closing_turn<3 else "外围已经应战"
			return "群鸦丸　耐久 %d　%s　时限还剩 %d 回合"%[_enemy.hull,message,maxi(0,int(config.limit)-closing_turn)]
		if kind=="bounty":return "铜锣船耐久 %d　余 %d 回合"%[_enemy.hull,maxi(0,int(config.limit)-closing_turn)]
		if kind in ["wake","witness"]:
			var help:="" if kind=="wake" else ("　奥托牵制 %d 回合"%(3-closing_turn) if closing_turn<3 else "　友舰已离开")
			return "距西口 %d 格　余 %d 回合%s"%[_player.cell.x,maxi(0,int(config.limit)-closing_turn),help]
		if not transports.is_empty(): return "已护送 %d / %d 批　余 %d 回合"%[cleared,transports.size(),maxi(0,int(config.limit)-closing_turn)]
		if kind == "urano9":
			return "牵制 %d / 4 回合　东面尚余 %d 格"%[mini(4,enemy_attention),WIDTH-1-int(_player.cell.x)]
		return "假船离东缘 %d 格　余 %d 回合"%[WIDTH-1-int(_enemy.cell.x),maxi(0,int(config.limit)-closing_turn)]

var _voyage
var _scene_id := ""
var _model: Encounter
var _screen: VBoxContainer
var _intro: CenterContainer
var _status: Label
var _chart: Chart
var _completed := false

func setup(game, scene_id: String) -> void:
	_voyage = game
	_scene_id = scene_id
	if is_inside_tree(): _show_briefing()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _scene_id.is_empty(): _show_briefing()

func _plan() -> Dictionary:
	var plan:Dictionary=(Pursuit.PLANS if Pursuit.PLANS.has(_scene_id) else SCENES)[_scene_id].duplicate(true)
	if _scene_id=="urano10":
		plan.brief+=" 信风号和%s听你指挥。"%_voyage.east.turnabout.second()
	if _scene_id=="ming_rescue" and _voyage.captain_id=="ming" and _voyage.east.choices.length()>8:
		if _voyage.east.choices[8]=="0":
			plan.limit+=2
			plan.brief+=" 恩斯特在图上标出了候潮泊地，时限延长到 %d 回合。"%plan.limit
		else:
			plan.transports[2][4]+=1
			plan.brief+=" 领舟人沿副图上的浅道领航，殿后渔船每回合多走一格。"
		if _voyage.east.malacca_invested:
			plan.transports[1][2]+=15
			plan.brief+=" 西滩船户替林致远补过船板，客船耐久增加十五点。"
		var notes=_voyage.east.field
		if notes.route==0:plan.transports[2][4]+=1
		if notes.route==1:plan.limit+=2
		if notes.delivered>=notes.GOAL:
			plan.transports[0][2]+=15
			plan.brief+=" 两地货单换来船户相助。粮船耐久增加十五点。"
		var clue:int=_voyage.east.meetings.get("visit/warehouse",-1)
		if clue==0:
			plan.transports[1][5]-=1
			plan.transports[2][5]-=1
			plan.brief+=" 福州仓票核验无误，后两批提前一回合启航。"
		elif clue==1:
			plan.transports[0][4]+=1
			plan.brief+=" 福州水门图已送到，先行粮船每回合多走一格。"
	# The bounty is on the old seal, even if the player changed ship.
	if _scene_id!="bounty":
		plan.brief=_voyage.east.aboard(_voyage,plan.brief)
	return plan

func _show_briefing() -> void:
	if not SCENES.has(_scene_id) and not Pursuit.PLANS.has(_scene_id): return
	_completed = false
	_backdrop()
	var box := _center_panel("EastConflictBriefing")
	var scene: Dictionary = _plan()
	var heading:=_label(box,scene.title,23)
	heading.add_theme_color_override("font_color",Paper.ACTIVE)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_label(box,scene.brief,18)
	_label(box,scene.manifest,17)
	_label(box,"目标　"+str(scene.goal),17)
	var actual:Dictionary=_profile(scene).player
	var loadout:=_label(box,"%s　耐久%d　水手%d　火炮%d门　弹药%d"%[
		actual.name,actual.hull,actual.crew,actual.guns,actual.ammo],17)
	loadout.name="FlagshipProfile"
	loadout.add_theme_color_override("font_color",Paper.ACTIVE)
	if not scene.transports.is_empty():
		_label(box,"敌舰靠近时，货船会停航。用掩护舰接敌、开炮或调整阵位，为它们打开航道。",16)
	if Pursuit.PLANS.has(_scene_id):
		_label(box,("奥托能拖住跟梢船三回合。" if _scene_id=="witness" else "")+"此战临时整备，失利可重试。原船配装及货物不变。",16)
		_button(box,"迎战",_start)
	else:
		_label(box,"旗舰临时加固，补足水手、火炮和弹药。战后仍用原船配装。",16)
		_button(box,"出航 · 进入海战",_start)

func _start() -> void:
	_backdrop()
	var scene: Dictionary = _plan()
	_model = Encounter.new(_scene_id,scene,_profile(scene))
	_screen = VBoxContainer.new()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	var banner := PanelContainer.new()
	banner.theme_type_variation = &"ScrollDialoguePanel"
	_screen.add_child(banner)
	_status = _label(banner,"",16)
	_chart = Chart.new()
	_chart.name = "EastConflictChart"
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_screen.add_child(_chart)
	_chart.selected.connect(_command)
	_refresh()

func _profile(scene: Dictionary) -> Dictionary:
	var player: Dictionary = _voyage.campaign_flagship_profile().duplicate(true)
	player.name = _voyage.ship_name if not _voyage.ship_name.is_empty() else "本队旗舰"
	player.cell = scene.player
	player.hull = maxi(108,int(player.hull))
	player.hull_max = maxi(int(player.hull),int(player.hull_max))
	player.crew = maxi(105,int(player.crew))
	player.crew_max = maxi(int(player.crew_max),int(player.crew))
	player.guns = maxi(32,int(player.guns))
	player.ammo = maxi(20,int(player.ammo))
	player.movement = maxi(2,int(player.movement))
	if str(player.gun_kind).is_empty(): player.gun_kind = "culverin"
	var tactics: Dictionary = player.get("tactics",{})
	var provisions := {"leadership":82,"combat":31,"sword":84,"troops":65,"gunner":1}
	for attribute in provisions:
		tactics[attribute] = maxi(int(tactics.get(attribute,0)),int(provisions[attribute]))
	player.tactics = tactics
	var escort: Array = []
	if _scene_id in NAGASAKI:
		escort.append({"id":"east-friend","name":"片羽丸" if _scene_id=="ming5" else "长风号","type":"caravel","cell":[21,15],"hull":87,"crew":70,"movement":3,"guns":12,"ammo":10,"gun_kind":"culverin"})
	elif _scene_id=="ming_xudong":
		if _voyage.east.armada:_voyage.east.Armada.refit(player)
		if "林致远" in _voyage.crew_names:
			player.tactics.leadership=maxi(player.tactics.leadership,91)
			escort.append({"id":"longwind","name":"李美华船队","cell":[17,14],"hull":96,"crew":87,"type":"carrack","guns":16,"ammo":12,"gun_kind":"culverin"})
	elif _scene_id=="urano10":
		escort.append_array(_voyage.east.turnabout.allies())
	if _scene_id=="witness":
		escort.append({"id":"otto-patrol","name":"奥托的巡舰","cell":[20,15],"crew":115,"hull":112,"type":"galleon"})
	for wave in scene.transports:
		escort.append({"id":"transport-%d"%escort.size(),"name":wave[0],"cell":wave[1],
			"hull":wave[2],"crew":wave[3],"movement":wave[4],"cargo":wave[6],"type":"carrack"})
	var enemies: Array = []
	for row in scene.hostiles:
		if _scene_id=="urano10":
			var spec:Dictionary=preload("res://data/native_shipyard.json").data.models[int(row[2])]
			enemies.append({"id":"east-enemy-%d"%enemies.size(),"name":row[0],"cell":row[1],"type":spec.id,
				"hull":int(spec.hull)/2 if enemies.is_empty() else int(spec.hull),"hull_max":int(spec.hull),"crew":int(spec.crew)/2,"crew_max":int(spec.crew),"guns":int(spec.guns)/4,
				"ammo":12,"movement":3 if row[2]==24 else 2,"gun_kind":"culverin","tactics":{"combat":18,"leadership":62,"sword":60,"troops":47}})
			continue
		enemies.append({"id":"east-enemy-%d"%enemies.size(),"name":row[0],"cell":row[1],
			"hull":row[2],"crew":row[3],"guns":row[4],"ammo":12,"movement":2,"type":"galleon" if _scene_id=="ming_xudong" and enemies.size()<3 else "caravel",
			"gun_kind":"culverin","tactics":{"combat":18,"leadership":62,"sword":60,"troops":47}})
	if _scene_id not in PROBES:
		var own: Array = _voyage.campaign_escort_profiles().slice(0, Battle.FLEET_LIMIT - 1)
		var taken := {Vector2i(scene.player[0], scene.player[1]):true}
		for fixed: Dictionary in escort + enemies:
			taken[Vector2i(fixed.cell[0],fixed.cell[1])] = true
		# Preserve the scenario's scripted positions and leave a lane for transports.
		var start := Vector2i(scene.player[0],scene.player[1])
		for vessel: Dictionary in own:
			for offset in [Vector2i(-2,2),Vector2i(-3,3),Vector2i(2,2),Vector2i(3,3),
					Vector2i(-4,2),Vector2i(4,2),Vector2i(-2,4),Vector2i(2,4),Vector2i(-5,3),
					Vector2i(5,3),Vector2i(-3,5),Vector2i(3,5),Vector2i(-6,2),Vector2i(6,2),
					Vector2i(-2,6),Vector2i(2,6),Vector2i(-4,5),Vector2i(4,5)]:
				var cell: Vector2i = start + offset
				if not Rect2i(Vector2i.ZERO,Battle.Tactics.SIZE).has_point(cell) or taken.has(cell): continue
				vessel.cell = [cell.x, cell.y]
				taken[cell] = true
				break
		escort = own + escort
	return {"mode":"fleet","player":player,"player_escorts":escort,"enemy":enemies.pop_front(),
		"enemy_escorts":enemies,"duel_variant":"","duel_seed":int(_scene_id.hash())}

func _command(action: String) -> void:
	if _completed or not is_instance_valid(_chart) or _chart.presenting(): return
	_chart.watch_turn()
	if not _model.act(action):
		_model.turn_log.take()
		return
	if _chart.play_turn(_model.turn_log):
		await _chart.turn_finished
	if _model.snapshot().result.is_empty(): _refresh()
	else: _show_result()

func _refresh() -> void:
	_status.text = "%s　·　%s"%[_model.config.title,_model.progress_text()]
	_chart.show_battle(_model,false,_voyage.captain_id)
	# show_battle rebuilds the controls, including the map, on every turn.
	if is_instance_valid(_chart._map):chart_ready.emit(_chart._map)
	if is_instance_valid(_chart._command_tabs) and not _chart.is_cursor_active():
		var tab:Button=_chart._command_tabs.get_child(0)
		if _chart._command_page!=Chart.CommandPage.ROOT:
			tab=_chart._command_tabs.get_node(Chart.COMMAND_TAB_NAMES[_chart._command_page])
		tab.grab_focus()

func controller_scope()->Control:
	if is_instance_valid(_chart) and _chart.is_inside_tree() and is_instance_valid(_chart._inspection):
		return _chart._inspection
	return self

func back_to_orders()->void:
	if not is_instance_valid(_chart) or not _chart.is_inside_tree():return
	if is_instance_valid(_chart._inspection):
		_chart._close_inspection()
	elif _chart.cancel_cursor():
		return
	elif _chart._command_page!=Chart.CommandPage.ROOT:
		var tab:String=Chart.COMMAND_TAB_NAMES[_chart._command_page]
		_chart._set_command_page(Chart.CommandPage.ROOT)
		_chart._command_tabs.get_node(tab).grab_focus()

func _unhandled_input(event:InputEvent)->void:
	if event is InputEventKey and event.is_action_pressed("ui_cancel"):
		back_to_orders()
		get_viewport().set_input_as_handled()

func _show_result() -> void:
	var state := _model.snapshot()
	_backdrop()
	var box := _center_panel("EastConflictResult")
	var won: bool = state.result == "win"
	_label(box,"两船停手" if won and _scene_id in PROBES else "护航完成" if won and _scene_id in ["ming1","ming_rescue"] else ("遭遇战胜利" if won else "遭遇战未完成"),24)
	_label(box,_voyage.east.aboard(_voyage,state.log),18)
	if won:
		_button(box,"登上群鸦丸" if _scene_id=="urano10" else ("返回甲板" if Pursuit.PLANS.has(_scene_id) else "回港交报"),_finish)
	else:
		_button(box,"重试本场海战",_start)
		_button(box,"查看出航说明",_show_briefing)

func final_enemy_hulls() -> Array:
	return _model.snapshot().enemy_fleet.map(func(ship):return int(ship.hull))

func _finish() -> void:
	if _completed or _model == null or _model.snapshot().result != "win": return
	_completed = true
	finished.emit()

func _backdrop() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if theme == null: theme = Interior.build_theme()
	var back := ColorRect.new()
	back.color = Color("#1e1c18")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)

func _center_panel(panel_name: String) -> VBoxContainer:
	_intro = CenterContainer.new()
	_intro.name = panel_name
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_intro)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Paper.paper())
	panel.custom_minimum_size.x = clampf(get_viewport_rect().size.x-32,280,640 if panel_name=="EastConflictBriefing" else 480)
	_intro.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation",10)
	panel.add_child(rows)
	return rows

func _label(parent: Control, words: String, points: int) -> Label:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",points)
	parent.add_child(label)
	return label

func _button(parent: Control, words: String, action: Callable) -> void:
	var button := Button.new()
	button.text = words
	Paper.choice(button)
	button.custom_minimum_size.y = 36
	parent.add_child(button)
	button.pressed.connect(action)
	var controls := parent.get_children().filter(func(child):return child is Button)
	if controls.size() == 1: button.grab_focus()
