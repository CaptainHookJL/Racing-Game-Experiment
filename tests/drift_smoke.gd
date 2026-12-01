extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const Car = preload("res://vehicle/car.gd")
const Events = preload("res://career/harbor_events.gd")
const Profile = preload("res://garage/profile.gd")
const Session = preload("res://races/race_session.gd")
const Score = preload("res://races/drift_score.gd")

const PHYSICS_STEP := 1.0 / 60.0
const DRIFT_APPROACH := Vector3(-180, 0.85, 20)
const CORNER_STATIONS := [61.0, 174.57, 288.13]
const DRIFT_PAYOUT := 1250

var _profile_path: String
var _records_path: String
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_scorer()
	var run_id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_profile_path = "user://drift_smoke_%s.json" % run_id
	_records_path = "user://drift_smoke_%s.cfg" % run_id
	var district = Harbor.instantiate()
	district.profile_path = _profile_path
	district.records_path = _records_path
	root.add_child(district)
	current_scene = district
	var player: Car = district.car
	player.player_controlled = false
	player.recover_at(Transform3D(Basis.IDENTITY, DRIFT_APPROACH))
	await _ticks(75)
	var unlocked := await _test_unlock(district)
	if unlocked:
		await _test_actual_drives(district)
	district.queue_free()
	await process_frame
	for path in [_profile_path, _records_path]:
		for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("Drift checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_scorer() -> void:
	var score := Score.new()
	var invalid_samples := [
		[13.0, 0.0, 4, 0.2],
		[5.0, 3.0, 4, 0.06],
		[13.0, 5.0, 2, 0.2],
		[-13.0, 5.0, 4, 0.2],
		[13.0, 5.0, 4, 0.0],
	]
	var invalid_points := 0
	for sample in invalid_samples:
		score.reset()
		_feed_samples(score, 30, 0.0, sample[0], sample[1], sample[2], sample[3])
		invalid_points += score.bank_sector()
	_expect(
		invalid_points == 0,
		"Straight, slow, airborne, reverse, and zero-progress samples cannot earn drift points",
		"%d points across invalid cases" % invalid_points,
	)

	score.reset()
	_feed_samples(score, 12, 0.0)
	var short_slide := score.bank_sector()
	_expect(short_slide == 0, "A momentary slide ends before the minimum duration", "banked %d" % short_slide)

	score.reset()
	var station := _feed_samples(score, 35, 0.0)
	var first_pending := score.pending
	_expect(
		score.is_scoring and score.score == 0 and first_pending > 10.0,
		"Sustained valid slip over new distance builds pending points",
		"slip %.1f°, pending %.1f" % [score.slip_degrees, first_pending],
	)
	station = _feed_samples(score, 30, station, 13.0, 5.0, 4, -0.2)
	station = _feed_samples(score, 30, station)
	_expect(
		is_equal_approx(score.pending, first_pending),
		"Reversing and sliding back over the same stations earns no repeat points",
		"before %.1f, after %.1f" % [first_pending, score.pending],
	)
	var paid := score.bank_sector()
	_expect(
		paid == roundi(first_pending) and score.score == paid and is_zero_approx(score.pending),
		"Crossing a sector awards pending points once",
		"sector %d, total %d" % [paid, score.score],
	)
	station = _feed_samples(score, 35, station)
	var before_spin := score.pending
	station += 0.2
	score.step(PHYSICS_STEP, 4.0, 12.0, 4, station, true)
	_expect(
		before_spin > 10.0 and is_zero_approx(score.pending) and score.score == paid,
		"A spin discards pending points and preserves earlier banked points",
		"discarded %.1f, banked %d" % [before_spin, score.score],
	)
	station = _feed_samples(score, 35, station)
	var before_jump := score.pending
	station += 20.0
	score.step(PHYSICS_STEP, 13.0, 5.0, 4, station, true)
	var jump_rejected := is_zero_approx(score.pending)
	station = _feed_samples(score, 35, station)
	var before_penalty := score.pending
	score.penalize()
	_expect(
		before_jump > 10.0 and jump_rejected and before_penalty > 10.0
			and is_zero_approx(score.pending) and score.score == paid and not score.is_scoring,
		"A position discontinuity and an explicit course penalty cannot bank pending points",
		"discarded %.1f and %.1f, kept %d" % [before_jump, before_penalty, score.score],
	)


func _feed_samples(
	score: Score, ticks: int, station: float, forward := 13.0, lateral := 5.0,
	wheels := 4, increment := 0.2,
) -> float:
	for tick in ticks:
		score.step(PHYSICS_STEP, forward, lateral, wheels, station, true)
		station += increment
	return station - increment


func _test_unlock(district) -> bool:
	var profile: Profile = district.profile
	await _tap_key(KEY_T)
	_expect(
		not district.in_event and not profile.is_event_unlocked(Events.DRIFT)
			and not FileAccess.file_exists(_profile_path),
		"Starting at the Neon Drift beacon on a fresh profile leaves it locked",
		"cash %d, event %s" % [profile.cash, district.event_id],
	)
	var built := (
		profile.record_event(Events.SPRINT, Events.Outcome.FINISHED, 41.0) == Profile.Result.OK
		and profile.record_event(Events.DUEL, Events.Outcome.WON, 44.0) == Profile.Result.OK
		and profile.record_event(Events.BREAKWATER, Events.Outcome.FINISHED, 33.0) == Profile.Result.OK
		and profile.record_event(Events.YARD_QUALIFIER, Events.Outcome.FINISHED, 76.0) == Profile.Result.OK
		and profile.record_event(Events.DOCKSIDE_CUP, Events.Outcome.LOST, 102.0) == Profile.Result.OK
	)
	var early_result := profile.record_event(Events.DRIFT, Events.Outcome.FINISHED, 31.0, Events.DRIFT_GOAL)
	await _tap_key(KEY_T)
	_expect(
		built and early_result == Profile.Result.EVENT_LOCKED and not district.in_event
			and not profile.is_event_unlocked(Events.DRIFT),
		"Completing but losing Dockside Cup does not unlock Neon Drift",
		"attempt code %d, cash %d" % [early_result, profile.cash],
	)
	var win := profile.record_event(Events.DOCKSIDE_CUP, Events.Outcome.WON, 77.0)
	var unlocked := win == Profile.Result.OK and profile.is_event_unlocked(Events.DRIFT)
	_expect(unlocked, "A Dockside Cup win opens Neon Drift", "cash %d" % profile.cash)
	var paid_state := FileAccess.get_file_as_string(_profile_path)
	var scoreless_award := profile.award_once(Events.DRIFT)
	var invalid_finish := profile.record_event(
		Events.DRIFT, Events.Outcome.FINISHED, 31.0, Events.DRIFT_GOAL - 1,
	)
	_expect(
		scoreless_award == Profile.Result.INVALID_RESULT and invalid_finish == Profile.Result.INVALID_RESULT
			and FileAccess.get_file_as_string(_profile_path) == paid_state and not profile.has_reward(Events.DRIFT),
		"An unlocked event still rejects a scoreless award or a below-target qualified result",
		"award code %d, finish code %d" % [scoreless_award, invalid_finish],
	)
	return unlocked


func _test_actual_drives(district) -> void:
	var profile: Profile = district.profile
	var cash_before := profile.cash
	await _tap_key(KEY_T)
	var started := await _wait_for_go(district)
	_expect(
		started and district.event_id == Events.DRIFT and not district.is_duel
			and district.drift.score == 0 and district.drift.pending == 0.0,
		"T stages the unlocked timed drift route with a clean score",
		"event %s, state %d, target %d" % [
			district.event_id, district.session.state, Events.DRIFT_GOAL,
		],
	)
	if not started:
		return

	var ordinary := await _drive_course(district, false)
	var low_points: int = district.drift.score
	var low_history := profile.event_history()
	_expect(
		district.session.state == Session.State.FINISHED and ordinary.gates == _expected_gates(district)
			and district.drift_result == "Target missed" and low_points < Events.DRIFT_GOAL
			and profile.cash == cash_before and not profile.has_reward(Events.DRIFT)
			and low_history.back().event == Events.DRIFT
			and low_history.back().outcome == Events.Outcome.TARGET_MISSED
			and low_history.back().points == low_points
			and profile.best_drift_score(district.car.vehicle_id) == low_points
			and not FileAccess.file_exists(_records_path),
		"An ordinary full route finish misses the point target and earns no payout or timed record",
		"%.3f s, points %d, result %s, gate trace %s" % [
			district.session.elapsed, low_points, district.drift_result, ordinary.gates,
		],
	)

	await _tap_key(KEY_T)
	var retried := await _wait_for_go(district)
	_expect(
		retried and district.drift.score == 0 and district.drift.pending == 0.0
			and district.drift_result.is_empty() and district.session.next_gate_index == 1,
		"T retries Neon Drift and resets score, result, and gate order",
		"score %d, pending %.1f, state %d" % [
			district.drift.score, district.drift.pending, district.session.state,
		],
	)
	if not retried:
		return

	var sliding := await _drive_course(district, true)
	var points: int = district.drift.score
	var history := profile.event_history()
	_expect(
		district.session.state == Session.State.FINISHED and sliding.gates == _expected_gates(district)
			and district.drift_result == "Qualified" and points >= Events.DRIFT_GOAL
			and sliding.impulses == 3 and sliding.scoring_ticks >= 24 and sliding.minimum_wheels >= 2
			and sliding.sectors.size() >= 3 and profile.cash == cash_before + DRIFT_PAYOUT,
		"Three physical handbrake entries bank qualifying points and earn the first reward",
		"%d points in %.3f s, sectors %s, scored %.2f s, peak %.1f°, deviation %.2f m, %s" % [
			points, district.session.elapsed, sliding.sectors, sliding.scoring_ticks * PHYSICS_STEP,
			sliding.peak_angle, sliding.maximum_deviation, district.drift_result,
		],
	)
	var saved := Profile.new(_profile_path)
	var loaded := saved.load_profile() == OK
	_expect(
		loaded and saved.has_reward(Events.DRIFT) and saved.cash == cash_before + DRIFT_PAYOUT
			and saved.best_drift_score(district.car.vehicle_id) == points
			and saved.best_drift_score("lantern") == 0 and history.back().points == points
			and saved.event_history().back().outcome == Events.Outcome.FINISHED
			and not FileAccess.file_exists(_records_path),
		"The per-car score, qualified result, and reward reload without a time-trial record",
		"saved points %d, cash %d" % [saved.best_drift_score(district.car.vehicle_id), saved.cash],
	)
	var replay := profile.record_event(Events.DRIFT, Events.Outcome.FINISHED, district.session.elapsed, points)
	_expect(
		replay == Profile.Result.OK and profile.cash == cash_before + DRIFT_PAYOUT,
		"A subsequent valid score adds no duplicate first-finish payout",
		"cash %d" % profile.cash,
	)
	await _test_contact_penalty(district)
	if district.in_event:
		await _tap_key(KEY_ESCAPE)
	_expect(
		not district.in_event and district.event_id.is_empty() and district.course_id == Events.SPRINT
			and district.car.drive_enabled,
		"Leaving Neon Drift restores the default Sprint and free roam",
		"next course %s" % district.course_id,
	)


func _test_contact_penalty(district) -> void:
	var before := FileAccess.get_file_as_string(_profile_path)
	await _tap_key(KEY_T)
	var started := await _wait_for_go(district)
	if not started:
		_expect(false, "Physical barrier contact cancels unbanked points", "retry failed")
		return

	var barrier := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12.0, 1.10, 0.6)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	barrier.add_child(collider)
	barrier.transform = district.route.get_course_transform(92.0).translated(Vector3.UP * 0.55)
	district.add_child(barrier)
	var report := await _drive_course(district, true, barrier)
	var erased: bool = (
		report.hit_fixture and report.pending_peak > 20.0 and report.maximum_deviation < 1.5
		and district.session.next_gate_index == 2 and district.drift.score == 0
		and is_zero_approx(district.drift.pending)
	)
	barrier.queue_free()
	await _tap_key(KEY_ESCAPE)
	_expect(
		erased and FileAccess.get_file_as_string(_profile_path) == before,
		"Physical barrier contact cancels unbanked points and abandoning leaves the profile unchanged",
		"contact %s, peak unbanked %.1f, nearest route deviation %.2f m" % [
			report.hit_fixture, report.pending_peak, report.maximum_deviation,
		],
	)


