extends "res://district/harbor_sprint.gd"
## Northern shore, south through the cold-store junction, then east to the freight yards.

func _build_centerline() -> void:
	_course.add_point(Vector3(-180, 0, -152))
	_course.add_point(Vector3(-180, 0, -168), Vector3.ZERO, Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(-168, 0, -180), Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-72, 0, -180), Vector3.ZERO, Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-60, 0, -168), Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(-60, 0, -72), Vector3.ZERO, Vector3(0, 0, CORNER_HANDLE))
	_course.add_point(Vector3(-48, 0, -60), Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(32, 0, -60))


func _intermediate_gates() -> Array:
	return [19.0, 61.0, 119.0, 159.0, 217.0, 251.0, 302.0]
