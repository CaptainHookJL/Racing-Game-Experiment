extends "res://time_trial/time_trial.gd"

const HarborMap = preload("res://district/harbor_map.gd")
const HarborRival = preload("res://races/harbor_rival.gd")
const GarageView = preload("res://garage/garage_view.gd")

const Events = preload("res://career/harbor_events.gd")
const CareerJournal = preload("res://career/journal.gd")
const DriftScore = preload("res://races/drift_score.gd")
const DRIFT_BANK_GATES := [0, 2, 4, 6]

const JOIN_RADIUS := 10.0
const JOIN_SPEED := 3.0
const ROAM_RECOVERY := Transform3D(Basis.IDENTITY, Vector3(-180.0, 0.85, 150.0))

var in_event := false
var event_id := ""
var garage_open := false
var career_open := false
var is_duel := false
var drift := DriftScore.new()
var drift_result := ""
var duel_result := ""
var rival_session := RaceSession.new()
var rival_car: RigidBody3D:
	get:
		return _rival.car

@onready var _sprint_course: Node3D = $Course
@onready var _breakwater_course: Node3D = $BreakwaterCourse
@onready var _drift_course: Node3D = $DriftCourse
@onready var _drift_beacon: Node3D = $DriftBeacon
@onready var _yard_course: Node3D = $YardCourse
@onready var _yard_beacon: Node3D = $YardBeacon
@onready var _breakwater_beacon: Node3D = $BreakwaterBeacon
@onready var _journal: CareerJournal = $CareerJournal
@onready var _event_beacon: Node3D = $EventBeacon
@onready var _garage_beacon: Node3D = $GarageBeacon
@onready var _garage_view: GarageView = $GarageView
@onready var _map_panel: PanelContainer = $Overlay/MapPanel
@onready var _harbor_map: HarborMap = $Overlay/MapPanel/HarborMap
@onready var _rival: HarborRival = $Rival
@onready var _sites := {
	Events.Site.FREIGHT: _event_beacon,
	Events.Site.BREAKWATER: _breakwater_beacon,
	Events.Site.YARD: _yard_beacon,
	Events.Site.DRIFT: _drift_beacon,
}
@onready var _courses := {
	Events.Site.FREIGHT: _sprint_course,
	Events.Site.BREAKWATER: _breakwater_course,
	Events.Site.YARD: _yard_course,
	Events.Site.DRIFT: _drift_course,
}

var _departure := ROAM_RECOVERY
var _rival_off_course_time := 0.0
var _reward_notice := ""


func _ready() -> void:
	super._ready()
	_garage_view.close_requested.connect(close_garage)
	_journal.close_requested.connect(close_career)
	car.max_contacts_reported = maxi(4, car.max_contacts_reported)
	car.contact_monitor = true
	car.body_entered.connect(_on_drift_contact)


func _exit_tree() -> void:
	if garage_open or career_open:
		get_tree().paused = false


func _configure_initial_driving() -> void:
	car.recover_at(ROAM_RECOVERY)
	_update_mode_ui()


func get_event_distance() -> float:
	return _marker_distance(_event_beacon)


func get_garage_distance() -> float:
	return _marker_distance(_garage_beacon)


func open_garage() -> bool:
	if garage_open or career_open or in_event or get_garage_distance() > JOIN_RADIUS or car.linear_velocity.length() > JOIN_SPEED:
		return false
	garage_open = true
	_garage_view.open(profile, profile_load_error)
	get_tree().paused = true
	return true


func close_garage() -> void:
	if not garage_open:
		return
	_garage_view.close()
	garage_open = false
	get_tree().paused = false
	_update_trial_display()


func open_career() -> void:
	if career_open or garage_open or in_event:
		return
	career_open = true
	_journal.open(profile)
	get_tree().paused = true


func close_career() -> void:
	if not career_open:
		return
	_journal.hide()
	career_open = false
	get_tree().paused = false


func get_breakwater_distance() -> float:
	return _marker_distance(_breakwater_beacon)


func get_yard_distance() -> float:
	return _marker_distance(_yard_beacon)


func get_drift_distance() -> float:
	return _marker_distance(_drift_beacon)


func _marker_distance(marker: Node3D) -> float:
	var offset := car.global_position - marker.global_position
	return Vector2(offset.x, offset.z).length()


