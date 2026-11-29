extends SceneTree

const Ground = preload("res://proving_ground.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := Ground.instantiate()
	scene.profile_path = ""
	root.add_child(scene)
	var car = scene.get_node("Car")
	car.player_controlled = false
	await _ticks(90)
	if car.grounded_wheels != 4 or not (0.55 < car.position.y and car.position.y < 0.80):
		_fail("Suspension failed to settle with four grounded wheels at %s" % car.position)
		return
	car.throttle = 1.0
	await _ticks(150)
	var moving_speed: float = car.linear_velocity.length()
	if car.position.z > -10.0 or moving_speed < 7.0:
		_fail("Rear drive failed to accelerate the chassis: %s, %s m/s" % [car.position, moving_speed])
		return
	car.steering = 0.45
	await _ticks(48)
	if car.global_basis.z.x < 0.10:
		_fail("Front steering failed to yaw the chassis left")
		return
	car.steering = 0.0
	car.throttle = 0.0
	car.brake = 1.0
	await _ticks(130)
	if car.linear_velocity.length() > 1.0:
		_fail("Brakes failed to bring the car below 1 m/s")
		return
	print("4 vehicle checks passed: suspension, acceleration, steering and braking.")
	quit()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
