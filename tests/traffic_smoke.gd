extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const Car = preload("res://vehicle/car.gd")
const RaceSession = preload("res://races/race_session.gd")

const EASTBOUND_Z := -56.34
const NORTHBOUND_SIGNAL := Vector2(60, -60)
const NORTHBOUND_STOP_LINE := -47.4
const SIGNAL_CENTERS := [
	Vector2(-60, -60), Vector2(60, -60), Vector2(-60, 60), Vector2(60, 60),
]

var _passed := 0
var _failed := 0
var _body_contacts: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var district = _create_district()
	var fleet = district.get_node_or_null("Traffic")
	var signals = district.get_node_or_null("Signals")
	if fleet == null or signals == null or fleet.cars.size() != 4:
		_expect(false, "Harbor loads four civilian vehicles and its signals", "fleet or signals missing")
		district.queue_free()
		await process_frame
		_finish()
		return

	var cars: Array[RigidBody3D] = fleet.cars
	_watch_contacts(cars)
	await _ticks(20)
	var min_gap := _minimum_pair_distance(cars)
	_expect(
		min_gap > 10.0 and cars.all(func(car: Car) -> bool: return not car.player_controlled),
		"Four autonomous city cars spawn clear of each other",
		"minimum center spacing %.2f m" % min_gap,
	)
	await _test_lane_motion(cars[0])
	await _test_signal_phase(cars[1], signals)
	district.queue_free()
	await process_frame

	district = _create_district()
	fleet = district.get_node("Traffic")
	_watch_contacts(fleet.cars)
	await _test_following(district.car, fleet.cars[0])
	await _test_sprint_access(district, fleet.cars)
	_expect(
		_body_contacts.is_empty(),
		"Tested traffic flows avoid chassis collisions",
		"%d vehicle contacts%s" % [
			_body_contacts.size(), "" if _body_contacts.is_empty() else " " + str(_body_contacts),
		],
	)
	district.queue_free()
	await process_frame
	_finish()


func _test_lane_motion(car: Car) -> void:
	var start_x := car.global_position.x
	var max_lane_error := 0.0
	var peak_speed := 0.0
	var minimum_wheels := 4
	for tick in 310:
		max_lane_error = maxf(max_lane_error, absf(car.global_position.z - EASTBOUND_Z))
		peak_speed = maxf(peak_speed, car.linear_velocity.x)
		minimum_wheels = mini(minimum_wheels, car.grounded_wheels)
		await physics_frame
	var travel := car.global_position.x - start_x
	_expect(
		travel > 12.0 and max_lane_error < 1.0 and peak_speed > 4.0 and minimum_wheels >= 3,
		"An autonomous rigid body accelerates along its eastbound lane",
		"%.2f m forward, max lane error %.2f m, peak speed %.2f m/s, min contacts %d" % [
			travel, max_lane_error, peak_speed, minimum_wheels,
		],
	)


func _test_signal_phase(car: Car, signals) -> void:
	var held_ticks := 0
	var longest_hold := 0
	var closest_on_red := INF
	var mutually_green := false
	var observed_red_stop := false
	var passed_on_green := false
	for tick in 1900:
		var north_green: bool = signals.is_green(NORTHBOUND_SIGNAL, Vector2.UP)
		var east_green: bool = signals.is_green(NORTHBOUND_SIGNAL, Vector2.RIGHT)
		for center: Vector2 in SIGNAL_CENTERS:
			var ns: bool = signals.is_green(center, Vector2.UP)
			var ew: bool = signals.is_green(center, Vector2.RIGHT)
			mutually_green = mutually_green or (ns and ew)

		var stop_gap := car.global_position.z - NORTHBOUND_STOP_LINE
		if east_green and not north_green and not passed_on_green:
			closest_on_red = minf(closest_on_red, stop_gap)
			if stop_gap > 1.8 and stop_gap < 6.5 and absf(car.linear_velocity.z) < 0.45:
				held_ticks += 1
				longest_hold = maxi(longest_hold, held_ticks)
				observed_red_stop = observed_red_stop or held_ticks >= 45
			else:
				held_ticks = 0
		else:
			held_ticks = 0

		if observed_red_stop and north_green and stop_gap < -4.0 and car.linear_velocity.z < -2.0:
			passed_on_green = true
			break
		await physics_frame
	_expect(
		observed_red_stop and closest_on_red > 1.8,
		"A northbound car stops before the stop line while cross traffic has green",
		"nearest center gap %.2f m, longest stop %.2f s" % [
			closest_on_red, float(longest_hold) / 60.0,
		],
	)
	_expect(
		passed_on_green and not mutually_green,
		"The waiting car resumes when its signal turns green without conflicting greens",
		"passed %s, conflicting greens %s" % [passed_on_green, mutually_green],
	)


