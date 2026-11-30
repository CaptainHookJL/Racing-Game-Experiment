extends Node3D
## Drives the Harbor rival through the shared vehicle controls.

const Car = preload("res://vehicle/car.gd")
const Lantern = preload("res://vehicle/lantern.tscn")

const START_OFFSET := -3.7
const WHEELBASE := 2.48
const FRONT_BUMPER := 1.83
const VEHICLE_MASK := 2
const ROUTE_SPACING := 2.0
const CORNER_SPEED := 8.6

@export_range(8.0, 22.0, 0.1) var cruise_speed := 14.0

var car: Car

var _course: Node3D
var _closed := false
var _length := 0.0
var _step := ROUTE_SPACING
var _path := PackedVector3Array()
var _station := 0.0
var _lane_offset := START_OFFSET


func _ready() -> void:
	set_physics_process(false)


func prepare(course: Node3D, start_transform: Transform3D, closed: bool = false) -> RigidBody3D:
	clear()
	_course = course
	_closed = closed
	_length = _course.get_course_length()
	if _length <= 0.0:
		clear()
		return null
	var segments := maxi(1, ceili(_length / ROUTE_SPACING))
	_step = _length / segments
	for index in range(segments + 1):
		var frame: Transform3D = _course.get_course_transform(_step * index)
		_path.append(Vector3(frame.origin.x, 0.0, frame.origin.z))

	_lane_offset = START_OFFSET
	_station = _course.get_course_station(start_transform.origin) if _closed else 0.0
	car = Lantern.instantiate() as Car
	car.name = "RivalLantern"
	car.player_controlled = false
	car.drive_enabled = false
	car.brake = 1.0
	var spawn := start_transform.translated(start_transform.basis.x * START_OFFSET)
	car.transform = global_transform.affine_inverse() * spawn
	add_child(car)
	return car


func set_racing(enabled: bool) -> void:
	if not is_instance_valid(car):
		return
	car.drive_enabled = enabled
	if not enabled:
		car.throttle = 0.0
		car.brake = 1.0
		car.steering = 0.0
	set_physics_process(enabled)


func clear() -> void:
	set_racing(false)
	if is_instance_valid(car):
		car.collision_layer = 0
		car.collision_mask = 0
		car.hide()
		car.queue_free()
		car = null
	_course = null
	_path.clear()


func _physics_process(delta: float) -> void:
	var position := car.global_position
	var forward := -car.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.1 or car.global_basis.y.y < 0.45:
		car.throttle = 0.0
		car.brake = 1.0
		return
	forward = forward.normalized()
	var speed := maxf(0.0, car.linear_velocity.dot(forward))
	var rear := position - forward * (WHEELBASE * 0.5)
	_station = _closest_station(rear)
	var space := get_world_3d().direct_space_state
	var lane_goal := lerpf(START_OFFSET, 0.0, smoothstep(12.0, 43.0, _station))
	if lane_goal > _lane_offset and not _merge_blocked(space, forward):
		_lane_offset = move_toward(_lane_offset, lane_goal, delta * 1.65)

	var lookahead := clampf(5.6 + speed * 0.34, 5.6, 11.0)
	var aim_distance := _station + lookahead
	var target_frame := _course_frame(aim_distance)
	var target := target_frame.origin + target_frame.basis.x * _lane_offset
	if not _closed:
		target -= target_frame.basis.z * maxf(0.0, aim_distance - _length)
	var to_target := target - rear
	to_target.y = 0.0
	var aim := to_target.normalized()
	var angle := forward.signed_angle_to(aim, Vector3.UP)
	var wheel_angle := atan(2.0 * WHEELBASE * sin(angle) / maxf(2.0, to_target.length()))
	var max_steer := lerpf(0.53, 0.14, clampf(speed / 42.0, 0.0, 1.0))
	car.steering = clampf(wheel_angle / max_steer - car.angular_velocity.y * 0.08, -1.0, 1.0)

	var desired_speed := _route_speed(position)
	desired_speed = minf(desired_speed, _following_speed(space, forward, speed))
	var error := desired_speed - speed
	car.throttle = clampf(error * 0.25 + 0.09, 0.0, 0.85)
	car.brake = clampf((-error - 0.13) * 0.27, 0.0, 1.0)
	if desired_speed < 0.15:
		car.throttle = 0.0
		car.brake = maxf(car.brake, 0.45)


func _closest_station(position: Vector3) -> float:
	var ground_position := Vector3(position.x, 0.0, position.z)
	var nearby := floori(_station / _step)
	var segment_count := _path.size() - 1
	var first := nearby - 5 if _closed else maxi(0, nearby - 5)
	var end := nearby + 10 if _closed else mini(segment_count, nearby + 10)
	var best := INF
	var result := _station
	for index in range(first, end):
		# Keep the station unwrapped so a seam crossing preserves progress.
		var path_index := posmod(index, segment_count) if _closed else index
		var a := _path[path_index]
		var segment := _path[path_index + 1] - a
		var fraction := clampf((ground_position - a).dot(segment) / segment.length_squared(), 0, 1)
		var distance := ground_position.distance_squared_to(a + fraction * segment)
		if distance < best:
			best = distance
			result = (index + fraction) * _step
	return result


func _course_frame(station: float) -> Transform3D:
	var distance := fposmod(station, _length) if _closed else station
	return _course.get_course_transform(distance)


func _route_speed(position: Vector3) -> float:
	var here := _course_frame(_station - 1.5)
	var ahead := _course_frame(_station + 15.0)
	var bend := here.basis.z.angle_to(ahead.basis.z)
	var corner_speed := minf(cruise_speed, CORNER_SPEED)
	var target := lerpf(cruise_speed, corner_speed, clampf(bend / 1.15, 0.0, 1.0))
	if not _closed and _station > _length - 12.0:
		var finish: Transform3D = _course.get_course_transform(_length)
		var remaining := 7.0 + (position - finish.origin).dot(finish.basis.z)
		target = minf(target, sqrt(2.0 * 4.0 * maxf(0.0, remaining)))
	return target


func _merge_blocked(space: PhysicsDirectSpaceState3D, forward: Vector3) -> bool:
	var right := forward.cross(Vector3.UP)
	for offset: float in [-1.35, 0.5, 2.2]:
		var start := car.global_position + forward * offset
		if not _vehicle_ray(space, start, right, 3.3).is_empty():
			return true
	return false


func _following_speed(space: PhysicsDirectSpaceState3D, forward: Vector3, speed: float) -> float:
	var right := forward.cross(Vector3.UP)
	var nose := car.global_position + forward * FRONT_BUMPER
	var range_m := clampf(speed * 1.55 + 7.0, 11.0, 28.0)
	var permitted := INF
	for offset: float in [-0.70, 0.0, 0.70]:
		var start := nose + right * offset
		var hit := _vehicle_ray(space, start, forward, range_m)
		if hit.is_empty():
			continue
		var lead_velocity := Vector3.ZERO
		if hit.collider is RigidBody3D:
			lead_velocity = hit.collider.linear_velocity
		var lead_speed := maxf(0.0, lead_velocity.dot(forward))
		var point: Vector3 = hit.position
		var gap := start.distance_to(point) - 2.6 - lead_speed * 0.5
		permitted = minf(permitted, lead_speed + sqrt(2.0 * 3.1 * maxf(0.0, gap)))
	return permitted


func _vehicle_ray(
	space: PhysicsDirectSpaceState3D, from: Vector3, heading: Vector3, distance: float
) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(
		from, from + heading * distance, VEHICLE_MASK, [car.get_rid()]
	)
	ray.hit_from_inside = true
	return space.intersect_ray(ray)
