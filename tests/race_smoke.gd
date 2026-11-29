extends SceneTree

const RaceGate = preload("res://races/race_gate.gd")
const RaceSession = preload("res://races/race_session.gd")
const TimeTrial = preload("res://time_trial/time_trial.tscn")
const Records = preload("res://time_trial/records.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_gate_geometry()
	_test_checkpoint_order()
	_test_lap_count_and_finish_time()
	_test_countdown()
	_test_cancel_and_retry()
	_test_deadline()
	await _test_time_trial_scene()
	print("Race checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_gate_geometry() -> void:
	var pose := Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(4, 1, 7))
	var gate := RaceGate.new(pose, 8.0, 3.0)
	var forward_fraction: float = gate.crossing_fraction(Vector3(1, 1, 10), Vector3(9, 1, 10))
	_expect(
		is_equal_approx(forward_fraction, 0.375),
		"Forward sweep through rotated gate finds the crossing point",
		"fraction %.3f" % forward_fraction,
	)
	var reverse := gate.crossing_fraction(Vector3(9, 1, 10), Vector3(1, 1, 10))
	var parallel := gate.crossing_fraction(Vector3(3, 1, 10), Vector3(3, 1, 6))
	_expect(
		reverse < 0.0 and parallel < 0.0,
		"Reverse and parallel movement leave the checkpoint uncollected",
		"fractions %.3f and %.3f" % [reverse, parallel],
	)
	var wide := gate.crossing_fraction(Vector3(1, 1, 11.3), Vector3(9, 1, 11.3))
	var high := gate.crossing_fraction(Vector3(1, 2.6, 7), Vector3(9, 2.6, 7))
	var low := gate.crossing_fraction(Vector3(1, -0.6, 7), Vector3(9, -0.6, 7))
	_expect(
		wide < 0.0 and high < 0.0 and low < 0.0,
		"Gate bounds reject crossings beyond its side, top, or bottom",
		"fractions %.3f, %.3f, %.3f" % [wide, high, low],
	)


func _test_checkpoint_order() -> void:
	var race := RaceSession.new()
	race.configure(_straight_gates(), 1, 0.0, 0.0)
	race.start(_point(-15))
	race.step(0.1, _point(-22))
	_expect(
		race.next_gate_index == 1 and race.completed_laps == 0,
		"Crossing a later checkpoint cannot skip the expected one",
		"next index %d" % race.next_gate_index,
	)
	race.step(0.1, _point(1))
	race.step(0.1, _point(-22))
	_expect(
		race.next_gate_index == 2 and race.completed_laps == 0,
		"Sweeping two gates in one tick credits only the expected checkpoint",
		"next index %d" % race.next_gate_index,
	)
	race.step(0.1, _point(-23))
	race.step(0.1, _point(-19))
	_expect(
		race.next_gate_index == 2,
		"A checkpoint missed by an overshoot still needs a new forward crossing",
		"next index %d" % race.next_gate_index,
	)
	race.step(0.1, _point(-21))
	_expect(
		race.next_gate_index == 0,
		"Ordering permits the finish gate after the last checkpoint",
		"next index %d" % race.next_gate_index,
	)


func _test_lap_count_and_finish_time() -> void:
	var race := RaceSession.new()
	race.configure(_straight_gates(), 2, 0.0, 0.0)
	race.start(_point(1))
	_drive_fixture_lap(race)
	_expect(
		race.state == RaceSession.State.RUNNING
			and race.completed_laps == 1 and race.next_gate_index == 1,
		"A two-lap session restarts the checkpoint sequence after lap one",
		"laps %d, next index %d" % [race.completed_laps, race.next_gate_index],
	)
	_drive_fixture_lap(race)
	var finish_time: float = race.elapsed
	race.step(3.0, _point(-4))
	_expect(
		race.state == RaceSession.State.FINISHED and race.completed_laps == 2
			and is_equal_approx(finish_time, 7.5) and is_equal_approx(finish_time, race.elapsed),
		"Finish time lands on the swept crossing and remains stable",
		"laps %d, %.3f s" % [race.completed_laps, race.elapsed],
	)


func _test_countdown() -> void:
	var race := RaceSession.new()
	race.configure(_straight_gates(), 1, 0.0, 1.0)
	race.start(_point(1))
	var rejected_start: bool = not race.start(_point(1))
	var rejected_configure: bool = not race.configure(_straight_gates(), 2, 20.0, 0.0)
	race.step(0.35, Vector3(0, 1.5, 1))
	_expect(
		race.state == RaceSession.State.COUNTDOWN and is_equal_approx(race.countdown_remaining, 0.65)
			and is_zero_approx(race.elapsed) and rejected_start and rejected_configure,
		"Countdown keeps race time at zero and rejects concurrent start or configure calls",
		"countdown %.2f s, timer %.2f s" % [race.countdown_remaining, race.elapsed],
	)
	race.step(0.65, _point(1))
	race.step(0.15, _point(1))
	_expect(
		race.state == RaceSession.State.RUNNING and is_equal_approx(race.elapsed, 0.15)
			and not race.start(_point(1)) and not race.configure(_straight_gates(), 2),
		"Race time advances after GO and active runs reject reconfiguration",
		"elapsed %.2f s" % race.elapsed,
	)
	race.reset()
	race.start(_point(1))
	race.step(0.2, Vector3(1.75, 1, 1))
	_expect(
		race.state == RaceSession.State.FAILED and not race.failure_reason.is_empty()
			and is_zero_approx(race.elapsed),
		"Horizontal travel before GO fails the attempt",
		race.failure_reason,
	)


func _test_cancel_and_retry() -> void:
	var race := RaceSession.new()
	var too_short: Array[RaceGate] = [RaceGate.new(Transform3D.IDENTITY, 8.0, 3.0)]
	_expect(
		not race.configure(too_short) and not race.start(_point(1)),
		"Invalid gate configuration cannot start a race",
		"one gate",
	)
	race.configure(_straight_gates(), 1, 0.0, 0.0)
	race.start(_point(1))
	race.step(0.5, _point(-11))
	race.invalidate("Test cancellation")
	race.step(1.0, _point(-21))
	_expect(
		race.state == RaceSession.State.FAILED and race.failure_reason == "Test cancellation"
			and race.next_gate_index == 2 and is_equal_approx(race.elapsed, 0.5),
		"Cancellation preserves the reason and stops checkpoint and time updates",
		"reason %s, next index %d, elapsed %.2f s" % [
			race.failure_reason, race.next_gate_index, race.elapsed,
		],
	)
	race.reset()
	_expect(
		race.state == RaceSession.State.READY and race.failure_reason.is_empty()
			and race.start(_point(1)) and is_zero_approx(race.elapsed) and race.next_gate_index == 1,
		"Reset clears an invalidated attempt and starts from the first checkpoint",
		"next index %d, elapsed %.2f s" % [race.next_gate_index, race.elapsed],
	)


func _test_deadline() -> void:
	var early := _attempt_deadline_finish(0.75)
	var late := _attempt_deadline_finish(0.85)
	_expect(
		early.state == RaceSession.State.FINISHED and is_equal_approx(early.elapsed, 0.95),
		"A crossing before the deadline counts even if its physics tick ends afterward",
		"finish at %.3f s" % early.elapsed,
	)
	_expect(
		late.state == RaceSession.State.FAILED and is_equal_approx(late.elapsed, 1.0)
			and late.completed_laps == 0,
		"A finish crossing after the deadline fails without awarding a lap",
		"elapsed %.3f s, reason %s" % [late.elapsed, late.failure_reason],
	)


func _straight_gates() -> Array[RaceGate]:
	var gates: Array[RaceGate] = []
	for z in [0.0, -10.0, -20.0]:
		gates.append(RaceGate.new(Transform3D(Basis.IDENTITY, _point(z)), 8.0, 3.0))
	return gates


func _point(z: float) -> Vector3:
	return Vector3(0, 1, z)


func _drive_fixture_lap(race: RaceSession) -> void:
	for z in [-11.0, -21.0, 1.0, -1.0]:
		race.step(1.0, _point(z))


func _attempt_deadline_finish(approach_time: float) -> RaceSession:
	var race := RaceSession.new()
	race.configure(_straight_gates(), 1, 1.0, 0.0)
	race.start(_point(1))
	race.step(0.2, _point(-11))
	race.step(0.2, _point(-21))
	race.step(approach_time - 0.4, _point(1))
	race.step(0.4, _point(-1))
	return race


func _test_time_trial_scene() -> void:
	var trial = TimeTrial.instantiate()
	var records_path := "user://race_smoke_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	trial.records_path = records_path
	trial.profile_path = ""
	root.add_child(trial)
	var car = trial.car
	car.player_controlled = false
	await _ticks(75)
	await _tap_start()
	var first_started := await _wait_for_running(trial.session)
	_expect(
		first_started,
		"Starting from gameplay enters the time trial after countdown",
		"state %d" % trial.session.state,
	)
	car.reset_to_spawn()
	await _ticks(5)
	_expect(
		trial.session.state == RaceSession.State.FAILED and not FileAccess.file_exists(records_path),
		"Reset during an active trial invalidates it without a record",
		"state %d, reason %s" % [trial.session.state, trial.session.failure_reason],
	)
	await _tap_start()
	var retry_started := await _wait_for_running(trial.session)
	_expect(
		retry_started and trial.session.completed_laps == 0 and trial.session.next_gate_index == 1,
		"Starting from a failed attempt stages a fresh trial",
		"state %d, laps %d, next index %d" % [
			trial.session.state, trial.session.completed_laps, trial.session.next_gate_index,
		],
	)
	if retry_started:
		await _test_course_limits(trial, records_path)
		await _tap_start()
		retry_started = await _wait_for_running(trial.session)
		_expect(
			retry_started,
			"An off-course failure can be retried without reloading the scene",
			"state %d" % trial.session.state,
		)
	if retry_started:
		var min_contacts := await _drive_loop(trial)
		_expect(
			trial.session.state == RaceSession.State.FINISHED
				and trial.session.completed_laps == 1 and trial.session.elapsed > 10.0
				and min_contacts >= 2,
			"Physics-driven car completes the authored circuit through every checkpoint",
			"%.2f s, minimum wheel contacts %d, state %d, next index %d, position %s" % [
				trial.session.elapsed, min_contacts, trial.session.state,
				trial.session.next_gate_index, car.global_position,
			],
		)
		var record := ConfigFile.new()
		var loaded := record.load(records_path) == OK
		var record_key := "development_circuit_v1"
		var arguments := OS.get_cmdline_user_args()
		if "--drive=fwd" in arguments:
			record_key += "_fwd"
		elif "--drive=awd" in arguments:
			record_key += "_awd"
		var best: float = record.get_value("best_times", record_key, -1.0)
		_expect(
			loaded and is_equal_approx(best, trial.session.elapsed),
			"Completed race commits its personal best to the save file",
			"saved %.3f s, final %.3f s" % [best, trial.session.elapsed],
		)
		var records := Records.new(records_path)
		var result := records.submit(record_key, trial.session.elapsed + 1.0)
		_expect(
			result == Records.Result.UNCHANGED
				and is_equal_approx(Records.new(records_path).best_time(record_key), best),
			"A slower attempt preserves the best time across fresh loads",
			"existing %.3f s, slower %.3f s" % [best, trial.session.elapsed + 1.0],
		)
	trial.queue_free()
	await process_frame
	if FileAccess.file_exists(records_path):
		DirAccess.remove_absolute(records_path)


func _test_course_limits(trial, records_path: String) -> void:
	var car = trial.car
	var breach_ticks := 0
	for tick in 360:
		if trial.session.state != RaceSession.State.RUNNING:
			break
		var distance: float = trial.route.get_distance_from_course(car.global_position)
		breach_ticks = breach_ticks + 1 if distance > 8.0 else 0
		var forward: Vector3 = -car.global_basis.z
		var heading_error := forward.signed_angle_to(Vector3.RIGHT, Vector3.UP)
		car.steering = clampf(heading_error * 2.4, -1.0, 1.0)
		var speed: float = car.linear_velocity.dot(forward)
		car.throttle = clampf((8.0 - speed) * 0.45, 0.0, 1.0)
		await physics_frame
	car.throttle = 0.0
	car.steering = 0.0
	_expect(
		trial.session.state == RaceSession.State.FAILED and not FileAccess.file_exists(records_path)
			and trial.session.failure_reason == "Course limits exceeded" and breach_ticks in range(74, 78),
		"Sustained driving outside the course limits fails without saving a record",
		"outside for %.3f s, result %s" % [float(breach_ticks) / 60.0, trial.session.failure_reason],
	)


func _drive_loop(trial) -> int:
	var course = trial.route
	var car = trial.car
	var length: float = course.get_course_length()
	var station := 0.0
	var min_contacts := 4
	for tick in 6200:
		if trial.session.state != RaceSession.State.RUNNING:
			break
		var position: Vector3 = car.global_position
		station = _locate_on_course(course, position, station)
		var aim_station := fposmod(station + 8.0, length)
		var goal: Transform3D = course.get_course_transform(aim_station)
		var forward: Vector3 = -car.global_basis.z
		var to_goal := goal.origin - position
		to_goal.y = 0.0
		forward.y = 0.0
		var heading_error := forward.normalized().signed_angle_to(to_goal.normalized(), Vector3.UP)
		car.steering = clampf(heading_error * 2.4, -1.0, 1.0)
		var target_speed := lerpf(15.0, 8.0, clampf(absf(heading_error) / 0.65, 0.0, 1.0))
		var speed: float = car.linear_velocity.dot(forward.normalized())
		car.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
		car.brake = clampf((speed - target_speed) * 0.4, 0.0, 1.0)
		min_contacts = mini(min_contacts, car.grounded_wheels)
		await physics_frame
	car.throttle = 0.0
	car.brake = 1.0
	return min_contacts


func _locate_on_course(course, position: Vector3, station: float) -> float:
	var best_distance := INF
	var best_station := station
	var length: float = course.get_course_length()
	for offset in range(-6, 15):
		var candidate := fposmod(station + float(offset), length)
		var pose: Transform3D = course.get_course_transform(candidate)
		var distance := position.distance_squared_to(pose.origin)
		if distance < best_distance:
			best_distance = distance
			best_station = candidate
	return best_station


func _wait_for_running(race: RaceSession) -> bool:
	for tick in 245:
		if race.state == RaceSession.State.RUNNING:
			return true
		await physics_frame
	return false


func _tap_start() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_T
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event = InputEventKey.new()
	event.physical_keycode = KEY_T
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
