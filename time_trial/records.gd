extends RefCounted
## Best valid elapsed time per course and drivetrain profile.

enum Result { UNCHANGED, SAVED, WRITE_FAILED }

const SECTION := "best_times"

var _path: String


func _init(path: String) -> void:
	_path = path


func best_time(course_id: String) -> float:
	var records := ConfigFile.new()
	if records.load(_path) != OK:
		return 0.0
	return _read_time(records, course_id)


func submit(course_id: String, elapsed_seconds: float) -> Result:
	if elapsed_seconds <= 0.0 or not is_finite(elapsed_seconds):
		return Result.UNCHANGED
	var records := ConfigFile.new()
	var loaded := records.load(_path)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		return Result.WRITE_FAILED
	var previous_best := _read_time(records, course_id)
	if previous_best > 0.0 and previous_best <= elapsed_seconds:
		return Result.UNCHANGED

	records.set_value(SECTION, course_id, elapsed_seconds)
	var pending_path := _path + ".tmp"
	if records.save(pending_path) != OK:
		return Result.WRITE_FAILED
	if DirAccess.rename_absolute(pending_path, _path) != OK:
		DirAccess.remove_absolute(pending_path)
		return Result.WRITE_FAILED
	return Result.SAVED


func _read_time(records: ConfigFile, course_id: String) -> float:
	var saved: Variant = records.get_value(SECTION, course_id, 0.0)
	if (saved is float or saved is int) and is_finite(saved) and saved > 0.0:
		return float(saved)
	return 0.0
