extends SceneTree

const Ground = preload("res://proving_ground.tscn")
const Car = preload("res://vehicle/car.gd")
const Race = preload("res://races/race_session.gd")

const GAS := &"drive_throttle"
const BRAKE := &"drive_brake"
const LEFT := &"drive_left"
const RIGHT := &"drive_right"
const BOOST := &"drive_nitrous"
const HANDBRAKE := &"drive_handbrake"
const EVENT_APPROACH := Vector3(-180, 0.85, 120)
const GARAGE_APPROACH := Vector3(-169, 0.85, 163)

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var ground := Ground.instantiate()
	ground.profile_path = ""
	root.add_child(ground)
	current_scene = ground
	await _ticks(80)
	var touch = _touch_layer(ground)
	if touch == null or not _has_button(touch, GAS):
		_expect(false, "Forced touch displays the production dashboard controls", "Start the test with -- --touch")
		_finish()
		return

	var player: Car = ground.car
	await _test_layout(touch)
	await _test_vehicle_inputs(player, touch)
	await _test_touch_shift(player, touch)
	await _test_touch_cancel(player, touch)
	await _test_focus_loss(player, touch)
	var harbor = await _enter_harbor(touch)
	if harbor != null:
		var harbor_touch = _touch_layer(harbor)
		if harbor_touch != null:
			await _test_career_pause(harbor, harbor_touch)
			await _test_sprint_button(harbor, harbor_touch)
			await _test_garage_pause(harbor, harbor_touch)
			await _test_platform_back(harbor, harbor_touch)
			await _test_back_to_practice(harbor, harbor_touch)
		else:
			_expect(false, "Harbor loads its own touch controls", "No Harbor control layer")
	_finish()


func _test_layout(touch) -> void:
	var visible_rect := root.get_visible_rect()
	var visible_buttons := true
	for action: StringName in [GAS, BRAKE, LEFT, RIGHT, BOOST, HANDBRAKE]:
		var button: Rect2 = touch.get_button_rect(action)
		visible_buttons = visible_buttons and button.has_area() and visible_rect.encloses(button)
	_expect(
		visible_buttons
			and not touch.get_button_rect(GAS).intersects(touch.get_button_rect(LEFT))
			and not touch.get_button_rect(GAS).intersects(touch.get_button_rect(BRAKE)),
		"Steering, pedals, handbrake, and nitrous fit on the landscape viewport",
		"viewport %s, throttle %s" % [visible_rect.size, touch.get_button_rect(GAS)],
	)
	var full_size: Vector2 = touch.get_button_rect(GAS).size
	var saved_scale := root.content_scale_size
	root.content_scale_size = Vector2i(928, 522)
	root.size = Vector2i(928, 522)
	await _ticks(5)
	var compact: Rect2 = touch.get_button_rect(GAS)
	_expect(
		compact.has_area() and compact.size.x < full_size.x and root.get_visible_rect().encloses(compact)
			and not compact.intersects(touch.get_button_rect(BRAKE)),
		"Compact landscape layout scales and separates the pedals",
		"viewport %s, pedal width %.1f instead of %.1f" % [
			root.get_visible_rect().size, compact.size.x, full_size.x,
		],
	)
	root.content_scale_size = saved_scale
	root.size = Vector2i(1280, 720)
	await _ticks(5)


func _test_vehicle_inputs(player: Car, touch) -> void:
	var gas := _point(touch, GAS)
	var left := _point(touch, LEFT)
	var right := _point(touch, RIGHT)
	var boost := _point(touch, BOOST)
	var brake := _point(touch, BRAKE)
	var initial := player.global_position
	_finger(1, gas, true)
	await _ticks(90)
	_finger(2, left, true)
	await _ticks(32)
	_expect(
		player.throttle > 0.9 and player.steering > 0.9
			and player.global_position.distance_to(initial) > 4.0 and player.global_basis.z.x > 0.10,
		"Concurrent throttle and left-steering touches drive and yaw the real chassis",
		"travel %.2f m, yaw x %.2f, throttle %.2f, steer %.2f" % [
			player.global_position.distance_to(initial), player.global_basis.z.x,
			player.throttle, player.steering,
		],
	)
	_drag(2, left, right)
	await _ticks(5)
	var switched_steer := player.steering
	_finger(2, right, false)
	await _ticks(5)
	_expect(
		switched_steer < -0.9 and is_zero_approx(player.steering) and player.throttle > 0.9,
		"Dragging the steering finger across directions and lifting leaves throttle held",
		"drag steer %.2f, released steer %.2f, throttle %.2f" % [
			switched_steer, player.steering, player.throttle,
		],
	)
	var charge_before := player.powertrain.nitrous_charge
	_finger(3, boost, true)
	await _ticks(5)
	var boost_applied := player.nitrous_requested
	await _ticks(43)
	var charge := player.powertrain.nitrous_charge
	_finger(3, boost, false)
	await _ticks(3)
	_expect(
		boost_applied and charge < charge_before - 0.02 and player.throttle > 0.9 and not player.nitrous_requested,
		"A separate nitrous finger consumes charge and releases independently",
		"remaining charge %.2f, throttle %.2f" % [charge, player.throttle],
	)

	_finger(1, gas, false)
	var rolling_speed := _road_speed(player)
	_finger(4, brake, true)
	await _ticks(28)
	var braking_speed := _road_speed(player)
	var brake_applied := player.brake > 0.9 and player.brake_lights_on
	_finger(4, brake, false)
	await _ticks(5)
	_expect(
		brake_applied and rolling_speed > 5.0 and braking_speed < rolling_speed - 1.0
			and is_zero_approx(player.brake) and is_zero_approx(player.throttle),
		"The brake touch slows the car, illuminates its lamps, and releases cleanly",
		"rolling %.2f m/s, braking %.2f m/s" % [rolling_speed, braking_speed],
	)


