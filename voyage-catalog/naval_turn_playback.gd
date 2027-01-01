extends RefCounted
## Replay only the already resolved orders on the live chart, in engine order.
## The viewport lock lasts exactly as long as the chart that owns it.
const Figures := preload("res://fonts/md_digits.gd")
const Music := preload("res://voyage_music.gd")
const Tiles := preload("res://md_battle_tiles.gd")
const SELECT := 0.28
const PER_HEX := 0.28
const HOLD := 0.23
const LAUNCH := 0.32
const IMPACT := 0.68
const REVEAL := 1.48
var view
var ships: Array
var split: int
var label: Label
var events: Array[Dictionary]
var cursor := -1
var current: Dictionary
var bounds: Array[Vector2i] = []
var elapsed := 0.0
var duration := 0.0
var launched := false
var struck := false
var moving_from: Vector2i
var moving_to: Vector2i
var fraction := 0.0
var summary := ""
var figures: Array[Dictionary] = []


func start(owner, orders: Array[Dictionary]) -> void:
	view = owner
	ships = view._state.player_fleet + view._state.enemy_fleet
	split = view._state.player_fleet.size()
	events = orders
	label = view.find_child("BattleLog",true,false) as Label
	for ship: Dictionary in ships:
		if view._draws_as_ship(ship): bounds.append(ship.cell)
	for entry in events:
		if entry.kind == "move": bounds.append_array(entry.cells)
		else: bounds.append(entry.cell)
		if entry.has("aim"): bounds.append(entry.aim)
	view._accepting_actions = false
	view._cursor_active = false
	view._state.actions = []
	view._fx.clear()
	view.get_viewport().gui_release_focus()
	view.get_viewport().set_meta(&"naval_playback",view.get_instance_id())
	if is_instance_valid(view._cursor_status): view._cursor_status.hide()
	if is_instance_valid(view._command_tabs): view._command_tabs.hide()
	if is_instance_valid(view._command_dock): view._command_dock.hide()
	if view._md_orders != null:
		view._md_orders.prompt.hide()
		view._md_orders.panel.hide()
		if is_instance_valid(view._md_orders.switcher): view._md_orders.switcher.hide()
	_next()


func _name(index: int) -> String:
	var n := index if index < split else index-split
	if view._classic_chart():
		var tag: String = "旗舰" if n==0 else "%d号舰"%n
		return ("我方" if index<split else "敌方") + tag + view.quoted_ship(ships[index],n,9)
	var vessel := str(ships[index].get("name","")).strip_edges()
	if vessel.length()>10: vessel = vessel.left(9)+"…"
	return ("我方" if index<split else "敌方") + "%d号舰" % (n+1) + ("「%s」" % vessel if not vessel.is_empty() else "")


func _text(line: String) -> void:
	summary = line
	if is_instance_valid(label):
		label.text = "第%d回合　%s" % [view._state.turn, line]


func _next() -> void:
	cursor += 1
	current = events[cursor]
	var id := int(current.actor)
	elapsed = 0.0
	launched = false
	struck = false
	figures.clear()
	fraction = 0.0
	duration = 0.72
	moving_from = current.cells[0] if current.kind == "move" else current.cell
	ships[id].cell = moving_from
	moving_to = moving_from
	if int(current.get("face",-1)) >= 0: _face(id, current.face)
	match current.kind:
		"move":
			duration = SELECT + PER_HEX*current.faces.size() + HOLD
			_text(_name(id) + "　移动 %d 格" % current.faces.size())
		"fire", "board":
			ships[current.target].cell = current.aim
			duration = REVEAL
			_text(_name(id) + ("　炮击　" if current.kind=="fire" else "　接舷　") + _name(current.target))
		"turn": _text(_name(id) + "　调整航向")
		"wait": _text(_name(id) + "　保持阵位")
		"cover": _text(_name(id) + "　牵制追船")
		"challenge":
			duration = 1.0
			_text(_name(id) + "　向我方旗舰提出单挑")
		"leave": _text(_name(id) + "　退出战场")
	view._map.queue_redraw()


func _face(id: int, face: int) -> void:
	if id < view._state.get("courses",[]).size():
		view._state.courses[id] = face


func _effect(kind: String, cell: Vector2i) -> void:
	view._fx.append({"kind":kind,"cell":cell,"age":0.0})


func _strike() -> void:
	struck = true
	var actor: Dictionary = ships[current.actor]
	var victim: Dictionary = ships[current.target]
	var hull := maxi(0, int(victim.hull)-int(current.target_hull))
	var crew := maxi(0, int(victim.crew)-int(current.target_crew))
	var cost := maxi(0, int(actor.crew)-int(current.crew))
	victim.hull = current.target_hull
	victim.crew = current.target_crew
	actor.crew = current.crew
	actor.hull = current.hull
	# Cannon numbers are hull loss. Boarding shows sailor losses over
	# both hulls, even when the final hit has removed a sprite.
	figures.append({"cell":current.aim, "value":hull if current.kind == "fire" else crew})
	if current.kind == "board" and cost>0:
		figures.append({"cell":current.cell, "value":cost})
	var losses := PackedStringArray()
	if hull: losses.append("耐久 −%d" % hull)
	if crew: losses.append("水手 −%d" % crew)
	if cost: losses.append("攻方水手 −%d" % cost)
	if victim.hull <= 0: losses.append("沉没")
	elif victim.crew <= 0: losses.append("失去战力")
	if losses.is_empty(): losses.append("未受损")
	_text(_name(current.target) + "　" + "　".join(losses))
	if current.kind == "fire": _effect("sinking" if victim.hull <= 0 else "splash", current.aim)
	elif victim.crew > 0: _effect("sail_hit", current.aim)


