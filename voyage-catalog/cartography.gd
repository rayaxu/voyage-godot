extends RefCounted

# Japanese MD: chart grid at FF0252, 12 bytes per row; 3B2F2 initializes Europe.
const WIDTH := 90
const HEIGHT := 45
const SECTOR_SIZE := 24
const MASTERS := {3: "里贝罗", 12: "奥利韦斯", 13: "韦拉扎诺", 32: "杰拉德·德约德", 33: "墨卡托"}
const WORLD_CELLS := WIDTH * HEIGHT
const HOME_EUROPE := Rect2i(4, 8, 13, 10)
const HOME_EAST_ASIA := Rect2i(31, 13, 13, 10)
const INITIAL_CELLS := 130
var _bits := PackedByteArray()
var client := -1
var trained := false
var pending := 0
var fame := 0
var surveyed := INITIAL_CELLS
var _last_sector := Vector2i(-1, -1)
var _home: Rect2i

func _init(east_asia := false) -> void:
	_home = HOME_EAST_ASIA if east_asia else HOME_EUROPE
	_bits.resize(12 * HEIGHT)
	for y in range(_home.position.y, _home.end.y):
		for x in range(_home.position.x, _home.end.x): _mark(x, y)

func _mark(x: int, y: int) -> bool:
	var index := 12 * y + (x >> 3)
	var mask := 128 >> (x & 7)
	if _bits[index] & mask: return false
	_bits[index] |= mask
	return true

func known(x: int, y: int) -> bool:
	return x >= 0 and x < WIDTH and y >= 0 and y < HEIGHT and bool(_bits[12 * y + (x >> 3)] & (128 >> (x & 7)))

func observe(position: Vector2) -> void:
	if not position.is_finite() or position.y < 0 or position.y >= 1080: return
	var center := Vector2i(posmod(floori(position.x / SECTOR_SIZE), WIDTH), floori(position.y / SECTOR_SIZE))
	if center == _last_sector: return
	_last_sector = center
	for y in range(maxi(0, center.y - 1), mini(HEIGHT, center.y + 2)):
		for dx in range(-1, 2):
			if _mark(posmod(center.x + dx, WIDTH), y):
				pending += 1
				surveyed += 1

# 4C950 checks navigation, knowledge, intuition and calculates tuition here.
static func tuition(aptitudes: Array) -> int:
	if aptitudes.size() != 4 or mini(int(aptitudes[0]), mini(int(aptitudes[1]), int(aptitudes[2]))) < 75: return 0
	@warning_ignore("integer_division")
	var quote := (5000 / (int(aptitudes[3]) / 5 + 1)) * 100 + 20000
	return mini(60000, quote & 0xffff)

func sign(port: int) -> bool:
	if not trained or not MASTERS.has(port) or client == port: return false
	client = port
	pending = 0
	return true

func report_quote(port: int) -> Dictionary:
	if client != port or not MASTERS.has(port) or pending == 0: return {}
	var units := pending
	if surveyed >= 3300:
		units += WORLD_CELLS - surveyed + 4000
	# All five initial masters have low two commission bits 01.
	return {"cells": units, "gold": units * 80, "fame": mini(50000 - fame, units * 5)}


func report(port: int) -> Dictionary:
	var receipt := report_quote(port)
	if receipt.is_empty(): return {}
	if surveyed >= 3300 and surveyed < WORLD_CELLS:
		for y in HEIGHT:
			for x in WIDTH: _mark(x, y)
	pending = 0
	fame += int(receipt.fame)
	return receipt

func save_state() -> Dictionary:
	return {"cells": _bits.hex_encode(), "surveyed": surveyed, "client": client, "trained": trained, "pending": pending, "fame": fame}

func restore(state: Variant) -> bool:
	if not state is Dictionary: return false
	if state.is_empty(): return true
	var bits: Variant = state.get("cells")
	if not bits is String or bits.length() != 12 * HEIGHT * 2: return false
	if bits.begins_with("+") or bits.begins_with("-") or not bits.is_valid_hex_number(false): return false
	var payload: PackedByteArray = bits.hex_decode()
	if payload.size() != 12 * HEIGHT: return false
	var total := 0
	var home_known := true
	var europe_known := true
	for y in HEIGHT:
		if payload[y * 12 + 11] & 63: return false
		for x in WIDTH:
			var set_bit := bool(payload[12 * y + (x >> 3)] & (128 >> (x & 7)))
			if set_bit:
				total += 1
			else:
				var sector := Vector2i(x, y)
				if _home.has_point(sector): home_known = false
				if HOME_EUROPE.has_point(sector): europe_known = false
	# Older East Asian voyages began with the European chart.
	if not home_known and not europe_known: return false
	for key in ["client", "pending", "fame"]:
		var raw: Variant = state.get(key)
		if not (raw is int or raw is float) or not is_finite(raw) or raw != floor(raw): return false
	# Earlier saves only recorded the visible chart.
	var measured: Variant = state.get("surveyed", total)
	if not (measured is int or measured is float) or not is_finite(measured) or measured != floor(measured): return false
	if measured != total and (total != WORLD_CELLS or measured < 3300 or measured > total or state.pending != 0): return false
	if not state.get("trained") is bool or state.pending < 0 or state.pending > measured - INITIAL_CELLS or state.fame < 0 or state.fame > 50000: return false
	if state.client != -1 and (not MASTERS.has(int(state.client)) or not state.trained): return false
	_bits = payload
	surveyed = int(measured)
	client = int(state.client)
	trained = state.trained
	pending = int(state.pending)
	fame = int(state.fame)
	_last_sector = Vector2i(-1, -1)
	return true
