extends "res://district/harbor_sprint.gd"
## Closed course around the southwest loading yards.

const GRID_STATION := 8.0
const YARD_GATES := [35.0, 69.0, 117.0, 166.0, 216.0, 267.0, 318.0, 371.0, 419.0]
const FINISH_LINE := Vector3(-145, 0, 180)


func _build_centerline() -> void:
	_course.add_point(FINISH_LINE)
	_course.add_point(Vector3(-72, 0, 180), Vector3.ZERO, Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-60, 0, 168), Vector3(0, 0, CORNER_HANDLE))
	_course.add_point(Vector3(-60, 0, 72), Vector3.ZERO, Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(-72, 0, 60), Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-168, 0, 60), Vector3.ZERO, Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-180, 0, 72), Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(-180, 0, 168), Vector3.ZERO, Vector3(0, 0, CORNER_HANDLE))
	_course.add_point(Vector3(-168, 0, 180), Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(FINISH_LINE)


func _intermediate_gates() -> Array:
	return YARD_GATES


func get_start_transform() -> Transform3D:
	return get_course_transform(GRID_STATION).translated(Vector3.UP * SPAWN_HEIGHT)


func get_course_transform(distance: float) -> Transform3D:
	var length := get_course_length()
	var station := fposmod(distance, length)
	var point := _course.sample_baked(station, true)
	var before := _course.sample_baked(fposmod(station - 0.4, length), true)
	var after := _course.sample_baked(fposmod(station + 0.4, length), true)
	return global_transform * Transform3D(Basis.looking_at(after - before), point)


func get_course_station(position: Vector3) -> float:
	return fposmod(super.get_course_station(position), get_course_length())
