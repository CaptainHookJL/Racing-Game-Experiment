extends Node3D
## Original Harbor scenery. Profiled architecture and props share one mesh per material.

const WATER_SHADER = preload("res://district/harbor_water.gdshader")
const YARD = Color("#34393e")
const CONCRETE = Color("#555b60")
const SHADOW = Color("#1a2027")
const STEEL = Color("#63757d")
const STRIPE = Color("#c08736")
const BRICK = Color("#624c48")
const BLUE = Color("#334b64")
const CELADON = Color("#557469")
const RUST = Color("#985443")
const CREAM = Color("#bcb29a")
const INK = Color("#263d4a")
const CYAN = Color("#69dccc")
const AMBER = Color("#ffbd66")
const WARM = Color("#ffc386")

var _materials: Dictionary[Color, Material] = {}
var _surfaces: Dictionary[Material, SurfaceTool] = {}


func _ready() -> void:
	_build_quay()
	_build_freight_terminal()
	_build_cold_store()
	_build_workshops()
	for material in _surfaces:
		var batch := MeshInstance3D.new()
		batch.name = "HarborSurface"
		var surface := _surfaces[material]
		surface.index()
		batch.mesh = surface.commit()
		batch.material_override = material
		add_child(batch)
	_surfaces.clear()


func _build_quay() -> void:
	_water(Vector3(-243.0, -0.07, 0.0), Vector2(82.0, 404.0))
	_water(Vector3(-139.0, 0.16, -1.0), Vector2(50.0, 85.0))
	_yard(Vector3(-103.0, 0.0, -1.0), Vector2(20.0, 86.0))
	# Raised limestone quay inside the western block. Collision stays behind the sidewalk.
	for rail_z in [-44.0, 42.0]:
		_quay_wall(Vector3(-139.0, 0.52, rail_z), Vector3(51.0, 1.04, 1.7))
	for rail_x in [-164.0, -114.0]:
		_quay_wall(Vector3(rail_x, 0.52, -1.0), Vector3(1.7, 1.04, 86.0))
	for rail_z in range(-37, 39, 12):
		var bollard := Transform3D(Basis.IDENTITY, Vector3(-112.3, 0.13, rail_z))
		_round_profile(bollard, [Vector2(0.60, 0.0), Vector2(0.48, 0.20),
			Vector2(0.48, 0.65), Vector2(0.68, 0.72), Vector2(0.68, 0.87)], SHADOW, 12)
		var stripe_cap := bollard.translated(Vector3.UP * 0.73)
		_round_profile(stripe_cap, [Vector2(0.69, 0.0), Vector2(0.65, 0.16)], STRIPE, 12)
		_box_collider(bollard.translated(Vector3.UP * 0.49), Vector3(1.2, 0.98, 1.2))
	_gantry(Vector3(-105.5, 0.0, -23.0), 1.0)
	_gantry(Vector3(-105.5, 0.0, 21.0), -1.0)
	_warehouse(Vector3(-89.0, 0.0, 0.0), Vector3(16.0, 6.8, 30.0),
		PI * 0.5, CELADON, "BERTH 06", CYAN, false)
	_container(Transform3D(Basis.IDENTITY, Vector3(-90.5, 0.0, 30.0)), BLUE)
	_container(Transform3D(Basis.IDENTITY, Vector3(-85.0, 0.0, 34.0)), RUST)
	_container(Transform3D(Basis.IDENTITY, Vector3(-81.5, 0.0, -32.0)), CREAM)
	_sign("HARBOR • 06", Vector3(-72.8, 5.5, 14.0), PI * 0.5, CYAN, 0.034)


