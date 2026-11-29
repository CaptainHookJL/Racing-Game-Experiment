extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const RaceSession = preload("res://races/race_session.gd")
const Records = preload("res://time_trial/records.gd")

const SPAWN := Vector3(-180, 0.85, 150)
const TRIGGER_RADIUS := 10.0
const STAGING_SPEED := 3.0

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var district = Harbor.instantiate()
	var run_id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var records_path := "user://district_smoke_%s.cfg" % run_id
	var profile_path := "user://district_smoke_%s.json" % run_id
	district.records_path = records_path
	district.profile_path = profile_path
	root.add_child(district)
	current_scene = district
	var car = district.car
	car.player_controlled = false
	await _ticks(90)
	var initial_position: Vector3 = car.global_position
	_expect(
		not district.in_event and car.drive_enabled and car.grounded_wheels == 4
			and initial_position.distance_to(SPAWN) < 0.5,
		"Harbor opens in drivable free roam with four grounded wheels",
		"position %s, contacts %d" % [initial_position, car.grounded_wheels],
	)

	await _tap_key(KEY_T)
	var remote_distance: float = district.get_event_distance()
	_expect(
		not district.in_event and remote_distance > TRIGGER_RADIUS
			and car.global_position.distance_to(initial_position) < 0.1,
		"Starting remotely leaves the car in free roam at its original position",
		"beacon %.2f m away, position %s" % [remote_distance, car.global_position],
	)

	await _approach_beacon(district)
	var moving_distance: float = district.get_event_distance()
	var moving_speed: float = car.linear_velocity.length()
	await _tap_key(KEY_T)
	_expect(
		not district.in_event and moving_distance < TRIGGER_RADIUS and moving_speed > STAGING_SPEED,
		"Driving into range at speed does not allow staging",
		"beacon %.2f m away at %.2f m/s" % [moving_distance, moving_speed],
	)

	car.throttle = 0.0
	car.brake = 1.0
	await _ticks(100)
	car.brake = 0.0
	var stopped_distance: float = district.get_event_distance()
	var stopped_speed: float = car.linear_velocity.length()
	_expect(
		stopped_distance < TRIGGER_RADIUS and stopped_speed < STAGING_SPEED,
		"Driving and braking reaches the event beacon at staging speed",
		"beacon %.2f m away at %.3f m/s" % [stopped_distance, stopped_speed],
	)

	await _tap_key(KEY_T)
	await _ticks(5)
	var staged_position: Vector3 = car.global_position
	var stage_offset: float = staged_position.distance_to(district.route.get_start_transform().origin)
	car.throttle = 1.0
	await _ticks(60)
	car.throttle = 0.0
	_expect(
		district.in_event and district.session.state == RaceSession.State.COUNTDOWN
			and not car.drive_enabled and is_zero_approx(district.session.elapsed)
			and stage_offset < 0.5 and car.global_position.distance_to(staged_position) < 0.4,
		"Staging moves the car to the sprint start and locks throttle during countdown",
		"start offset %.2f m, countdown %.2f s, speed %.2f m/s" % [
			stage_offset, district.session.countdown_remaining, car.linear_velocity.length(),
		],
	)

	var first_started := await _wait_for_go(district.session)
	_expect(
		first_started and car.drive_enabled and district.session.next_gate_index == 1,
		"GO restores driving and arms the first ordered sprint checkpoint",
		"state %d, next index %d" % [district.session.state, district.session.next_gate_index],
	)

	car.reset_to_spawn()
	await _ticks(6)
	_expect(
		district.in_event and district.session.state == RaceSession.State.FAILED
			and not FileAccess.file_exists(records_path),
		"Recovery invalidates an active sprint without awarding a record",
		"state %d, reason %s" % [district.session.state, district.session.failure_reason],
	)

	await _tap_key(KEY_T)
	var retry_started := await _wait_for_go(district.session)
	_expect(
		retry_started and district.session.next_gate_index == 1,
		"Retry stages a fresh attempt after recovery",
		"state %d, next index %d" % [district.session.state, district.session.next_gate_index],
	)

	if retry_started:
		await _test_finish_and_return(district, records_path)
	district.queue_free()
	await process_frame
	for path in [records_path, profile_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("District checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _approach_beacon(district) -> void:
	for tick in 450:
		if district.get_event_distance() < TRIGGER_RADIUS - 1.0:
			break
		district.car.throttle = 1.0
		await physics_frame


func _test_finish_and_return(district, records_path: String) -> void:
	var car = district.car
	var min_contacts := await _drive_sprint(district)
	var distance: float = district.route.get_course_length()
	var finish: Transform3D = district.route.get_course_transform(distance)
	var finish_offset: float = car.global_position.distance_to(finish.origin)
	_expect(
		district.session.state == RaceSession.State.FINISHED and finish_offset < 10.0
			and min_contacts >= 2 and district.session.elapsed > 10.0,
		"Driven chassis clears the full point-to-point sprint in gate order",
		"%.1f m in %.3f s, finish offset %.2f m, min contacts %d, state %d, next index %d" % [
			distance, district.session.elapsed, finish_offset, min_contacts,
			district.session.state, district.session.next_gate_index,
		],
	)
	var key := "harbor_sprint_v1"
	var arguments := OS.get_cmdline_user_args()
	if "--drive=fwd" in arguments:
		key += "_fwd"
	elif "--drive=awd" in arguments:
		key += "_awd"
	var saved_time: float = Records.new(records_path).best_time(key)
	_expect(
		saved_time > 0.0 and is_equal_approx(saved_time, district.session.elapsed),
		"Harbor Sprint finishes by persisting its own personal-best record",
		"saved %.3f s, official %.3f s" % [saved_time, district.session.elapsed],
	)
	car.brake = 0.0
	await _tap_key(KEY_ESCAPE)
	await _ticks(75)
	var return_offset: float = car.global_position.distance_to(finish.origin)
	_expect(
		not district.in_event and car.drive_enabled and district.session.state == RaceSession.State.READY
			and return_offset < 10.0,
		"Leaving the result resumes free roam near the sprint finish",
		"state %d, %.2f m from finish" % [district.session.state, return_offset],
	)
	if not district.in_event:
		await _test_perimeter_collision(car)


func _test_perimeter_collision(car) -> void:
	car.steering = 0.0
	car.throttle = 1.0
	var farthest_z: float = car.global_position.z
	for tick in 480:
		farthest_z = minf(farthest_z, car.global_position.z)
		await physics_frame
	car.throttle = 0.0
	var final_height: float = car.global_position.y
	var final_speed: float = car.linear_velocity.length()
	_expect(
		farthest_z < -195.0 and farthest_z > -200.0
			and final_height > 0.4 and final_speed < 2.0,
		"Free-roam driving reaches the north breakwater and its collision stops the car",
		"farthest z %.2f m, final height %.2f m, speed %.2f m/s" % [
			farthest_z, final_height, final_speed,
		],
	)


func _drive_sprint(district) -> int:
	var course = district.route
	var car = district.car
	var length: float = course.get_course_length()
	var station := 0.0
	var min_contacts := 4
	var max_ticks: int = ceili(district.session.time_limit * 60.0) + 60
	for tick in max_ticks:
		if district.session.state != RaceSession.State.RUNNING:
			break
		var position: Vector3 = car.global_position
		station = _locate_on_course(course, position, station, length)
		var aim_station := station + 8.0
		var goal: Transform3D = course.get_course_transform(minf(aim_station, length))
		# Keep aiming forward after the curve endpoint so the car crosses the finish plane.
		var to_goal := goal.origin - goal.basis.z * maxf(0.0, aim_station - length) - position
		to_goal.y = 0.0
		var forward: Vector3 = -car.global_basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var heading_error := forward.signed_angle_to(to_goal.normalized(), Vector3.UP)
		car.steering = clampf(heading_error * 2.4, -1.0, 1.0)
		var target_speed := lerpf(14.0, 7.0, clampf(absf(heading_error) / 0.65, 0.0, 1.0))
		var speed: float = car.linear_velocity.dot(forward)
		car.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
		car.brake = clampf((speed - target_speed) * 0.4, 0.0, 1.0)
		min_contacts = mini(min_contacts, car.grounded_wheels)
		await physics_frame
	car.throttle = 0.0
	car.brake = 1.0
	return min_contacts


func _locate_on_course(course, position: Vector3, station: float, length: float) -> float:
	var best_distance := INF
	var best_station := station
	for offset in range(-6, 15):
		var candidate := clampf(station + float(offset), 0.0, length)
		var pose: Transform3D = course.get_course_transform(candidate)
		var distance := position.distance_squared_to(pose.origin)
		if distance < best_distance:
			best_distance = distance
			best_station = candidate
	return best_station


func _wait_for_go(session: RaceSession) -> bool:
	for tick in 245:
		if session.state == RaceSession.State.RUNNING:
			return true
		await physics_frame
	return false


func _tap_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()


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
