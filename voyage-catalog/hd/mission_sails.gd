extends RefCounted
## Project the fleets already chosen by the story. Never advance their clocks,
## change a contact or ask the battle engine to roll an encounter to draw a hull.
const Story = preload("res://jp_story_fleet.gd")
const Chase = preload("res://catalina_story.gd")
const Fleet = preload("res://hd/flotilla.gd")
var _leads: Dictionary = {}
var _centre: Vector2
var _span: float
var _obstacles: Array[Rect2] = []
var caption := Rect2()
# Non-interactive squadrons sit one chart cell apart in river bends.
# Change brush size alone; never displace the contact or its waterline.
var escort_scale := .74

func _slot(key: int) -> String:
	if _leads.has(key): return _leads[key]
	var models := Story.River.contact_models(key)
	var hulls := []
	for model in models:
		hulls.append(int(Story.Catalog.encounter_specs(model).hull_max))
	var chosen := str(models[Story.Form.flagship(hulls)])
	_leads[key] = chosen
	return chosen

func _red_sea(g, index: int) -> String:
	var key := 100 + index
	if _leads.has(key): return _leads[key]
	var formation: Dictionary = g.massawa.defense_opponent(index)
	for ship in formation.ships:
		if ship.id == formation.flagship_id:
			_leads[key] = ship.model_id
			return ship.model_id
	return ""

func _single(sea) -> int:
	var g = sea.voyage_model
	if g != null:
		if sea.mission_fleet_id == 1000: return g.campaign.mission_slot()
		if sea.mission_fleet_id == 1001: return g.otto.mission_slot()
	# The Spanish fleet summoned for a signal has no battle profile.
	return -1

func _course(slot: int) -> Vector2:
	return Vector2.UP.rotated(int(Story.COURSES.get(slot,6)) * PI / 4.0)

func _river(geometry: Array, at: Vector2) -> Vector3:
	var idx := geometry.find(Vector2i(at))
	if idx >= 0 and idx + 1 < geometry.size():
		var step := Vector2(geometry[idx+1] - geometry[idx])
		return Vector3(step.x, step.y, 1.)
	if idx > 0:
		var tail := Vector2(geometry[idx] - geometry[idx-1])
		return Vector3(tail.x, tail.y, 0.)
	return Vector3(-1., 0., 0.)

func paint(sea, chart: Rect2, cell: Vector2, target: Vector2) -> bool:
	var water = sea._painting
	var g = sea.voyage_model
	var legs := []
	var points: Array = []
	var river: bool = sea.mission_fleet_id == 60 and g != null
	var red: bool = sea.defense_wave >= 0 and sea.mission_fleet_id < 0 and g != null
	if river:
		points = sea.amazon_positions()
	elif red:
		points = sea.defense_positions(legs)
	elif target.is_finite():
		points = [target]
	var placed := {}
	var layers := []
	var main := false
	_obstacles.clear()
	caption = Rect2()
	for index in points.size():
		var pt: Vector2 = points[index]
		# Co-located units share a display pin. The contact scan chooses
		# the first of equal points, including after a shore fit failed.
		if placed.has(pt): continue
		placed[pt] = true
		var focus := pt == target
		if focus and not sea._is_water(pt): continue
		var pin: Vector2 = sea._project(pt,chart)
		if not chart.has_point(pin): continue
		var hull := "md_ship_10"
		var way := Vector2.LEFT
		var moving := false
		if red:
			hull = _red_sea(g,index)
			way = legs[index]
			moving = true
		elif river:
			hull = _slot(60+index)
			var course := _river(sea._amazon_path,pt)
			way = Vector2(course.x,course.y)
			moving = course.z > 0.
		else:
			var slot := _single(sea)
			if slot >= 0:
				hull = _slot(slot)
				way = _course(slot)
			if sea.mission_fleet_id == 1000 and g != null and g.campaign.stage == Chase.PEROT_FIGHT:
				var to_player: Vector2 = sea._longitude_delta(pt,sea._ship)
				if to_player.length_squared() >= 1.:
					way = to_player
					moving = true
		var center: Vector2 = water.ship_center(pin,cell)
		var size := 1. if focus else escort_scale
		var span := cell.y * 2.06 * Fleet.size_class(hull) * size
		_obstacles.append(Rect2(center-Vector2(span*.54,span*.89), Vector2(span*1.08,span*1.18)))
		if focus:
			main = true
			_centre = center
			_span = span
		layers.append([pin,hull,way.normalized(),moving,center.y,focus,size])
	layers.sort_custom(func(a,b):return not a[5] if a[5]!=b[5] else a[4]<b[4])
	for layer in layers:
		water.ship(layer[1],layer[0],cell,layer[2],false,Color.TRANSPARENT,layer[3],layer[6])
	return main

# Keep the name clear of sails, the player's ship, date and compass. It may
# pass to the lower or to the outboard side of a crowded stack. Pixel UI
# keeps the original position. The hit area belongs to the sea logic.
func label(sea, chart: Rect2, cell: Vector2, own_pin: Vector2):
	var font := ThemeDB.fallback_font
	var text: String = sea.fleet_name()
	if text.is_empty(): return
	var sz := clampi(roundi(minf(chart.size.y/33.,chart.size.x/57.)),14,27)
	var ext := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).ceil()
	var field := chart.grow(-8.)
	if field.size.x < ext.x or field.size.y < ext.y:return
	var avoid := _obstacles.duplicate()
	var own: Vector2 = own_pin + sea._painting.WATERLINE*cell
	avoid.append(Rect2(own-cell*Vector2(1.5,2.44),cell*Vector2(3.,3.3)))
	avoid.append(Rect2(chart.position,Vector2.ONE*clampf(chart.size.y*.16,68.,132.)))
	avoid.append(Rect2(Vector2(chart.end.x-chart.size.x*.24,chart.position.y),Vector2(chart.size.x*.24,chart.size.y*.16)))
	var score := INF
	var gap := maxf(5.,sz*.26)
	var xx := _centre.x - ext.x*.5
	var top := _centre.y - _span*.89 - gap - ext.y
	var bottom := _centre.y + _span*.29 + gap
	var left := _centre.x - _span*.54 - gap - ext.x
	var right := _centre.x + _span*.54 + gap
	var mid := _centre.y - ext.y*.5 - _span*.25
	for xy in [Vector2(xx,top),Vector2(xx,bottom),Vector2(left,mid),Vector2(right,mid),Vector2(xx,top-ext.y-3.),Vector2(xx,bottom+ext.y+3.)]:
		var box := Rect2(Vector2(xy).clamp(field.position,field.end-ext).round(),ext)
		var load_cost := 0.
		for obstacle in avoid:
			load_cost += box.intersection(obstacle).get_area()
		if load_cost < score:
			score = load_cost
			caption = box
			if score == 0.: break
	var pos := caption.position + Vector2(0,font.get_ascent(sz))
	sea.draw_string_outline(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,clampi(sz/4,3,6),sea.INK)
	sea.draw_string(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,sea.PAPER)
