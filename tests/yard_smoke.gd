extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const Car = preload("res://vehicle/car.gd")
const Events = preload("res://career/harbor_events.gd")
const Profile = preload("res://garage/profile.gd")
const Session = preload("res://races/race_session.gd")
const Records = preload("res://time_trial/records.gd")

const YARD_APPROACH := Vector3(-140.0, 0.85, 180.0)
const QUALIFIER_REWARD := 650
const CUP_REWARD := 1200
const RIVAL_HEAD_START := 29.0

var _profile_path: String
var _records_path: String
var _passed := 0
var _failed := 0
var _vehicle_contacts := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var run_id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_profile_path = "user://yard_smoke_%s.json" % run_id
	_records_path = "user://yard_smoke_%s.cfg" % run_id
	var district = Harbor.instantiate()
	district.profile_path = _profile_path
	district.records_path = _records_path
	root.add_child(district)
	current_scene = district
	var player: Car = district.car
	player.player_controlled = false
	player.max_contacts_reported = 8
	player.contact_monitor = true
	player.body_entered.connect(_on_player_contact)
	await _park_at_yard(player)

	var ready := await _test_unlocks(district)
	if ready:
		var qualified := await _test_qualifier(district)
		if qualified:
			await _test_dockside_cup(district)
	district.queue_free()
	await process_frame
	for path in [_profile_path, _records_path]:
		for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("Yard checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_unlocks(district) -> bool:
	var profile: Profile = district.profile
	await _tap_key(KEY_T)
	await _tap_key(KEY_G)
	_expect(
		not district.in_event and not profile.is_event_unlocked(Events.YARD_QUALIFIER)
			and not profile.is_event_unlocked(Events.DOCKSIDE_CUP)
			and profile.event_history().is_empty() and not FileAccess.file_exists(_profile_path),
		"Both Yard events reject entry at their beacon on a new profile",
		"cash %d, in event %s" % [profile.cash, district.in_event],
	)
	if district.in_event:
		await _tap_key(KEY_ESCAPE)
		return false

	var sprint := profile.record_event(Events.SPRINT, Events.Outcome.FINISHED, 41.0)
	var duel := profile.record_event(Events.DUEL, Events.Outcome.WON, 44.0)
	await _tap_key(KEY_T)
	_expect(
		sprint == Profile.Result.OK and duel == Profile.Result.OK
			and profile.is_event_unlocked(Events.BREAKWATER)
			and not profile.is_event_unlocked(Events.YARD_QUALIFIER) and not district.in_event,
		"Harbor Sprint and Duel results alone cannot enter Yard Qualifier",
		"history %d, cash %d" % [profile.event_history().size(), profile.cash],
	)
	var breakwater := profile.record_event(Events.BREAKWATER, Events.Outcome.FINISHED, 42.0)
	var prior_state := FileAccess.get_file_as_string(_profile_path)
	var early_cup := profile.record_event(Events.DOCKSIDE_CUP, Events.Outcome.WON, 89.0)
	await _tap_key(KEY_G)
	var ready: bool = (
		breakwater == Profile.Result.OK and profile.is_event_unlocked(Events.YARD_QUALIFIER)
		and not profile.is_event_unlocked(Events.DOCKSIDE_CUP) and not district.in_event
		and early_cup == Profile.Result.EVENT_LOCKED and FileAccess.get_file_as_string(_profile_path) == prior_state
	)
	_expect(
		ready,
		"Breakwater opens Yard Qualifier while Cup entry and payout stay locked",
		"cup attempt code %d, cash %d" % [early_cup, profile.cash],
	)
	return ready


func _test_qualifier(district) -> bool:
	var profile: Profile = district.profile
	var cash_before := profile.cash
	await _tap_key(KEY_T)
	var started := await _wait_for_go(district, false)
	_expect(
		started and district.event_id == Events.YARD_QUALIFIER and district.course_id == Events.YARD_QUALIFIER
			and district.session.lap_count == 2 and not district.is_duel,
		"T stages a timed two-lap Yard Qualifier",
		"event %s, laps %d, state %d" % [
			district.event_id, district.session.lap_count, district.session.state,
		],
	)
	if not started:
		return false

	var report := await _drive_event(district, false, false)
	var expected := _lap_sequence(district.route.get_gates().size())
	var timed: bool = district.session.state == Session.State.FINISHED and district.session.completed_laps == 2
	_expect(
		report.player == expected and timed and report.lap_one_hud and report.lap_two_hud
			and report.halfway_unpaid and report.minimum_wheels >= 2,
		"The physical chassis visits both gate sequences and HUD lap counts without an early payout",
		"%.3f s, transitions %s, state %d %s, halfway unpaid %s" % [
			district.session.elapsed, report.player, district.session.state,
			district.session.failure_reason, report.halfway_unpaid,
		],
	)
	_expect(
		_has_two_splits(district.session) and report.last_lap_hud,
		"Interpolated lap times add up to the official Qualifier time and appear in the HUD",
		"splits %s, finish %.3f s" % [district.session.lap_times, district.session.elapsed],
	)
	var record := Records.new(_records_path).best_time(_qualifier_record_key())
	var unlocked := profile.is_event_unlocked(Events.DOCKSIDE_CUP)
	_expect(
		timed and unlocked and profile.has_reward(Events.YARD_QUALIFIER)
			and profile.cash == cash_before + QUALIFIER_REWARD and is_equal_approx(record, district.session.elapsed),
		"Qualifier pays $650 after lap two, saves the official time, and unlocks Dockside Cup",
		"record %.3f s, cup open %s, cash %d" % [record, unlocked, profile.cash],
	)
	await _leave_to_sprint(district)
	return timed and unlocked


func _test_dockside_cup(district) -> void:
	var profile: Profile = district.profile
	var cash_before := profile.cash
	var qualifier_best := Records.new(_records_path).best_time(_qualifier_record_key())
	await _park_at_yard(district.car)
	await _tap_key(KEY_G)
	var started := await _wait_for_go(district, true)
	_expect(
		started and district.event_id == Events.DOCKSIDE_CUP and district.is_duel
			and district.session.lap_count == 2 and district.rival_session.lap_count == 2
			and absf(district.session.elapsed - district.rival_session.elapsed) < 0.05,
		"G starts the two-lap Cup for both physical competitors",
		"player laps %d, rival laps %d, synchronized %s" % [
			district.session.lap_count, district.rival_session.lap_count, started,
		],
	)
	if not started:
		return

	var loss := await _drive_event(district, true, false)
	var expected := _lap_sequence(district.route.get_gates().size())
	var rival_finish: float = district.rival_session.elapsed
	var history := profile.event_history()
	_expect(
		loss.player == expected and loss.rival == expected and loss.halfway_unpaid
			and district.rival_session.state == Session.State.FINISHED and district.session.state == Session.State.FINISHED
			and _has_two_splits(district.rival_session) and _has_two_splits(district.session)
			and district.session.elapsed > rival_finish and district.duel_result == "Lost"
			and profile.cash == cash_before and not profile.has_reward(Events.DOCKSIDE_CUP)
			and history.back().event == Events.DOCKSIDE_CUP and history.back().outcome == Events.Outcome.LOST,
		"Rival crosses both laps before the player and a completed Cup loss earns no cash",
		"rival %.3f s, player %.3f s, rival trace %s, result %s, cash %d" % [
			rival_finish, district.session.elapsed, loss.rival, district.duel_result, profile.cash,
		],
	)

	await _tap_key(KEY_T)
	var restarted := await _wait_for_go(district, true)
	_expect(
		restarted and district.event_id == Events.DOCKSIDE_CUP and district.duel_result.is_empty()
			and district.session.completed_laps == 0 and district.rival_session.completed_laps == 0,
		"T retries the Cup and resets both lap counts",
		"player %d, rival %d, result %s" % [
			district.session.completed_laps, district.rival_session.completed_laps, district.duel_result,
		],
	)
	if not restarted:
		return
	var initial_contacts := _vehicle_contacts
	var win := await _drive_event(district, false, true)
	_expect(
		district.session.state == Session.State.FINISHED and win.player == expected and win.halfway_unpaid
			and district.duel_result == "Won" and _vehicle_contacts == initial_contacts
			and profile.cash == cash_before + CUP_REWARD and profile.has_reward(Events.DOCKSIDE_CUP),
		"Winning both physical Cup laps pays $1200 with a clean pass",
		"%.3f s, rival state %d, result %s, contacts %d, cash %d, state %d %s" % [
			district.session.elapsed, district.rival_session.state, district.duel_result,
			_vehicle_contacts - initial_contacts, profile.cash, district.session.state,
			district.session.failure_reason,
		],
	)
	var loaded := Profile.new(_profile_path)
	var reloaded := loaded.load_profile() == OK
	var saved := loaded.event_history()
	var records := Records.new(_records_path)
	_expect(
		reloaded and loaded.has_reward(Events.YARD_QUALIFIER)
			and loaded.has_reward(Events.DOCKSIDE_CUP) and loaded.cash == cash_before + CUP_REWARD
			and saved.size() >= 2 and saved[-2].event == Events.DOCKSIDE_CUP
			and saved[-2].outcome == Events.Outcome.LOST and saved[-1].event == Events.DOCKSIDE_CUP
			and saved[-1].outcome == Events.Outcome.WON
			and saved[-1].time_ms == roundi(district.session.elapsed * 1000.0)
			and is_equal_approx(records.best_time(_qualifier_record_key()), qualifier_best),
		"Both Cup outcomes reload without rewriting the solo Qualifier record",
		"history %d, paid %s, qualifier %.3f s" % [
			saved.size(), loaded.has_reward(Events.DOCKSIDE_CUP), records.best_time(_qualifier_record_key()),
		],
	)
	var replay := profile.record_event(Events.DOCKSIDE_CUP, Events.Outcome.WON, 90.0)
	_expect(
		replay == Profile.Result.OK and profile.cash == cash_before + CUP_REWARD,
		"A subsequent valid Cup win does not pay another milestone reward",
		"cash %d" % profile.cash,
	)
	await _leave_to_sprint(district)


func _drive_event(district, give_head_start: bool, attack: bool) -> Dictionary:
	var player: Car = district.car
	var course = district.route
	var length: float = course.get_course_length()
	var rival: Car = district.rival_car
	var hud: Label = district.get_node("Overlay/TrialPanel/Trial/Best")
	var report := {
		"player": [],
		"rival": [],
		"lap_one_hud": false,
		"lap_two_hud": false,
		"last_lap_hud": false,
		"halfway_unpaid": false,
		"minimum_wheels": 4,
	}
	var cash_at_go: int = district.profile.cash
	var lane_offset := 4.3 if attack else 0.0
	for tick in 8000:
		_sample_lap(district.session, report.player)
		if is_instance_valid(rival):
			_sample_lap(district.rival_session, report.rival)
		if district.session.state != Session.State.RUNNING:
			break
		report.minimum_wheels = mini(report.minimum_wheels, player.grounded_wheels)
		if district.session.completed_laps == 0:
			report.lap_one_hud = report.lap_one_hud or "Lap 1 / 2" in hud.text
		elif not report.halfway_unpaid:
			report.lap_two_hud = report.lap_two_hud or "Lap 2 / 2" in hud.text
			report.last_lap_hud = report.last_lap_hud or "Last lap" in hud.text
			report.halfway_unpaid = (
				district.profile.cash == cash_at_go and not district.profile.has_reward(district.event_id)
				and (district.is_duel or not FileAccess.file_exists(_records_path))
			)
		if give_head_start and district.session.elapsed < RIVAL_HEAD_START:
			player.brake = 1.0
		else:
			var station: float = course.get_course_station(player.global_position)
			if attack and is_instance_valid(rival):
				var gap: float = (
					(district.session.completed_laps - district.rival_session.completed_laps) * length
					+ station - float(course.get_course_station(rival.global_position))
				)
				if station > 110.0 and gap > 18.0:
					lane_offset = move_toward(lane_offset, 0.0, 0.02)
			_follow_course(player, course, station, lane_offset, attack, district.session.elapsed)
		await physics_frame
	player.throttle = 0.0
	player.brake = 0.0
	player.steering = 0.0
	player.nitrous_requested = false
	return report


func _follow_course(
	player: Car, course, station: float, lane: float, attack: bool, elapsed: float,
) -> void:
	var aim: Transform3D = course.get_course_transform(station + 8.0)
	var to_goal := aim.origin + aim.basis.x * lane - player.global_position
	to_goal.y = 0.0
	var forward := -player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var error := forward.signed_angle_to(to_goal.normalized(), Vector3.UP)
	var straight_speed := 14.0
	if attack:
		straight_speed += 2.0 * (1.0 - smoothstep(28.0, 48.0, station))
	var target_speed := lerpf(straight_speed, 7.0, clampf(absf(error) / 0.65, 0.0, 1.0))
	var speed := player.linear_velocity.dot(forward)
	player.steering = clampf(error * 2.4, -1.0, 1.0)
	player.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
	player.brake = clampf((speed - target_speed) * 0.4, 0.0, 1.0)
	player.nitrous_requested = attack and elapsed < 4.0 and player.throttle > 0.6


func _sample_lap(session: Session, trace: Array) -> void:
	var cursor := Vector2i(session.completed_laps, session.next_gate_index)
	if trace.is_empty() or trace.back() != cursor:
		trace.append(cursor)


func _has_two_splits(session: Session) -> bool:
	var splits := session.lap_times
	return (
		splits.size() == 2 and splits[0] > 15.0 and splits[1] > 15.0
		and absf(splits[0] + splits[1] - session.elapsed) < 0.001
	)


func _lap_sequence(gate_count: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for lap in 2:
		for gate in range(1, gate_count):
			result.append(Vector2i(lap, gate))
		result.append(Vector2i(lap, 0))
	result.append(Vector2i(2, 0))
	return result


func _wait_for_go(district, versus: bool) -> bool:
	for tick in 240:
		if district.session.state == Session.State.RUNNING:
			return not versus or district.rival_session.state == Session.State.RUNNING
		await physics_frame
	return false


func _leave_to_sprint(district) -> void:
	if district.in_event:
		await _tap_key(KEY_ESCAPE)
	_expect(
		not district.in_event and district.event_id.is_empty() and district.course_id == Events.SPRINT
			and district.rival_car == null and district.car.drive_enabled,
		"Leaving Yard restores the default Sprint selection and free roam",
		"event %s, course %s" % [district.event_id, district.course_id],
	)


func _park_at_yard(player: Car) -> void:
	player.recover_at(Transform3D(Basis.looking_at(Vector3.RIGHT), YARD_APPROACH))
	await _ticks(75)


func _qualifier_record_key() -> String:
	var flags := OS.get_cmdline_user_args()
	if "--drive=fwd" in flags:
		return Events.YARD_QUALIFIER + "_fwd"
	if "--drive=awd" in flags:
		return Events.YARD_QUALIFIER + "_awd"
	return Events.YARD_QUALIFIER


func _on_player_contact(other: Node) -> void:
	if other is Car:
		_vehicle_contacts += 1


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
