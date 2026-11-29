extends SceneTree

const Ground = preload("res://proving_ground.tscn")
const DrivetrainSpec = preload("res://vehicle/drivetrain_spec.gd")
const Powertrain = preload("res://vehicle/powertrain.gd")

var _scene: Node3D
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_neutral_and_manual_shift()
	await _test_automatic_shifts()
	await _test_player_pedals()
	await _test_ratios_and_nitrous()
	await _test_driven_axles()
	await _test_tyre_grip()
	await _test_handbrake()
	await _test_raised_lane()
	await _test_airborne_chassis()
	await _test_recovery()
	_test_shift_interruption()
	_test_buffered_shift()
	_test_engine_braking()
	_test_limiters()
	_test_reverse()
	_test_nitrous_depletion()
	print("Powertrain checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_neutral_and_manual_shift() -> void:
	var car = await _spawn_car()
	car.powertrain.automatic = false
	car.shift_request = -1
	await _ticks(20)
	car.throttle = 1.0
	await _ticks(100)
	var neutral_speed: float = car.linear_velocity.length()
	_expect(
		car.powertrain.gear == 0
			and neutral_speed < 0.2
			and car.powertrain.engine_rpm > car.powertrain.spec.idle_rpm + 500.0,
		"Neutral lets the engine rev without driving the wheels",
		"gear %d, %.2f m/s, %.0f RPM" % [car.powertrain.gear, neutral_speed, car.powertrain.engine_rpm]
	)
	car.shift_request = 1
	await _ticks(80)
	_expect(
		car.powertrain.gear == 1 and car.linear_velocity.dot(Vector3.FORWARD) > 2.0,
		"Manual upshift re-engages drive",
		"gear %d, velocity %s" % [car.powertrain.gear, car.linear_velocity]
	)
	car.shift_request = 1
	await _ticks(20)
	_expect(
		car.powertrain.gear == 2,
		"One manual shift request selects one gear",
		"gear %d" % car.powertrain.gear
	)


func _test_automatic_shifts() -> void:
	var car = await _spawn_car()
	car.throttle = 1.0
	for tick in 540:
		await physics_frame
		if car.powertrain.gear > 1:
			break
	_expect(
		car.powertrain.gear > 1 and car.linear_velocity.dot(Vector3.FORWARD) > 8.0,
		"Automatic transmission upshifts under sustained load",
		"gear %d, velocity %s" % [car.powertrain.gear, car.linear_velocity]
	)
	car.throttle = 0.0
	car.brake = 1.0
	await _ticks(350)
	_expect(
		car.powertrain.gear == 1 and car.linear_velocity.length() < 0.5,
		"Automatic transmission downshifts under braking",
		"gear %d, velocity %s" % [car.powertrain.gear, car.linear_velocity]
	)


func _test_player_pedals() -> void:
	var car = await _spawn_car()
	car.player_controlled = true
	Input.action_press("drive_throttle")
	await _ticks(110)
	Input.action_release("drive_throttle")
	var initial_speed: float = car.linear_velocity.dot(Vector3.FORWARD)
	Input.action_press("drive_brake")
	await _ticks(160)
	Input.action_release("drive_brake")
	var reverse_speed: float = car.linear_velocity.dot(Vector3.BACK)
	var reverse_gear: int = car.powertrain.gear
	Input.action_press("drive_throttle")
	await _ticks(230)
	Input.action_release("drive_throttle")
	var resumed_speed: float = car.linear_velocity.dot(Vector3.FORWARD)
	_expect(
		initial_speed > 3.0 and reverse_gear == -1 and reverse_speed > 2.0
			and car.powertrain.gear > 0 and resumed_speed > 3.0,
		"Player pedal actions drive, brake into reverse, and return to forward",
		"forward %.2f m/s, reverse %.2f m/s in gear %d, forward again %.2f m/s in gear %d" % [
			initial_speed, reverse_speed, reverse_gear, resumed_speed, car.powertrain.gear
		]
	)


func _test_ratios_and_nitrous() -> void:
	var first := await _rolling_drive(1, false)
	var third := await _rolling_drive(3, false)
	var boosted := await _rolling_drive(3, true)
	_expect(
		first.x > third.x + 0.5,
		"First gear accelerates harder than third from the same road speed",
		"first gained %.2f m/s, third gained %.2f m/s" % [first.x, third.x]
	)
	_expect(
		boosted.x > third.x + 0.25 and boosted.y < third.y - 0.02,
		"Nitrous improves acceleration in third gear and consumes charge",
		"normal gained %.2f m/s at %.3f charge, boost gained %.2f m/s at %.3f charge" % [
			third.x, third.y, boosted.x, boosted.y
		]
	)


func _rolling_drive(target_gear: int, boost: bool) -> Vector2:
	var car = await _spawn_car()
	car.powertrain.automatic = false
	for next_gear in range(2, target_gear + 1):
		car.shift_request = 1
		await _ticks(20)
	car.linear_velocity = Vector3.FORWARD * 14.0
	await _ticks(20)
	var start_speed: float = car.linear_velocity.dot(Vector3.FORWARD)
	car.throttle = 1.0
	car.nitrous_requested = boost
	await _ticks(48)
	var speed_gain: float = car.linear_velocity.dot(Vector3.FORWARD) - start_speed
	return Vector2(speed_gain, car.powertrain.nitrous_charge)


func _test_driven_axles() -> void:
	var rear_drive := await _launch_wheel_rotation(0.0)
	var front_drive := await _launch_wheel_rotation(1.0)
	var all_wheel_drive := await _launch_wheel_rotation(0.5)
	_expect(
		rear_drive.y > 0.08 and rear_drive.x < rear_drive.y * 0.25
			and front_drive.x > 0.08 and front_drive.y < front_drive.x * 0.25
			and minf(all_wheel_drive.x, all_wheel_drive.y) > 0.05
			and minf(all_wheel_drive.x, all_wheel_drive.y)
				> maxf(all_wheel_drive.x, all_wheel_drive.y) * 0.75,
		"RWD, FWD, and AWD apply torque to the configured axle or both axles",
		"front/rear rotation in radians, RWD %s, FWD %s, AWD %s" % [
			rear_drive, front_drive, all_wheel_drive
		]
	)


func _launch_wheel_rotation(front_torque_fraction: float) -> Vector2:
	var spec := DrivetrainSpec.new()
	spec.front_torque_fraction = front_torque_fraction
	var car = await _spawn_car(spec)
	car.throttle = 1.0
	await _ticks(4)
	var front: Transform3D = car.wheel_pose(0)
	var rear: Transform3D = car.wheel_pose(2)
	return Vector2(
		front.basis.get_rotation_quaternion().get_angle(),
		rear.basis.get_rotation_quaternion().get_angle()
	)


func _test_tyre_grip() -> void:
	var low_grip := await _grip_launch(0.45)
	var high_grip := await _grip_launch(1.30)
	_expect(
		high_grip > low_grip + 2.0 and low_grip > 2.0,
		"Reduced tyre grip limits launch acceleration",
		"after 2.5 s, low-grip %.2f m/s and high-grip %.2f m/s" % [low_grip, high_grip]
	)


func _grip_launch(grip: float) -> float:
	var car = await _spawn_car()
	car.tyre_grip = grip
	car.throttle = 1.0
	await _ticks(150)
	return car.linear_velocity.dot(Vector3.FORWARD)


func _test_handbrake() -> void:
	var coast_speed := await _rolling_stop(false)
	var handbrake_speed := await _rolling_stop(true)
	_expect(
		handbrake_speed < coast_speed - 1.0,
		"Handbrake slows a rolling chassis independently of the service brake",
		"coast %.2f m/s, handbrake %.2f m/s" % [coast_speed, handbrake_speed]
	)


func _rolling_stop(use_handbrake: bool) -> float:
	var car = await _spawn_car()
	car.linear_velocity = Vector3.FORWARD * 15.0
	await _ticks(20)
	car.handbrake = 1.0 if use_handbrake else 0.0
	await _ticks(60)
	return car.linear_velocity.length()


func _test_raised_lane() -> void:
	const LANE_CENTER := 37.0
	const LANE_EXIT := -126.0
	const TARGET_SPEED := 11.0
	var car = await _spawn_car(null, Vector3(LANE_CENTER, 0.85, -18.0))
	var base_height: float = car.position.y
	var bump_peak := base_height
	var bank_roll := 0.0
	var lowest_height := base_height
	var max_lane_error := 0.0
	var contact_ticks := 0
	var drive_ticks := 0
	for tick in 950:
		var position: Vector3 = car.position
		if position.z < LANE_EXIT:
			break
		var speed: float = car.linear_velocity.dot(-car.global_basis.z)
		car.throttle = clampf((TARGET_SPEED - speed) * 0.3, 0.0, 1.0)
		car.brake = clampf((speed - TARGET_SPEED) * 0.3, 0.0, 1.0)
		var lane_error := position.x - LANE_CENTER
		car.steering = clampf(lane_error * 0.15 - car.global_basis.z.x * 1.3, -0.35, 0.35)
		lowest_height = minf(lowest_height, position.y)
		max_lane_error = maxf(max_lane_error, absf(lane_error))
		if position.z > -44.0 and position.z < -30.0:
			bump_peak = maxf(bump_peak, position.y)
		if position.z > -87.0 and position.z < -75.0:
			bank_roll = maxf(bank_roll, -car.global_basis.y.x)
		contact_ticks += int(car.grounded_wheels >= 2)
		drive_ticks += 1
		await physics_frame
	var contact_fraction := float(contact_ticks) / maxf(1.0, float(drive_ticks))
	_expect(
		car.position.z < LANE_EXIT and max_lane_error < 4.0 and lowest_height > 0.45
			and bump_peak > base_height + 0.10 and bank_roll > 0.04 and contact_fraction > 0.9,
		"Chassis crosses the bump and bank fixtures and clears the raised lane",
		"exit z %.2f m, max lane error %.2f m, min chassis height %.2f m, bump rise %.2f m, bank roll %.1f deg, contact %.1f%%" % [
			car.position.z, max_lane_error, lowest_height, bump_peak - base_height,
			rad_to_deg(asin(clampf(bank_roll, -1.0, 1.0))), contact_fraction * 100.0
		]
	)


func _test_recovery() -> void:
	var car = await _spawn_car()
	var start: Vector3 = car.position
	car.throttle = 1.0
	await _ticks(110)
	var travelled: float = car.position.distance_to(start)
	car.throttle = 0.0
	car.reset_to_spawn()
	await _ticks(90)
	_expect(
		travelled > 3.0 and car.position.distance_to(start) < 0.4
			and car.linear_velocity.length() < 0.2 and car.grounded_wheels == 4,
		"Recovery returns the moving chassis to a settled spawn point",
		"travelled %.2f m, returned to %s, velocity %s" % [travelled, car.position, car.linear_velocity]
	)


func _test_airborne_chassis() -> void:
	var car = await _spawn_car(null, Vector3(0, 4.85, 0), 1)
	car.throttle = 1.0
	await _ticks(20)
	var wheels_in_air: int = car.grounded_wheels
	var air_velocity: Vector3 = car.linear_velocity
	var air_height: float = car.position.y
	car.throttle = 0.0
	await _ticks(150)
	var landing_height: float = car.position.y
	var landing_velocity: Vector3 = car.linear_velocity
	_expect(
		air_height > 2.0 and wheels_in_air == 0 and air_velocity.y < -2.0
			and Vector2(air_velocity.x, air_velocity.z).length() < 0.1
			and car.grounded_wheels == 4 and 0.55 < landing_height and landing_height < 0.80
			and absf(landing_velocity.y) < 0.1,
		"Airborne throttle cannot propel the chassis, and suspension re-engages on landing",
		"in air %.2f m above the floor at velocity %s, landed at %.2f m on %d wheels at velocity %s" % [
			air_height, air_velocity, landing_height, car.grounded_wheels, landing_velocity
		]
	)


func _test_shift_interruption() -> void:
	var box = Powertrain.new()
	box.automatic = false
	var initial: float = box.step(0.1, 1.0, 40.0, 12.8)
	var shifting: float = box.step(1.0 / 60.0, 1.0, 40.0, 12.8, 1)
	var interrupted: float = box.step(box.spec.shift_duration * 0.5, 1.0, 40.0, 12.8)
	var engaged: float = box.step(box.spec.shift_duration, 1.0, 40.0, 12.8)
	_expect(
		initial > 100.0 and shifting == 0.0 and interrupted == 0.0 and engaged > 100.0,
		"Shifting interrupts engine torque until the next gear engages",
		"before %.1f Nm, during %.1f and %.1f Nm, after %.1f Nm" % [
			initial, shifting, interrupted, engaged
		]
	)


func _test_buffered_shift() -> void:
	var box = Powertrain.new()
	box.automatic = false
	var shift_duration: float = box.spec.shift_duration
	box.step(shift_duration, 0.0, 0.0, 0.0, 1)
	box.step(shift_duration * 0.5, 0.0, 0.0, 0.0, 1)
	var pending_gear: int = box.gear
	box.step(shift_duration, 0.0, 0.0, 0.0)
	var queued_gear: int = box.gear
	box.step(shift_duration, 0.0, 0.0, 0.0)
	_expect(
		pending_gear == 2 and queued_gear == 3 and box.gear == 3,
		"A manual tap during a shift is buffered once and applied after interruption",
		"gears during, after and settled %d, %d, %d" % [pending_gear, queued_gear, box.gear]
	)


func _test_engine_braking() -> void:
	var box = Powertrain.new()
	box.automatic = false
	box.step(1.0, 0.0, 40.0, 12.8)
	var in_gear: float = box.engine_brake_torque
	box.step(1.0, 0.0, 40.0, 12.8, -1)
	box.step(1.0, 0.0, 40.0, 12.8)
	_expect(
		in_gear > 50.0 and box.gear == 0 and box.engine_brake_torque == 0.0,
		"Closed-throttle engine drag acts in gear and disconnects in neutral",
		"in gear %.1f Nm and in neutral %.1f Nm" % [in_gear, box.engine_brake_torque]
	)


func _test_limiters() -> void:
	var box = Powertrain.new()
	box.automatic = false
	var first_ratio: float = box.spec.forward_ratios[0] * box.spec.final_drive
	var rpm_to_wheel_rate := TAU / (60.0 * first_ratio)
	var below_limit: float = box.spec.redline_rpm * 0.8 * rpm_to_wheel_rate
	var above_limit: float = box.spec.redline_rpm * 1.15 * rpm_to_wheel_rate
	var torque_below: float = box.step(1.0, 1.0, below_limit, below_limit * 0.32)
	var torque_above: float = box.step(1.0, 1.0, above_limit, above_limit * 0.32)
	_expect(
		torque_below > 100.0 and absf(torque_above) < 0.01
			and box.engine_rpm <= box.spec.redline_rpm,
		"Redline cuts torque when the first-gear wheel speed exceeds the limit",
		"below %.1f Nm, above %.1f Nm, engine %.0f RPM" % [
			torque_below, torque_above, box.engine_rpm
		]
	)
	box.step(1.0, 0.0, 0.0, 0.0, 1)
	box.step(1.0, 0.0, above_limit, above_limit * 0.32, -1)
	_expect(box.gear == 2, "Manual downshift rejects over-rev", "gear %d" % box.gear)


func _test_reverse() -> void:
	var box = Powertrain.new()
	box.step(0.5, 1.0, 40.0, 12.8, 0, false, true)
	_expect(
		box.gear > 0,
		"Automatic reverse request cannot engage at forward road speed",
		"gear %d" % box.gear
	)
	box.step(0.5, 1.0, 0.0, 0.0, 0, false, true)
	var reverse_torque: float = box.step(0.5, 1.0, 0.0, 0.0, 0, false, true)
	_expect(
		box.gear == -1 and reverse_torque < -100.0,
		"Automatic reverse produces signed torque after the chassis stops",
		"gear %d, torque %.1f Nm" % [box.gear, reverse_torque]
	)


func _test_nitrous_depletion() -> void:
	var box = Powertrain.new()
	var baseline: float = box.step(1.0, 1.0, 0.0, 0.0)
	var boosted: float = box.step(box.spec.nitrous_duration, 1.0, 0.0, 0.0, 0, true)
	var depleted: float = box.step(1.0, 1.0, 0.0, 0.0, 0, true)
	_expect(
		boosted > depleted and is_equal_approx(depleted, baseline)
			and is_zero_approx(box.nitrous_charge) and not box.boost_active,
		"Depleted nitrous stops adding torque while the boost command is held",
		"baseline %.1f Nm, boosted %.1f Nm, depleted %.1f Nm, charge %.3f" % [
			baseline, boosted, depleted, box.nitrous_charge
		]
	)


func _spawn_car(
	drivetrain_spec: DrivetrainSpec = null, spawn := Vector3(0, 0.85, 0), settle_ticks := 90
):
	if is_instance_valid(_scene):
		_scene.queue_free()
		await process_frame
	_scene = Ground.instantiate()
	_scene.profile_path = ""
	var car = _scene.get_node("Car")
	car.position = spawn
	car.player_controlled = false
	if drivetrain_spec != null:
		car.drivetrain_spec = drivetrain_spec
	root.add_child(_scene)
	await _ticks(settle_ticks)
	return car


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _expect(condition: bool, label: String, evidence: String) -> void:
	if condition:
		_passed += 1
		print("PASS %s (%s)" % [label, evidence])
	else:
		_failed += 1
		printerr("FAIL %s (%s)" % [label, evidence])
