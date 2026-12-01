extends Node3D
## Cosmetic rear-tyre smoke driven by contact slip from the physical chassis.

const Car = preload("res://vehicle/car.gd")
const REAR_WHEELS: Array[int] = [2, 3]
const PARTICLES_PER_WHEEL := 16
const START_SLIP_MPS := 2.9
const STOP_SLIP_MPS := 2.3

@export var show_non_player := false

@onready var _car: Car = get_parent() as Car

var _emitters: Array[CPUParticles3D] = []


func _build_emitters() -> void:
	var mesh := _puff_mesh()
	var fade := _lifetime_gradient()
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.42))
	growth.add_point(Vector2(1, 1.0))
	for wheel in REAR_WHEELS:
		var emitter := CPUParticles3D.new()
		emitter.name = "RearSmoke%d" % wheel
		emitter.emitting = false
		emitter.amount = PARTICLES_PER_WHEEL
		emitter.lifetime = 0.72
		emitter.local_coords = false
		emitter.direction = Vector3(0.0, 0.60, 1.0)
		emitter.spread = 37.0
		emitter.gravity = Vector3(0.0, 0.48, 0.0)
		emitter.initial_velocity_min = 0.4
		emitter.initial_velocity_max = 2.1
		emitter.scale_amount_min = 0.72
		emitter.scale_amount_max = 1.38
		emitter.scale_amount_curve = growth
		emitter.angle_min = -180.0
		emitter.angle_max = 180.0
		emitter.color_ramp = fade
		emitter.mesh = mesh
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(emitter)
		_emitters.append(emitter)


func _physics_process(_delta: float) -> void:
	if not (_car.player_controlled or show_non_player):
		for emitter in _emitters:
			emitter.emitting = false
		return
	if _emitters.is_empty():
		_build_emitters()
	for index in _emitters.size():
		var wheel := REAR_WHEELS[index]
		var emitter := _emitters[index]
		emitter.position = _car.wheel_pose(wheel).origin + Vector3.DOWN * (Car.RADIUS - 0.21)
		var threshold := STOP_SLIP_MPS if emitter.emitting else START_SLIP_MPS
		emitter.emitting = _car.wheel_slip_speed(wheel) >= threshold


func _puff_mesh() -> QuadMesh:
	var softness := Gradient.new()
	softness.offsets = PackedFloat32Array([0.0, 0.40, 0.74, 1.0])
	softness.colors = PackedColorArray([
		Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.64),
		Color(1, 1, 1, 0.21), Color(1, 1, 1, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = softness
	texture.width = 48
	texture.height = 48
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)

	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture

	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.84, 0.84)
	mesh.material = material
	return mesh


func _lifetime_gradient() -> Gradient:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 0.55, 1.0])
	fade.colors = PackedColorArray([
		Color(0.76, 0.82, 0.88, 0.08), Color(0.75, 0.81, 0.88, 0.45),
		Color(0.70, 0.77, 0.86, 0.28), Color(0.66, 0.72, 0.80, 0.0),
	])
	return fade
