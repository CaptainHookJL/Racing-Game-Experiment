extends RefCounted
## Versioned garage state with recoverable saves and transactional purchases.

signal changed

const Catalog = preload("res://garage/catalog.gd")
const DEFAULT_PATH := "user://afterlight_profile.json"
const VERSION := 1
const STARTER_CASH := 1800
const MAX_CASH := 2147483647
const EVENT_REWARDS := {
	"harbor_sprint_v1": 500,
	"harbor_duel_v1": 750,
}

enum Result {
	OK,
	INVALID_PART,
	ALREADY_OWNED,
	INSUFFICIENT_CASH,
	NOT_OWNED,
	ALREADY_EQUIPPED,
	ALREADY_REWARDED,
	SAVE_FAILED,
	INVALID_EVENT,
}

static var _file_lock := Mutex.new()

var cash: int:
	get:
		return _data["cash"]

var was_recovered: bool:
	get:
		return _recovered

var _path: String
var _data := _default_data()
var _primary_digest := ""
var _loaded := false
var _recovered := false


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


func load_profile() -> Error:
	_file_lock.lock()
	var status := _load_profile_file()
	_file_lock.unlock()
	return status


func is_owned(part_id: String) -> bool:
	return _data["owned"].has(part_id)


func get_equipped_id(slot: String) -> String:
	return _data["equipped"].get(slot, "")


func get_equipped_part(slot: String) -> Dictionary:
	var equipped_id := get_equipped_id(slot)
	return Catalog.get_stock(slot) if equipped_id.is_empty() else Catalog.get_part(equipped_id)


func has_reward(event_id: String) -> bool:
	return _data["rewarded"].has(event_id)


func buy_part(part_id: String) -> Result:
	var part := Catalog.get_part(part_id)
	if part.is_empty():
		return Result.INVALID_PART
	var before := _data
	if before["owned"].has(part_id):
		return Result.ALREADY_OWNED
	var price: int = part["price"]
	var balance: int = before["cash"]
	if balance < price:
		return Result.INSUFFICIENT_CASH
	var candidate := before.duplicate(true)
	candidate["cash"] = balance - price
	candidate["owned"].append(part_id)
	return _commit(before, candidate)


func equip_part(slot: String, part_id: String) -> Result:
	if not Catalog.SLOTS.has(slot):
		return Result.INVALID_PART
	var before := _data
	if not part_id.is_empty():
		var part := Catalog.get_part(part_id)
		if part.is_empty() or part["slot"] != slot:
			return Result.INVALID_PART
		if not before["owned"].has(part_id):
			return Result.NOT_OWNED
	if before["equipped"].get(slot, "") == part_id:
		return Result.ALREADY_EQUIPPED

	var candidate := before.duplicate(true)
	if part_id.is_empty():
		candidate["equipped"].erase(slot)
	else:
		candidate["equipped"][slot] = part_id
	return _commit(before, candidate)


func remove_part(slot: String) -> Result:
	return equip_part(slot, "")


func award_once(event_id: String) -> Result:
	if not EVENT_REWARDS.has(event_id):
		return Result.INVALID_EVENT
	var before := _data
	if before["rewarded"].has(event_id):
		return Result.ALREADY_REWARDED

	var candidate := before.duplicate(true)
	candidate["cash"] = mini(MAX_CASH, int(before["cash"]) + int(EVENT_REWARDS[event_id]))
	candidate["rewarded"].append(event_id)
	return _commit(before, candidate)


static func result_message(result: Result) -> String:
	match result:
		Result.OK:
			return "Saved."
		Result.INVALID_PART:
			return "This part cannot be used in that slot."
		Result.ALREADY_OWNED:
			return "You already own this part."
		Result.INSUFFICIENT_CASH:
			return "You need more cash to buy this part."
		Result.NOT_OWNED:
			return "Buy this part before installing it."
		Result.ALREADY_EQUIPPED:
			return "This part is already installed."
		Result.ALREADY_REWARDED:
			return "You already collected this event reward."
		Result.INVALID_EVENT:
			return "This event has no garage reward."
		_:
			return "The garage could not save your changes."


func _load_profile_file() -> Error:
	_loaded = false
	_recovered = false
	var primary := _read_file(_path)
	var primary_status: Error = primary["status"]
	if primary_status == OK:
		_set_loaded(primary["data"], primary["digest"], false)
		return OK
	if primary_status != ERR_FILE_NOT_FOUND and primary_status != ERR_FILE_CORRUPT:
		return primary_status

	var backup := _read_file(_path + ".bak")
	var backup_status: Error = backup["status"]
	if backup_status == OK:
		_set_loaded(backup["data"], primary["digest"], true)
		return OK
	if primary_status == ERR_FILE_NOT_FOUND and backup_status == ERR_FILE_NOT_FOUND:
		_set_loaded(_default_data(), "", false)
		return OK
	return backup_status if primary_status == ERR_FILE_NOT_FOUND else primary_status


