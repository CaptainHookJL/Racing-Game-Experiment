extends Resource
## Tunable engine, transmission, and driven-axle configuration.

@export_group("Engine")
@export_range(100.0, 3000.0) var idle_rpm := 900.0
@export_range(1000.0, 8000.0) var launch_rpm := 2600.0
@export_range(2000.0, 18000.0) var redline_rpm := 7100.0
@export_range(40.0, 3000.0) var peak_torque := 215.0
@export_range(0.0, 200.0) var closed_throttle_drag := 27.0
## X is RPM / redline. Y is delivered torque / peak torque.
@export var torque_curve: Curve = _default_torque_curve()

@export_group("Transmission")
@export var forward_ratios := PackedFloat32Array([3.36, 2.10, 1.45, 1.08, 0.83])
@export_range(0.1, 8.0) var reverse_ratio := 3.25
@export_range(0.1, 8.0) var final_drive := 3.70
@export_range(0.01, 1.0) var shift_duration := 0.17
@export_range(0.1, 1.0) var driveline_efficiency := 0.88

@export_group("Drive")
## Zero sends torque to the rear axle, one sends it to the front axle.
@export_range(0.0, 1.0) var front_torque_fraction := 0.0
## Amount of torque bias toward the loaded wheel on each axle.
@export_range(0.0, 1.0) var limited_slip := 0.25

@export_group("Nitrous")
@export_range(0.1, 30.0) var nitrous_duration := 5.0
@export_range(0.0, 1.5) var nitrous_torque_bonus := 0.38


static func _default_torque_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.13, 0.62))
	curve.add_point(Vector2(0.37, 0.87))
	curve.add_point(Vector2(0.56, 1.00))
	curve.add_point(Vector2(0.76, 0.96))
	curve.add_point(Vector2(0.93, 0.82))
	curve.add_point(Vector2(1.0, 0.72))
	return curve
