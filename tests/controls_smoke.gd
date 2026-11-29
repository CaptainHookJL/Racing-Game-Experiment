extends SceneTree

const Car = preload("res://vehicle/car.gd")
const Ground = preload("res://proving_ground.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ground := Ground.instantiate()
	ground.profile_path = ""
	root.add_child(ground)
	current_scene = ground
	var car: Car = ground.get_node("Car")
	var indicator: Label = ground.get_node("Overlay/Readout/Gauges/Engine")
	await _ticks(80)

	_key(KEY_M, true)
	await _ticks(2)
	_key(KEY_M, false)
	if car.powertrain.automatic or not indicator.text.begins_with("Manual"):
		_fail("M did not toggle the transmission and update the HUD")
		return

	_key(KEY_Q, true)
	await _ticks(14)
	_key(KEY_Q, false)
	if car.powertrain.gear != 0 or not indicator.text.contains("·  N  ·"):
		_fail("Q did not select and display neutral")
		return

	_key(KEY_E, true)
	await _ticks(14)
	_key(KEY_E, false)
	_key(KEY_UP, true)
	_key(KEY_F, true)
	await _ticks(80)
	_key(KEY_UP, false)
	_key(KEY_F, false)
	if car.powertrain.gear != 1 or car.position.z >= -2.0 or car.powertrain.nitrous_charge >= 1.0:
		_fail("Shift, throttle, and nitrous keys did not drive the car")
		return

	_key(KEY_R, true)
	await _ticks(2)
	_key(KEY_R, false)
	if absf(car.position.z) > 0.02 or car.powertrain.nitrous_charge != 1.0:
		_fail("Reset did not restore position and nitrous")
		return

	_key(KEY_T, true)
	await _ticks(8)
	_key(KEY_T, false)
	if current_scene == null or current_scene.name != &"TimeTrial":
		_fail("T did not open the time trial")
		return
	_key(KEY_ESCAPE, true)
	await _ticks(8)
	_key(KEY_ESCAPE, false)
	if current_scene == null or current_scene.name != &"ProvingGround":
		_fail("Escape did not return to the proving ground")
		return

	_key(KEY_H, true)
	await _ticks(8)
	_key(KEY_H, false)
	if current_scene == null or current_scene.name != &"Harbor":
		_fail("H did not open Harbor")
		return
	_key(KEY_ESCAPE, true)
	await _ticks(8)
	_key(KEY_ESCAPE, false)
	if current_scene == null or current_scene.name != &"ProvingGround":
		_fail("Escape from free roam did not open the proving ground")
		return

	print("8 keyboard and HUD checks passed: mode, neutral, boosted drive, reset and scene navigation.")
	quit()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for index in count:
		await physics_frame


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
