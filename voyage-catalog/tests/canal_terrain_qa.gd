extends SceneTree

# godot --headless --path . --script res://tests/canal_terrain_qa.gd

const Terrain := preload("res://lisbon_terrain.gd")
const Projects := preload("res://canal_projects.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func route(terrain: RefCounted, start: Vector2i, goal: Vector2i, bounds: Rect2i) -> Array[Vector2i]:
	var grid := AStarGrid2D.new()
	grid.region = bounds
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			grid.set_point_solid(cell, not terrain.is_water(cell))
	return grid.get_id_path(start, goal)

func _initialize() -> void:
	var terrain := Terrain.new()
	var closed := Terrain.new()
	var projects := Projects.new()
	check(projects.restore({},0), "legacy initial state")
	check(projects.restore({"suez":120.0,"panama":90.0},0), "load saved deadlines from JSON")
	check(not projects.restore({"suez":121.0},0), "reject impossible deadline")
	check(projects.active_mask(89)==0 and projects.active_mask(90)==2 and projects.active_mask(120)==3, "completion day")
	var endpoints := {
		"suez":[Vector2i(356,416),Vector2i(428,528)],
		"panama":[Vector2i(1824,596),Vector2i(1828,602)],
	}
	for mask in [0,1,2,3,0]:
		terrain.sync_canals(mask)
		for id: String in endpoints:
			var project: Dictionary = Projects.PROJECTS[id]
			var test: Array = endpoints[id]
			var open: bool = (mask & int(project.flag)) != 0
			check(terrain.is_water(test[0]) and terrain.is_water(test[1]), "%s berth mask=%d" % [id,mask])
			check(terrain.canal_lines().size() == int((mask & 1) != 0) + int((mask & 2) != 0), "map lines")
			for direction in 2:
				var path := route(terrain,test[direction],test[1-direction],project.bounds)
				check(open == not path.is_empty(), "%s connectivity mask=%d direction=%d" % [id,mask,direction])
				for i in range(1,path.size()):
					var from := Vector2(path[i-1])
					var to := Vector2(path[i])
					check(terrain.water_step(from,to)==to, "%s swept water route" % id)
		check(not closed.is_water(Vector2i(378,420)) and not closed.is_water(Vector2i(1824,599)), "base chart isolation")
	print("CANAL TERRAIN QA failures=", failures)
	quit(failures)

