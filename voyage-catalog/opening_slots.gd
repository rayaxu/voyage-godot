extends RefCounted

const MAX_SAVE_BYTES := 1048576
const East = preload("res://east_voyages.gd")
# JSON numbers are read as doubles. Keep every generation exactly representable.
const MAX_SEQUENCE := 9007199254740991

# Each write uses the older bank. An interrupted write leaves a complete save.
var directory := "user://"
var _loaded_banks: Dictionary = {}

func confirm_loaded(slot: String, bank: int) -> void:
	finish_sea_write()
	_loaded_banks[slot] = bank

func candidates(slot: String, keep_text := false) -> Array[Dictionary]:
	finish_sea_write()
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

# Keep the exact bytes of a displaced story from a different edition.
# A failed copy must leave the rotating bank untouched.
func _keep_edition(destination: String) -> bool:
	var digest := FileAccess.get_sha256(destination)
	if digest.is_empty():
		return false
	var archive := directory.path_join("other-editions")
	if DirAccess.make_dir_recursive_absolute(archive) != OK:
		return false
	var copy := archive.path_join(destination.get_file().get_basename() + "-" + digest + ".json")
	if not FileAccess.file_exists(copy):
		var partial := copy + ".tmp"
		if DirAccess.copy_absolute(destination, partial) != OK or FileAccess.get_sha256(partial) != digest:
			return false
		if DirAccess.rename_absolute(partial, copy) != OK:
			return false
	return FileAccess.get_sha256(copy) == digest

# Preserve exact legacy bytes before the first use or rotation by this release.
const EDITION := "R17"
func protect_before_use(slot: String, index: int) -> bool:
	var original:=directory.path_join("joao-%s-%d.json"%[slot,index])
	if not FileAccess.file_exists(original):return true
	var stream:=FileAccess.open(original,FileAccess.READ)
	if not stream:return false
	var parsed:Variant=null
	if stream.get_length()<=MAX_SAVE_BYTES:parsed=JSON.parse_string(stream.get_as_text())
	stream.close()
	if parsed is Dictionary and parsed.get("edition")==EDITION:return true
	var checksum:=FileAccess.get_sha256(original)
	if checksum=="":return false
	var archive:=directory.path_join("before-"+EDITION).path_join(checksum)
	if DirAccess.make_dir_recursive_absolute(archive)!=OK:return false
	var dst:=archive.path_join(original.get_file())
	if FileAccess.file_exists(dst):return FileAccess.get_sha256(dst)==checksum
	var temp:=dst+".writing"
	if DirAccess.copy_absolute(original,temp)!=OK or FileAccess.get_sha256(temp)!=checksum:return false
	return DirAccess.rename_absolute(temp,dst)==OK and FileAccess.get_sha256(dst)==checksum

func write(slot: String, game: Dictionary, sea: Dictionary) -> bool:
	finish_sea_write()
	var previous := candidates(slot, true)
	if not previous.is_empty():
		var latest: Dictionary = previous[0]
		if _loaded_banks.get(slot, latest.bank) == latest.bank:
			var unchanged := JSON.stringify({"version": 1, "edition": EDITION, "sequence": int(latest.sequence), "game": game, "sea": sea})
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
	var data := JSON.stringify({"version": 1, "edition": EDITION, "sequence": sequence, "game": game, "sea": sea}).to_utf8_buffer()
	if data.size() > MAX_SAVE_BYTES:
		return false
	var destination := directory.path_join("joao-%s-%d.json" % [slot, bank])
	for old in previous:
		if old.bank == bank and East.incompatible_story(old.game.get("captain_id"), old.game.get("east")):
			if not _keep_edition(destination):
				return false
	if not protect_before_use(slot,bank):return false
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

# Only the non-interactive sea timer and sighting reports may use this
# writer. Make one isolated copy before dispatch. The original rotation,
# bank validation, preservation and serialization all run unchanged on it.
# The main store waits on *every* access and at shutdown. An in-flight
# checkpoint is never skipped, even when consecutive sightings are close.
var _writer: Thread
var _pending: RefCounted
var _failed := false
var threaded_sea := true
var scheduled_writes:=0

func finish_sea_write() -> void:
	if _writer == null:return
	var done:Variant = _writer.wait_to_finish()
	_writer=null
	_loaded_banks=_pending.get("_loaded_banks")
	_pending=null
	if not (done is bool and done):_failed=true

func poll_sea_write()->bool:
	if _writer!=null and not _writer.is_alive():finish_sea_write()
	var ok=not _failed
	_failed=false
	return ok

func _in_worker(state:Dictionary,boat:Dictionary)->bool:
	return preload("res://captain_archive.gd").write(self,"auto",state,boat)

func sea_checkpoint(state:Dictionary,boat:Dictionary)->bool:
	finish_sea_write()
	if not threaded_sea or OS.has_feature("web"):
		return _in_worker(state,boat)
	_pending=get_script().new()
	_pending.set("directory",directory)
	_pending.set("_loaded_banks",_loaded_banks.duplicate(true))
	var callback:=Callable(_pending,"_in_worker").bind(state.duplicate(true),boat.duplicate(true))
	_writer=Thread.new()
	if _writer.start(callback,Thread.PRIORITY_LOW)==OK:
		scheduled_writes+=1
		return true
	_writer=null
	_pending=null
	return _in_worker(state,boat)
