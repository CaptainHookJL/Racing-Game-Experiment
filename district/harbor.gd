extends "res://time_trial/time_trial.gd"

const HarborMap = preload("res://district/harbor_map.gd")

const JOIN_RADIUS := 10.0
const JOIN_SPEED := 3.0
const ROAM_RECOVERY := Transform3D(Basis.IDENTITY, Vector3(-180.0, 0.85, 150.0))

var in_event := false

@onready var _event_beacon: Node3D = $EventBeacon
@onready var _map_panel: PanelContainer = $Overlay/MapPanel
@onready var _harbor_map: HarborMap = $Overlay/MapPanel/HarborMap

var _departure := ROAM_RECOVERY


func _configure_initial_driving() -> void:
	car.recover_at(ROAM_RECOVERY)
	_update_mode_ui()


func get_event_distance() -> float:
	var offset := car.global_position - _event_beacon.global_position
	return Vector2(offset.x, offset.z).length()


func start_trial() -> void:
	if not _course_valid or _start_requested:
		return
	if not in_event:
		if get_event_distance() > JOIN_RADIUS or car.linear_velocity.length() > JOIN_SPEED:
			return
		var forward := car.global_basis.z
		forward.y = 0.0
		var exit_basis := Basis.IDENTITY
		if forward.length_squared() > 0.04:
			exit_basis = Basis.looking_at(-forward)
		_departure = Transform3D(exit_basis, Vector3(car.position.x, 0.85, car.position.z))
		in_event = true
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
	session.reset()
	_start_requested = false
	car.drive_enabled = true
	car.recover_at(recovery)
	_update_mode_ui()
	_update_trial_display()


func _on_car_recovered(position: Vector3) -> void:
	if in_event:
		super._on_car_recovered(position)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_start"):
		get_viewport().set_input_as_handled()
		start_trial()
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
		controls.text += "\nY  Join event   D-pad left  Proving ground" if uses_gamepad else "\nT  Join event   Esc  Proving ground"


func _update_mode_ui() -> void:
	_event_beacon.visible = not in_event
	_route_map.visible = in_event
	route.set_guidance_visible(in_event)
	_harbor_map.visible = not in_event
	_map_panel.offset_top = -264.0 if in_event else -162.0
	_update_control_hints()


func _update_trial_display() -> void:
	if in_event:
		super._update_trial_display()
		return

	_indicator.hide()
	_harbor_map.update_markers(car.global_transform, _event_beacon.global_position)
	_status.text = "Harbor Sprint"
	var distance := get_event_distance()
	if distance > JOIN_RADIUS:
		_timer.text = "%d m to event" % roundi(distance)
	elif car.linear_velocity.length() > JOIN_SPEED:
		_timer.text = "Slow down to join"
	else:
		_timer.text = "T to start" if Input.get_connected_joypads().is_empty() else "Y to start"
	_best.text = "Free roam"
