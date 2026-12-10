extends SceneTree

const Portraits := preload("res://character_portraits.gd")
const Story := preload("res://story_zh.gd")
const Player := preload("res://story_player.gd")
const NON_SPEAKERS := ["", "旁白", "选项", "系统", "告示", "酒馆告示"]
const FACILITIES := ["market", "tavern", "shipyard", "pier", "inn", "palace", "guild", "bank", "outfitter", "church"]

var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
	print("PASS  " if condition else "FAIL  ", label)


func _initialize() -> void:
	test_story()
	test_facilities()
	test_fallback()
	check(Portraits.story_art("") == null, "empty art id returns null")
	check(Portraits.story_art("not a slug") == null, "invalid art id returns null")
	print("FAILURES: ", failures)
	quit(1 if failures else 0)


func test_story() -> void:
	var total := 0
	var speakers := {}
	var covered := 0
	var excluded := 0
	for captain: String in Story.captains():
		for row: Dictionary in Story.lines(captain):
			total += 1
			var name: String = row.speaker
			var portrait: Texture2D = Player.record(captain, str(row.id)).portrait
			if name in NON_SPEAKERS:
				excluded += 1
				if portrait != null:
					check(false, "%s %s labels a non-speaker with a portrait: %s" % [captain, row.id, name])
				continue
			speakers[name] = true
			if is_authored_portrait(portrait):
				covered += 1
			else:
				check(false, "%s %s needs an authored 40x48 portrait: %s" % [captain, row.id, name])
	check(total == 4451 and excluded == 18, "%d dialogue rows, %d non-speaker rows" % [total, excluded])
	check(covered == total - excluded, "%d/%d speaking rows have an authored 40x48 portrait (%d speakers)"
		% [covered, total - excluded, speakers.size()])

	for name: String in Portraits.NPC_IDENTITIES:
		var path := "res://art/portraits_npc/%s.png" % Portraits.NPC_IDENTITIES[name]
		var texture := Portraits.for_person(name)
		if not is_authored_portrait(texture) or texture.resource_path != path:
			check(false, "NPC alias %s resolves to %s" % [name, path])
	for name in ["马尔科", "管家马尔科", "法雷尔家管家"]:
		check(Portraits.for_person(name) == Portraits.story_art("ferrero_steward"), "steward alias: " + name)
	check(Portraits.for_person("国王", "joao") == Portraits.for_person("葡萄牙国王"),
		"Joao's king uses the Portuguese king's face")


func test_facilities() -> void:
	var distinct := {}
	for facility in FACILITIES + ["home"]:
		var texture := Portraits.for_facility(facility)
		check(is_authored_portrait(texture) and texture.resource_path.begins_with("res://art/portraits_npc/"),
			"facility host has a dedicated 40x48 portrait: " + facility)
		if texture != null:
			distinct[texture.resource_path] = true
	check(distinct.size() == 11, "the ten facilities and the residence have distinct hosts")
	for facility in ["market", "tavern"]:
		var regional := {}
		for port in ["lisbon", "istanbul", "basra", "massawa"]:
			var host := Portraits.for_facility(facility, port)
			check(is_authored_portrait(host) and host == Portraits.for_person(Portraits.facility_host_name(facility, port), "", port),
				"facility and dialogue agree on the host: %s/%s" % [port, facility])
			if host != null:
				regional[host.resource_path] = true
		check(regional.size() == 4, "distinct regional variants: " + facility)


func test_fallback() -> void:
	var buckets := {}
	for index in Portraits.GENERATED_FACE_COUNT + 1:
		var name := "海边路人%d" % index
		var slot := posmod(name.hash(), Portraits.GENERATED_FACE_COUNT)
		if buckets.has(slot):
			var previous: String = buckets[slot]
			var first := Portraits.for_person(previous)
			var second := Portraits.for_person(name)
			check(first is ImageTexture and second is ImageTexture and Portraits.is_portrait(first)
				and Portraits.is_portrait(second), "unlisted names use the four-layer 40x48 atlas")
			check(first != null and second != null and first.get_image().get_data() != second.get_image().get_data(),
				"names in the same hash bucket receive different faces")
			check(Portraits.for_person(" " + previous + " ") == first and Portraits.for_person(name) == second,
				"repeated names retain their generated faces")
			return
		buckets[slot] = name
	check(false, "the fallback collision case was exercised")


func is_authored_portrait(texture: Texture2D) -> bool:
	return Portraits.is_portrait(texture) and (texture.resource_path.begins_with("res://art/story/")
		or texture.resource_path.begins_with("res://art/portraits_npc/")
		or texture.resource_path.begins_with("res://art/officers/"))
