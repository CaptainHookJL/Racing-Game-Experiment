extends RefCounted
## Versioned garage state with recoverable saves and transactional purchases.

signal changed

const Catalog = preload("res://garage/catalog.gd")
const VehicleCatalog = preload("res://garage/vehicle_catalog.gd")
const DEFAULT_PATH := "user://afterlight_profile.json"
const VERSION := 2
const LEGACY_VERSION := 1
const STARTER_CASH := 1800
const MAX_CASH := 2147483647
const Events = preload("res://career/harbor_events.gd")
const EVENT_REWARDS := Events.REWARDS
const HISTORY_LIMIT := 24
const MAX_RESULT_MS := 3600000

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
	INVALID_VEHICLE,
	VEHICLE_ALREADY_OWNED,
	VEHICLE_LOCKED,
	VEHICLE_NOT_OWNED,
	VEHICLE_ALREADY_SELECTED,
	INVALID_RESULT,
	EVENT_LOCKED,
}

static var _file_lock := Mutex.new()

var cash: int:
	get:
		return _data["cash"]

var active_vehicle_id: String:
	get:
		return _data["active_vehicle"]

var was_recovered: bool:
	get:
		return _recovered

var _path: String
var _data := _default_data()
var _primary_digest := ""
var _snapshot_encoding := ""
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
	return _data["vehicles"][active_vehicle_id]["owned"].has(part_id)


func get_equipped_id(slot: String) -> String:
	return _data["vehicles"][active_vehicle_id]["equipped"].get(slot, "")


func get_equipped_part(slot: String) -> Dictionary:
	return get_vehicle_equipped_part(active_vehicle_id, slot)


func get_vehicle_equipped_part(vehicle_id: String, slot: String) -> Dictionary:
	if not VehicleCatalog.IDS.has(vehicle_id):
		return {}
	var equipped_id: String = ""
	if owns_vehicle(vehicle_id):
		equipped_id = _data["vehicles"][vehicle_id]["equipped"].get(slot, "")
	return Catalog.get_stock(slot) if equipped_id.is_empty() else Catalog.get_part(equipped_id)


func has_reward(event_id: String) -> bool:
	return _data["rewarded"].has(event_id)


func is_event_unlocked(event_id: String) -> bool:
	return Events.is_unlocked(event_id, _data["rewarded"])


func event_history() -> Array:
	return _data["event_history"].duplicate(true)


func best_drift_score(vehicle_id: String) -> int:
	return int(_data["drift_bests"].get(vehicle_id, 0))


func record_event(event_id: String, outcome: Events.Outcome, seconds: float, points: int = 0) -> Result:
	if not Events.valid_outcome(event_id, outcome, points):
		return Result.INVALID_RESULT
	if not is_finite(seconds) or seconds < 0.001 or seconds > MAX_RESULT_MS / 1000.0:
		return Result.INVALID_RESULT
	var before := _data
	if not Events.is_unlocked(event_id, before["rewarded"]):
		return Result.EVENT_LOCKED
	var candidate := before.duplicate(true)
	var history: Array = candidate["event_history"]
	if history.size() == HISTORY_LIMIT:
		history.pop_front()
	var vehicle: String = before["active_vehicle"]
	var entry := {
		"event": event_id, "outcome": outcome, "time_ms": roundi(seconds * 1000.0),
		"vehicle": vehicle,
	}
	if event_id == Events.DRIFT:
		entry["points"] = points
		candidate["drift_bests"][vehicle] = maxi(best_drift_score(vehicle), points)
	history.append(entry)
	if Events.earns_reward(outcome) and not candidate["rewarded"].has(event_id):
		_credit_reward(candidate, event_id)
	return _commit(before, candidate)


func owns_vehicle(vehicle_id: String) -> bool:
	return _data["vehicles"].has(vehicle_id)


func is_vehicle_unlocked(vehicle_id: String) -> bool:
	var vehicle := VehicleCatalog.get_vehicle(vehicle_id)
	return not vehicle.is_empty() and _meets_unlock(vehicle, _data["rewarded"])


func buy_vehicle(vehicle_id: String) -> Result:
	var vehicle := VehicleCatalog.get_vehicle(vehicle_id)
	if vehicle.is_empty():
		return Result.INVALID_VEHICLE
	var before := _data
	if before["vehicles"].has(vehicle_id):
		return Result.VEHICLE_ALREADY_OWNED
	if not _meets_unlock(vehicle, before["rewarded"]):
		return Result.VEHICLE_LOCKED
	var price: int = vehicle["price"]
	var balance: int = before["cash"]
	if balance < price:
		return Result.INSUFFICIENT_CASH

	var candidate := before.duplicate(true)
	candidate["cash"] = balance - price
	candidate["vehicles"][vehicle_id] = _empty_inventory()
	return _commit(before, candidate)