func _test_touch_shift(player: Car, touch) -> void:
	await _tap(touch, &"drive_reset")
	await _ticks(65)
	var recovered := _road_speed(player) < 0.1 and player.global_position.length() < 1.0
	await _tap(touch, &"drive_toggle_transmission")
	await _tap(touch, &"drive_shift_down")
	await _ticks(14)
	var neutral := player.powertrain.gear == 0 and not player.powertrain.automatic
	await _tap(touch, &"drive_shift_up")
	await _ticks(14)
	_expect(
		recovered and neutral and player.powertrain.gear == 1 and not player.powertrain.automatic,
		"Touch reset and manual shift buttons use the same gameplay controls",
		"recovered %s, neutral %s, gear %d" % [recovered, neutral, player.powertrain.gear],
	)
	await _tap(touch, &"drive_toggle_transmission")


func _test_focus_loss(player: Car, touch) -> void:
	var gas := _point(touch, GAS)
	var right := _point(touch, RIGHT)
	_finger(5, gas, true)
	_finger(6, right, true)
	await _ticks(6)
	var held := player.throttle > 0.9 and player.steering < -0.9
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _ticks(6)
	var suspended := is_zero_approx(player.throttle) and is_zero_approx(player.steering)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_drag(5, gas, gas)
	await _ticks(6)
	var stray_drag_rejected := is_zero_approx(player.throttle)
	_finger(5, gas, false)
	_finger(6, right, false)

	_finger(7, gas, true)
	await _ticks(6)
	var resumed := player.throttle > 0.9
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _ticks(6)
	var focus_cleared := is_zero_approx(player.throttle)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_finger(7, gas, false)
	_expect(
		held and suspended and stray_drag_rejected and resumed and focus_cleared and _driving_neutral(),
		"Suspension and focus loss release touches, and only a fresh press resumes driving",
		"paused release %s, stale drag rejected %s, fresh press %s, focus release %s" % [
			suspended, stray_drag_rejected, resumed, focus_cleared,
		],
	)


func _test_touch_cancel(player: Car, touch) -> void:
	var gas := _point(touch, GAS)
	_finger(11, gas, true)
	_finger(12, gas, true)
	await _ticks(5)
	_finger(11, gas, false, true)
	await _ticks(5)
	var second_held := player.throttle > 0.9
	_finger(12, gas, false, true)
	await _ticks(5)
	_expect(
		second_held and is_zero_approx(player.throttle) and _driving_neutral(),
		"Canceling one of two throttle fingers leaves the other active until canceled",
		"second held %s, final throttle %.2f" % [second_held, player.throttle],
	)


func _enter_harbor(touch):
	var gas := _point(touch, GAS)
	_finger(8, gas, true)
	await _ticks(5)
	var held := Input.is_action_pressed(GAS)
	await _tap(touch, &"district_enter")
	await _ticks(12)
	var harbor = current_scene
	var entered: bool = is_instance_valid(harbor) and harbor.name == &"Harbor"
	var initially_neutral := _driving_neutral()
	var no_stray_drive := false
	if entered:
		var new_touch = _touch_layer(harbor)
		if new_touch != null and _has_button(new_touch, GAS):
			var new_gas := _point(new_touch, GAS)
			_drag(8, gas, new_gas)
			await _ticks(7)
			no_stray_drive = is_zero_approx(harbor.car.throttle)
	_finger(8, gas, false)
	_expect(
		held and entered and initially_neutral and no_stray_drive,
		"The Harbor touch link changes scenes and clears a finger that was holding throttle",
		"entered %s, held before switch %s, stale drag rejected %s" % [
			entered, held, no_stray_drive,
		],
	)
	return harbor if entered else null


