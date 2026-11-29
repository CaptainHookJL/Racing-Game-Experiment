extends StaticBody3D
## Authored cross sections for the temporary suspension and cross-slope test lane.

const HALF_WIDTH := 6.0
const PAINT_LIFT := 0.012
# Cross sections are distance from the entrance, center elevation, and rise at the right edge.
const CROSS_SECTIONS: Array[Vector3] = [
	Vector3(0, -0.02, 0),
	Vector3(4, 0.01, 0),
	Vector3(7, 0.12, 0),
	Vector3(9, 0.12, 0),
	Vector3(12, 0.01, 0),
	Vector3(17, 0.01, 0),
	Vector3(20, 0.24, 0),
	Vector3(22, 0.24, 0),
	Vector3(27, 0.01, 0),
	Vector3(35, 0.01, 0),
	Vector3(46, 0.42, 0.31),
	Vector3(54, 0.80, 0.64),
	Vector3(72, 0.80, 0.64),
	Vector3(81, 0.42, 0.31),
	Vector3(97, 0.01, 0),
	Vector3(104, 0.01, 0),
	Vector3(108, -0.02, 0),
]


func _ready() -> void:
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)

	for index in range(CROSS_SECTIONS.size() - 1):
		var start := CROSS_SECTIONS[index]
		var end := CROSS_SECTIONS[index + 1]
		var start_left := _road_point(start, -HALF_WIDTH)
		var start_right := _road_point(start, HALF_WIDTH)
		var end_left := _road_point(end, -HALF_WIDTH)
		var end_right := _road_point(end, HALF_WIDTH)
		_add_quad(road, start_left, end_left, end_right, start_right)
		_add_quad(road, _below(start_left), _below(end_left), end_left, start_left)
		_add_quad(road, start_right, end_right, _below(end_right), _below(start_right))

		for x in [-5.7, 0.0, 5.7]:
			_add_quad(
				paint,
				_road_point(start, x - 0.05) + Vector3.UP * PAINT_LIFT,
				_road_point(end, x - 0.05) + Vector3.UP * PAINT_LIFT,
				_road_point(end, x + 0.05) + Vector3.UP * PAINT_LIFT,
				_road_point(start, x + 0.05) + Vector3.UP * PAINT_LIFT
			)

	var road_mesh := _add_surface(road, Color(0.19, 0.22, 0.28))
	var road_collider := CollisionShape3D.new()
	road_collider.shape = road_mesh.create_trimesh_shape()
	add_child(road_collider)
	_add_surface(paint, Color(0.92, 0.67, 0.27))


func _road_point(section: Vector3, x: float) -> Vector3:
	return Vector3(x, section.y + section.z * x / HALF_WIDTH, -section.x)


func _below(point: Vector3) -> Vector3:
	return Vector3(point.x, -0.05, point.z)


func _add_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		tool.add_vertex(vertex)


func _add_surface(tool: SurfaceTool, color: Color) -> ArrayMesh:
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	tool.set_material(material)
	var mesh := tool.commit()
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	add_child(surface)
	return mesh