func select_vehicle(vehicle_id: String) -> Result:
	if not VehicleCatalog.IDS.has(vehicle_id):
		return Result.INVALID_VEHICLE
	var before := _data
	if not before["vehicles"].has(vehicle_id):
		return Result.VEHICLE_NOT_OWNED
	if before["active_vehicle"] == vehicle_id:
		return Result.VEHICLE_ALREADY_SELECTED

	var candidate := before.duplicate(true)
	candidate["active_vehicle"] = vehicle_id
	return _commit(before, candidate)


func buy_part(part_id: String) -> Result:
	var part := Catalog.get_part(part_id)
	if part.is_empty():
		return Result.INVALID_PART
	var before := _data
	var vehicle_id: String = before["active_vehicle"]
	if before["vehicles"][vehicle_id]["owned"].has(part_id):
		return Result.ALREADY_OWNED
	var price: int = part["price"]
	var balance: int = before["cash"]
	if balance < price:
		return Result.INSUFFICIENT_CASH
	var candidate := before.duplicate(true)
	candidate["cash"] = balance - price
	candidate["vehicles"][vehicle_id]["owned"].append(part_id)
	return _commit(before, candidate)


func equip_part(slot: String, part_id: String) -> Result:
	if not Catalog.SLOTS.has(slot):
		return Result.INVALID_PART
	var before := _data
	var vehicle_id: String = before["active_vehicle"]
	var inventory: Dictionary = before["vehicles"][vehicle_id]
	if not part_id.is_empty():
		var part := Catalog.get_part(part_id)
		if part.is_empty() or part["slot"] != slot:
			return Result.INVALID_PART
		if not inventory["owned"].has(part_id):
			return Result.NOT_OWNED
	if inventory["equipped"].get(slot, "") == part_id:
		return Result.ALREADY_EQUIPPED

	var candidate := before.duplicate(true)
	var equipment: Dictionary = candidate["vehicles"][vehicle_id]["equipped"]
	if part_id.is_empty():
		equipment.erase(slot)
	else:
		equipment[slot] = part_id
	return _commit(before, candidate)


func remove_part(slot: String) -> Result:
	return equip_part(slot, "")


func award_once(event_id: String) -> Result:
	if event_id == Events.DRIFT:
		return Result.INVALID_RESULT
	if not EVENT_REWARDS.has(event_id):
		return Result.INVALID_EVENT
	var before := _data
	if not Events.is_unlocked(event_id, before["rewarded"]):
		return Result.EVENT_LOCKED
	if before["rewarded"].has(event_id):
		return Result.ALREADY_REWARDED

	var candidate := before.duplicate(true)
	_credit_reward(candidate, event_id)
	return _commit(before, candidate)


static func _credit_reward(candidate: Dictionary, event_id: String) -> void:
	candidate["cash"] = mini(MAX_CASH, int(candidate["cash"]) + int(EVENT_REWARDS[event_id]))
	candidate["rewarded"].append(event_id)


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
		Result.INVALID_VEHICLE:
			return "This vehicle is unavailable."
		Result.VEHICLE_ALREADY_OWNED:
			return "You already own this vehicle."
		Result.VEHICLE_LOCKED:
			return "Complete the unlock requirement first."
		Result.VEHICLE_NOT_OWNED:
			return "Buy this vehicle before selecting it."
		Result.VEHICLE_ALREADY_SELECTED:
			return "This vehicle is already selected."
		_:
			return "The garage could not save your changes."


func _load_profile_file() -> Error:
	_loaded = false
	_recovered = false
	var primary := _read_file(_path)
	var primary_status: Error = primary["status"]
	if primary_status == OK:
		_set_loaded(primary["data"], primary["digest"], primary["encoding"], false)
		return OK
	if primary_status != ERR_FILE_NOT_FOUND and primary_status != ERR_FILE_CORRUPT:
		return primary_status

	var backup := _read_file(_path + ".bak")
	var backup_status: Error = backup["status"]
	if backup_status == OK:
		_set_loaded(backup["data"], primary["digest"], backup["encoding"], true)
		return OK
	if primary_status == ERR_FILE_NOT_FOUND and backup_status == ERR_FILE_NOT_FOUND:
		_set_loaded(_default_data(), "", "", false)
		return OK
	return backup_status if primary_status == ERR_FILE_NOT_FOUND else primary_status


func _set_loaded(data: Dictionary, digest: String, encoding: String, recovered: bool) -> void:
	_data = data
	_primary_digest = digest
	_snapshot_encoding = encoding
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
	if not _primary_digest.is_empty() and not _write_atomic(_path + ".bak", _snapshot_encoding):
		return false
	var serialized := _encode(candidate)
	if not _write_atomic(_path, serialized):
		# Some platforms remove the destination before rename. The verified backup
		# holds the previous profile if a failure leaves the primary missing.
		if not _primary_digest.is_empty() and not FileAccess.file_exists(_path):
			_primary_digest = ""
			_recovered = true
		return false
	_set_loaded(candidate, serialized.sha256_text(), serialized, false)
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
	if version != VERSION and version != LEGACY_VERSION:
		return {"status": ERR_FILE_UNRECOGNIZED, "digest": digest}

	var normalized := _normalize(data, version)
	if normalized.is_empty():
		return {"status": ERR_FILE_CORRUPT, "digest": digest}
	return {"status": OK, "digest": digest, "data": normalized, "encoding": contents}