func _set_loaded(data: Dictionary, digest: String, recovered: bool) -> void:
	_data = data
	_primary_digest = digest
	_loaded = true
	_recovered = recovered


func _commit(before: Dictionary, candidate: Dictionary) -> Result:
	_file_lock.lock()
	var saved := _loaded and is_same(before, _data) and _write_candidate(candidate)
	_file_lock.unlock()
	if not saved:
		return Result.SAVE_FAILED
	changed.emit()
	return Result.OK


func _write_candidate(candidate: Dictionary) -> bool:
	if DirAccess.dir_exists_absolute(_path):
		return false
	# Multiple profile objects in one game session must not overwrite a newer save.
	var current_digest := FileAccess.get_sha256(_path) if FileAccess.file_exists(_path) else ""
	if current_digest != _primary_digest:
		return false
	if not _primary_digest.is_empty() and not _write_atomic(_path + ".bak", _encode(_data)):
		return false
	var serialized := _encode(candidate)
	if not _write_atomic(_path, serialized):
		# Some platforms remove the destination before rename. The verified backup
		# holds the previous profile if a failure leaves the primary missing.
		if not _primary_digest.is_empty() and not FileAccess.file_exists(_path):
			_primary_digest = ""
			_recovered = true
		return false
	_set_loaded(candidate, serialized.sha256_text(), false)
	return true


static func _write_atomic(path: String, encoded: String) -> bool:
	var pending := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(encoded)
	file.flush()
	var status := file.get_error()
	file.close()
	if not stored or status != OK or DirAccess.rename_absolute(pending, path) != OK:
		DirAccess.remove_absolute(pending)
		return false
	return true


static func _encode(data: Dictionary) -> String:
	return JSON.stringify(data, "\t") + "\n"


static func _read_file(path: String) -> Dictionary:
	if DirAccess.dir_exists_absolute(path):
		return {"status": ERR_CANT_OPEN, "digest": ""}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"status": FileAccess.get_open_error(), "digest": ""}
	var payload := file.get_buffer(file.get_length())
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(payload)
	var digest := hash.finish().hex_encode()
	var contents := payload.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(contents) != OK or not json.data is Dictionary:
		return {"status": ERR_FILE_CORRUPT, "digest": digest}
	var data: Dictionary = json.data
	var version := _read_integer(data.get("version"))
	if version < 0:
		return {"status": ERR_FILE_CORRUPT, "digest": digest}
	if version != VERSION:
		return {"status": ERR_FILE_UNRECOGNIZED, "digest": digest}
	if not _has_valid_entries(data):
		return {"status": ERR_FILE_CORRUPT, "digest": digest}

	var normalized := _default_data()
	normalized["cash"] = _read_integer(data["cash"])
	normalized["owned"] = data["owned"]
	normalized["equipped"] = data["equipped"]
	normalized["rewarded"] = data["rewarded"]
	return {"status": OK, "digest": digest, "data": normalized}


static func _has_valid_entries(data: Dictionary) -> bool:
	var owned: Variant = data.get("owned")
	var equipped: Variant = data.get("equipped")
	var rewarded: Variant = data.get("rewarded")
	if _read_integer(data.get("cash")) < 0:
		return false
	if not owned is Array or not equipped is Dictionary or not rewarded is Array:
		return false

	var seen := {}
	for part_id: Variant in owned:
		if not part_id is String or Catalog.get_part(part_id).is_empty() or seen.has(part_id):
			return false
		seen[part_id] = true
	for slot: Variant in equipped:
		var part_id: Variant = equipped[slot]
		if not slot is String or not Catalog.SLOTS.has(slot) or not part_id is String:
			return false
		if not seen.has(part_id) or Catalog.get_part(part_id)["slot"] != slot:
			return false

	seen.clear()
	for event_id: Variant in rewarded:
		if not event_id is String or not EVENT_REWARDS.has(event_id) or seen.has(event_id):
			return false
		seen[event_id] = true
	return true


static func _read_integer(value: Variant) -> int:
	if not (value is float or value is int):
		return -1
	if not is_finite(value) or value < 0 or value > MAX_CASH or floorf(value) != value:
		return -1
	return int(value)


static func _default_data() -> Dictionary:
	return {
		"version": VERSION, "cash": STARTER_CASH, "owned": [], "equipped": {}, "rewarded": [],
	}