func _build_freight_terminal() -> void:
	_yard(Vector3(-118.0, 0.0, 125.0), Vector2(92.0, 85.0))
	_warehouse(Vector3(-146.0, 0.0, 132.0), Vector3(49.0, 9.2, 31.0),
		-PI * 0.5, BRICK, "SOUTH QUAY FREIGHT", AMBER, true)
	_warehouse(Vector3(-96.0, 0.0, 148.0), Vector3(34.0, 6.4, 27.0),
		PI, BLUE, "SERVICE • 04", CYAN, false)
	_warehouse(Vector3(-145.0, 0.0, 159.5), Vector3(12.0, 4.6, 13.5),
		-PI * 0.5, BLUE, "DOCKSIDE CUSTOMS", AMBER, false)
	for row in range(3):
		for column in range(4):
			var base := Vector3(-119.0 + column * 8.4, 0.0, 85.0 + row * 13.4)
			var color: Color = [RUST, BLUE, CREAM, CELADON][(row + column * 3) % 4]
			_container(Transform3D(Basis.IDENTITY, base), color)
			if (row + column) % 3 != 1:
				_container(Transform3D(Basis.IDENTITY, base + Vector3(0.15, 2.63, 0.0)), BLUE if color == RUST else RUST)
	_fence(Vector3(-167.0, 0.0, 74.0), Vector3(-167.0, 0.0, 113.0))
	_fence(Vector3(-167.0, 0.0, 152.0), Vector3(-167.0, 0.0, 156.0))
	_fence(Vector3(-166.0, 0.0, 166.0), Vector3(-116.0, 0.0, 166.0))
	_gate_post(Vector3(-164.0, 0.0, 117.0))
	_gate_post(Vector3(-164.0, 0.0, 149.0))


func _build_cold_store() -> void:
	_yard(Vector3(0.0, 0.0, -121.0), Vector2(88.0, 84.0))
	_warehouse(Vector3(-6.0, 0.0, -138.0), Vector3(54.0, 8.0, 37.0),
		0.0, BLUE, "NORTH COLD STORAGE", CYAN, true)
	for index in range(3):
		var x := 21.0 + index * 8.6
		var tower := Transform3D(Basis.IDENTITY, Vector3(x, 0.0, -101.0))
		var top := 17.0 + index * 1.3
		_round_profile(tower, [Vector2(3.14, 0.08), Vector2(3.14, 0.65),
			Vector2(3.15, top - 1.9), Vector2(2.96, top - 1.5),
			Vector2(1.26, top), Vector2(0.87, top + 0.08)], STEEL, 18)
		_round_profile(tower, [Vector2(3.24, 2.1), Vector2(3.24, 2.28)], SHADOW, 18)
		_round_profile(tower, [Vector2(3.24, top - 2.2), Vector2(3.24, top - 2.02)], SHADOW, 18)
		_round_profile(tower, [Vector2(1.07, top + 0.08), Vector2(1.07, top + 0.87)], BRICK, 14)
		_box_collider(tower.translated(Vector3.UP * top * 0.5), Vector3(6.28, top, 6.28))
		_beam(Vector3(x, 2.5, -104.0), Vector3(x, 2.5, -111.2), 0.65, SHADOW)
		_beam(Vector3(x, 2.5, -111.2), Vector3(x, 8.75, -111.2), 0.65, SHADOW)
	_fence(Vector3(15.0, 0.0, -85.0), Vector3(45.0, 0.0, -85.0))


func _build_workshops() -> void:
	_warehouse(Vector3(-20.0, 0.0, -25.0), Vector3(46.0, 7.2, 30.0),
		0.0, BRICK, "FERRY WORKS", AMBER, true)
	_warehouse(Vector3(25.0, 0.0, 13.0), Vector3(40.0, 5.7, 23.0),
		PI * 0.5, CELADON, "STEBLE MARINE", CYAN, false)
	_warehouse(Vector3(-18.0, 0.0, 124.0), Vector3(42.0, 7.0, 26.0),
		-PI * 0.5, CELADON, "TIDEWAY MACHINING", AMBER, false)
	_warehouse(Vector3(24.0, 0.0, 132.0), Vector3(32.0, 7.4, 30.0),
		0.0, BRICK, "PIER ELECTRIC", CYAN, true)
	_yard(Vector3(114.0, 0.0, 0.0), Vector2(83.0, 82.0))
	_warehouse(Vector3(116.0, 0.0, -18.0), Vector3(58.0, 11.0, 33.0),
		0.0, BLUE, "EAST TERMINAL", CYAN, true)
	for index in range(4):
		_container(Transform3D(Basis.IDENTITY, Vector3(101.0 + 9.2 * index, 0.0, 31.0)), RUST if index % 2 else CREAM)
	_warehouse(Vector3(130.0, 0.0, 127.0), Vector3(49.0, 7.6, 40.0),
		PI, BRICK, "PORT SERVICE DEPOT", AMBER, false)
	_warehouse(Vector3(120.0, 0.0, -120.0), Vector3(65.0, 13.0, 50.0),
		0.0, BLUE, "VESSEL SUPPLY", CYAN, true)
	_warehouse(Vector3(-124.0, 0.0, -129.0), Vector3(64.0, 8.2, 42.0),
		-PI * 0.5, CELADON, "NORTH QUAY CARGO", AMBER, true)