static func _normalize(data: Dictionary, version: int) -> Dictionary:
	var balance := _read_integer(data.get("cash"))
	var rewarded: Variant = data.get("rewarded")
	if balance < 0 or not _has_valid_rewards(rewarded):
		return {}
	var normalized := _default_data()
	normalized["cash"] = balance
	normalized["rewarded"] = rewarded
	var history: Variant = data.get("event_history", [])
	if not _has_valid_history(history, rewarded):
		return {}
	normalized["event_history"] = history
	var drift_bests: Variant = data.get("drift_bests", {})
	if not _has_valid_drift_bests(drift_bests, rewarded):
		return {}
	normalized["drift_bests"] = drift_bests
	if version == LEGACY_VERSION:
		if not _has_valid_inventory(data):
			return {}
		normalized["vehicles"][VehicleCatalog.STARTER_ID] = {
			"owned": data["owned"], "equipped": data["equipped"],
		}
		return normalized

	var active: Variant = data.get("active_vehicle")
	var vehicles: Variant = data.get("vehicles")
	if not active is String or not vehicles is Dictionary:
		return {}
	if not vehicles.has(VehicleCatalog.STARTER_ID) or not vehicles.has(active):
		return {}
	for vehicle_id: Variant in vehicles:
		if not vehicle_id is String:
			return {}
		var vehicle := VehicleCatalog.get_vehicle(vehicle_id)
		if vehicle.is_empty() or not _meets_unlock(vehicle, rewarded):
			return {}
		var inventory: Variant = vehicles[vehicle_id]
		if not inventory is Dictionary or not _has_valid_inventory(inventory):
			return {}
	normalized["active_vehicle"] = active
	normalized["vehicles"] = vehicles
	return normalized


static func _has_valid_inventory(inventory: Dictionary) -> bool:
	var owned: Variant = inventory.get("owned")
	var equipped: Variant = inventory.get("equipped")
	if not owned is Array or not equipped is Dictionary:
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
	return true


static func _has_valid_history(history: Variant, rewarded: Array) -> bool:
	if not history is Array or history.size() > HISTORY_LIMIT:
		return false
	for entry: Variant in history:
		if not entry is Dictionary:
			return false
		var event_id: Variant = entry.get("event")
		var vehicle_id: Variant = entry.get("vehicle")
		var outcome := _read_integer(entry.get("outcome"))
		var millis := _read_integer(entry.get("time_ms"))
		var points := _read_integer(entry.get("points", 0))
		if not event_id is String or not Events.valid_outcome(event_id, outcome, points):
			return false
		if not vehicle_id is String or not VehicleCatalog.IDS.has(vehicle_id):
			return false
		if millis <= 0 or millis > MAX_RESULT_MS or not Events.is_unlocked(event_id, rewarded):
			return false
		if Events.earns_reward(outcome) and not rewarded.has(event_id):
			return false
	return true


static func _has_valid_drift_bests(values: Variant, rewarded: Array) -> bool:
	if not values is Dictionary:
		return false
	if not values.is_empty() and not Events.is_unlocked(Events.DRIFT, rewarded):
		return false
	for vehicle: Variant in values:
		var points := _read_integer(values[vehicle])
		if not vehicle is String or not VehicleCatalog.IDS.has(vehicle) or points < 0 or points > Events.MAX_DRIFT_SCORE:
			return false
	return true


static func _has_valid_rewards(rewarded: Variant) -> bool:
	if not rewarded is Array:
		return false
	var seen := {}
	for event_id: Variant in rewarded:
		if not event_id is String or not Events.is_unlocked(event_id, rewarded) or seen.has(event_id):
			return false
		seen[event_id] = true
	return true


static func _meets_unlock(vehicle: Dictionary, rewards: Array) -> bool:
	var event: Variant = vehicle.get("unlock_event")
	return event == null or event == "" or rewards.has(event)


static func _read_integer(value: Variant) -> int:
	if not (value is float or value is int):
		return -1
	if not is_finite(value) or value < 0 or value > MAX_CASH or floorf(value) != value:
		return -1
	return int(value)


static func _default_data() -> Dictionary:
	return {
		"version": VERSION,
		"cash": STARTER_CASH,
		"rewarded": [],
		"event_history": [],
		"drift_bests": {},
		"active_vehicle": VehicleCatalog.STARTER_ID,
		"vehicles": {VehicleCatalog.STARTER_ID: _empty_inventory()},
	}


static func _empty_inventory() -> Dictionary:
	return {"owned": [], "equipped": {}}
