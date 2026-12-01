extends RigidBody3D
## Four independently suspended wheels with rotational inertia and load-limited tyre forces.

signal recovered(position: Vector3)

const DrivetrainSpec = preload("res://vehicle/drivetrain_spec.gd")
const Powertrain = preload("res://vehicle/powertrain.gd")
const VehicleCatalog = preload("res://garage/vehicle_catalog.gd")
const FRONT_BRAKE_TORQUE := 1850.0
const REAR_BRAKE_TORQUE := 1450.0

const WHEEL_OFFSETS = [
	Vector3(-0.77, 0, -1.24), Vector3(0.77, 0, -1.24),
	Vector3(-0.77, 0, 1.24), Vector3(0.77, 0, 1.24),
]
const REST_LENGTH = 0.47
const TRAVEL = 0.20
const RADIUS = 0.32
const SPRING_RATE = 32000.0
const DAMPER_RATE = 4200.0
const WHEEL_INERTIA = 1.6
const LONGITUDINAL_STIFFNESS = 3000.0
const LATERAL_STIFFNESS = 3100.0
const GROUND_MASK = 1

class Wheel:
	var point := Vector3.ZERO
	var forward := Vector3.FORWARD
	var normal := Vector3.UP
	var longitudinal_speed := 0.0
	var lateral_speed := 0.0
	var load := 0.0
	var slip_speed := 0.0
	var omega := 0.0
	var suspension_length := REST_LENGTH + TRAVEL
	var steer := 0.0
	var spin := 0.0

@export_range(0.4, 2.0, 0.01) var tyre_grip := 1.10
@export var drivetrain_spec: DrivetrainSpec
@export var vehicle_id := VehicleCatalog.STARTER_ID

var throttle := 0.0
var brake := 0.0
var brake_lights_on := false
var steering := 0.0
var handbrake := 0.0
var nitrous_requested := false
var shift_request := 0
var player_controlled := true
var drive_enabled := true
var grounded_wheels := 0
var powertrain: Powertrain

var _wheels: Array[Wheel] = [Wheel.new(), Wheel.new(), Wheel.new(), Wheel.new()]
var _spawn_transform: Transform3D
var _reset_requested := false
var _factory_peak_torque: float
var _factory_tyre_grip: float
var _brake_multiplier := 1.0
var _starter_drivetrain: DrivetrainSpec


func _ready() -> void:
	_spawn_transform = global_transform
	if vehicle_id == VehicleCatalog.STARTER_ID:
		_starter_drivetrain = drivetrain_spec
		_reset_factory_tuning()
	else:
		_use_vehicle(VehicleCatalog.get_vehicle(vehicle_id))


func apply_vehicle(id: String) -> bool:
	if id == vehicle_id:
		return true
	var vehicle := VehicleCatalog.get_vehicle(id)
	if vehicle.is_empty():
		return false
	_use_vehicle(vehicle)
	return true


func _use_vehicle(vehicle: Dictionary) -> void:
	vehicle_id = vehicle["id"]
	mass = vehicle["mass"]
	center_of_mass = vehicle["center_of_mass"]
	tyre_grip = vehicle["tyre_grip"]
	var starter := vehicle_id == VehicleCatalog.STARTER_ID
	drivetrain_spec = _starter_drivetrain if starter else vehicle["spec"]
	_reset_factory_tuning()
	$BodyVisual.replace_model(vehicle["model"])
	var headlight := $LeftHeadlight as SpotLight3D
	headlight.position = Vector3(-0.56, 0.17, -1.80) if starter else Vector3(0, 0.20, -1.80)
	headlight.rotation_degrees = Vector3(-4.5, 2, 0) if starter else Vector3(-5, 0, 0)
	headlight.light_energy = 2.6 if starter else 1.55
	headlight.spot_range = 38.0 if starter else 24.0
	$RightHeadlight.visible = starter


func _reset_factory_tuning() -> void:
	var automatic := powertrain.automatic if powertrain != null else true
	var spec := drivetrain_spec.duplicate() as DrivetrainSpec if drivetrain_spec != null else null
	powertrain = Powertrain.new(spec)
	powertrain.automatic = automatic
	_factory_peak_torque = powertrain.spec.peak_torque
	_factory_tyre_grip = tyre_grip
	_brake_multiplier = 1.0


func apply_paint(paint: Variant) -> void:
	$BodyVisual.apply_paint(paint)


func apply_underglow(glow: Variant) -> void:
	var light := $Underglow as OmniLight3D
	light.visible = glow is Color
	if glow is Color:
		light.light_color = glow


