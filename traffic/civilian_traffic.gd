extends Node3D
## Controls physical chassis on Harbor's two east-terminal lane loops.

const LaneLoop = preload("res://traffic/lane_loop.gd")
const Car = preload("res://vehicle/car.gd")

const EAST_TERMINAL := [
	Vector2(60, -60), Vector2(180, -60), Vector2(180, 60), Vector2(60, 60),
]
const PORT_DEPOT := [
	Vector2(60, 60), Vector2(180, 60), Vector2(180, 180), Vector2(60, 180),
]
const SPAWN_HEIGHT := 0.80
const BUMPER := 1.83
const WHEELBASE := 2.48
const STREET_AND_VEHICLE_COLLISION := 3

class Driver:
	var car: Car
	var route: LaneLoop
	var cruise_speed: float

@export var vehicle_scene: PackedScene
@export var signals_path: NodePath

var cars: Array[RigidBody3D] = []

var _drivers: Array[Driver] = []
var _signals: Node


func _ready() -> void:
	if vehicle_scene == null:
		push_error("Civilian traffic requires a vehicle scene.")
		return
	if not signals_path.is_empty():
		_signals = get_node_or_null(signals_path)
		if _signals == null or not _signals.has_method("is_green"):
			push_error("Civilian traffic requires a signal controller at signals_path.")
			_signals = null
	var east := LaneLoop.new(PackedVector2Array(EAST_TERMINAL))
	var south := LaneLoop.new(PackedVector2Array(PORT_DEPOT))
	_spawn(east, Vector3(92.0, 0.0, -56.34), 10.6)
	_spawn(east, Vector3(63.66, 0.0, 26.0), 10.1)
	_spawn(south, Vector3(96.0, 0.0, 63.66), 11.2)
	_spawn(south, Vector3(176.34, 0.0, 128.0), 9.7)


func _spawn(route: LaneLoop, near_position: Vector3, cruise_speed: float) -> void:
	var instance := vehicle_scene.instantiate()
	var car := instance as Car
	if car == null:
		instance.free()
		push_error("Civilian traffic vehicles must use the Car physics controller.")
		return
	var station := route.closest_station(near_position)
	var spawn := route.position_at(station) + Vector3.UP * SPAWN_HEIGHT
	car.name = "Civilian%02d" % (cars.size() + 1)
	car.transform = Transform3D(Basis.looking_at(route.heading_at(station)), spawn)
	car.player_controlled = false
	car.brake = 0.25
	add_child(car)
	cars.append(car)
	var driver := Driver.new()
	driver.car = car
	driver.route = route
	driver.cruise_speed = cruise_speed
	_drivers.append(driver)


func _physics_process(_delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for driver in _drivers:
		_drive(driver, space)


func _drive(driver: Driver, space: PhysicsDirectSpaceState3D) -> void:
	var car := driver.car
	var route := driver.route
	var position := to_local(car.global_position)
	position.y = 0.0
	var forward := -car.transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.1 or car.global_basis.y.dot(Vector3.UP) < 0.45:
		car.throttle = 0.0
		car.brake = 1.0
		return
	forward = forward.normalized()
	var world_heading := global_basis * forward
	var speed := maxf(0.0, car.linear_velocity.dot(world_heading))
	var station := route.closest_station(position)
	var rear_axle := position - forward * (WHEELBASE * 0.5)
	var rear_station := route.closest_station(rear_axle)
	var lookahead := clampf(5.0 + speed * 0.47, 5.0, 11.0)
	var target := route.position_at(rear_station + lookahead)
	var to_target := target - rear_axle
	var angle := forward.signed_angle_to(to_target.normalized(), Vector3.UP)
	var effective_distance := maxf(3.5, to_target.length())
	var wheel_angle := atan(2.0 * WHEELBASE * sin(angle) / effective_distance)
	var max_steer := lerpf(0.53, 0.14, clampf(speed / 42.0, 0.0, 1.0))
	car.steering = clampf(wheel_angle / max_steer - car.angular_velocity.y * 0.10, -1.0, 1.0)

	var bend := route.heading_at(station - 1.6).angle_to(route.heading_at(station + 12.0))
	var desired_speed := lerpf(driver.cruise_speed, 5.5, clampf(bend / 1.3, 0.0, 1.0))
	desired_speed = minf(desired_speed, _signal_speed(route, station))
	desired_speed = minf(desired_speed, _clearance_speed(car, world_heading, speed, space))
	var error := desired_speed - speed
	car.throttle = clampf(error * 0.23 + 0.085, 0.0, 0.65)
	car.brake = clampf((-error - 0.12) * 0.17, 0.0, 1.0)
	if desired_speed < 0.15:
		car.throttle = 0.0
		car.brake = maxf(car.brake, 0.32)


func _signal_speed(route: LaneLoop, station: float) -> float:
	if _signals == null:
		return INF
	var target := INF
	for approach in route.approaches:
		var gap := route.distance_ahead(station, approach.station)
		if gap > 29.0 or _signals.is_green(approach.intersection, approach.heading):
			continue
		target = minf(target, sqrt(2.0 * 2.3 * maxf(0.0, gap - 1.0)))
	return target


func _clearance_speed(
	car: Car, forward: Vector3, speed: float, space: PhysicsDirectSpaceState3D
) -> float:
	var side := forward.cross(Vector3.UP)
	var range_m := clampf(speed * 1.45 + 8.0, 12.0, 26.0)
	var nose := car.global_position + forward * BUMPER
	var permitted_speed := INF
	for offset: float in [-0.69, 0.0, 0.69]:
		var from := nose + side * offset
		var query := PhysicsRayQueryParameters3D.create(
			from, from + forward * range_m, STREET_AND_VEHICLE_COLLISION, [car.get_rid()]
		)
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var collision_point: Vector3 = hit.position
		var gap := from.distance_to(collision_point)
		var lead_speed := 0.0
		if hit.collider is RigidBody3D:
			var body: RigidBody3D = hit.collider
			lead_speed = maxf(0.0, body.linear_velocity.dot(forward))
		var free_distance := maxf(0.0, gap - 2.4 - lead_speed * 0.52)
		permitted_speed = minf(permitted_speed, lead_speed + sqrt(2.0 * 2.65 * free_distance))
	return permitted_speed