func start_trial() -> void:
	if in_event:
		_start_event(event_id)
	elif get_drift_distance() <= JOIN_RADIUS:
		_start_event(Events.DRIFT)
	elif get_yard_distance() <= JOIN_RADIUS:
		_start_event(Events.YARD_QUALIFIER)
	elif get_breakwater_distance() <= JOIN_RADIUS:
		_start_event(Events.BREAKWATER)
	else:
		_start_event(Events.SPRINT)


func start_duel() -> void:
	if in_event:
		if is_duel:
			_start_event(event_id)
	elif get_yard_distance() <= JOIN_RADIUS:
		_start_event(Events.DOCKSIDE_CUP)
	else:
		_start_event(Events.DUEL)


func _start_event(id: String) -> void:
	if _start_requested or garage_open or career_open or not profile.is_event_unlocked(id):
		return
	var rules: Dictionary = Events.RULES[id]
	var marker: Node3D = _sites[rules.site]
	if not in_event:
		if _marker_distance(marker) > JOIN_RADIUS or car.linear_velocity.length() > JOIN_SPEED:
			return
		var forward := car.global_basis.z
		forward.y = 0.0
		var exit_basis := Basis.IDENTITY
		if forward.length_squared() > 0.04:
			exit_basis = Basis.looking_at(-forward)
		_departure = Transform3D(exit_basis, Vector3(car.position.x, 0.85, car.position.z))

	session.reset()
	_configure_course(_courses[rules.site], id, rules.seconds, rules.laps)
	if not _course_valid:
		return

	if rules.rival:
		rival_session.reset()
		rival_session.configure(_course_gates, rules.laps, time_limit_seconds)
		if _rival.prepare(route, route.get_start_transform(), rules.laps > 1) == null:
			return
	_rival_off_course_time = 0.0
	duel_result = ""
	_reward_notice = ""
	drift.reset()
	drift_result = ""
	in_event = true
	event_id = id
	is_duel = rules.rival
	super.start_trial()
	_update_mode_ui()


func leave_trial() -> void:
	if not in_event:
		return
	var recovery := _departure
	if session.state == RaceSession.State.FINISHED:
		var finish: Transform3D = route.get_course_transform(route.get_course_length())
		recovery = finish.translated(Vector3.UP * 0.85 - finish.basis.z * 8.0)
	in_event = false
	event_id = ""
	drift.reset()
	drift_result = ""
	is_duel = false
	duel_result = ""
	session.reset()
	if course_id != Events.SPRINT:
		_configure_course(_sprint_course, Events.SPRINT, Events.RULES[Events.SPRINT].seconds)
	rival_session.reset()
	_rival.clear()
	_start_requested = false
	car.drive_enabled = true
	car.recover_at(recovery)
	_update_mode_ui()
	_update_trial_display()


func _on_car_recovered(position: Vector3) -> void:
	if not in_event:
		return
	var starting := _start_requested
	super._on_car_recovered(position)
	if event_id == Events.DRIFT and not starting:
		drift.penalize()
	if not is_duel:
		return
	if starting:
		rival_session.start(rival_car.global_position)
	elif session.state == RaceSession.State.FAILED:
		duel_result = "Did not finish"
		rival_session.invalidate("Player recovered")
		_rival.set_racing(false)


func _physics_process(delta: float) -> void:
	if event_id == Events.DRIFT and session.state == RaceSession.State.RUNNING:
		_score_drift(delta)
	if is_duel and rival_car != null:
		rival_session.step(delta, rival_car.global_position)
		if rival_session.state == RaceSession.State.RUNNING:
			if _outside_course_limits(rival_car.global_position):
				_rival_off_course_time += delta
				if _rival_off_course_time >= OFF_COURSE_GRACE:
					rival_session.invalidate("Rival exceeded course limits")
			else:
				_rival_off_course_time = 0.0

	super._physics_process(delta)
	if is_duel:
		if session.state == RaceSession.State.FAILED and duel_result.is_empty():
			duel_result = "Lost" if rival_session.state == RaceSession.State.FINISHED else "Did not finish"
			_update_trial_display()
		_rival.set_racing(session.is_active() and rival_session.state == RaceSession.State.RUNNING)


