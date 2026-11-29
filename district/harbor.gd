extends "res://time_trial/time_trial.gd"

const HarborMap = preload("res://district/harbor_map.gd")
const HarborRival = preload("res://races/harbor_rival.gd")
const GarageView = preload("res://garage/garage_view.gd")

const Events = preload("res://career/harbor_events.gd")
const CareerJournal = preload("res://career/journal.gd")
const SPRINT_LIMIT := 85.0
const BREAKWATER_LIMIT := 70.0

const JOIN_RADIUS := 10.0
const JOIN_SPEED := 3.0
const ROAM_RECOVERY := Transform3D(Basis.IDENTITY, Vector3(-180.0, 0.85, 150.0))

var in_event := false
var garage_open := false
var career_open := false
var is_duel := false
var duel_result := ""
var rival_session := RaceSession.new()
var rival_car: RigidBody3D:
	get:
		return _rival.car

@onready var _sprint_course: Node3D = $Course
@onready var _breakwater_course: Node3D = $BreakwaterCourse
@onready var _breakwater_beacon: Node3D = $BreakwaterBeacon
@onready var _journal: CareerJournal = $CareerJournal
@onready var _event_beacon: Node3D = $EventBeacon
@onready var _garage_beacon: Node3D = $GarageBeacon
@onready var _garage_view: GarageView = $GarageView
@onready var _map_panel: PanelContainer = $Overlay/MapPanel
@onready var _harbor_map: HarborMap = $Overlay/MapPanel/HarborMap
@onready var _rival: HarborRival = $Rival

var _departure := ROAM_RECOVERY
var _rival_off_course_time := 0.0
var _reward_notice := ""


func _ready() -> void:
	super._ready()
	_garage_view.close_requested.connect(close_garage)
	_journal.close_requested.connect(close_career)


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


func _marker_distance(marker: Node3D) -> float:
	var offset := car.global_position - marker.global_position
	return Vector2(offset.x, offset.z).length()


func start_trial() -> void:
	if not in_event and get_breakwater_distance() <= JOIN_RADIUS:
		_start_event(false, true)
	else:
		_start_event(is_duel, in_event and course_id == Events.BREAKWATER)


func start_duel() -> void:
	if not in_event or is_duel:
		_start_event(true, false)


func _start_event(duel: bool, breakwater: bool) -> void:
	if _start_requested or garage_open or career_open:
		return
	if breakwater and not profile.is_event_unlocked(Events.BREAKWATER):
		return
	if not in_event:
		var distance := get_breakwater_distance() if breakwater else get_event_distance()
		if distance > JOIN_RADIUS or car.linear_velocity.length() > JOIN_SPEED:
			return
		var forward := car.global_basis.z
		forward.y = 0.0
		var exit_basis := Basis.IDENTITY
		if forward.length_squared() > 0.04:
			exit_basis = Basis.looking_at(-forward)
		_departure = Transform3D(exit_basis, Vector3(car.position.x, 0.85, car.position.z))

	var selected_course := _breakwater_course if breakwater else _sprint_course
	if route != selected_course:
		var selected_id := Events.BREAKWATER if breakwater else Events.SPRINT
		_configure_course(selected_course, selected_id, BREAKWATER_LIMIT if breakwater else SPRINT_LIMIT)
	if not _course_valid:
		return

	if duel:
		rival_session.reset()
		rival_session.configure(_course_gates, 1, time_limit_seconds)
		if _rival.prepare(route, route.get_start_transform()) == null:
			return
	_rival_off_course_time = 0.0
	duel_result = ""
	_reward_notice = ""
	in_event = true
	is_duel = duel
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
	is_duel = false
	duel_result = ""
	session.reset()
	if route != _sprint_course:
		_configure_course(_sprint_course, Events.SPRINT, SPRINT_LIMIT)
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
	if not is_duel:
		return
	if starting:
		rival_session.start(rival_car.global_position)
	elif session.state == RaceSession.State.FAILED:
		duel_result = "Did not finish"
		rival_session.invalidate("Player recovered")
		_rival.set_racing(false)


