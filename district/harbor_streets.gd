extends StaticBody3D
## Shared road collision and authored street grid for the Harbor development district.

const STREET_CENTERS: Array[float] = [-180.0, -60.0, 60.0, 180.0]
const HALF_STREET_WIDTH := 8.0
const SIDEWALK_WIDTH := 3.0
const CURB_HEIGHT := 0.125
const CORNER_RADIUS := 3.5
const FLOOR_LIMIT := 202.0
const BARRIER_LIMIT := 200.0
const PAINT_HEIGHT := 0.014
const LAMP_HEIGHT := 6.2
const LAMP_REACH := 2.4
const LAMP_PLACEMENTS := [
	[Vector2(-170.4, 149.0), Vector2.LEFT],
	[Vector2(-170.4, 87.0), Vector2.LEFT],
	[Vector2(-189.6, 8.0), Vector2.RIGHT],
	[Vector2(-170.4, -95.0), Vector2.LEFT],
	[Vector2(-116.0, -50.4), Vector2.UP],
	[Vector2(-69.6, -12.0), Vector2.RIGHT],
	[Vector2(49.6, 114.0), Vector2.RIGHT],
	[Vector2(119.0, 69.6), Vector2.UP],
]


func _ready() -> void:
	var floor_size := FLOOR_LIMIT * 2.0
	_add_box_collision(Vector3(0, -0.5, 0), Vector3(floor_size, 1.0, floor_size))
	var asphalt := _surface_tool()
	_horizontal_quad(asphalt, Rect2(-FLOOR_LIMIT, -FLOOR_LIMIT, floor_size, floor_size), 0.0)
	_commit(asphalt, "Asphalt", Color("#222831"))
	_build_blocks()
	_build_street_paint()
	_build_perimeter()
	_build_streetlights()


func _build_blocks() -> void:
	var strips: Array[Vector2] = []
	var begin := -FLOOR_LIMIT
	for street in STREET_CENTERS:
		strips.append(Vector2(begin, street - HALF_STREET_WIDTH))
		begin = street + HALF_STREET_WIDTH
	strips.append(Vector2(begin, FLOOR_LIMIT))

	var sidewalks := _surface_tool()
	var curbs := _surface_tool()
	var yards := _surface_tool()
	for x in strips:
		for z in strips:
			var block := Rect2(x.x, z.x, x.y - x.x, z.y - z.x)
			_add_block(block, sidewalks, curbs, yards)
	_commit(sidewalks, "Sidewalks", Color("#777d84"))
	_commit(curbs, "CurbFaces", Color("#969aa0"))
	_commit(yards, "PavedLots", Color("#333941"))


func _add_block(
	block: Rect2, sidewalks: SurfaceTool, curbs: SurfaceTool, yards: SurfaceTool
) -> void:
	var edge := _rounded_loop(block, CORNER_RADIUS)
	var inside := _rounded_loop(block.grow(-SIDEWALK_WIDTH), CORNER_RADIUS - SIDEWALK_WIDTH)
	var hull := PackedVector3Array()
	var center := _point(block.get_center(), CURB_HEIGHT)
	for index in edge.size():
		var following := (index + 1) % edge.size()
		var a := _point(edge[index], CURB_HEIGHT)
		var b := _point(edge[following], CURB_HEIGHT)
		var c := _point(inside[following], CURB_HEIGHT)
		var d := _point(inside[index], CURB_HEIGHT)
		var base_a := _point(edge[index], 0.0)
		var base_b := _point(edge[following], 0.0)
		_quad(sidewalks, a, b, c, d)
		_quad(curbs, a, base_a, base_b, b)
		_triangle(yards, center, d, c)
		hull.append(a)
		hull.append(base_a)

	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)


