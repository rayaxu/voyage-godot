extends RefCounted
## One command's visible consequences. No RNG, save data, timing or AI here.
## Only an attached battle screen requests a log. It detaches before playback.
const Grid := preload("res://jp_battle_ai.gd")
var ships: Array = []
var friendly_count := 0
var events: Array[Dictionary] = []


func begin(own: Array, enemy: Array) -> void:
	ships = own + enemy
	friendly_count = own.size()
	events.clear()


func _slot(ship: Dictionary) -> int:
	for i in ships.size():
		if is_same(ship, ships[i]): return i
	return -1


func sail(ship: Dictionary, origin: Vector2i, faces: Array) -> void:
	if ships.is_empty() or faces.is_empty(): return
	var cells: Array[Vector2i] = [origin]
	for heading: int in faces:
		cells.append(Grid.step(cells.back(), heading))
	# Never invent a shortcut across a reef, a ship or an obstructed cell.
	if cells.back() != ship.cell: return
	events.append({"kind":"move", "actor":_slot(ship), "cells":cells, "faces":faces.duplicate()})


func straight(ship: Dictionary, origin: Vector2i, heading: int) -> void:
	if ships.is_empty() or origin == ship.cell or heading < 0: return
	var legs := []
	legs.resize(Grid.distance(origin, ship.cell))
	legs.fill(heading)
	sail(ship, origin, legs)


func action(kind: String, ship: Dictionary, target := {}, face := -1) -> void:
	if ships.is_empty(): return
	var entry := {"kind":kind, "actor":_slot(ship), "cell":ship.cell, "face":face,
		"crew":int(ship.crew), "hull":int(ship.hull)}
	if not target.is_empty():
		entry.target = _slot(target)
		entry.aim = target.cell
		entry.target_hull = int(target.hull)
		entry.target_crew = int(target.crew)
	events.append(entry)


func take() -> Array[Dictionary]:
	ships.clear()
	var result := events
	events = []
	return result
