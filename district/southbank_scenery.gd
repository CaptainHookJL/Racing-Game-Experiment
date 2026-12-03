extends Node3D
## Southbank's original night architecture and road surface.

const ROAD := Color("#202732")
const PAVEMENT := Color("#70777f")
const CONCRETE := Color("#596169")
const STEEL := Color("#5f7a86")
const CYAN := Color("#62d8ef")
const AMBER := Color("#ffb866")


func _ready() -> void:
	_build_ground()
	_build_landmarks()


func _build_ground() -> void:
	_add_box(Vector3(145, -0.5, 0), Vector3(110, 1.0, 360), ROAD)
	_add_box(Vector3(145, 0.08, 92), Vector3(78, 0.16, 18), PAVEMENT)
	_add_box(Vector3(145, 0.08, -92), Vector3(78, 0.16, 18), PAVEMENT)
	_add_box(Vector3(110, 0.08, 0), Vector3(18, 0.16, 174), PAVEMENT)


func _build_landmarks() -> void:
	_build_tram_hall()
	_build_tower()
	_build_boulevard()
	_build_docks()


func _build_tram_hall() -> void:
	_add_building(Vector3(145, 0, 138), Vector3(58, 12, 28), CONCRETE, "SOUTHBANK TRAM")
	for x in [-18.0, 0.0, 18.0]:
		_add_box(Vector3(145 + x, 5.2, 123.2), Vector3(9.0, 4.2, 0.25), STEEL)


func _build_tower() -> void:
	_add_building(Vector3(145, 0, 40), Vector3(42, 18, 36), STEEL, "HALCYON 11")
	_add_sign(Vector3(145, 18.8, 21.8), "NIGHTLINE", CYAN)
	for y in [6.0, 10.0, 14.0]:
		_add_box(Vector3(145, y, 21.7), Vector3(34, 1.0, 0.22), CYAN)


func _build_boulevard() -> void:
	for z in [-42.0, 42.0]:
		_add_building(Vector3(145, 0, z), Vector3(48, 9.5, 18), CONCRETE,
			"SOUTH LOOP" if z > 0.0 else "MARKET EAST")
	for z in [-132.0, 132.0]:
		_add_lamp(Vector3(184, 0, z), Vector3.LEFT)


func _build_docks() -> void:
	_add_building(Vector3(145, 0, -138), Vector3(58, 10, 28), STEEL, "PORTAL SOUTH")
	for x in [122.0, 168.0]:
		_add_box(Vector3(x, 4.4, -123.2), Vector3(8.0, 3.8, 0.25), AMBER)


func _add_building(origin: Vector3, size: Vector3, color: Color, title: String) -> void:
	_add_box(origin + Vector3.UP * size.y * 0.5, size, color)
	_add_sign(origin + Vector3(0, size.y + 0.8, size.z * 0.5), title, AMBER)


func _add_sign(origin: Vector3, title: String, color: Color) -> void:
	var sign := Label3D.new()
	sign.text = title
	sign.font_size = 56
	sign.pixel_size = 0.018
	sign.outline_size = 6
	sign.modulate = color
	sign.outline_modulate = Color("#17202a")
	sign.position = origin
	sign.rotation.y = PI
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	add_child(sign)


func _add_lamp(origin: Vector3, direction: Vector3) -> void:
	_add_box(origin + Vector3.UP * 3.1, Vector3(0.18, 6.2, 0.18), STEEL)
	var head := origin + Vector3.UP * 6.1 - direction * 1.1
	_add_box(head, Vector3(0.8, 0.18, 0.38), AMBER)
	var light := SpotLight3D.new()
	light.position = head + Vector3.DOWN * 0.18
	light.light_color = AMBER
	light.light_energy = 2.0
	light.spot_range = 14.0
	light.spot_angle = 48.0
	light.look_at(head - direction * 3.0 - Vector3.UP * 5.0)
	add_child(light)


func _add_box(origin: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = origin
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	box.material = material
	mesh.mesh = box
	body.add_child(mesh)
	add_child(body)