func _rounded_loop(bounds: Rect2, radius: float) -> PackedVector2Array:
	var corners: Array[Vector2] = [
		bounds.end - Vector2.ONE * radius,
		Vector2(bounds.position.x + radius, bounds.end.y - radius),
		bounds.position + Vector2.ONE * radius,
		Vector2(bounds.end.x - radius, bounds.position.y + radius),
	]
	var loop := PackedVector2Array()
	for corner in corners.size():
		for step in 5:
			var angle := (corner + step / 4.0) * PI * 0.5
			loop.append(corners[corner] + Vector2.from_angle(angle) * radius)
	return loop


func _build_street_paint() -> void:
	var white := _surface_tool()
	var yellow := _surface_tool()
	for along_z: bool in [true, false]:
		for street in STREET_CENTERS:
			var segment_start := -BARRIER_LIMIT + 2.0
			for crossing in STREET_CENTERS:
				_add_lane_lines(white, yellow, street, segment_start, crossing - 13.5, along_z)
				_add_crossing(white, street, crossing, along_z)
				segment_start = crossing + 13.5
			_add_lane_lines(white, yellow, street, segment_start, BARRIER_LIMIT - 2.0, along_z)
			for cap: float in [-197.0, 197.0]:
				_paint(yellow, street, cap - 0.26, cap + 0.26, -6.9, 6.9, along_z)

	_commit(white, "CrosswalksAndLaneEdges", Color("#d2d5d6"), 0.16)
	_commit(yellow, "CenterAndClosurePaint", Color("#e4b85f"), 0.16)


func _add_lane_lines(
	white: SurfaceTool, yellow: SurfaceTool, street: float,
	first: float, last: float, along_z: bool
) -> void:
	for edge: float in [-7.38, 7.38]:
		_paint(white, street, first, last, edge - 0.075, edge + 0.075, along_z)
	var dash := first + 1.2
	while dash + 1.5 < last:
		var dash_end := minf(dash + 4.2, last - 0.6)
		_paint(yellow, street, dash, dash_end, -0.14, 0.14, along_z)
		dash += 8.8


func _add_crossing(
	white: SurfaceTool, street: float, intersection: float, along_z: bool
) -> void:
	for side: float in [-1.0, 1.0]:
		var center := intersection + side * 10.2
		for stripe in range(-4, 5):
			var offset := stripe * 1.62
			_paint(white, street, center - 1.16, center + 1.16, offset - 0.31, offset + 0.31, along_z)

		var stop_line := intersection + side * 12.6
		var stop_offset := side * 3.66
		if not along_z:
			stop_offset = -stop_offset
		_paint(
			white, street, stop_line - 0.16, stop_line + 0.16,
			stop_offset - 3.2, stop_offset + 3.2, along_z
		)


func _paint(
	mesh: SurfaceTool, street: float, first: float, last: float,
	left: float, right: float, along_z: bool
) -> void:
	var band := Rect2(street + left, first, right - left, last - first)
	if not along_z:
		band = Rect2(first, street + left, last - first, right - left)
	_horizontal_quad(mesh, band, PAINT_HEIGHT)


func _build_perimeter() -> void:
	var concrete := _surface_tool()
	var steel := _surface_tool()
	var length := BARRIER_LIMIT * 2.0
	for edge: float in [-BARRIER_LIMIT, BARRIER_LIMIT]:
		var horizontal := Vector3(length, 1.1, 0.55)
		var vertical := Vector3(0.55, 1.1, length)
		_add_box_collision(Vector3(0, 0.55, edge), horizontal)
		_add_box_collision(Vector3(edge, 0.55, 0), vertical)

		_box_faces(concrete, Vector3(0, 0.28, edge), Vector3(length, 0.56, 0.55))
		_box_faces(concrete, Vector3(edge, 0.28, 0), Vector3(0.55, 0.56, length))
		_box_faces(steel, Vector3(0, 1.03, edge), Vector3(length, 0.14, 0.16))
		_box_faces(steel, Vector3(edge, 1.03, 0), Vector3(0.16, 0.14, length))
		for station in range(-196, 197, 8):
			var post := Vector3(0.14, 0.44, 0.14)
			_box_faces(steel, Vector3(station, 0.78, edge), post)
			_box_faces(steel, Vector3(edge, 0.78, station), post)

	_commit(concrete, "BreakwaterBase", Color("#61666b"))
	_commit(steel, "BreakwaterGuardrails", Color("#465e67"))


