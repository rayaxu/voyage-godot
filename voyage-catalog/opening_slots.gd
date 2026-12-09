extends RefCounted

const MAX_SAVE_BYTES := 262144
# JSON numbers are read as doubles. Keep every generation exactly representable.
const MAX_SEQUENCE := 9007199254740991

# Each write uses the older bank. An interrupted write leaves a complete save.
var directory := "user://"
var _loaded_banks: Dictionary = {}

func confirm_loaded(slot: String, bank: int) -> void:
	_loaded_banks[slot] = bank

func candidates(slot: String, keep_text := false) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for index in 2:
		var path := directory.path_join("joao-%s-%d.json" % [slot, index])
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > MAX_SAVE_BYTES:
			continue
		var json := JSON.new()
		var contents := file.get_as_text()
		if json.parse(contents) != OK:
			continue
		var record: Variant = json.data
		if not record is Dictionary or record.get("version") != 1 or not record.get("game") is Dictionary or not record.get("sea") is Dictionary:
			continue
		var sequence: Variant = record.get("sequence")
		if not sequence is float or not is_finite(sequence) or sequence < 1 or sequence > MAX_SEQUENCE or sequence != floor(sequence):
			continue
		record["bank"] = index
		if keep_text:
			record["contents"] = contents
		records.append(record)
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.sequence > b.sequence)
	if records.size() == 2 and records[0].sequence == MAX_SEQUENCE and records[1].sequence == 1:
		records.reverse()
	return records

func write(slot: String, game: Dictionary, sea: Dictionary) -> bool:
	var previous := candidates(slot, true)
	if not previous.is_empty():
		var latest: Dictionary = previous[0]
		if _loaded_banks.get(slot, latest.bank) == latest.bank:
			var unchanged := JSON.stringify({"version": 1, "sequence": int(latest.sequence), "game": game, "sea": sea})
			if unchanged == latest.contents:
				return true
	var bank := 0 if previous.is_empty() else 1 - int(previous[0].bank)
	if _loaded_banks.has(slot):
		bank = 1 - int(_loaded_banks[slot])
	var sequence := 1
	for record in previous:
		if record.bank != bank:
			sequence = 1 if record.sequence == MAX_SEQUENCE else int(record.sequence) + 1
			break
	var data := JSON.stringify({"version": 1, "sequence": sequence, "game": game, "sea": sea}).to_utf8_buffer()
	if data.size() > MAX_SAVE_BYTES:
		return false
	var destination := directory.path_join("joao-%s-%d.json" % [slot, bank])
	var pending := destination + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(data)
	file.flush()
	var complete := file.get_error() == OK and file.get_position() == data.size()
	file.close()
	if not complete or DirAccess.rename_absolute(pending, destination) != OK:
		DirAccess.remove_absolute(pending)
		return false
	_loaded_banks.erase(slot)
	return true