func apply_tuning(torque_multiplier: float, grip_multiplier: float, brake_multiplier: float) -> void:
	powertrain.spec.peak_torque = _factory_peak_torque * torque_multiplier
	tyre_grip = _factory_tyre_grip * grip_multiplier
	_brake_multiplier = brake_multiplier


func reset_to_spawn() -> void:
	_reset_requested = true


func recover_at(recovery_transform: Transform3D) -> void:
	_spawn_transform = recovery_transform
	reset_to_spawn()


func wheel_pose(index: int) -> Transform3D:
	var wheel := _wheels[index]
	var wheel_basis := Basis(Vector3.UP, wheel.steer) * Basis(Vector3.RIGHT, -wheel.spin)
	var hub: Vector3 = WHEEL_OFFSETS[index] + Vector3.DOWN * wheel.suspension_length
	return Transform3D(wheel_basis, hub)


func wheel_slip_speed(index: int) -> float:
	return _wheels[index].slip_speed


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if player_controlled:
		_read_input()
	if _reset_requested:
		_reset_requested = false
		state.transform = _spawn_transform
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		grounded_wheels = 0
		brake_lights_on = false
		shift_request = 0
		for wheel in _wheels:
			wheel.omega = 0.0
			wheel.slip_speed = 0.0
			wheel.spin = 0.0
			wheel.steer = 0.0
			wheel.suspension_length = REST_LENGTH + TRAVEL
		powertrain.reset()
		recovered.emit(state.transform.origin)
		return

	var speed := state.linear_velocity.dot(-state.transform.basis.z)
	var max_steer := lerpf(0.53, 0.14, clampf(absf(speed) / 42.0, 0.0, 1.0))
	grounded_wheels = 0
	for index in _wheels.size():
		var angle := steering * max_steer if index < 2 else 0.0
		_sample_contact(state, _wheels[index], WHEEL_OFFSETS[index], angle)

	var drive_throttle := clampf(throttle, 0.0, 1.0)
	var service_brake := clampf(brake, 0.0, 1.0)
	if not drive_enabled:
		drive_throttle = 0.0
		service_brake = 1.0
		shift_request = 0
	var reverse_selected := powertrain.gear < 0
	var reverse_requested := reverse_selected
	# Automatic pedal direction selection is only a player aid. AI and test
	# drivers retain independent throttle/brake commands at every speed.
	if drive_enabled and player_controlled and powertrain.automatic:
		if drive_throttle > 0.01 and speed > -0.7:
			reverse_requested = false
		elif service_brake > 0.01 and speed < 0.7:
			reverse_requested = true
		if reverse_selected and reverse_requested and drive_throttle < 0.01:
			drive_throttle = service_brake
			service_brake = 0.0
		elif reverse_selected and speed < -0.7 and drive_throttle > 0.01:
			service_brake = maxf(service_brake, drive_throttle)
			drive_throttle = 0.0
		elif reverse_selected:
			drive_throttle = 0.0

	brake_lights_on = service_brake > 0.10
	var front_fraction := clampf(powertrain.spec.front_torque_fraction, 0.0, 1.0)
	var front_omega := (_wheels[0].omega + _wheels[1].omega) * 0.5
	var rear_omega := (_wheels[2].omega + _wheels[3].omega) * 0.5
	var driven_omega := lerpf(rear_omega, front_omega, front_fraction)
	var axle_torque := powertrain.step(
		state.step, drive_throttle, driven_omega, speed, shift_request,
		drive_enabled and nitrous_requested, reverse_requested
	)
	shift_request = 0

	var engine_brake_per_wheel := 0.5 * powertrain.engine_brake_torque
	_apply_axle(
		state, 0, axle_torque * front_fraction,
		service_brake * FRONT_BRAKE_TORQUE * _brake_multiplier
			+ engine_brake_per_wheel * front_fraction, 0.0
	)
	_apply_axle(
		state, 2, axle_torque * (1.0 - front_fraction),
		service_brake * REAR_BRAKE_TORQUE * _brake_multiplier
			+ engine_brake_per_wheel * (1.0 - front_fraction),
		clampf(handbrake, 0.0, 1.0)
	)
	for wheel in _wheels:
		wheel.spin = fposmod(wheel.spin + wheel.omega * state.step, TAU)
	state.apply_central_force(-state.linear_velocity * (12.0 + 0.44 * state.linear_velocity.length()))