func _warehouse(
	origin: Vector3, size: Vector3, angle: float, finish: Color,
	title: String, lighting: Color, sawtooth: bool
) -> void:
	var building := Transform3D(Basis(Vector3.UP, angle), origin)
	var face_z := size.z * 0.5
	var width := size.x
	var roofline := size.y
	_box(building.translated(Vector3.UP * roofline * 0.5), size, finish)
	_box(building.translated(Vector3.UP * 0.33), Vector3(width + 0.28, 0.66, size.z + 0.24), CONCRETE)
	_box_collider(building.translated(Vector3.UP * roofline * 0.5), size)
	if sawtooth:
		for bay in range(3):
			var section := width / 3.0
			_sloped_roof(building, -width * 0.5 + bay * section, section, roofline, size.z, true)
	else:
		_sloped_roof(building, -width * 0.5, width, roofline, size.z, false)
	var dock_count := maxi(2, floori(width / 10.0))
	var spacing := width / (dock_count + 0.75)
	for bay in range(dock_count):
		var x := (float(bay) - float(dock_count - 1) * 0.5) * spacing
		var roller_face := building * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, face_z))
		_loading_bay(roller_face, minf(spacing * 0.70, 5.5), minf(roofline * 0.54, 4.5))
		var clerestory_y := roofline - 1.59
		var panes := building * Transform3D(Basis.IDENTITY, Vector3(x, clerestory_y, face_z + 0.084))
		_box(panes, Vector3(minf(spacing * 0.65, 6.0), 0.86, 0.08), SHADOW)
		for panel in range(4):
			_box(panes * Transform3D(Basis.IDENTITY, Vector3((panel - 1.5) * spacing * 0.13, 0.0, 0.06)),
				Vector3(spacing * 0.105, 0.66, 0.044), INK if (bay + panel) % 3 else lighting,
				0.0 if (bay + panel) % 3 else 0.16)
	# A second lower strip breaks up the long sides facing adjacent streets.
	for side in [-1.0, 1.0]:
		var side_frame := building * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * width * 0.5, roofline * 0.61, 0))
		for index in range(maxi(2, floori(size.z / 6.5))):
			var x := (-size.z * 0.5) + 3.25 + float(index) * 6.5
			if x > size.z * 0.5 - 2.5:
				continue
			_box(side_frame * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.08)),
				Vector3(3.85, 1.2, 0.15), SHADOW)
			for pane in [-1.0, 0.0, 1.0]:
				_box(side_frame * Transform3D(Basis.IDENTITY, Vector3(x + pane * 1.19, 0, 0.18)),
					Vector3(1.10, 0.92, 0.09), INK if (index % 3) else WARM,
					0.0 if (index % 3) else 0.16)
	_box(building * Transform3D(Basis.IDENTITY, Vector3(0, roofline - 0.42, face_z + 0.16)),
		Vector3(minf(width - 1.2, float(title.length()) * 0.91 + 1.2), 1.44, 0.21), SHADOW)
	_sign(title, building * Vector3(0, roofline - 0.44, face_z + 0.31), angle, lighting, 0.024)


func _sloped_roof(
	building: Transform3D, left: float, span: float, base: float, depth: float, shed: bool
) -> void:
	var right := left + span
	var ridge := left + span * (0.74 if shed else 0.5)
	var peak := base + (2.55 if shed else 2.05)
	var profile := [Vector2(left - 0.18, base), Vector2(ridge, peak), Vector2(right + 0.18, base)]
	var front := depth * 0.5 + 0.42
	var back := -front
	for panel in range(profile.size() - 1):
		var a: Vector2 = profile[panel]
		var b: Vector2 = profile[panel + 1]
		_polygon(building, [Vector3(a.x, a.y, front), Vector3(b.x, b.y, front),
			Vector3(b.x, b.y, back), Vector3(a.x, a.y, back)], STEEL if panel == 0 else YARD)
		for index in range(7):
			var z := lerpf(back, front, float(index) / 6.0)
			_beam(building * Vector3(a.x, a.y + 0.03, z),
				building * Vector3(b.x, b.y + 0.03, z), 0.085, YARD)
	_polygon(building, [Vector3(profile[2].x, base, front), Vector3(ridge, peak, front),
		Vector3(profile[0].x, base, front)], STEEL if shed else YARD)
	_polygon(building, [Vector3(profile[0].x, base, back), Vector3(ridge, peak, back),
		Vector3(profile[2].x, base, back)], YARD)
	_beam(building * Vector3(ridge, peak, back), building * Vector3(ridge, peak, front), 0.18, SHADOW)


