extends RefCounted
## Revisit greetings for João's home port.
##
## The DOS original repeats a short greeting on every return to the manor, pier
## and tavern — roughly a quarter of its dialogue volume. This project had no
## such layer. The table lives in data/joao_daily.json and is written in the
## project's own voice, not copied from the DOS text.
##
## Wiring is deliberately not done yet: call `line()` from wherever a location
## has nothing else to say, then advance `visits` once per return.

const TABLE = preload("res://data/joao_daily.json")


static func places() -> Array:
	return TABLE.data.get("entries", {}).keys()


## How many greetings `place` cycles through, 0 when unknown.
static func count(place: String) -> int:
	var entries: Dictionary = TABLE.data.get("entries", {})
	if not entries.has(place):
		return 0
	return (entries[place].get("lines", []) as Array).size()


## Greeting for `place` on the n-th return. Empty when the place has no table.
static func line(place: String, visits: int) -> Dictionary:
	var entries: Dictionary = TABLE.data.get("entries", {})
	if not entries.has(place):
		return {}
	var entry: Dictionary = entries[place]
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
