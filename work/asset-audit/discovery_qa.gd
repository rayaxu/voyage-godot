extends SceneTree
## Discovery data + icon consistency.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/asset-audit/discovery_qa.gd

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	var villages: Array = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/adventure_villages.json"))
	var icons: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/discovery_icons.json"))
	_check(villages.size() == 98, "village table lists 98 discoveries")
	_check(int(icons.get("count", 0)) == 98, "icon index lists 98 entries")

	var with_ja := 0
	var missing_file := 0
	for row: Dictionary in villages:
		var id := int(row.get("id", -1))
		_check(id >= 130 and id <= 227, "id %d is inside 130..227" % id)
		if not str(row.get("name_ja", "")).is_empty():
			with_ja += 1
		var path := "res://art/discoveries/%d.png" % id
		if not ResourceLoader.exists(path):
			missing_file += 1
	_check(missing_file == 0, "every id has an icon file (missing %d)" % missing_file)
	_check(with_ja == 78, "78 entries carry a Japanese name (got %d)" % with_ja)

	# ids must be contiguous: 130..227 with no hole
	var seen := {}
	for row: Dictionary in villages:
		seen[int(row["id"])] = true
	var holes := []
	for id in range(130, 228):
		if not seen.has(id):
			holes.append(id)
	_check(holes.is_empty(), "no holes in 130..227 (holes: %s)" % str(holes))

	# icon index and village table must agree on names
	var mismatched := 0
	var by_id := {}
	for row: Dictionary in villages:
		by_id[int(row["id"])] = row
	for item: Dictionary in icons.get("items", []):
		var id := int(item.get("id", -1))
		if not by_id.has(id) or str(by_id[id]["finding"]) != str(item.get("name", "")):
			mismatched += 1
	_check(mismatched == 0, "icon index names match the village table (mismatch %d)" % mismatched)

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