func _score_drift(delta: float) -> void:
	var forward := -car.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var velocity := car.linear_velocity
	var eligible := (
		car.global_basis.y.y >= 0.75 and car.get_contact_count() == 0
		and not _outside_course_limits(car.global_position)
	)
	drift.step(
		delta, velocity.dot(forward), velocity.dot(right), car.grounded_wheels,
		route.get_course_station(car.global_position), eligible
	)


func _on_drift_contact(_body: Node) -> void:
	if event_id == Events.DRIFT and session.state == RaceSession.State.RUNNING:
		drift.penalize()


func _on_checkpoint_crossed(index: int) -> void:
	if event_id == Events.DRIFT and index in DRIFT_BANK_GATES:
		drift.bank_sector()


func _on_trial_finished() -> void:
	if event_id == Events.DRIFT:
		var qualified := drift.score >= Events.DRIFT_GOAL
		drift_result = "Qualified" if qualified else "Target missed"
		_record_event(Events.DRIFT, Events.Outcome.FINISHED if qualified else Events.Outcome.TARGET_MISSED, drift.score)
		return
	if not is_duel:
		super._on_trial_finished()
		_record_event(course_id, Events.Outcome.FINISHED)
		return
	duel_result = "Won"
	if rival_session.state == RaceSession.State.FINISHED:
		var gap := session.elapsed - rival_session.elapsed
		if absf(gap) <= 0.001:
			duel_result = "Tied"
		elif gap > 0.0:
			duel_result = "Lost"
	var outcome := Events.Outcome.WON
	if duel_result == "Lost":
		outcome = Events.Outcome.LOST
	elif duel_result == "Tied":
		outcome = Events.Outcome.TIED
	_record_event(event_id, outcome)


func _record_event(id: String, outcome: Events.Outcome, points: int = 0) -> void:
	if profile_path.is_empty():
		return
	var previous_cash := profile.cash
	var breakwater_was_open := profile.is_event_unlocked(Events.BREAKWATER)
	if profile.record_event(id, outcome, session.elapsed, points) != GarageProfile.Result.OK:
		_reward_notice = "Career result could not be saved"
	elif profile.cash > previous_cash:
		_reward_notice = "+$%d" % (profile.cash - previous_cash)
		if id == Events.BREAKWATER:
			_reward_notice += "  ·  Yard Qualifier unlocked"
		elif id == Events.YARD_QUALIFIER:
			_reward_notice += "  ·  Dockside Cup unlocked"
		elif id == Events.DOCKSIDE_CUP:
			_reward_notice += "  ·  Neon Drift unlocked"
		elif not breakwater_was_open and profile.is_event_unlocked(Events.BREAKWATER):
			_reward_notice += "  ·  Breakwater Run unlocked"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_start"):
		get_viewport().set_input_as_handled()
		start_trial()
	elif event.is_action_pressed("duel_start"):
		get_viewport().set_input_as_handled()
		start_duel()
	elif event.is_action_pressed("career_toggle"):
		get_viewport().set_input_as_handled()
		open_career()
	elif event.is_action_pressed("garage_toggle"):
		get_viewport().set_input_as_handled()
		open_garage()
	elif event.is_action_pressed("trial_leave"):
		get_viewport().set_input_as_handled()
		if in_event:
			leave_trial()
		else:
			get_tree().change_scene_to_file("res://proving_ground.tscn")


func _on_mobile_back() -> void:
	if garage_open:
		close_garage()
	elif career_open:
		close_career()
	elif in_event:
		leave_trial()
	else:
		get_tree().quit()


func _touch_actions() -> Dictionary:
	if in_event:
		return {&"trial_start": "Retry", &"trial_leave": "Free roam"}
	var actions := {&"career_toggle": "Career", &"trial_leave": "Practice"}
	if car.linear_velocity.length() > JOIN_SPEED:
		return actions
	if get_garage_distance() <= JOIN_RADIUS:
		actions[&"garage_toggle"] = "Garage"
	elif get_drift_distance() <= JOIN_RADIUS and profile.is_event_unlocked(Events.DRIFT):
		actions[&"trial_start"] = "Start drift"
	elif get_yard_distance() <= JOIN_RADIUS and profile.is_event_unlocked(Events.YARD_QUALIFIER):
		actions[&"trial_start"] = "Qualifier"
		if profile.is_event_unlocked(Events.DOCKSIDE_CUP):
			actions[&"duel_start"] = "Cup"
	elif get_breakwater_distance() <= JOIN_RADIUS and profile.is_event_unlocked(Events.BREAKWATER):
		actions[&"trial_start"] = "Breakwater"
	elif get_event_distance() <= JOIN_RADIUS:
		actions[&"trial_start"] = "Sprint"
		actions[&"duel_start"] = "Duel"
	return actions