func _drive_course(district, drift_attempt: bool, barrier: StaticBody3D = null) -> Dictionary:
	var player: Car = district.car
	var route = district.route
	var length: float = route.get_course_length()
	var impulse_end := 0.0
	var report := {
		"gates": [],
		"sectors": [],
		"impulses": 0,
		"scoring_ticks": 0,
		"minimum_wheels": 4,
		"peak_angle": 0.0,
		"maximum_deviation": 0.0,
		"pending_peak": 0.0,
		"hit_fixture": false,
	}
	var last_bank := 0
	for tick in 5200:
		var gate: int = district.session.next_gate_index
		if report.gates.is_empty() or report.gates.back() != gate:
			report.gates.append(gate)
		if district.drift.score != last_bank:
			report.sectors.append(district.drift.score - last_bank)
			last_bank = district.drift.score
		if district.session.state != Session.State.RUNNING:
			break
		if is_instance_valid(barrier) and player.get_colliding_bodies().has(barrier):
			report.hit_fixture = true
			break
		var station: float = route.get_course_station(player.global_position)
		var impulses: int = report.impulses
		if drift_attempt and impulses < CORNER_STATIONS.size() and station >= CORNER_STATIONS[impulses] + 2.0:
			impulse_end = district.session.elapsed + 0.55
			report.impulses += 1
		var initiating: bool = district.session.elapsed < impulse_end
		var turn_bias := 0.0
		if initiating:
			turn_bias = 0.4 if report.impulses == 3 else -0.4
		report.scoring_ticks += int(district.drift.is_scoring)
		report.minimum_wheels = mini(report.minimum_wheels, player.grounded_wheels)
		report.peak_angle = maxf(report.peak_angle, district.drift.slip_degrees)
		report.maximum_deviation = maxf(report.maximum_deviation, route.get_distance_from_course(player.global_position))
		report.pending_peak = maxf(report.pending_peak, district.drift.pending)
		_drive_toward_course(
			player, route, length, station, turn_bias, 0.45 if initiating else 0.0, drift_attempt,
		)
		await physics_frame
	player.handbrake = 0.0
	player.throttle = 0.0
	player.brake = 0.0
	player.steering = 0.0
	return report


