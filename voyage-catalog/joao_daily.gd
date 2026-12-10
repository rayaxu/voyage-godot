extends RefCounted
## Greetings authored for each captain. The visit owns selection and persistence.

const TABLE = preload("res://data/joao_daily.json")


static func places() -> Array:
	var keys := []
	for key: String in TABLE.data.get("entries", {}).keys():
		if "/" not in key:
			keys.append(key)
	return keys


## How many greetings `place` cycles through, 0 when unknown.
static func count(captain: String, place: String) -> int:
	var entries: Dictionary = TABLE.data.get("entries", {})
	var scoped := captain + "/" + place
	if not captain.is_empty() and entries.has(scoped):
		return (entries[scoped].get("lines", []) as Array).size()
	if not entries.has(place):
		return 0
	return (entries[place].get("lines", []) as Array).size()


## Greeting for `place` on the n-th return. Empty when the place has no table.
## Captain-specific entries live under "<captain>/<place>" and win over the
## shared ones, so a line written for João never shows up in Otto's port.
static func line(captain: String, place: String, visits: int) -> Dictionary:
	var entries: Dictionary = TABLE.data.get("entries", {})
	var key := place
	var scoped := captain + "/" + place
	if not captain.is_empty() and entries.has(scoped):
		key = scoped
	elif captain != "joao":
		# the shared table is written in João's household voice; other captains
		# must bring their own lines instead of borrowing his butler
		return {}
	if not entries.has(key):
		return {}
	var entry: Dictionary = entries[key]
	var lines: Array = entry.get("lines", [])
	if lines.is_empty():
		return {}
	var index := posmod(visits, lines.size())
	return {
		"speaker": str(entry.get("speaker", "")),
		"plate": str(entry.get("plate", "")),
		"text": str(lines[index]),
		"index": index,
		"count": lines.size(),
	}


## The actor and the line travel together, with no speaker prefix in the text.
@warning_ignore("integer_division")
static func visit_greeting(captain: String, place: String, visit_id: int, visits: int,
		entry_day: int, entry_tick: int) -> Dictionary:
	var row := line(captain, place, maxi(0, visits - 1) + entry_day * 2 + entry_tick / 8)
	if row.is_empty():
		return {}
	row["visit_id"] = visit_id
	row.text = str(row.text).trim_prefix(str(row.speaker) + "　")
	return row