func _physics_process(delta: float) -> void:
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


func _on_trial_finished() -> void:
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
	_record_event(Events.DUEL, outcome)


func _record_event(event_id: String, outcome: Events.Outcome) -> void:
	if profile_path.is_empty():
		return
	var previous_cash := profile.cash
	var breakwater_was_open := profile.is_event_unlocked(Events.BREAKWATER)
	if profile.record_event(event_id, outcome, session.elapsed) != GarageProfile.Result.OK:
		_reward_notice = "Career result could not be saved"
	elif profile.cash > previous_cash:
		_reward_notice = "+$%d" % (profile.cash - previous_cash)
		if event_id == Events.BREAKWATER:
			_reward_notice += "  ·  Harbor chapter complete"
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
	_route_map.visible = in_event
	_route_map.update_rival(Vector3.ZERO, false)
	_sprint_course.set_guidance_visible(in_event and route == _sprint_course)
	_breakwater_course.set_guidance_visible(in_event and route == _breakwater_course)
	_harbor_map.visible = not in_event
	_map_panel.offset_top = -264.0 if in_event else -162.0
	_update_control_hints()


func _update_trial_display() -> void:
	if in_event:
		super._update_trial_display()
		if course_id == Events.BREAKWATER:
			_best.text = "Breakwater Run\n" + _best.text
		if is_duel:
			_update_duel_display()
		if not _reward_notice.is_empty():
			_best.text += "\n" + _reward_notice
		return

	_indicator.hide()
	var breakwater_open := profile.is_event_unlocked(Events.BREAKWATER)
	_breakwater_beacon.visible = breakwater_open
	_harbor_map.update_markers(
		car.global_transform, _event_beacon.global_position, _garage_beacon.global_position,
		_breakwater_beacon.global_position, breakwater_open
	)
	var garage_distance := get_garage_distance()
	var at_speed := car.linear_velocity.length() > JOIN_SPEED
	var uses_gamepad := not Input.get_connected_joypads().is_empty()
	var balance := "$%d" % profile.cash if profile_load_error == OK else "Save unavailable"
	if garage_distance <= JOIN_RADIUS:
		_status.text = "Dockside Customs"
		_timer.text = "Slow down to enter" if at_speed else (
			"D-pad right  Enter" if uses_gamepad else "B  Enter garage"
		)
		_best.text = "%s  ·  Harbor Sprint %d m" % [balance, roundi(get_event_distance())]
		return
	if get_breakwater_distance() <= JOIN_RADIUS:
		_status.text = "Breakwater Run"
		if not breakwater_open:
			_timer.text = "Finish Sprint and win Duel"
		elif at_speed:
			_timer.text = "Slow down to join"
		else:
			_timer.text = "Y  Start" if uses_gamepad else "T  Start"
		_best.text = balance
		return
	_status.text = "Harbor Sprint"
	var distance := get_event_distance()
	if distance > JOIN_RADIUS:
		_timer.text = "%d m to event" % roundi(distance)
	elif at_speed:
		_timer.text = "Slow down to join"
	else:
		_timer.text = "Y  Time trial   X  Duel" if uses_gamepad else "T  Time trial   G  Duel"
	_best.text = "Garage %d m  ·  %s" % [roundi(garage_distance), balance]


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
		var rival_target := "finish" if next == 0 else "gate %d" % next
		_best.text = "%s of 2 · Rival near %s" % [rank, rival_target]
	else:
		_best.text = "Harbor Duel"


func _player_leads() -> bool:
	var player_gate := session.next_gate_index if session.next_gate_index != 0 else _course_gates.size()
	var rival_gate := rival_session.next_gate_index if rival_session.next_gate_index != 0 else _course_gates.size()
	if player_gate != rival_gate:
		return player_gate > rival_gate
	return route.get_course_station(car.global_position) >= route.get_course_station(rival_car.global_position)
