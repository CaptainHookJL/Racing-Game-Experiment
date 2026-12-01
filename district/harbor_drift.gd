extends "res://district/harbor_sprint.gd"
## Three sweeping freight-road bends with recovery straights between them.

const CORNER_RADIUS := 15.0
const DRIFT_CORNER_HANDLE := CORNER_RADIUS * 0.55228475
const DRIFT_GATES := [29.0, 99.0, 148.0, 212.0, 260.0, 326.0]


func _build_centerline() -> void:
	_course.add_point(Vector3(-180, 0, 16))
	_add_bend(Vector3(-180, 0, -60), Vector3.FORWARD, Vector3.RIGHT)
	_add_bend(Vector3(-60, 0, -60), Vector3.RIGHT, Vector3.BACK)
	_add_bend(Vector3(-60, 0, 60), Vector3.BACK, Vector3.RIGHT)
	_course.add_point(Vector3(28, 0, 60))


func _add_bend(junction: Vector3, incoming: Vector3, outgoing: Vector3) -> void:
	_course.add_point(
		junction - incoming * CORNER_RADIUS, Vector3.ZERO, incoming * DRIFT_CORNER_HANDLE
	)
	_course.add_point(junction + outgoing * CORNER_RADIUS, -outgoing * DRIFT_CORNER_HANDLE)


func _intermediate_gates() -> Array:
	return DRIFT_GATES


func _build_guide() -> void:
	super._build_guide()
	_guide.name = "DriftGuidance"
	var paint := _guide.mesh.surface_get_material(0) as StandardMaterial3D
	paint.albedo_color = Color("#f68dc7")