func _loading_bay(frame: Transform3D, width: float, height: float) -> void:
	_box(frame * Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5, 0.08)),
		Vector3(width + 0.35, height + 0.25, 0.16), SHADOW)
	_box(frame * Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5 + 0.1, 0.20)),
		Vector3(width, height, 0.15), STEEL)
	for ridge in range(1, 13):
		_sheet_ridge(frame * Transform3D(Basis.IDENTITY, Vector3(0, height * ridge / 13.0 + 0.08, 0.278)),
			width - 0.18, 0.045, 0.023, YARD)
	for side in [-1.0, 1.0]:
		_box(frame * Transform3D(Basis.IDENTITY, Vector3(side * (width * 0.5 + 0.25), 0.78, 0.54)),
			Vector3(0.22, 1.56, 0.28), STRIPE)
	_box(frame * Transform3D(Basis.IDENTITY, Vector3(0, height + 0.45, 0.46)),
		Vector3(width + 0.3, 0.15, 1.05), SHADOW)
	_box(frame * Transform3D(Basis.IDENTITY, Vector3(0, height + 0.39, 0.58)),
		Vector3(width * 0.43, 0.085, 0.16), WARM, 0.85)


func _container(anchor: Transform3D, color: Color) -> void:
	var size := Vector3(2.51, 2.61, 6.12)
	_box(anchor * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0)), size, color)
	_box_collider(anchor * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0)), size)
	for side in [-1.0, 1.0]:
		var rib_orientation := Basis(Vector3.UP, side * PI * 0.5) * Basis(Vector3.BACK, PI * 0.5)
		var ridge_color := color.darkened(0.27)
		for step in range(1, 14):
			var z := lerpf(-2.95, 2.95, float(step) / 14.0)
			_sheet_ridge(anchor * Transform3D(rib_orientation, Vector3(side * 1.258, 1.31, z)),
				2.32, 0.14, 0.06, ridge_color)
		for y in [0.13, 2.48]:
			_box(anchor * Transform3D(Basis.IDENTITY, Vector3(side * 1.26, y, 0)),
				Vector3(0.21, 0.18, 6.10), color.lightened(0.13))
		for x in [0.31, 0.89]:
			_box(anchor * Transform3D(Basis.IDENTITY, Vector3(side * x, 1.33, 3.11)),
				Vector3(0.075, 2.25, 0.10), STEEL)
	_box(anchor * Transform3D(Basis.IDENTITY, Vector3(0, 1.31, 3.08)),
		Vector3(0.045, 2.40, 0.04), SHADOW)


