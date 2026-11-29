extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const Car = preload("res://vehicle/car.gd")
const RaceSession = preload("res://races/race_session.gd")
const Records = preload("res://time_trial/records.gd")
const Events = preload("res://career/harbor_events.gd")
const Profile = preload("res://garage/profile.gd")

const STAGING_POSITION := Vector3(-180.0, 0.85, 120.0)
const HEAD_START_SECONDS := 17.0
const DUEL_ID := "harbor_duel_v1"
const DUEL_REWARD := 750

var _passed := 0
var _failed := 0
var _vehicle_contacts := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var district = Harbor.instantiate()
	var run_id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var records_path := "user://duel_smoke_%s.cfg" % run_id
	var profile_path := "user://duel_smoke_%s.json" % run_id
	var seeded := Records.new(records_path).submit("harbor_sprint_v1", 49.25) == Records.Result.SAVED
	var original_records := FileAccess.get_file_as_string(records_path)
	district.records_path = records_path
	district.profile_path = profile_path
	root.add_child(district)
	current_scene = district
	var initial_cash: int = district.profile.cash

	var player: Car = district.car
	player.player_controlled = false
	player.max_contacts_reported = 8
	player.contact_monitor = true
	player.body_entered.connect(_on_player_contact)
	await _ticks(75)
	await _tap_key(KEY_G)
	_expect(
		not district.in_event and not district.is_duel and district.rival_car == null,
		"The duel cannot be started from outside the event beacon",
		"distance %.2f m" % district.get_event_distance(),
	)

	player.recover_at(Transform3D(Basis.IDENTITY, STAGING_POSITION))
	await _ticks(75)
	await _tap_key(KEY_G)
	await _ticks(10)
	var rival: Car = district.rival_car
	var staged: bool = district.in_event and district.is_duel and is_instance_valid(rival)
	_expect(staged, "G at the event beacon stages Harbor Duel", "staged %s" % staged)
	if staged:
		await _test_shared_countdown(district)
		var started := await _wait_for_go(district)
		_expect(
			started and player.drive_enabled
				and absf(district.session.elapsed - district.rival_session.elapsed) < 0.05,
			"Both cars start evaluating their first gate at the same GO",
			"player %.3f s, rival %.3f s" % [
				district.session.elapsed, district.rival_session.elapsed,
			],
		)
		if started:
			await _test_loss(district)
			_expect(
				district.profile.cash == initial_cash and not district.profile.has_reward(DUEL_ID)
					and district.profile.event_history().size() == 1
					and district.profile.event_history()[0]["outcome"] == Events.Outcome.LOST,
				"Losing the duel does not pay the victory reward",
				"cash %d" % district.profile.cash,
			)
			await _tap_key(KEY_T)
			await _test_win(district)
			var saved_profile := Profile.new(profile_path)
			var loaded := saved_profile.load_profile() == OK
			_expect(
				loaded and saved_profile.has_reward(DUEL_ID)
					and saved_profile.cash == initial_cash + DUEL_REWARD
					and district.profile.cash == saved_profile.cash
					and saved_profile.event_history().size() == 2
					and saved_profile.event_history()[1]["outcome"] == Events.Outcome.WON,
				"Winning the duel pays and persists the configured victory reward",
				"cash %d, saved cash %d" % [district.profile.cash, saved_profile.cash],
			)
			await _tap_key(KEY_ESCAPE)
			await _ticks(60)
			_expect(
				not district.is_duel and not district.in_event and district.rival_car == null
					and player.drive_enabled and district.session.state == RaceSession.State.READY,
				"Leaving a duel clears the opponent and restores free roam",
				"in event %s, state %d" % [district.in_event, district.session.state],
			)
	_expect(
		seeded and FileAccess.get_file_as_string(records_path) == original_records,
		"Duel finishes leave the Sprint personal-best file untouched",
		"saved sprint best %.2f s" % Records.new(records_path).best_time("harbor_sprint_v1"),
	)
	district.queue_free()
	await process_frame
	for path in [records_path, profile_path, profile_path + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("Duel checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_shared_countdown(district) -> void:
	var player: Car = district.car
	var rival: Car = district.rival_car
	var player_start := player.global_position
	var rival_start := rival.global_position
	player.throttle = 1.0
	await _ticks(52)
	player.throttle = 0.0
	var player_travel := _road_distance(player_start, player.global_position)
	var rival_travel := _road_distance(rival_start, rival.global_position)
	var lateral_spacing := _road_distance(player_start, rival_start)
	_expect(
		district.session.state == RaceSession.State.COUNTDOWN
			and district.rival_session.state == RaceSession.State.COUNTDOWN
			and absf(district.session.countdown_remaining - district.rival_session.countdown_remaining) < 0.05
			and district.session.elapsed == 0.0 and district.rival_session.elapsed == 0.0
			and not player.drive_enabled and player_travel < 0.25 and rival_travel < 0.25
			and lateral_spacing >= 3.0,
		"Both cars hold separate lanes through a synchronized countdown",
		"spacing %.2f m, player moved %.3f m, rival moved %.3f m" % [
			lateral_spacing, player_travel, rival_travel,
		],
	)


func _test_loss(district) -> void:
	var rival_gates: Array[int] = [1]
	var observation := {
		"gates": rival_gates,
		"minimum_wheels": 4,
		"finish_error": INF,
		"head_start": 0.0,
	}
	await _drive_player(district, false, observation)
	var rival_time: float = district.rival_session.elapsed
	var expected_order: Array[int] = []
	for index in range(1, district.route.get_gates().size()):
		expected_order.append(index)
	expected_order.append(0)
	_expect(
		district.rival_session.state == RaceSession.State.FINISHED
			and rival_gates == expected_order and observation.finish_error < 7.0
			and observation.minimum_wheels >= 2 and observation.head_start > 90.0,
		"The rival opens a lead and drives the entire ordered route under physics",
		"rival %.3f s, gates %s, head start %.1f m, finish error %.2f m, min contacts %d" % [
			rival_time, rival_gates, observation.head_start, observation.finish_error,
			observation.minimum_wheels,
		],
	)
	_expect(
		district.duel_result == "Lost" and district.session.state == RaceSession.State.FINISHED
			and district.rival_session.state == RaceSession.State.FINISHED
			and district.session.elapsed > rival_time,
		"The later player finish records a loss from the two real crossing times",
		"player %.3f s, rival %.3f s, result %s, state %d %s" % [
			district.session.elapsed, rival_time, district.duel_result,
			district.session.state, district.session.failure_reason,
		],
	)


func _test_win(district) -> void:
	var restarted := await _wait_for_go(district)
	_expect(
		restarted and district.is_duel and district.duel_result.is_empty()
			and district.session.next_gate_index == 1 and district.rival_session.next_gate_index == 1,
		"T retries the duel with both gate sequences and the result reset",
		"player index %d, rival index %d, result %s" % [
			district.session.next_gate_index, district.rival_session.next_gate_index,
			district.duel_result,
		],
	)
	if not restarted:
		return
	var contacts_before := _vehicle_contacts
	await _drive_player(district, true)
	_expect(
		district.duel_result == "Won" and district.session.state == RaceSession.State.FINISHED
			and district.rival_session.state != RaceSession.State.FINISHED
			and _vehicle_contacts == contacts_before,
		"A faster player finish wins before the rival crosses without chassis contact",
		"player %.3f s, rival state %d, result %s, contacts %d, state %d %s" % [
			district.session.elapsed, district.rival_session.state, district.duel_result,
			_vehicle_contacts - contacts_before, district.session.state, district.session.failure_reason,
		],
	)


func _drive_player(district, boost_launch: bool, rival_observation: Dictionary = {}) -> void:
	var route = district.route
	var player: Car = district.car
	var course_length: float = route.get_course_length()
	var finish: Transform3D = route.get_course_transform(course_length)
	var lane_offset := 3.0 if boost_launch else 0.0
	for tick in 5400:
		if district.session.state != RaceSession.State.RUNNING:
			break
		var held: bool = not boost_launch and district.session.elapsed < HEAD_START_SECONDS
		if not rival_observation.is_empty():
			_sample_rival(district, rival_observation, finish, held)
		if held:
			player.brake = 1.0
		else:
			var station: float = route.get_course_station(player.global_position)
			if boost_launch:
				var rival_station: float = route.get_course_station(district.rival_car.global_position)
				if station > rival_station + 13.0:
					lane_offset = move_toward(lane_offset, 0.0, 0.02)
			_follow_route(player, route, course_length, station, lane_offset, boost_launch)
		await physics_frame
	player.nitrous_requested = false
	player.throttle = 0.0
	player.brake = 0.0
	player.steering = 0.0


func _sample_rival(district, observation: Dictionary, finish: Transform3D, player_held: bool) -> void:
	var rival: Car = district.rival_car
	var gate_index: int = district.rival_session.next_gate_index
	if gate_index != observation.gates.back():
		observation.gates.append(gate_index)
	if player_held:
		observation.head_start = district.route.get_course_station(rival.global_position)
	observation.minimum_wheels = mini(observation.minimum_wheels, rival.grounded_wheels)
	if district.rival_session.state == RaceSession.State.FINISHED and is_inf(observation.finish_error):
		observation.finish_error = _road_distance(finish.origin, rival.global_position)


func _follow_route(
	player: Car, route, length: float, station: float, lane_offset: float, faster_launch: bool
) -> void:
	var aim := station + 8.0
	var target: Transform3D = route.get_course_transform(minf(aim, length))
	var to_target := (
		target.origin + target.basis.x * lane_offset
		- target.basis.z * maxf(0.0, aim - length) - player.global_position
	)
	to_target.y = 0.0
	var forward := -player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var heading_error := forward.signed_angle_to(to_target.normalized(), Vector3.UP)
	player.steering = clampf(heading_error * 2.4, -1.0, 1.0)
	var straight_speed := 14.0
	if faster_launch:
		straight_speed += 2.0 * (1.0 - smoothstep(28.0, 43.0, station))
	var speed_target := lerpf(straight_speed, 7.0, clampf(absf(heading_error) / 0.65, 0.0, 1.0))
	var speed := player.linear_velocity.dot(forward)
	player.throttle = clampf((speed_target - speed) * 0.45, 0.0, 1.0)
	player.brake = clampf((speed - speed_target) * 0.4, 0.0, 1.0)
	player.nitrous_requested = faster_launch and station < 25.0 and player.throttle > 0.6


func _wait_for_go(district) -> bool:
	for tick in 245:
		if (
			district.session.state == RaceSession.State.RUNNING
			and district.rival_session.state == RaceSession.State.RUNNING
		):
			return true
		await physics_frame
	return false


func _road_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()


func _on_player_contact(other: Node) -> void:
	if other is Car:
		_vehicle_contacts += 1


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