func _control_prompt(touch: String, keyboard: String, gamepad: String) -> String:
	if is_touch_active():
		return touch
	return keyboard if Input.get_connected_joypads().is_empty() else gamepad


func _update_control_hints() -> void:
	var uses_gamepad := not Input.get_connected_joypads().is_empty()
	controls.text = GAMEPAD_CONTROLS if uses_gamepad else KEYBOARD_CONTROLS
	if in_event:
		controls.text += "\nY  Retry   D-pad left  Free roam" if uses_gamepad else "\nT  Retry   Esc  Free roam"
	else:
		controls.text += (
			"\nY  Time trial   X  Duel   D-pad right  Garage   D-pad left  Practice\nRight stick click  Career" if uses_gamepad
			else "\nT  Time trial   G  Duel   B  Garage   Esc  Practice   J  Career"
		)


func _update_mode_ui() -> void:
	_event_beacon.visible = not in_event
	_garage_beacon.visible = not in_event
	_breakwater_beacon.visible = not in_event and profile.is_event_unlocked(Events.BREAKWATER)
	_yard_beacon.visible = not in_event and profile.is_event_unlocked(Events.YARD_QUALIFIER)
	_drift_beacon.visible = not in_event and profile.is_event_unlocked(Events.DRIFT)
	_route_map.visible = in_event
	_route_map.update_rival(Vector3.ZERO, false)
	for course: Node3D in _courses.values():
		course.set_guidance_visible(in_event and route == course)
	_harbor_map.visible = not in_event
	if not is_touch_active():
		_map_panel.offset_top = -264.0 if in_event else -162.0
	_update_control_hints()


func _update_trial_display() -> void:
	if in_event:
		super._update_trial_display()
		if is_duel:
			_update_duel_display()
		if session.lap_count > 1:
			var lap := mini(session.completed_laps + 1, session.lap_count)
			var lap_info := "%s  ·  Lap %d / %d" % [Events.NAMES[event_id], lap, session.lap_count]
			if not session.lap_times.is_empty():
				lap_info += "\nLast lap  " + _time_text(session.lap_times.back())
			_best.text = lap_info + "\n" + _best.text
		elif course_id == Events.BREAKWATER:
			_best.text = "Breakwater Run\n" + _best.text
		if event_id == Events.DRIFT:
			_update_drift_display()
		if not _reward_notice.is_empty():
			_best.text += "\n" + _reward_notice
		return

	_indicator.hide()
	var breakwater_open := profile.is_event_unlocked(Events.BREAKWATER)
	var yard_open := profile.is_event_unlocked(Events.YARD_QUALIFIER)
	var drift_open := profile.is_event_unlocked(Events.DRIFT)
	_breakwater_beacon.visible = breakwater_open
	_yard_beacon.visible = yard_open
	_drift_beacon.visible = drift_open
	var markers := {_event_beacon.global_position: Color("#64f1d9")}
	if breakwater_open:
		markers[_breakwater_beacon.global_position] = Color("#bd9cff")
	if yard_open:
		markers[_yard_beacon.global_position] = Color("#f8d981")
	if drift_open:
		markers[_drift_beacon.global_position] = Color("#f68dc7")
	_harbor_map.update_markers(car.global_transform, _garage_beacon.global_position, markers)
	var garage_distance := get_garage_distance()
	var at_speed := car.linear_velocity.length() > JOIN_SPEED
	var balance := "$%d" % profile.cash if profile_load_error == OK else "Save unavailable"
	if garage_distance <= JOIN_RADIUS:
		_status.text = "Dockside Customs"
		_timer.text = "Slow down to enter" if at_speed else _control_prompt("Tap Garage", "B  Enter garage", "D-pad right  Enter")
		_best.text = "%s  ·  Harbor Sprint %d m" % [balance, roundi(get_event_distance())]
		return
	if get_drift_distance() <= JOIN_RADIUS:
		_status.text = "Neon Drift"
		if not drift_open:
			_timer.text = "Win Dockside Cup"
		elif at_speed:
			_timer.text = "Slow down to join"
		else:
			_timer.text = _control_prompt("Tap Start drift", "T  Start drift", "Y  Start drift")
		_best.text = balance
		return
	if get_yard_distance() <= JOIN_RADIUS:
		_status.text = "Yard Circuit"
		if not yard_open:
			_timer.text = "Finish Breakwater Run"
		elif at_speed:
			_timer.text = "Slow down to join"
		elif profile.is_event_unlocked(Events.DOCKSIDE_CUP):
			_timer.text = _control_prompt("Tap Qualifier or Cup", "T  Qualifier   G  Cup", "Y  Qualifier   X  Cup")
		else:
			_timer.text = _control_prompt("Tap Qualifier", "T  Start qualifier", "Y  Start qualifier")
		_best.text = balance
		return
	if get_breakwater_distance() <= JOIN_RADIUS:
		_status.text = "Breakwater Run"
		if not breakwater_open:
			_timer.text = "Finish Sprint and win Duel"
		elif at_speed:
			_timer.text = "Slow down to join"
		else:
			_timer.text = _control_prompt("Tap Breakwater", "T  Start", "Y  Start")
		_best.text = balance
		return
	_status.text = "Harbor Sprint"
	var distance := get_event_distance()
	if distance > JOIN_RADIUS:
		_timer.text = "%d m to event" % roundi(distance)
	elif at_speed:
		_timer.text = "Slow down to join"
	else:
		_timer.text = _control_prompt("Tap Sprint or Duel", "T  Time trial   G  Duel", "Y  Time trial   X  Duel")
	_best.text = "Garage %d m  ·  %s" % [roundi(garage_distance), balance]