func _gantry(center: Vector3, mirror: float) -> void:
	var left := center.x - 3.3
	var right := center.x + 3.3
	var near := center.z - 2.9
	var far := center.z + 2.9
	var beam_y := 13.6
	for x in [left, right]:
		for z in [near, far]:
			var footing := Vector3(x, 0.17, z)
			var top := Vector3(lerpf(x, center.x, 0.3), beam_y, z)
			_beam(footing, top, 0.52, STRIPE)
			_box(Transform3D(Basis.IDENTITY, footing), Vector3(1.1, 0.33, 1.1), SHADOW)
			_box_collider(Transform3D(Basis.IDENTITY, footing + Vector3.UP * 1.9), Vector3(1.12, 4.0, 1.12))
		_beam(Vector3(x, 2.2, near), Vector3(x, 9.3, far), 0.26, STRIPE)
		_beam(Vector3(x, 2.2, far), Vector3(x, 9.3, near), 0.26, STRIPE)
	var jib_end := center.x - 17.0
	var counterweight := right + 4.0
	for z in [near, far]:
		_beam(Vector3(jib_end, beam_y, z), Vector3(counterweight, beam_y, z), 0.36, STRIPE)
		_beam(Vector3(jib_end, beam_y + 2.3, z), Vector3(counterweight, beam_y + 2.3, z), 0.31, STRIPE)
		for step in range(1, 8):
			var x := lerpf(jib_end, counterweight, float(step - 1) / 7.0)
			var next := lerpf(jib_end, counterweight, float(step) / 7.0)
			_beam(Vector3(x, beam_y, z), Vector3(next, beam_y + 2.3, z), 0.16, STRIPE)
			_beam(Vector3(next, beam_y, z), Vector3(next, beam_y + 2.3, z), 0.15, STRIPE)
	_box(Transform3D(Basis.IDENTITY, Vector3(counterweight - 1.2, beam_y + 1.12, center.z)),
		Vector3(2.6, 2.25, 5.8), SHADOW)
	var trolley := Vector3(center.x - 10.5, beam_y - 0.3, center.z + mirror * 0.65)
	_box(Transform3D(Basis.IDENTITY, trolley), Vector3(2.18, 0.6, 1.55), STRIPE)
	for side in [-0.57, 0.57]:
		var start := trolley + Vector3(side, -0.3, 0.0)
		_beam(start, start - Vector3.UP * 5.8, 0.06, SHADOW)
	_box(Transform3D(Basis.IDENTITY, trolley - Vector3.UP * 6.13), Vector3(1.77, 0.3, 0.55), STRIPE)


func _fence(start: Vector3, finish: Vector3) -> void:
	var count := maxi(1, floori(start.distance_to(finish) / 3.8))
	for index in range(count + 1):
		var point := start.lerp(finish, float(index) / float(count))
		_beam(point, point + Vector3.UP * 2.28, 0.12, STEEL)
		if index < count:
			var next := start.lerp(finish, float(index + 1) / float(count))
			for stripe in range(1, 7):
				var y := float(stripe) * 0.32
				var start_at_height := point + Vector3.UP * y
				var end_at_height := next + Vector3.UP * y
				_beam(start_at_height, end_at_height, 0.035, SHADOW)
	_beam(start + Vector3.UP * 2.15, finish + Vector3.UP * 2.15, 0.085, STEEL)
	var direction := finish - start
	var yaw := atan2(-direction.z, direction.x)
	_box_collider(Transform3D(Basis(Vector3.UP, yaw), (start + finish) * 0.5 + Vector3.UP),
		Vector3(direction.length(), 2.0, 0.15))


func _gate_post(position: Vector3) -> void:
	var post := Transform3D(Basis.IDENTITY, position + Vector3.UP * 1.3)
	var size := Vector3(0.55, 2.6, 0.55)
	_box(post, size, CONCRETE)
	_box_collider(post, size)
	_box(Transform3D(Basis.IDENTITY, position + Vector3.UP * 2.55), Vector3(0.76, 0.28, 0.76),
		AMBER, 0.8)


func _quay_wall(center: Vector3, size: Vector3) -> void:
	var transform_at := Transform3D(Basis.IDENTITY, center)
	_box(transform_at, size, CONCRETE)
	_box_collider(transform_at, size)
	_box(transform_at.translated(Vector3.UP * size.y * 0.47), Vector3(size.x + 0.09, 0.17, size.z + 0.09), STEEL)


func _yard(center: Vector3, size: Vector2) -> void:
	var anchor := Transform3D(Basis.IDENTITY, center + Vector3.UP * 0.155)
	_polygon(anchor, [Vector3(-size.x * 0.5, 0, -size.y * 0.5), Vector3(-size.x * 0.5, 0, size.y * 0.5),
		Vector3(size.x * 0.5, 0, size.y * 0.5), Vector3(size.x * 0.5, 0, -size.y * 0.5)], YARD)
	for lane in range(2):
		for dash in range(9):
			var z := -size.y * 0.43 + float(dash) * size.y * 0.106
			var x := size.x * (-0.36 if lane == 0 else 0.36)
			_box(anchor * Transform3D(Basis.IDENTITY, Vector3(x, 0.005, z)), Vector3(0.16, 0.012, 2.7), STRIPE.darkened(0.35))


