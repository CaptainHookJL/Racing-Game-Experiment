extends Node3D
## Authored proving-ground circuit. Painted layers use the shared flat collision surface.

const START_DISTANCE := 10.0
const SPAWN_HEIGHT := 0.85
const GATE_HEIGHT := 1.15
const ROAD_HEIGHT := 0.025
const PAINT_HEIGHT := 0.033
const MESH_STEP := 2.0
const CHECKER_CELL_LENGTH := 0.73
const GATE_DISTANCES := [
	22.0, 92.0, 155.0, 224.0, 282.0, 332.0, 358.0, 394.0,
	454.0, 523.0, 576.0, 613.0, 665.0, 711.0, 744.0, 770.0,
]
const DIRECTION_ARROW_DISTANCES := [7.0, 72.0, 201.0, 305.0, 422.0, 548.0, 638.0, 692.0, 752.0]

@export_range(8.0, 16.0, 0.25) var gate_width := 11.0

@onready var _centerline: Path3D = $Centerline
@onready var _start: Marker3D = $Start
@onready var _checkpoints: Node3D = $Checkpoints

var _gates: Array[Marker3D] = []


func _ready() -> void:
	var start_frame := get_course_transform(START_DISTANCE)
	_start.global_transform = start_frame.translated(Vector3.UP * SPAWN_HEIGHT)
	for index in GATE_DISTANCES.size():
		var gate := Marker3D.new()
		gate.name = "Checkpoint%02d" % index
		_checkpoints.add_child(gate)
		var frame := get_course_transform(GATE_DISTANCES[index])
		gate.global_transform = frame.translated(Vector3.UP * GATE_HEIGHT)
		_gates.append(gate)
	_build_road()


func get_start_transform() -> Transform3D:
	return _start.global_transform


func get_gates() -> Array[Marker3D]:
	return _gates.duplicate()


func get_course_length() -> float:
	return _centerline.curve.get_baked_length()


func get_course_transform(distance: float) -> Transform3D:
	return _centerline.global_transform * _sample_frame(distance)


func get_distance_from_course(position: Vector3) -> float:
	var local_position := _centerline.to_local(position)
	local_position.y = 0.0
	return local_position.distance_to(_centerline.curve.get_closest_point(local_position))


func _sample_frame(distance: float) -> Transform3D:
	var curve := _centerline.curve
	var length := curve.get_baked_length()
	var point := curve.sample_baked(fposmod(distance, length), true)
	var before := curve.sample_baked(fposmod(distance - 0.35, length), true)
	var after := curve.sample_baked(fposmod(distance + 0.35, length), true)
	return Transform3D(Basis.looking_at(after - before), point)


func _build_road() -> void:
	var course_length := get_course_length()
	var half_width := gate_width * 0.5
	var asphalt := _begin_mesh()
	_append_band(asphalt, 0.0, course_length, -half_width, half_width, ROAD_HEIGHT)
	_add_mesh(asphalt, "Asphalt", Color(0.085, 0.11, 0.15))

	var edge_lines := _begin_mesh()
	for edge in [-half_width + 0.28, half_width - 0.28]:
		_append_band(edge_lines, 0.0, course_length, edge - 0.095, edge + 0.095, PAINT_HEIGHT)
	_append_start_line(edge_lines, half_width)
	_add_mesh(edge_lines, "EdgeAndStartPaint", Color(0.84, 0.90, 0.98))

	var guide := _begin_mesh()
	var station := 1.0
	var start_line: float = GATE_DISTANCES[0]
	while station + 3.5 < course_length:
		# Leave an intentional opening for the start/finish checker.
		if station + 3.5 < start_line - CHECKER_CELL_LENGTH or station > start_line + CHECKER_CELL_LENGTH:
			_append_band(guide, station, station + 3.5, -0.11, 0.11, PAINT_HEIGHT)
		station += 8.0
	for distance in DIRECTION_ARROW_DISTANCES:
		_append_arrow(guide, distance)
	_add_mesh(guide, "DirectionPaint", Color(0.95, 0.69, 0.31))

	var gate_paint := _begin_mesh()
	for index in range(1, GATE_DISTANCES.size()):
		var distance: float = GATE_DISTANCES[index]
		_append_band(
			gate_paint, distance - 0.18, distance + 0.18, -half_width,
			-half_width + 1.25, PAINT_HEIGHT + 0.001
		)
		_append_band(
			gate_paint, distance - 0.18, distance + 0.18, half_width - 1.25,
			half_width, PAINT_HEIGHT + 0.001
		)
	_add_mesh(gate_paint, "CheckpointPaint", Color(0.37, 0.87, 0.87))


func _append_start_line(mesh: SurfaceTool, half_width: float) -> void:
	var cell_width := gate_width / 16.0
	var station: float = GATE_DISTANCES[0]
	for row in 2:
		for column in range(row, 16, 2):
			var left := -half_width + column * cell_width
			var from := station + (row - 1) * CHECKER_CELL_LENGTH
			_append_band(
				mesh, from, from + CHECKER_CELL_LENGTH, left, left + cell_width,
				PAINT_HEIGHT + 0.002
			)


func _append_arrow(mesh: SurfaceTool, distance: float) -> void:
	var frame := _sample_frame(distance)
	var shaft_left := frame * Vector3(-0.23, PAINT_HEIGHT + 0.001, 0.95)
	var shaft_right := frame * Vector3(0.23, PAINT_HEIGHT + 0.001, 0.95)
	var head_left := frame * Vector3(-0.65, PAINT_HEIGHT + 0.001, 0.03)
	var head_right := frame * Vector3(0.65, PAINT_HEIGHT + 0.001, 0.03)
	var tip := frame * Vector3(0.0, PAINT_HEIGHT + 0.001, -1.15)
	_add_quad(
		mesh, shaft_left, frame * Vector3(-0.23, PAINT_HEIGHT + 0.001, 0.03),
		frame * Vector3(0.23, PAINT_HEIGHT + 0.001, 0.03), shaft_right
	)
	for vertex in [head_left, tip, head_right]:
		mesh.add_vertex(vertex)


func _append_band(
	mesh: SurfaceTool, start: float, end: float, left: float, right: float, height: float
) -> void:
	var sections := maxi(1, ceili((end - start) / MESH_STEP))
	var current := _sample_frame(start)
	for index in sections:
		var next := _sample_frame(lerpf(start, end, float(index + 1) / sections))
		_add_quad(
			mesh, current * Vector3(left, height, 0.0), next * Vector3(left, height, 0.0),
			next * Vector3(right, height, 0.0), current * Vector3(right, height, 0.0)
		)
		current = next


func _add_quad(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		mesh.add_vertex(vertex)


func _begin_mesh() -> SurfaceTool:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_normal(Vector3.UP)
	return mesh


func _add_mesh(geometry: SurfaceTool, title: String, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	geometry.set_material(material)

	var surface := MeshInstance3D.new()
	surface.name = title
	surface.mesh = geometry.commit()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_centerline.add_child(surface)