func _test_following(player: Car, follower: Car) -> void:
	player.brake = 1.0
	var lane_pose := Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(127, 0.85, EASTBOUND_Z))
	player.recover_at(lane_pose)
	await _ticks(30)

	var start_x := follower.global_position.x
	var minimum_gap := INF
	var held_ticks := 0
	for tick in 760:
		var gap := player.global_position.x - follower.global_position.x
		minimum_gap = minf(minimum_gap, gap)
		if gap > 4.0 and gap < 14.0 and follower.linear_velocity.length() < 0.5:
			held_ticks += 1
			if held_ticks >= 48:
				break
		else:
			held_ticks = 0
		await physics_frame
	var held_x := follower.global_position.x
	_expect(
		held_ticks >= 48 and minimum_gap > 4.0 and held_x - start_x > 10.0,
		"A traffic car approaches and stops behind the parked player with clearance",
		"travel %.2f m, minimum gap %.2f m, held %.2f s" % [
			held_x - start_x, minimum_gap, float(held_ticks) / 60.0,
		],
	)

	player.brake = 0.0
	player.throttle = 1.0
	var follower_moved := false
	for tick in 205:
		var gap := player.global_position.x - follower.global_position.x
		minimum_gap = minf(minimum_gap, gap)
		if follower.global_position.x > held_x + 3.0 and follower.linear_velocity.x > 2.0:
			follower_moved = true
			break
		await physics_frame
	player.throttle = 0.0
	player.brake = 1.0
	_expect(
		follower_moved and minimum_gap > 4.0,
		"The follower resumes under power as the player pulls away",
		"follower resumes %.2f m ahead at %.2f m/s, minimum gap %.2f m" % [
			follower.global_position.x - held_x, follower.linear_velocity.x, minimum_gap,
		],
	)


func _test_sprint_access(district, cars: Array[RigidBody3D]) -> void:
	var player: Car = district.car
	player.recover_at(Transform3D(Basis.IDENTITY, Vector3(-180, 0.85, 120)))
	await _ticks(35)
	district.start_trial()
	for tick in 245:
		if district.session.state == RaceSession.State.RUNNING:
			break
		await physics_frame
	var starts := PackedVector3Array()
	for car in cars:
		starts.append(car.global_position)

	player.brake = 0.0
	player.throttle = 1.0
	for tick in 255:
		if district.session.state != RaceSession.State.RUNNING or district.session.next_gate_index != 1:
			break
		await physics_frame
	var traffic_movers := 0
	for index in cars.size():
		if cars[index].global_position.distance_to(starts[index]) > 2.0:
			traffic_movers += 1
	_expect(
		district.session.state == RaceSession.State.RUNNING and district.session.next_gate_index == 2
			and traffic_movers >= 1,
		"Harbor Sprint clears the first checkpoint while civilian traffic keeps moving",
		"race state %d, next gate %d, %d active traffic cars" % [
			district.session.state, district.session.next_gate_index, traffic_movers,
		],
	)


func _create_district():
	var district = Harbor.instantiate()
	district.profile_path = ""
	root.add_child(district)
	district.car.player_controlled = false
	return district


func _minimum_pair_distance(cars: Array[RigidBody3D]) -> float:
	var minimum := INF
	for first in cars.size():
		for second in range(first + 1, cars.size()):
			minimum = minf(minimum, cars[first].global_position.distance_to(cars[second].global_position))
	return minimum


func _watch_contacts(cars: Array[RigidBody3D]) -> void:
	for car in cars:
		car.max_contacts_reported = 8
		car.contact_monitor = true
		car.body_entered.connect(_on_body_contact.bind(car))


func _on_body_contact(other: Node, car: Car) -> void:
	if other is Car:
		_body_contacts.append("%s hit %s" % [car.name, other.name])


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


func _finish() -> void:
	print("Traffic checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