func tick(seconds: float) -> bool:
	elapsed += seconds
	for effect: Dictionary in view._fx: effect.age += seconds
	while not view._fx.is_empty() and view._fx[0].age > view.FX_TTL: view._fx.pop_front()
	var id := int(current.actor)
	match current.kind:
		"move":
			var position := clampf((elapsed - SELECT)/PER_HEX,0.0,float(current.faces.size()))
			var n := mini(floori(position),current.faces.size()-1)
			_face(id, current.faces[n])
			moving_from = current.cells[n]
			moving_to = current.cells[n+1]
			fraction = clampf(position - float(n),0.0,1.0)
			ships[id].cell = moving_to if fraction>=1.0 else moving_from
		"fire", "board":
			if elapsed >= LAUNCH and not launched:
				launched = true
				if current.kind == "fire":
					Music.sfx("cannon")
					_effect("muzzle",current.cell)
			if elapsed >= IMPACT and not struck: _strike()
		"leave":
			if elapsed >= 0.54: ships[id].escaped = true
	view._map.queue_redraw()
	if elapsed < duration: return false
	if cursor+1 == events.size(): return true
	_next()
	return false


func point(cell: Vector2i) -> Vector2:
	return view._project_cell(cell,view._view_origin,view._view_scale)


func actor_point() -> Vector2:
	return point(moving_from).lerp(point(moving_to),fraction)


func draw() -> void:
	var at := actor_point()
	var size := float(view._view_scale)
	var map: Control = view._map
	var side := maxf(12.0,roundf(size))
	if not ships[current.actor].get("escaped",false):
		if view.HD.on:view.Effects.bracket(map,at,side,view.Effects.GOLD)
		else:map.draw_texture_rect(Tiles.marker(Tiles.SELECTED),Rect2((at-Vector2.ONE*side*0.5).round(),Vector2.ONE*side),false)
	if current.kind not in ["fire","board"]: return
	var to := point(current.aim)
	if view.HD.on:
		if elapsed<LAUNCH:view._stamp(current.aim,Tiles.BOARD if current.kind=="board" else Tiles.FIRE)
		else:view.Salvo.action(self)
		return
	if not struck:
		if current.kind == "board" or elapsed<LAUNCH:
			view._stamp(current.aim, Tiles.BOARD if current.kind=="board" else Tiles.FIRE)
		elif current.kind == "fire":
			var t := (elapsed-LAUNCH)/(IMPACT-LAUNCH)
			var ball := at.lerp(to,t)
			ball.y -= size*0.16*sin(PI*t)
			var dot := maxf(2.0,roundf(size*0.085))
			map.draw_circle(ball.round(),dot+1,Color("#241624"))
			map.draw_circle(ball.round(),dot,Color("#fff1a6"))

# Draw above the muzzle flash and splash, with integral pixel positions.
func draw_losses() -> void:
	if figures.is_empty(): return
	var map: Control = view._map
	var rise := clampf((elapsed - IMPACT) / 0.26, 0.0, 1.0)
	var hop := roundf(14.0 * (1.0 - (1.0 - rise) * (1.0 - rise)))
	var fade := clampf((REVEAL - elapsed) / 0.11, 0.0, 1.0)
	var size := 16
	var first := Rect2()
	for tag in figures:
		var digits := str(tag.value)
		var width := Figures.LIGHT.get_string_size(digits,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		var center := point(tag.cell)
		var padding := maxf(12.0, view._view_scale * 0.42)
		var y := center.y - padding - hop
		if center.y < padding + 36.0: y = center.y + padding + 30.0 - hop
		var x := clampf(center.x - width * 0.5, 2.0, map.size.x - width - 2.0)
		var box := Rect2(x, y-size, width, size)
		if first.has_area() and first.grow(2.0).intersects(box):
			x = first.end.x + 4.0 if first.end.x + width + 4.0 < map.size.x else first.position.x-width-4.0
		else: first = box
		var at := Vector2(x, clampf(y, float(size)+1.0, map.size.y-3.0)).round()
		if view.HD.on:
			var h=clampf(view._view_scale*.339,11.5,15.9)
			var anchor=Vector2(at.x+width*.5,at.y-8.)
			var tint=Color("fff1af") if tag.cell==current.aim else Color("c1edff")
			if figures.size()>1 and abs(point(current.aim).x-actor_point().x)<view._view_scale*.51:
				anchor.x+=view._view_scale*(.626 if tag.cell==current.aim else -.784)
			anchor.x=clampf(anchor.x,width*.5+1.,map.size.x-width*.5-1.)
			view.Effects.digits(map,anchor,h,digits,Color(tint,fade),Color(.047,.089,.127,fade))
		else:map.draw_string(Figures.LIGHT, at, digits, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 1.0, 1.0, fade))
