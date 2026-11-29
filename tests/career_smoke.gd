extends SceneTree

const District = preload("res://district/harbor.tscn")
const Events = preload("res://career/harbor_events.gd")
const Profile = preload("res://garage/profile.gd")
const Session = preload("res://races/race_session.gd")
const Records = preload("res://time_trial/records.gd")

var _qualified := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := "user://career_smoke_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var legacy := JSON.stringify({
		"version": 2, "cash": 1800, "rewarded": [], "active_vehicle": "vesper",
		"vehicles": {"vesper": {"owned": [], "equipped": {}}},
	})
	var file := FileAccess.open(path + ".json", FileAccess.WRITE)
	file.store_string(legacy)
	file.close()

	var district = District.instantiate()
	district.profile_path = path + ".json"
	district.records_path = path + ".cfg"
	root.add_child(district)
	var player = district.car
	player.player_controlled = false
	var profile: Profile = district.profile
	_check(district.profile_load_error == OK and profile.cash == 1800
		and profile.event_history().is_empty() and FileAccess.get_file_as_string(path + ".json") == legacy,
		"An existing v2 save opens with empty history and its original bytes")
	player.recover_at(Transform3D(Basis.IDENTITY, Vector3(-180, 0.85, -155)))
	await _ticks(75)
	await _key(KEY_T)
	_check(not district.in_event and not district.get_node("BreakwaterBeacon").visible,
		"Locked Breakwater rejects entry at its physical start")
	await _key(KEY_J)
	var journal = district.get_node("CareerJournal")
	_check(district.career_open and paused and journal.visible and "Locked until" in journal._milestones.text,
		"J opens the career journal and displays milestones while driving is paused")
	await _key(KEY_ESCAPE)
	_check(not district.career_open and not paused, "Escape resumes free roam")

	var sprint := profile.record_event(Events.SPRINT, Events.Outcome.FINISHED, 46.0)
	var loss := profile.record_event(Events.DUEL, Events.Outcome.LOST, 53.0)
	_check(sprint == Profile.Result.OK and loss == Profile.Result.OK
		and profile.cash == 2300 and not profile.is_event_unlocked(Events.BREAKWATER),
		"Sprint plus a Duel loss keeps Breakwater locked and pays only the Sprint reward")
	var locked := profile.record_event(Events.BREAKWATER, Events.Outcome.FINISHED, 30.0)
	_check(locked == Profile.Result.EVENT_LOCKED and profile.event_history().size() == 2,
		"A locked result cannot award cash or add history")
	var win := profile.record_event(Events.DUEL, Events.Outcome.WON, 44.0)
	await _ticks(2)
	_check(win == Profile.Result.OK and district.get_node("BreakwaterBeacon").visible and profile.cash == 3050,
		"A Duel win unlocks the purple beacon and leaves the wallet ready for the finale")

	await _key(KEY_T)
	_check(district.in_event and district.course_id == Events.BREAKWATER and district.route.get_gates().size() == 8,
		"T stages the distinct eight-gate course")
	await _drive(district)
	var elapsed: float = district.session.elapsed
	var records := Records.new(district.records_path)
	_check(district.session.state == Session.State.FINISHED and records.best_time(Events.BREAKWATER) > 0.0,
		"The chassis completes Breakwater's ordered course in %.3f seconds" % elapsed)
	var loaded := Profile.new(district.profile_path)
	var reloaded := loaded.load_profile() == OK
	var history := loaded.event_history()
	_check(reloaded and loaded.has_reward(Events.BREAKWATER) and loaded.cash == 3950
		and history.size() == 4 and history.back()["time_ms"] == roundi(elapsed * 1000.0),
		"Finale payout and elapsed time survive profile reload")
	var replay := profile.record_event(Events.BREAKWATER, Events.Outcome.FINISHED, 45.0)
	_check(replay == Profile.Result.OK and profile.cash == 3950 and profile.event_history().size() == 5,
		"Repeating a valid finish adds history without paying again")
	await _key(KEY_ESCAPE)
	_check(not district.in_event and district.course_id == Events.SPRINT,
		"Leaving the finale restores the original Sprint route selection")
	await _key(KEY_J)
	_check("3 of 3 milestones complete" in journal._milestones.text
		and "Breakwater Run" in journal._latest.text and "Lost" in journal._latest.text,
		"The journal shows the completed chapter, timed finishes and the Duel loss")
	district.close_career()
	var recorded := true
	for tick in 30:
		recorded = recorded and profile.record_event(Events.BREAKWATER, Events.Outcome.FINISHED, 35.0 + tick) == Profile.Result.OK
	var recent := profile.event_history()
	_check(recorded and recent.size() == Profile.HISTORY_LIMIT and recent.front()["time_ms"] == 41000
		and recent.back()["time_ms"] == 64000 and profile.cash == 3950,
		"The ledger retains the latest 24 finishes without repeating rewards")
	district.queue_free()
	await process_frame
	for suffix: String in [".json", ".json.bak", ".cfg"]:
		var generated := path + suffix
		if FileAccess.file_exists(generated):
			DirAccess.remove_absolute(generated)
	print("Career checks: %d passed, %d failed." % [_qualified, _failed])
	quit(0 if _failed == 0 else 1)


func _drive(district) -> void:
	var car = district.car
	var course = district.route
	var length: float = course.get_course_length()
	for tick in 240:
		if district.session.state == Session.State.RUNNING:
			break
		await physics_frame
	for tick in 4300:
		if district.session.state != Session.State.RUNNING:
			break
		var station: float = course.get_course_station(car.global_position)
		var aim := station + 8.0
		var goal: Transform3D = course.get_course_transform(minf(aim, length))
		var offset: Vector3 = goal.origin - goal.basis.z * maxf(0.0, aim - length) - car.global_position
		offset.y = 0.0
		var direction: Vector3 = -car.global_basis.z
		direction.y = 0.0
		direction = direction.normalized()
		var error := direction.signed_angle_to(offset.normalized(), Vector3.UP)
		var speed: float = car.linear_velocity.dot(direction)
		var target_speed := lerpf(14.0, 7.0, clampf(absf(error) / 0.65, 0.0, 1.0))
		car.steering = clampf(error * 2.4, -1.0, 1.0)
		car.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
		car.brake = clampf((speed - target_speed) * 0.4, 0.0, 1.0)
		await physics_frame


func _key(code: Key) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.physical_keycode = code
	input.pressed = true
	Input.parse_input_event(input)
	await _ticks(3)
	input.pressed = false
	Input.parse_input_event(input)
	await _ticks(3)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		_qualified += 1
		print("PASS ", message)
	else:
		_failed += 1
		printerr("FAIL ", message)