func _drive_toward_course(
	player: Car, route, length: float, station: float, turn_bias: float, handbrake: float, drift_attempt: bool,
) -> void:
	var aim := station + 8.0
	var goal: Transform3D = route.get_course_transform(minf(length, aim))
	var offset := goal.origin - goal.basis.z * maxf(0.0, aim - length) - player.global_position
	offset.y = 0.0
	var forward := -player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var error := forward.signed_angle_to(offset.normalized(), Vector3.UP)
	var speed := player.linear_velocity.dot(forward)
	var straight_speed := 16.0 if drift_attempt else 14.0
	var turn_speed := 14.0 if drift_attempt else 7.0
	var target_speed := lerpf(straight_speed, turn_speed, clampf(absf(error) / 0.65, 0.0, 1.0))
	player.steering = clampf(error * 2.4 + turn_bias, -1.0, 1.0)
	player.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
	player.brake = clampf((speed - target_speed) * 0.4, 0.0, 1.0)
	player.handbrake = handbrake


func _expected_gates(district) -> Array[int]:
	var gates: Array[int] = []
	for index in range(1, district.route.get_gates().size()):
		gates.append(index)
	gates.append(0)
	return gates


func _wait_for_go(district) -> bool:
	for tick in 240:
		if district.session.state == Session.State.RUNNING:
			return true
		await physics_frame
	return false


func _tap_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event = InputEventKey.new()
	event.keycode = code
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
