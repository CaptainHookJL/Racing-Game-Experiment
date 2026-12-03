extends "res://district/harbor_sprint.gd"
## Expanded eastern Southbank route: waterfront warehouses, a tram plaza, and a closing boulevard.

const SOUTHBANK_GATES := [42.0, 92.0, 148.0, 205.0, 262.0, 318.0, 372.0, 428.0]


func _build_centerline() -> void:
	_course.add_point(Vector3(180, 0, 166))
	_course.add_point(Vector3(180, 0, 102), Vector3.ZERO, Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(168, 0, 90), Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(122, 0, 90), Vector3.ZERO, Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(110, 0, 78), Vector3(0, 0, CORNER_HANDLE))
	_course.add_point(Vector3(110, 0, -78), Vector3.ZERO, Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(122, 0, -90), Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(168, 0, -90), Vector3.ZERO, Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(180, 0, -102), Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(180, 0, -166))


func _intermediate_gates() -> Array:
	return SOUTHBANK_GATES


func _build_guide() -> void:
	super._build_guide()
	_guide.name = "SouthbankGuidance"
	var paint := _guide.mesh.surface_get_material(0) as StandardMaterial3D
	paint.albedo_color = Color("#6ddcff")
