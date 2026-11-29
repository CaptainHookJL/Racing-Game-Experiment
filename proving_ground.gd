extends Node3D

const Car = preload("res://vehicle/car.gd")
const GarageProfile = preload("res://garage/profile.gd")
const FRONT_DRIVE = preload("res://vehicle/presets/front_drive.tres")
const ALL_WHEEL_DRIVE = preload("res://vehicle/presets/all_wheel_drive.tres")
const KEYBOARD_CONTROLS := (
	"↑ Throttle   ↓ Brake / auto reverse   ← → Steer   Space Handbrake   F Nitrous\n"
	+ "Q / E Manual shifts   M Transmission mode   R Reset"
)
const GAMEPAD_CONTROLS := (
	"RT Throttle   LT Brake / auto reverse   Left stick Steer   A Handbrake   B Nitrous\n"
	+ "LB / RB Manual shifts   View Transmission mode   Start Reset"
)

@export var profile_path := GarageProfile.DEFAULT_PATH

var profile: GarageProfile
var profile_load_error: Error = OK

@onready var car: Car = $Car
@onready var camera: Camera3D = $Camera3D
@onready var speed: Label = $Overlay/Readout/Gauges/Speed
@onready var engine: Label = $Overlay/Readout/Gauges/Engine
@onready var tachometer: ProgressBar = $Overlay/Readout/Gauges/Tachometer
@onready var nitrous: Label = $Overlay/Readout/Gauges/Nitrous
@onready var controls: Label = $Overlay/ControlsPanel/Controls

var _camera_heading := Vector3.BACK
var _snap_camera := true


func _enter_tree() -> void:
	var options := OS.get_cmdline_user_args()
	var test_car: Car = $Car
	if "--drive=fwd" in options:
		test_car.drivetrain_spec = FRONT_DRIVE
	elif "--drive=awd" in options:
		test_car.drivetrain_spec = ALL_WHEEL_DRIVE


func _ready() -> void:
	profile = GarageProfile.new(profile_path)
	if not profile_path.is_empty():
		profile_load_error = profile.load_profile()
	profile.changed.connect(apply_garage_loadout)
	apply_garage_loadout()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	car.recovered.connect(_on_vehicle_recovered)
	_update_control_hints()


func apply_garage_loadout() -> void:
	car.apply_vehicle(profile.active_vehicle_id)
	car.apply_paint(profile.get_equipped_part("paint")["value"])
	car.apply_underglow(profile.get_equipped_part("underglow")["value"])
	car.apply_tuning(
		profile.get_equipped_part("engine")["value"],
		profile.get_equipped_part("tyres")["value"],
		profile.get_equipped_part("brakes")["value"]
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_start"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://time_trial/time_trial.tscn")
	elif event.is_action_pressed("district_enter"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://district/harbor.tscn")


func _process(delta: float) -> void:
	var backward := car.global_basis.z
	backward.y = 0.0
	if backward.length_squared() > 0.04:
		_camera_heading = backward.normalized()
	var target := car.global_position + _camera_heading * 8.0 + Vector3.UP * 3.5
	var camera_blend := 1.0 if _snap_camera else 1.0 - exp(-7.0 * delta)
	var view_point := car.global_position + Vector3.UP * 0.75
	var proposed := camera.global_position.lerp(target, camera_blend)
	var camera_ray := PhysicsRayQueryParameters3D.create(view_point, proposed, 1)
	var obstruction := get_world_3d().direct_space_state.intersect_ray(camera_ray)
	if not obstruction.is_empty():
		proposed = view_point.lerp(obstruction.position, 0.94)
	camera.global_position = proposed
	_snap_camera = false
	camera.look_at(view_point)
	var road_speed := Vector2(car.linear_velocity.x, car.linear_velocity.z).length()
	speed.text = "%d km/h" % roundi(road_speed * 3.6)

	var powertrain := car.powertrain
	var mode := "Auto" if powertrain.automatic else "Manual"
	engine.text = "%s  ·  %s  ·  %d RPM" % [
		mode, _gear_label(powertrain.gear), roundi(powertrain.engine_rpm),
	]
	tachometer.max_value = powertrain.spec.redline_rpm
	tachometer.value = powertrain.engine_rpm
	nitrous.text = "Nitrous  %d%%" % roundi(powertrain.nitrous_charge * 100.0)


func _gear_label(gear: int) -> String:
	match gear:
		-1:
			return "R"
		0:
			return "N"
		_:
			return str(gear)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_update_control_hints()


func _on_vehicle_recovered(_position: Vector3) -> void:
	_snap_camera = true


func _update_control_hints() -> void:
	var uses_gamepad := not Input.get_connected_joypads().is_empty()
	controls.text = GAMEPAD_CONTROLS if uses_gamepad else KEYBOARD_CONTROLS
	controls.text += (
		"\nY  Time trial   D-pad up  Harbor" if uses_gamepad else "\nT  Time trial   H  Harbor"
	)
