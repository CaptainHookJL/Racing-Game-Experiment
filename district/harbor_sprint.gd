extends Node3D
## Point-to-point route through the western freight streets.

const SPAWN_HEIGHT := 0.85
const GATE_HEIGHT := 1.15
const CORNER_HANDLE := 6.63
const INTERMEDIATE_GATES := [28.0, 83.0, 135.0, 178.0, 229.0, 275.0, 316.0, 365.0, 413.0]
const GUIDE_HEIGHT := 0.041

@export_range(8.0, 16.0, 0.25) var gate_width := 13.0

var _course := Curve3D.new()
var _gates: Array[Marker3D] = []
var _guide: MeshInstance3D


func _ready() -> void:
	_course.bake_interval = 0.4
	_build_centerline()
	# The shared session reserves gate zero for the final crossing.
	_add_gate(get_course_length())
	for distance: float in _intermediate_gates():
		_add_gate(distance)
	_build_guide()


func _build_centerline() -> void:
	_course.add_point(Vector3(-180, 0, 116))
	_course.add_point(Vector3(-180, 0, 72), Vector3.ZERO, Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(-168, 0, 60), Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-72, 0, 60), Vector3.ZERO, Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-60, 0, 48), Vector3(0, 0, CORNER_HANDLE))
	_course.add_point(Vector3(-60, 0, -48), Vector3.ZERO, Vector3(0, 0, -CORNER_HANDLE))
	_course.add_point(Vector3(-72, 0, -60), Vector3(CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-168, 0, -60), Vector3.ZERO, Vector3(-CORNER_HANDLE, 0, 0))
	_course.add_point(Vector3(-180, 0, -72), Vector3(0, 0, CORNER_HANDLE))
	_course.add_point(Vector3(-180, 0, -153))


func _intermediate_gates() -> Array:
	return INTERMEDIATE_GATES

func get_start_transform() -> Transform3D:
	return get_course_transform(0.0).translated(Vector3.UP * SPAWN_HEIGHT)


func get_gates() -> Array[Marker3D]:
	return _gates.duplicate()


func get_course_length() -> float:
	return _course.get_baked_length()


func get_course_transform(distance: float) -> Transform3D:
	var length := get_course_length()
	var station := clampf(distance, 0.0, length)
	var point := _course.sample_baked(station, true)
	var before := _course.sample_baked(maxf(0.0, station - 0.4), true)
	var after := _course.sample_baked(minf(length, station + 0.4), true)
	return global_transform * Transform3D(Basis.looking_at(after - before), point)


func get_distance_from_course(position: Vector3) -> float:
	var local_position := to_local(position)
	local_position.y = 0.0
	return local_position.distance_to(_course.get_closest_point(local_position))


func get_course_station(position: Vector3) -> float:
	var local_position := to_local(position)
	local_position.y = 0.0
	return _course.get_closest_offset(local_position)


func set_guidance_visible(active: bool) -> void:
	_guide.visible = active


func _add_gate(distance: float) -> void:
	var gate := Marker3D.new()
	gate.name = "Finish" if _gates.is_empty() else "Checkpoint%02d" % _gates.size()
	add_child(gate)
	gate.global_transform = get_course_transform(distance).translated(Vector3.UP * GATE_HEIGHT)
	_gates.append(gate)


func _build_guide() -> void:
	var triangles := SurfaceTool.new()
	triangles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var station := 4.0
	while station + 2.25 < get_course_length():
		var rear := global_transform.affine_inverse() * get_course_transform(station)
		var front := global_transform.affine_inverse() * get_course_transform(station + 2.25)
		var lift := Vector3.UP * GUIDE_HEIGHT
		var a := rear.origin - rear.basis.x * 0.22 + lift
		var b := front.origin - front.basis.x * 0.22 + lift
		var c := front.origin + front.basis.x * 0.22 + lift
		var d := rear.origin + rear.basis.x * 0.22 + lift
		for vertex in [a, b, c, a, c, d]:
			triangles.add_vertex(vertex)
		station += 5.2

	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.31, 0.93, 0.80)
	triangles.set_material(paint)
	_guide = MeshInstance3D.new()
	_guide.name = "SprintGuidance"
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide.mesh = triangles.commit()
	_guide.hide()
	add_child(_guide)