func _test_career_pause(harbor, touch) -> void:
	var gas := _point(touch, GAS)
	_finger(9, gas, true)
	await _ticks(5)
	await _tap(touch, &"career_toggle")
	await _ticks(5)
	var journal = harbor.get_node("CareerJournal")
	var opened: bool = (
		harbor.career_open and paused and journal.visible and _driving_neutral()
		and not _has_button(touch, GAS)
	)
	if opened:
		var close: Button = journal._close
		await _tap_ui(close)
	await _ticks(5)
	_finger(9, gas, false)
	_expect(
		opened and not harbor.career_open and not paused and _has_button(touch, GAS),
		"Career opens via touch, releases the pedal, and its visible Back button resumes play",
		"opened %s, still paused %s" % [opened, paused],
	)
	if paused:
		harbor.close_career()


func _test_sprint_button(harbor, touch) -> void:
	var player: Car = harbor.car
	player.recover_at(Transform3D(Basis.IDENTITY, EVENT_APPROACH))
	await _ticks(75)
	await _tap(touch, &"trial_start")
	await _ticks(10)
	var staged: bool = (
		harbor.in_event and harbor.event_id == "harbor_sprint_v1"
		and harbor.session.state == Race.State.COUNTDOWN and not player.drive_enabled
	)
	if staged:
		await _tap(touch, &"trial_leave")
	await _ticks(10)
	_expect(
		staged and is_instance_valid(harbor) and current_scene == harbor and not harbor.in_event
			and player.drive_enabled,
		"Harbor's touch buttons stage Sprint and return to free roam during countdown",
		"staged %s, scene %s" % [staged, current_scene.name],
	)


func _test_garage_pause(harbor, touch) -> void:
	var player: Car = harbor.car
	player.recover_at(Transform3D(Basis.IDENTITY, GARAGE_APPROACH))
	await _ticks(75)
	await _tap(touch, &"garage_toggle")
	await _ticks(5)
	var garage = harbor.get_node("GarageView")
	var opened: bool = harbor.garage_open and paused and garage.visible and not _has_button(touch, GAS)
	if opened:
		await _tap_ui(garage.get_node("%CloseButton"))
	await _ticks(5)
	_expect(
		opened and not harbor.garage_open and not paused and _has_button(touch, GAS),
		"The garage touch button and in-menu Back button pause and resume the district",
		"opened %s, still paused %s" % [opened, paused],
	)
	if paused:
		harbor.close_garage()


func _test_back_to_practice(harbor, touch) -> void:
	var held := _point(touch, LEFT)
	_finger(10, held, true)
	await _ticks(4)
	await _tap(touch, &"trial_leave")
	await _ticks(12)
	var returned := (
		not is_instance_valid(harbor) and current_scene != null and current_scene.name == &"ProvingGround"
	)
	var released := _driving_neutral()
	_finger(10, held, false)
	_expect(
		returned and released,
		"The Harbor Back touch returns to practice without carrying held steering",
		"returned %s, actions neutral %s" % [returned, released],
	)


func _test_platform_back(harbor, touch) -> void:
	await _tap(touch, &"career_toggle")
	var menu_open: bool = harbor.career_open and paused
	if menu_open:
		harbor.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _ticks(4)
	var closed_menu: bool = menu_open and not harbor.career_open and not paused
	var player: Car = harbor.car
	player.recover_at(Transform3D(Basis.IDENTITY, EVENT_APPROACH))
	await _ticks(75)
	await _tap(touch, &"trial_start")
	await _ticks(5)
	var event_open: bool = harbor.in_event
	if event_open:
		harbor.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _ticks(5)
	_expect(
		closed_menu and event_open and not harbor.in_event and current_scene == harbor and player.drive_enabled,
		"The Android Back notification closes a modal or race and leaves Harbor playable",
		"closed modal %s, canceled event %s" % [closed_menu, event_open and not harbor.in_event],
	)


func _touch_layer(scene: Node):
	return scene.get_node_or_null("Overlay/TouchControls")


func _has_button(touch, action: StringName) -> bool:
	var available: Rect2 = touch.get_button_rect(action)
	return available.has_area()


func _point(touch, action: StringName) -> Vector2:
	var target: Rect2 = touch.get_button_rect(action)
	return target.get_center()


func _tap(touch, action: StringName) -> void:
	if not _has_button(touch, action):
		_expect(false, "Touch action %s is available" % action, "No button rectangle")
		return
	await _tap_at(_point(touch, action))


func _tap_ui(button: Button) -> void:
	await _tap_at(button.get_global_rect().get_center())


func _tap_at(position: Vector2) -> void:
	_finger(0, position, true)
	await _ticks(2)
	_finger(0, position, false)
	await _ticks(2)


func _finger(index: int, position: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _drag(index: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _road_speed(car: Car) -> float:
	var velocity := car.linear_velocity
	return Vector2(velocity.x, velocity.z).length()


func _driving_neutral() -> bool:
	for action: StringName in [GAS, BRAKE, LEFT, RIGHT, BOOST, HANDBRAKE]:
		if Input.is_action_pressed(action):
			return false
	return true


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
	print("Mobile checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
