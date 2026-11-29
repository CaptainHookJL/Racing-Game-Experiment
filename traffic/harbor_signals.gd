extends Node3D
## Coordinated two-axis signals. Junction and heading vectors use world X/Z coordinates.

enum Phase { GREEN, AMBER, RED }

const INTERSECTIONS: Array[Vector2] = [
	Vector2(-60.0, -60.0),
	Vector2(60.0, -60.0),
	Vector2(-60.0, 60.0),
	Vector2(60.0, 60.0),
]
const STOP_DISTANCE := 12.6
const GREEN_SECONDS := 11.0
const AMBER_SECONDS := 2.0
const CLEARANCE_SECONDS := 0.9
const AXIS_SECONDS := GREEN_SECONDS + AMBER_SECONDS + CLEARANCE_SECONDS
const CYCLE_SECONDS := AXIS_SECONDS * 2.0

const OFFSETS := [0.0, 3.5, 6.5, 9.0]
const HEADINGS: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const LENS_SIGNALS := [Phase.RED, Phase.AMBER, Phase.GREEN]
const LENS_ON := [Color("#ff4d46"), Color("#ffbd42"), Color("#57f887")]
const LENS_OFF := [Color("#351316"), Color("#362a17"), Color("#143420")]

const CURB_HEIGHT := 0.125
const POLE_OFFSET := 9.6
const HEAD_OFFSET := 3.6
const FAR_SIDE := 10.3
const MAST_HEIGHT := 6.85
const HEAD_HEIGHT := 5.94

var _clock := 0.0
var _lenses: MultiMesh
var _displayed := PackedInt32Array()


func _ready() -> void:
	_build_signal_heads()
	_refresh_lenses()


func _physics_process(delta: float) -> void:
	_clock = fposmod(_clock + delta, CYCLE_SECONDS)
	_refresh_lenses()


func is_signalized(intersection: Vector2) -> bool:
	return INTERSECTIONS.has(intersection)


func is_green(intersection: Vector2, heading: Vector2) -> bool:
	return signal_state(intersection, heading) == Phase.GREEN


func signal_state(intersection: Vector2, heading: Vector2) -> Phase:
	var index := INTERSECTIONS.find(intersection)
	if index < 0:
		return Phase.GREEN
	if heading.is_zero_approx():
		return Phase.RED
	return _axis_signal(index, absf(heading.y) >= absf(heading.x))


func _axis_signal(intersection_index: int, north_south: bool) -> Phase:
	var shift := 0.0 if north_south else AXIS_SECONDS
	var phase := fposmod(_clock + OFFSETS[intersection_index] - shift, CYCLE_SECONDS)
	if phase < GREEN_SECONDS:
		return Phase.GREEN
	if phase < GREEN_SECONDS + AMBER_SECONDS:
		return Phase.AMBER
	return Phase.RED


func _build_signal_heads() -> void:
	var head_count := INTERSECTIONS.size() * HEADINGS.size()

	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3.ONE
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color("#344651")
	frame_material.roughness = 0.72
	frame_mesh.material = frame_material
	var structures := _add_batch(frame_mesh, head_count * 4, "SignalMasts")

	var lens_mesh := CylinderMesh.new()
	lens_mesh.top_radius = 0.207
	lens_mesh.bottom_radius = 0.207
	lens_mesh.height = 0.049
	lens_mesh.radial_segments = 14
	lens_mesh.rings = 1
	var lens_material := StandardMaterial3D.new()
	lens_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens_material.vertex_color_use_as_albedo = true
	lens_material.vertex_color_is_srgb = true
	lens_mesh.material = lens_material
	_lenses = _add_batch(lens_mesh, head_count * LENS_SIGNALS.size(), "SignalLenses", true)

	_displayed.resize(head_count)
	_displayed.fill(-1)
	for intersection_index in INTERSECTIONS.size():
		for direction_index in HEADINGS.size():
			var head_index := intersection_index * HEADINGS.size() + direction_index
			_place_head(structures, head_index, INTERSECTIONS[intersection_index], HEADINGS[direction_index])


func _place_head(structures: MultiMesh, index: int, center: Vector2, heading: Vector2) -> void:
	var right := Vector2(-heading.y, heading.x)
	var approach := center + heading * FAR_SIDE
	var pole := approach + right * POLE_OFFSET
	var face := approach + right * HEAD_OFFSET
	var mount := Basis.looking_at(Vector3(heading.x, 0.0, heading.y))

	var pole_height := MAST_HEIGHT - CURB_HEIGHT
	var part := index * 4
	structures.set_instance_transform(
		part, _box_pose(pole, CURB_HEIGHT + pole_height * 0.5, Vector3(0.24, pole_height, 0.24))
	)
	structures.set_instance_transform(
		part + 1, _box_pose(pole, CURB_HEIGHT + 0.10, Vector3(0.46, 0.20, 0.46))
	)
	structures.set_instance_transform(
		part + 2,
		_box_pose(
			pole.lerp(face, 0.5), MAST_HEIGHT - 0.12,
			Vector3(POLE_OFFSET - HEAD_OFFSET + 0.2, 0.19, 0.19), mount
		)
	)
	structures.set_instance_transform(
		part + 3, _box_pose(face, HEAD_HEIGHT, Vector3(0.64, 1.66, 0.33), mount)
	)

	var lens_basis := mount * Basis(Vector3.RIGHT, PI * 0.5)
	for lens in LENS_SIGNALS.size():
		var height := HEAD_HEIGHT + (1 - lens) * 0.49
		var position := face - heading * 0.175
		var lens_index := index * LENS_SIGNALS.size() + lens
		_lenses.set_instance_transform(lens_index, Transform3D(lens_basis, _point(position, height)))


func _refresh_lenses() -> void:
	for intersection_index in INTERSECTIONS.size():
		var north_south := _axis_signal(intersection_index, true)
		var east_west := _axis_signal(intersection_index, false)
		for direction_index in HEADINGS.size():
			var state := north_south if HEADINGS[direction_index].x == 0.0 else east_west
			var index := intersection_index * HEADINGS.size() + direction_index
			if state == _displayed[index]:
				continue
			_displayed[index] = state
			for lens in LENS_SIGNALS.size():
				var color: Color = LENS_ON[lens] if state == LENS_SIGNALS[lens] else LENS_OFF[lens]
				_lenses.set_instance_color(index * LENS_SIGNALS.size() + lens, color)


func _box_pose(
	position: Vector2, height: float, size: Vector3, orientation: Basis = Basis.IDENTITY
) -> Transform3D:
	return Transform3D(orientation * Basis.from_scale(size), _point(position, height))


func _point(position: Vector2, height: float) -> Vector3:
	return Vector3(position.x, height, position.y)


func _add_batch(mesh: Mesh, count: int, node_name: String, use_colors: bool = false) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = use_colors
	batch.mesh = mesh
	batch.instance_count = count

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return batch