func _build_streetlights() -> void:
	var fixtures := _surface_tool()
	var lamps := _surface_tool()
	for placement in LAMP_PLACEMENTS:
		var pole: Vector2 = placement[0]
		var roadward: Vector2 = placement[1]
		var head := pole + roadward * LAMP_REACH
		var shaft_height := LAMP_HEIGHT - CURB_HEIGHT
		var shaft_center := _point(pole, CURB_HEIGHT + shaft_height * 0.5)
		var shaft_size := Vector3(0.19, shaft_height, 0.19)
		_box_faces(fixtures, shaft_center, shaft_size)
		_add_box_collision(shaft_center, shaft_size)

		var arm_size := Vector3(0.16, 0.16, LAMP_REACH + 0.2)
		var head_size := Vector3(0.43, 0.15, 0.76)
		if roadward.x != 0.0:
			arm_size = Vector3(arm_size.z, arm_size.y, arm_size.x)
			head_size = Vector3(head_size.z, head_size.y, head_size.x)
		_box_faces(fixtures, _point(pole.lerp(head, 0.5), LAMP_HEIGHT), arm_size)
		_box_faces(fixtures, _point(head, LAMP_HEIGHT - 0.04), head_size)
		_box_faces(lamps, _point(head, LAMP_HEIGHT - 0.13), head_size * Vector3(0.88, 0.32, 0.88))

		var light := SpotLight3D.new()
		light.position = _point(head, LAMP_HEIGHT - 0.20)
		light.light_color = Color("#ffd8a3")
		light.light_energy = 2.1
		light.spot_range = 18.0
		light.spot_angle = 53.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = 62.0
		light.distance_fade_length = 22.0
		add_child(light)
		light.look_at(to_global(_point(head + roadward * 2.8, 0.0)))

	_commit(fixtures, "StreetlightFixtures", Color("#516069"))
	_commit(lamps, "StreetlightLenses", Color("#ffd8a3"), 2.0)


func _add_box_collision(center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	add_child(collider)


func _box_faces(mesh: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	var footprint := Rect2(center.x - half.x, center.z - half.z, size.x, size.z)
	var top := center.y + half.y
	var bottom := center.y - half.y
	_horizontal_quad(mesh, footprint, top)
	var edge: Array[Vector2] = [
		footprint.position,
		Vector2(footprint.end.x, footprint.position.y),
		footprint.end,
		Vector2(footprint.position.x, footprint.end.y),
	]
	for index in edge.size():
		var a := edge[index]
		var b := edge[(index + 1) % edge.size()]
		_quad(mesh, _point(a, top), _point(a, bottom), _point(b, bottom), _point(b, top))


func _horizontal_quad(mesh: SurfaceTool, rect: Rect2, height: float) -> void:
	_quad(
		mesh, _point(rect.position, height), Vector3(rect.end.x, height, rect.position.y),
		_point(rect.end, height), Vector3(rect.position.x, height, rect.end.y)
	)


func _point(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x, height, point.y)


func _quad(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(mesh, a, b, c)
	_triangle(mesh, a, c, d)


func _triangle(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	mesh.add_vertex(a)
	mesh.add_vertex(b)
	mesh.add_vertex(c)


func _surface_tool() -> SurfaceTool:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	return mesh


func _commit(tool: SurfaceTool, title: String, color: Color, emission: float = 0.0) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	tool.generate_normals()
	tool.set_material(material)
	var mesh := MeshInstance3D.new()
	mesh.name = title
	mesh.mesh = tool.commit()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