func _update_drift_display() -> void:
	_best.text = "Neon Drift  ·  %d / %d pts\nBest  %d pts" % [
		drift.score, Events.DRIFT_GOAL, profile.best_drift_score(car.vehicle_id),
	]
	if session.state == RaceSession.State.RUNNING:
		var index := session.next_gate_index
		if index != 0 and index in DRIFT_BANK_GATES:
			_gate_name.text = "BANK DRIFT"
			if _off_course_time == 0.0:
				_status.text = "Bank gate %d of 3" % floori(float(index) / 2.0)
		if drift.is_scoring:
			_best.text += "\n%.0f° slip  ·  +%d unbanked" % [drift.slip_degrees, floori(drift.pending)]
		elif drift.pending >= 1.0:
			_best.text += "\n+%d unbanked  ·  Cross bank gate" % floori(drift.pending)
		else:
			_best.text += "\nSlide, then cross a bank gate"
	elif session.state == RaceSession.State.FINISHED:
		_status.text = drift_result


func _update_duel_display() -> void:
	if rival_car != null:
		_route_map.update_rival(rival_car.global_position, true)
	if not duel_result.is_empty():
		_status.text = duel_result + " · " + _status.text
	if rival_session.state == RaceSession.State.FINISHED:
		_best.text = "Rival  " + _time_text(rival_session.elapsed)
	elif rival_session.state == RaceSession.State.FAILED:
		_best.text = "Rival did not finish"
	elif session.state == RaceSession.State.FINISHED:
		_best.text = "Rival behind at finish"
	elif rival_session.state == RaceSession.State.RUNNING:
		var next := rival_session.next_gate_index
		var rank := "1st" if _player_leads() else "2nd"
		var rival_target := "gate %d" % next
		if next == 0:
			rival_target = "finish" if rival_session.completed_laps + 1 == rival_session.lap_count else "lap line"
		_best.text = "%s of 2 · Rival near %s" % [rank, rival_target]
	else:
		_best.text = Events.NAMES[event_id]


func _player_leads() -> bool:
	if session.completed_laps != rival_session.completed_laps:
		return session.completed_laps > rival_session.completed_laps
	var player_gate := session.next_gate_index if session.next_gate_index != 0 else _course_gates.size()
	var rival_gate := rival_session.next_gate_index if rival_session.next_gate_index != 0 else _course_gates.size()
	if player_gate != rival_gate:
		return player_gate > rival_gate
	return route.get_course_station(car.global_position) >= route.get_course_station(rival_car.global_position)
