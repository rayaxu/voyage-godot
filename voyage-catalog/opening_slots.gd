extends RefCounted

const MAX_SAVE_BYTES := 262144

# Each write uses the older bank. An interrupted write leaves a complete save.
var directory := "user://"
var _loaded_banks: Dictionary = {}

func confirm_loaded(slot: String, bank: int) -> void:
	_loaded_banks[slot] = bank

func candidates(slot: String) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for index in 2:
		var path := directory.path_join("joao-%s-%d.json" % [slot, index])
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > MAX_SAVE_BYTES:
			continue
		var json := JSON.new()
		if json.parse(file.get_as_text()) != OK:
			continue
		var record: Variant = json.data
		if record is Dictionary and record.get("version") == 1 and record.get("game") is Dictionary and record.get("sea") is Dictionary and record.get("sequence") is float:
			record["bank"] = index
			records.append(record)
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.sequence > b.sequence)
	return records

func write(slot: String, game: Dictionary, sea: Dictionary) -> bool:
	var previous := candidates(slot)
	var bank := 0 if previous.is_empty() else 1 - int(previous[0].bank)
	if _loaded_banks.has(slot):
		bank = 1 - int(_loaded_banks[slot])
	var sequence := 1 if previous.is_empty() else int(previous[0].sequence) + 1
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
