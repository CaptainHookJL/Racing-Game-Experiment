extends "res://proving_ground.gd"

const RaceGate = preload("res://races/race_gate.gd")
const RaceSession = preload("res://races/race_session.gd")
const Records = preload("res://time_trial/records.gd")
const CourseMap = preload("res://time_trial/course_map.gd")

const COURSE_EDGE_MARGIN := 2.5
const OFF_COURSE_GRACE := 1.25

@export var course_id := "development_circuit_v1"
@export var time_limit_seconds := 95.0
@export var records_path := "user://time_trial_records.cfg"

var session := RaceSession.new()

@onready var route = $Course
@onready var _indicator: Node3D = $ActiveGate
@onready var _gate_name: Label3D = $ActiveGate/GateName
@onready var _left_post: MeshInstance3D = $ActiveGate/LeftPost
@onready var _right_post: MeshInstance3D = $ActiveGate/RightPost
@onready var _status: Label = $Overlay/TrialPanel/Trial/Status
@onready var _timer: Label = $Overlay/TrialPanel/Trial/Timer
@onready var _best: Label = $Overlay/TrialPanel/Trial/Best
@onready var _route_map: CourseMap = $Overlay/MapPanel/CourseMap

var _records: Records
var _record_key: String
var _best_time := 0.0
var _record_result := Records.Result.UNCHANGED
var _start_requested := false
var _course_valid := false
var _course_gates: Array[RaceGate]
var _gate_markers: Array[Marker3D]
var _off_course_time := 0.0


func _ready() -> void:
	super._ready()
	_records = Records.new(records_path)
	_configure_course(route, course_id, time_limit_seconds)
	_refresh_record_key()

	car.recovered.connect(_on_car_recovered)
	_configure_initial_driving()
	_update_trial_display()


func _configure_course(selected_route: Node3D, id: String, limit: float, laps: int = 1) -> void:
	route = selected_route
	course_id = id
	time_limit_seconds = limit
	_course_gates.clear()
	_gate_markers = route.get_gates()
	for marker in _gate_markers:
		_course_gates.append(RaceGate.new(marker.global_transform, route.gate_width, 4.0))
	_course_valid = session.configure(_course_gates, laps, time_limit_seconds)
	_route_map.configure(route)
	_left_post.position.x = -route.gate_width * 0.5
	_right_post.position.x = route.gate_width * 0.5


func _refresh_record_key() -> void:
	_record_key = course_id
	if car.vehicle_id != Car.VehicleCatalog.STARTER_ID:
		_record_key += "_" + car.vehicle_id
	elif car.drivetrain_spec == FRONT_DRIVE:
		_record_key += "_fwd"
	elif car.drivetrain_spec == ALL_WHEEL_DRIVE:
		_record_key += "_awd"
	_best_time = _records.best_time(_record_key)


func _configure_initial_driving() -> void:
	car.drive_enabled = false
	car.recover_at(route.get_start_transform())


func start_trial() -> void:
	if not _course_valid or _start_requested:
		return
	_refresh_record_key()
	session.reset()
	_off_course_time = 0.0
	_record_result = Records.Result.UNCHANGED
	_start_requested = true
	car.drive_enabled = false
	car.recover_at(route.get_start_transform())
	_update_trial_display()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_start"):
		get_viewport().set_input_as_handled()
		start_trial()
	elif event.is_action_pressed("trial_leave"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://proving_ground.tscn")


func _physics_process(delta: float) -> void:
	var previous_state := session.state
	var previous_gate := session.next_gate_index
	var previous_laps := session.completed_laps
	session.step(delta, car.global_position)
	if session.state == RaceSession.State.RUNNING:
		if _outside_course_limits(car.global_position):
			_off_course_time += delta
			if _off_course_time >= OFF_COURSE_GRACE:
				session.invalidate("Course limits exceeded")
		else:
			_off_course_time = 0.0
	if session.state in [RaceSession.State.RUNNING, RaceSession.State.FINISHED]:
		if session.next_gate_index != previous_gate or session.completed_laps != previous_laps:
			_on_checkpoint_crossed(previous_gate)
	if session.state == RaceSession.State.FINISHED and previous_state != session.state:
		_on_trial_finished()
	if session.state != previous_state:
		car.drive_enabled = session.state == RaceSession.State.RUNNING
	_update_trial_display()


func _outside_course_limits(position: Vector3) -> bool:
	var course_limit: float = route.gate_width * 0.5 + COURSE_EDGE_MARGIN
	return route.get_distance_from_course(position) > course_limit


func _on_checkpoint_crossed(_index: int) -> void:
	pass


func _on_trial_finished() -> void:
	_record_result = _records.submit(_record_key, session.elapsed)
	if _record_result == Records.Result.SAVED:
		_best_time = session.elapsed


func _on_car_recovered(position: Vector3) -> void:
	if _start_requested:
		_start_requested = false
		session.start(position)
	else:
		session.invalidate("Vehicle recovered")
		car.drive_enabled = false


func _update_control_hints() -> void:
	var uses_gamepad := not Input.get_connected_joypads().is_empty()
	controls.text = GAMEPAD_CONTROLS if uses_gamepad else KEYBOARD_CONTROLS
	controls.text += (
		"\nY  Start / retry   D-pad left  Proving ground" if uses_gamepad
		else "\nT  Start / retry   Esc  Proving ground"
	)


func _update_trial_display() -> void:
	var driving := session.state == RaceSession.State.RUNNING
	_indicator.visible = driving
	var gate_transform := Transform3D.IDENTITY
	if driving:
		gate_transform = _gate_markers[session.next_gate_index].global_transform
		_indicator.global_transform = gate_transform
	_route_map.update_marker(car.global_transform, gate_transform, driving, session.next_gate_index == 0)
	_best.text = "Personal best  " + (_time_text(_best_time) if _best_time > 0.0 else "—")
	_timer.text = "%s   /   %s" % [_time_text(session.elapsed), _time_text(time_limit_seconds)]
	if not _course_valid:
		_status.text = "Course unavailable"
		return

	match session.state:
		RaceSession.State.READY:
			_status.text = "Ready"
		RaceSession.State.COUNTDOWN:
			_status.text = "Starting in %d" % ceili(session.countdown_remaining)
		RaceSession.State.RUNNING:
			var index := session.next_gate_index
			if index == 0:
				var final_lap := session.completed_laps + 1 == session.lap_count
				_gate_name.text = "FINISH" if final_lap else "LAP LINE"
				_status.text = "Finish ahead" if final_lap else "Next lap ahead"
			else:
				_gate_name.text = "CHECKPOINT %d" % index
				_status.text = "Checkpoint %d of %d" % [index, _gate_markers.size() - 1]
			if _off_course_time > 0.0:
				_status.text = "Return to the course"
		RaceSession.State.FINISHED:
			_status.text = "Finished"
			match _record_result:
				Records.Result.SAVED:
					_status.text = "New personal best"
				Records.Result.WRITE_FAILED:
					_status.text = "Finished · record not saved"
		RaceSession.State.FAILED:
			_status.text = session.failure_reason


func _time_text(seconds: float) -> String:
	var total_ms := roundi(seconds * 1000.0)
	var minutes := floori(float(total_ms) / 60000.0)
	var whole_seconds := floori(float(total_ms % 60000) / 1000.0)
	return "%02d:%02d.%03d" % [minutes, whole_seconds, total_ms % 1000]