func _water(center: Vector3, size: Vector2) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var surface := MeshInstance3D.new()
	surface.name = "AnimatedWater"
	surface.mesh = mesh
	surface.position = center
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	surface.material_override = material
	add_child(surface)


func _sign(title: String, center: Vector3, angle: float, color: Color, word_scale: float) -> void:
	var sign_text := Label3D.new()
	sign_text.name = "HarborSign"
	sign_text.text = title
	sign_text.font_size = 51
	sign_text.pixel_size = word_scale
	sign_text.outline_size = 5
	sign_text.modulate = color
	sign_text.outline_modulate = SHADOW
	sign_text.no_depth_test = false
	sign_text.position = center
	sign_text.rotation.y = angle
	add_child(sign_text)


func _beam(from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var along := to - from
	var orientation := Basis.looking_at(along.normalized(), Vector3.FORWARD if absf(along.normalized().y) > 0.94 else Vector3.UP)
	_box(Transform3D(orientation, (from + to) * 0.5), Vector3(width, width, along.length()), color)


func _sheet_ridge(frame: Transform3D, length: float, width: float, height: float, color: Color) -> void:
	var a := Vector3(-length * 0.5, 0, height)
	var b := Vector3(length * 0.5, 0, height)
	var side := Vector3.UP * width * 0.5
	var ridge := Vector3.BACK * height
	_polygon(frame, [a - side - ridge, b - side - ridge, b, a], color)
	_polygon(frame, [a, b, b + side - ridge, a + side - ridge], color)


func _round_profile(frame: Transform3D, profile: Array, color: Color, sides: int) -> void:
	for ring in range(profile.size() - 1):
		var low: Vector2 = profile[ring]
		var high: Vector2 = profile[ring + 1]
		for face in range(sides):
			var a := TAU * float(face) / float(sides)
			var b := TAU * float(face + 1) / float(sides)
			var radial_a := Vector3(cos(a), 0, sin(a))
			var radial_b := Vector3(cos(b), 0, sin(b))
			_polygon(frame, [radial_a * low.x + Vector3.UP * low.y, radial_a * high.x + Vector3.UP * high.y,
				radial_b * high.x + Vector3.UP * high.y, radial_b * low.x + Vector3.UP * low.y], color)
	var top: Vector2 = profile.back()
	var cap: Array[Vector3] = []
	for index in range(sides):
		var angle := -TAU * float(index) / float(sides)
		cap.append(Vector3(top.x * cos(angle), top.y, top.x * sin(angle)))
	_polygon(frame, cap, color)


func _box_collider(frame: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "HarborObstacle"
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = frame
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _box(frame: Transform3D, size: Vector3, color: Color, emission: float = 0.0) -> void:
	var extent := size * 0.5
	var points := [
		Vector3(-extent.x, -extent.y, -extent.z), Vector3(extent.x, -extent.y, -extent.z),
		Vector3(extent.x, extent.y, -extent.z), Vector3(-extent.x, extent.y, -extent.z),
		Vector3(-extent.x, -extent.y, extent.z), Vector3(extent.x, -extent.y, extent.z),
		Vector3(extent.x, extent.y, extent.z), Vector3(-extent.x, extent.y, extent.z),
	]
	for face in [[3, 2, 1, 0], [4, 5, 6, 7], [0, 1, 5, 4], [7, 6, 2, 3], [0, 4, 7, 3], [1, 2, 6, 5]]:
		_polygon(frame, [points[face[0]], points[face[1]], points[face[2]], points[face[3]]], color, emission)


func _polygon(frame: Transform3D, points: Array[Vector3], color: Color, emission: float = 0.0) -> void:
	var key := Color(color.r, color.g, color.b, 1.0 + emission)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.86
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if emission > 0.0:
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = emission
		_materials[key] = material
	var surface_material := _materials[key]
	if not _surfaces.has(surface_material):
		var new_surface := SurfaceTool.new()
		new_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[surface_material] = new_surface
	var surface := _surfaces[surface_material]
	var a := frame * points[0]
	for index in range(1, points.size() - 1):
		var b := frame * points[index]
		var c := frame * points[index + 1]
		var normal := (b - a).cross(c - a).normalized()
		surface.set_normal(normal)
		surface.add_vertex(a)
		surface.add_vertex(c)
		surface.add_vertex(b)