func _read_input() -> void:
	throttle = Input.get_action_strength("drive_throttle")
	brake = Input.get_action_strength("drive_brake")
	steering = Input.get_axis("drive_right", "drive_left")
	handbrake = Input.get_action_strength("drive_handbrake")
	nitrous_requested = Input.is_action_pressed("drive_nitrous")
	shift_request = int(Input.is_action_just_pressed("drive_shift_up"))
	shift_request -= int(Input.is_action_just_pressed("drive_shift_down"))
	if Input.is_action_just_pressed("drive_toggle_transmission"):
		powertrain.automatic = not powertrain.automatic
	if Input.is_action_just_pressed("drive_reset"):
		reset_to_spawn()


func _sample_contact(
	state: PhysicsDirectBodyState3D, wheel: Wheel, mount: Vector3, steering_angle: float
) -> void:
	wheel.load = 0.0
	wheel.slip_speed = 0.0
	wheel.suspension_length = REST_LENGTH + TRAVEL
	wheel.steer = steering_angle
	var up := state.transform.basis.y
	var origin := state.transform * mount
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin - up * (REST_LENGTH + TRAVEL + RADIUS), GROUND_MASK, [get_rid()]
	)
	var contact := state.get_space_state().intersect_ray(query)
	if contact.is_empty():
		return

	var normal: Vector3 = contact.normal
	var alignment := up.dot(normal)
	if alignment < 0.35:
		return

	wheel.point = contact.position
	wheel.normal = normal
	wheel.forward = (-state.transform.basis.z).rotated(up, steering_angle).slide(normal).normalized()
	var right := wheel.forward.cross(normal)
	var arm := wheel.point - state.transform.origin
	var velocity := state.linear_velocity + state.angular_velocity.cross(arm - state.center_of_mass)
	var compression := REST_LENGTH + RADIUS - origin.distance_to(wheel.point)
	compression = clampf(compression, -TRAVEL, TRAVEL)
	wheel.suspension_length = REST_LENGTH - compression
	wheel.load = maxf(0.0, compression * SPRING_RATE - velocity.dot(up) * DAMPER_RATE) * alignment
	wheel.longitudinal_speed = velocity.dot(wheel.forward)
	wheel.lateral_speed = velocity.dot(right)
	if wheel.load > 0.0:
		grounded_wheels += 1


func _apply_axle(
	state: PhysicsDirectBodyState3D, first_index: int, torque: float, brake_torque: float,
	lock_strength: float
) -> void:
	var left := _wheels[first_index]
	var right := _wheels[first_index + 1]
	var axle_load := left.load + right.load
	var left_share := 0.5
	if axle_load > 0.0:
		left_share = lerpf(0.5, left.load / axle_load, powertrain.spec.limited_slip)
	brake_torque += lock_strength * 3600.0
	_apply_wheel(state, left, torque * left_share, brake_torque)
	_apply_wheel(state, right, torque * (1.0 - left_share), brake_torque)


func _apply_wheel(
	state: PhysicsDirectBodyState3D, wheel: Wheel, drive_torque: float, brake_torque: float
) -> void:
	var rotor_step := state.step / WHEEL_INERTIA
	wheel.omega += drive_torque * rotor_step
	wheel.omega = move_toward(wheel.omega, 0.0, (brake_torque + 1.8) * rotor_step)
	if wheel.load <= 0.0:
		wheel.omega *= exp(-0.18 * state.step)
		return

	var slip := wheel.omega * RADIUS - wheel.longitudinal_speed
	wheel.slip_speed = Vector2(slip, wheel.lateral_speed).length()
	# Implicit wheel response prevents a stiff tyre from reversing wheel
	# rotation every physics tick. Saturation shares grip across both axes.
	var contact_response := 1.0 + LONGITUDINAL_STIFFNESS * RADIUS * RADIUS * rotor_step
	var longitudinal_force := LONGITUDINAL_STIFFNESS * slip / contact_response
	var lateral_force := -wheel.lateral_speed * LATERAL_STIFFNESS
	var sliding_grip := lerpf(1.0, 0.72, smoothstep(1.0, 10.0, absf(slip)))
	var tyre_forces := Vector2(longitudinal_force, lateral_force)
	tyre_forces = tyre_forces.limit_length(wheel.load * tyre_grip * sliding_grip)

	wheel.omega -= tyre_forces.x * RADIUS * rotor_step
	var right := wheel.forward.cross(wheel.normal)
	var force := wheel.normal * wheel.load + wheel.forward * tyre_forces.x + right * tyre_forces.y
	state.apply_force(force, wheel.point - state.transform.origin)
