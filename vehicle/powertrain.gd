extends RefCounted
## Converts pedal input and driven-wheel speed into signed axle torque.

const DrivetrainSpec = preload("res://vehicle/drivetrain_spec.gd")

const DIRECTION_CHANGE_SPEED := 1.0
const ENGINE_RESPONSE := 14.0
const RPM_PER_RADIAN_PER_SECOND := 60.0 / TAU

var spec: DrivetrainSpec
var engine_rpm: float
var gear := 1
var automatic := true:
	set(value):
		if automatic != value:
			_queued_shift = 0
		automatic = value
var nitrous_charge := 1.0
var boost_active := false
## Aggregate deceleration torque. Apply it against each driven wheel's rotation.
var engine_brake_torque := 0.0

var _shift_remaining := 0.0
var _queued_shift := 0


func _init(configuration: DrivetrainSpec = null) -> void:
	spec = configuration if configuration != null else DrivetrainSpec.new()
	reset()


func reset() -> void:
	gear = mini(1, spec.forward_ratios.size())
	engine_rpm = spec.idle_rpm
	nitrous_charge = 1.0
	boost_active = false
	engine_brake_torque = 0.0
	_shift_remaining = 0.0
	_queued_shift = 0


## Wheel omega is in radians per second and forward speed is in metres per second.
## Positive torque accelerates forward. The caller distributes it across the wheels.
func step(
	delta: float,
	throttle: float,
	driven_wheel_omega: float,
	forward_speed: float,
	shift_request: int = 0,
	boost_requested: bool = false,
	automatic_reverse: bool = false,
) -> float:
	throttle = clampf(throttle, 0.0, 1.0)
	_shift_remaining = maxf(0.0, _shift_remaining - delta)
	boost_active = false
	engine_brake_torque = 0.0
	if not automatic and shift_request != 0:
		_queued_shift = signi(shift_request)
	if _shift_remaining == 0.0:
		if automatic:
			_update_auto_gear(throttle, driven_wheel_omega, forward_speed, automatic_reverse)
		elif _queued_shift != 0:
			var requested_gear := clampi(gear + _queued_shift, -1, spec.forward_ratios.size())
			_queued_shift = 0
			_try_shift(requested_gear, driven_wheel_omega, forward_speed)

	var linked_rpm := _coupled_rpm(gear, driven_wheel_omega)
	var target_rpm := maxf(linked_rpm, lerpf(spec.idle_rpm, spec.launch_rpm, throttle))
	if gear == 0:
		target_rpm = lerpf(spec.idle_rpm, spec.redline_rpm, throttle)
	engine_rpm = lerpf(
		engine_rpm,
		clampf(target_rpm, spec.idle_rpm, spec.redline_rpm),
		1.0 - exp(-ENGINE_RESPONSE * delta),
	)
	if gear == 0 or _shift_remaining > 0.0:
		return 0.0

	var ratio := _gear_ratio(gear)
	var torque_multiplier := ratio * spec.final_drive * spec.driveline_efficiency
	if throttle <= 0.0:
		var clutch_engagement := smoothstep(spec.idle_rpm, spec.idle_rpm * 1.8, linked_rpm)
		engine_brake_torque = absf(torque_multiplier) * spec.closed_throttle_drag * clutch_engagement
		return 0.0

	var normalized_rpm := engine_rpm / spec.redline_rpm
	var torque_fraction := 1.0
	if spec.torque_curve != null:
		torque_fraction = maxf(0.0, spec.torque_curve.sample_baked(normalized_rpm))
	var limiter := 1.0 - smoothstep(spec.redline_rpm * 0.965, spec.redline_rpm, linked_rpm)
	var axle_torque := spec.peak_torque * torque_fraction * throttle * torque_multiplier * limiter
	if boost_requested and gear > 0 and axle_torque > 0.0 and throttle >= 0.5 and delta > 0.0:
		var frame_charge := delta / maxf(0.1, spec.nitrous_duration)
		var used_charge := minf(nitrous_charge, frame_charge)
		axle_torque *= 1.0 + spec.nitrous_torque_bonus * used_charge / frame_charge
		nitrous_charge -= used_charge
		boost_active = used_charge > 0.0
	return axle_torque


func _update_auto_gear(
	throttle: float, wheel_omega: float, forward_speed: float, requested_reverse: bool
) -> void:
	var gear_count := spec.forward_ratios.size()
	if requested_reverse:
		_try_shift(-1, wheel_omega, forward_speed)
		return
	if gear <= 0:
		_try_shift(mini(1, gear_count), wheel_omega, forward_speed)
		return

	var rpm := _coupled_rpm(gear, wheel_omega)
	var upshift_rpm := spec.redline_rpm * lerpf(0.55, 0.945, throttle)
	if gear < gear_count and rpm >= upshift_rpm:
		_try_shift(gear + 1, wheel_omega, forward_speed)
	elif gear > 1:
		var downshift_rpm := spec.redline_rpm * lerpf(0.25, 0.47, throttle)
		var lower_gear_rpm := _coupled_rpm(gear - 1, wheel_omega)
		if rpm < downshift_rpm and lower_gear_rpm < upshift_rpm * 0.88:
			_try_shift(gear - 1, wheel_omega, forward_speed)


func _try_shift(requested_gear: int, wheel_omega: float, forward_speed: float) -> void:
	if requested_gear == gear:
		return
	if requested_gear < 0 and forward_speed > DIRECTION_CHANGE_SPEED:
		return
	if requested_gear > 0 and gear <= 0 and forward_speed < -DIRECTION_CHANGE_SPEED:
		return
	if _coupled_rpm(requested_gear, wheel_omega) >= spec.redline_rpm:
		return
	gear = requested_gear
	_shift_remaining = spec.shift_duration


func _coupled_rpm(selected_gear: int, wheel_omega: float) -> float:
	var ratio := absf(_gear_ratio(selected_gear))
	return absf(wheel_omega) * ratio * spec.final_drive * RPM_PER_RADIAN_PER_SECOND


func _gear_ratio(selected_gear: int) -> float:
	if selected_gear < 0:
		return -spec.reverse_ratio
	if selected_gear == 0:
		return 0.0
	return spec.forward_ratios[selected_gear - 1]
