extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const Car = preload("res://vehicle/car.gd")
const RaceSession = preload("res://races/race_session.gd")
const Catalog = preload("res://garage/catalog.gd")
const Profile = preload("res://garage/profile.gd")

const ENGINE_ID := "engine_stage_1"
const PAINT_ID := "oxide_red"
const BRAKES_ID := "brakes_fast_road"
const TYRES_ID := "tyres_street_sport"
const SPRINT_ID := "harbor_sprint_v1"
const SPRINT_REWARD := 500
const STOCK_LAUNCH := Vector3(-180, 0.85, 150)
const GARAGE_APPROACH := Vector3(-169, 0.85, 163)
const EVENT_APPROACH := Vector3(-180, 0.85, 120)
const PAINT_MATERIAL := "Vesper | ultramarine metallic"

var _profile_path: String
var _records_path: String
var _run_id: String
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_run_id = "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_profile_path = "user://garage_smoke_%s.json" % _run_id
	_records_path = "user://garage_smoke_%s.cfg" % _run_id
	var district = _create_district()
	var player: Car = district.car
	await _ticks(75)

	await _tap_key(KEY_B)
	_expect(
		not district.garage_open and district.get_garage_distance() > 10.0,
		"Garage action rejects a driver outside the entrance radius",
		"entrance %.2f m away" % district.get_garage_distance(),
	)
	var baseline_torque := player.powertrain.spec.peak_torque
	var baseline_speed := await _measure_launch(player)
	var baseline_paint := _body_paint(player, PAINT_MATERIAL)
	var traffic = district.get_node("Traffic")
	var commuter: Car = traffic.cars[0]
	var commuter_torque := commuter.powertrain.spec.peak_torque
	var commuter_paint := _body_paint(commuter, "Milled ochre")

	player.recover_at(Transform3D(Basis.IDENTITY, GARAGE_APPROACH))
	await _ticks(75)
	await _check_approach_speed(district)
	await _tap_key(KEY_B)
	var opened: bool = district.garage_open
	_expect(
		opened and district.get_garage_distance() < 10.0,
		"B opens the garage from the entrance at a stop",
		"entrance %.2f m away, speed %.2f m/s" % [
			district.get_garage_distance(), player.linear_velocity.length(),
		],
	)
	if opened:
		await _check_pause(district, commuter)
		var view = district.find_child("GarageView", true, false)
		if view == null:
			_expect(false, "The visible garage provides a catalog and preview", "GarageView missing")
		else:
			await _test_preview_and_install(district, view, baseline_torque, baseline_paint)
		await _tap_key(KEY_ESCAPE)
		_expect(
			not district.garage_open and not paused and player.drive_enabled,
			"Closing the garage resumes driving and simulation",
			"paused %s, drive enabled %s" % [paused, player.drive_enabled],
		)
		var tuned_speed := await _measure_launch(player)
		_expect(
			tuned_speed > baseline_speed * 1.08 and baseline_speed > 2.0,
			"An installed engine upgrade measurably improves a matched launch",
			"stock %.2f m/s, equipped %.2f m/s after 2.5 s" % [baseline_speed, tuned_speed],
		)
		_expect(
			is_equal_approx(commuter.powertrain.spec.peak_torque, commuter_torque)
				and _body_paint(commuter, "Milled ochre").is_equal_approx(commuter_paint),
			"Garage upgrades leave civilian drivetrain and paint unchanged",
			"civilian torque %.1f Nm" % commuter.powertrain.spec.peak_torque,
		)

	district.queue_free()
	paused = false
	await process_frame
	if opened:
		await _test_reload_and_reward(baseline_torque)
		await _test_tyres_and_brakes()
	_test_write_failure()
	_test_backup_recovery()
	_remove_fixture(_profile_path)
	_remove_fixture(_records_path)
	print("Garage checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_pause(district, commuter: Car) -> void:
	var player: Car = district.car
	var parked := player.global_position
	var traffic_before := commuter.global_position
	player.throttle = 1.0
	await _ticks(60)
	player.throttle = 0.0
	_expect(
		paused and player.global_position.distance_to(parked) < 0.08
			and commuter.global_position.distance_to(traffic_before) < 0.08,
		"Garage holds the player and traffic in place while the catalog is open",
		"player moved %.3f m, traffic moved %.3f m" % [
			player.global_position.distance_to(parked),
			commuter.global_position.distance_to(traffic_before),
		],
	)


func _check_approach_speed(district) -> void:
	var player: Car = district.car
	player.throttle = 0.58
	for tick in 150:
		if player.linear_velocity.length() > 3.6:
			break
		await physics_frame
	var speed := player.linear_velocity.length()
	var distance: float = district.get_garage_distance()
	await _tap_key(KEY_B)
	_expect(
		speed > 3.0 and distance < 10.0 and not district.garage_open,
		"Garage entry requires slowing down even within the approach radius",
		"entrance %.2f m away at %.2f m/s" % [distance, speed],
	)
	player.throttle = 0.0
	player.brake = 1.0
	await _ticks(84)
	player.brake = 0.0


func _test_preview_and_install(district, view: Node, stock_torque: float, stock_paint: Color) -> void:
	var profile: Profile = district.profile
	var player: Car = district.car
	var preview := view.get_node("%PreviewCar")
	var turntable: Node3D = view.get_node("%Turntable")
	var original_yaw := turntable.rotation.y
	var rotated := _press(view, "%RotateRight")
	_expect(
		rotated and absf(turntable.rotation.y - original_yaw) > 0.1,
		"Garage rotation control moves the preview while the district is paused",
		"yaw change %.1f degrees" % rad_to_deg(turntable.rotation.y - original_yaw),
	)
	var paint: Dictionary = Catalog.get_part(PAINT_ID)
	var paint_color: Color = paint.value
	var initial_cash := profile.cash
	var paint_selected := _select_catalog_part(view, PAINT_ID)
	await process_frame
	var preview_paint := _body_paint(preview, PAINT_MATERIAL)
	_expect(
		paint_selected and preview_paint.is_equal_approx(paint_color)
			and _body_paint(player, PAINT_MATERIAL).is_equal_approx(stock_paint)
			and profile.cash == initial_cash and not profile.is_owned(PAINT_ID),
		"Selecting a paint previews the new finish without buying or applying it",
		"preview %s, garage balance %d" % [preview_paint, profile.cash],
	)
	var paint_bought := _press(view, "%BuyButton")
	var paint_installed := _press(view, "%InstallButton")
	_expect(
		paint_bought and paint_installed and profile.is_owned(PAINT_ID)
			and profile.get_equipped_id("paint") == PAINT_ID
			and profile.cash == initial_cash - int(paint.price)
			and _body_paint(player, PAINT_MATERIAL).is_equal_approx(paint_color),
		"Buying and installing paint updates the saved loadout and actual chassis",
		"equipped %s, cash %d" % [profile.get_equipped_id("paint"), profile.cash],
	)

	var engine: Dictionary = Catalog.get_part(ENGINE_ID)
	var tuned_torque := stock_torque * float(engine.value)
	var cash_before := profile.cash
	var engine_selected := _select_catalog_part(view, ENGINE_ID)
	var bought := _press(view, "%BuyButton")
	_expect(
		engine_selected and bought and profile.is_owned(ENGINE_ID)
			and profile.get_equipped_id("engine").is_empty()
			and profile.cash == cash_before - int(engine.price)
			and is_equal_approx(player.powertrain.spec.peak_torque, stock_torque),
		"Buying an engine part acquires it once without equipping it",
		"balance %d, installed torque %.1f Nm" % [
			profile.cash, player.powertrain.spec.peak_torque,
		],
	)
	var money_after_buy := profile.cash
	var installed := _press(view, "%InstallButton")
	var first_install := player.powertrain.spec.peak_torque
	var removed := _press(view, "%RemoveButton")
	var restored := player.powertrain.spec.peak_torque
	var reinstalled := _select_catalog_part(view, ENGINE_ID) and _press(view, "%InstallButton")
	_expect(
		installed and removed and reinstalled and profile.is_owned(ENGINE_ID)
			and profile.get_equipped_id("engine") == ENGINE_ID and profile.cash == money_after_buy
			and is_equal_approx(first_install, tuned_torque)
			and is_equal_approx(restored, stock_torque)
			and is_equal_approx(player.powertrain.spec.peak_torque, tuned_torque),
		"Install, remove, and reinstall apply the torque change once with no extra charge",
		"stock %.1f Nm, tuned %.1f Nm, restored %.1f Nm, reapplied %.1f Nm" % [
			stock_torque, first_install, restored, player.powertrain.spec.peak_torque,
		],
	)

	var prior_save := FileAccess.get_file_as_string(_profile_path)
	var repeated := profile.buy_part(ENGINE_ID)
	var unaffordable := profile.buy_part("engine_stage_2")
	_expect(
		repeated == Profile.Result.ALREADY_OWNED and unaffordable == Profile.Result.INSUFFICIENT_CASH
			and profile.cash == money_after_buy and FileAccess.get_file_as_string(_profile_path) == prior_save,
		"Duplicate and unaffordable purchases leave both the balance and save unchanged",
		"duplicate code %d, unaffordable code %d, cash %d" % [
			repeated, unaffordable, profile.cash,
		],
	)


func _test_reload_and_reward(stock_torque: float) -> void:
	var district = _create_district()
	var player: Car = district.car
	var profile: Profile = district.profile
	await _ticks(70)
	var expected_cash := 1800 - int(Catalog.get_part(PAINT_ID).price) - int(Catalog.get_part(ENGINE_ID).price)
	var expected_torque := stock_torque * float(Catalog.get_part(ENGINE_ID).value)
	var expected_paint: Color = Catalog.get_part(PAINT_ID).value
	_expect(
		profile.cash == expected_cash and profile.is_owned(PAINT_ID) and profile.is_owned(ENGINE_ID)
			and profile.get_equipped_id("paint") == PAINT_ID and profile.get_equipped_id("engine") == ENGINE_ID
			and is_equal_approx(player.powertrain.spec.peak_torque, expected_torque)
			and _body_paint(player, PAINT_MATERIAL).is_equal_approx(expected_paint),
		"Fresh district reload applies saved inventory, paint, and drivetrain settings",
		"cash %d, torque %.1f Nm, paint %s" % [
			profile.cash, player.powertrain.spec.peak_torque, profile.get_equipped_id("paint"),
		],
	)
	player.recover_at(Transform3D(Basis.IDENTITY, EVENT_APPROACH))
	await _ticks(70)
	await _tap_key(KEY_T)
	var first_finish := await _run_sprint(district)
	var first_time: float = district.session.elapsed
	_expect(
		first_finish and profile.has_reward(SPRINT_ID) and profile.cash == expected_cash + SPRINT_REWARD,
		"A valid Sprint completion pays the configured reward",
		"finished %s in %.3f s, cash %d" % [first_finish, first_time, profile.cash],
	)
	await _tap_key(KEY_T)
	var second_finish := await _run_sprint(district)
	var restored := Profile.new(_profile_path)
	var loaded := restored.load_profile() == OK
	_expect(
		second_finish and loaded and restored.has_reward(SPRINT_ID)
			and profile.cash == expected_cash + SPRINT_REWARD and restored.cash == profile.cash,
		"Replaying and reloading the Sprint preserves the single reward payment",
		"replay %.3f s, current cash %d, reloaded cash %d" % [
			district.session.elapsed, profile.cash, restored.cash,
		],
	)
	district.queue_free()
	await process_frame


func _run_sprint(district) -> bool:
	var player: Car = district.car
	var route = district.route
	var length: float = route.get_course_length()
	for tick in 225:
		if district.session.state == RaceSession.State.RUNNING:
			break
		await physics_frame
	for tick in 5200:
		if district.session.state != RaceSession.State.RUNNING:
			break
		var station: float = route.get_course_station(player.global_position)
		var aim := station + 8.0
		var frame: Transform3D = route.get_course_transform(minf(length, aim))
		var to_target := frame.origin - frame.basis.z * maxf(0.0, aim - length) - player.global_position
		to_target.y = 0.0
		var forward := -player.global_basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var lateral_error := forward.signed_angle_to(to_target.normalized(), Vector3.UP)
		var target_speed := lerpf(14.0, 7.0, clampf(absf(lateral_error) / 0.65, 0.0, 1.0))
		var speed := player.linear_velocity.dot(forward)
		player.steering = clampf(lateral_error * 2.4, -1.0, 1.0)
		player.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
		player.brake = clampf((speed - target_speed) * 0.40, 0.0, 1.0)
		await physics_frame
	player.steering = 0.0
	player.throttle = 0.0
	player.brake = 0.0
	return district.session.state == RaceSession.State.FINISHED


func _test_write_failure() -> void:
	var path := "user://garage_smoke_missing_%s/profile.json" % _run_id
	var profile := Profile.new(path)
	var loaded := profile.load_profile() == OK
	var before := profile.cash
	var purchase := profile.buy_part(ENGINE_ID)
	var reward := profile.award_once(SPRINT_ID)
	_expect(
		loaded and purchase == Profile.Result.SAVE_FAILED and reward == Profile.Result.SAVE_FAILED
			and profile.cash == before and not profile.is_owned(ENGINE_ID)
			and not profile.has_reward(SPRINT_ID) and not FileAccess.file_exists(path),
		"A failed profile write rolls back both purchases and rewards",
		"purchase code %d, reward code %d, unchanged cash %d" % [purchase, reward, profile.cash],
	)
	_remove_fixture(path)


func _test_tyres_and_brakes() -> void:
	var path := "user://garage_smoke_chassis_%s.json" % _run_id
	var district = _create_district(path)
	var player: Car = district.car
	var civilian: Car = district.get_node("Traffic").cars[0]
	var stock_grip := player.tyre_grip
	var civilian_grip := civilian.tyre_grip
	var stock_braking := await _measure_braking(player)
	var view := await _open_fixture_garage(district)
	var brakes_bought := view != null and _buy_and_install(view, BRAKES_ID)
	await _tap_key(KEY_ESCAPE)
	var upgraded_braking := await _measure_braking(player)
	_expect(
		brakes_bought and district.profile.get_equipped_id("brakes") == BRAKES_ID
			and upgraded_braking > stock_braking + 0.18,
		"Fast Road Brakes increase deceleration under the same partial pedal input",
		"stock lost %.2f m/s, upgraded lost %.2f m/s over 50 ticks" % [
			stock_braking, upgraded_braking,
		],
	)
	view = await _open_fixture_garage(district)
	var tyres_bought := view != null and _buy_and_install(view, TYRES_ID)
	var expected_grip := stock_grip * float(Catalog.get_part(TYRES_ID).value)
	_expect(
		tyres_bought and district.profile.get_equipped_id("tyres") == TYRES_ID
			and is_equal_approx(player.tyre_grip, expected_grip)
			and is_equal_approx(civilian.tyre_grip, civilian_grip),
		"Street Sport Tyres increase the player's tyre grip while civilian tyres stay stock",
		"stock %.3f, player %.3f, civilian %.3f" % [stock_grip, player.tyre_grip, civilian.tyre_grip],
	)
	district.queue_free()
	await process_frame
	_remove_fixture(path)


func _open_fixture_garage(district) -> Node:
	var player: Car = district.car
	player.recover_at(Transform3D(Basis.IDENTITY, GARAGE_APPROACH))
	await _ticks(75)
	await _tap_key(KEY_B)
	return district.get_node_or_null("GarageView") if district.garage_open else null


func _buy_and_install(view: Node, part_id: String) -> bool:
	return (
		_select_catalog_part(view, part_id)
		and _press(view, "%BuyButton")
		and _press(view, "%InstallButton")
	)


func _measure_braking(car: Car) -> float:
	car.recover_at(Transform3D(Basis.IDENTITY, STOCK_LAUNCH))
	await _ticks(75)
	car.linear_velocity = Vector3.FORWARD * 11.0
	await _ticks(20)
	var speed := car.linear_velocity.dot(Vector3.FORWARD)
	car.brake = 0.22
	await _ticks(50)
	var drop := speed - car.linear_velocity.dot(Vector3.FORWARD)
	car.brake = 0.0
	return drop


func _test_backup_recovery() -> void:
	var path := "user://garage_smoke_backup_%s.json" % _run_id
	var profile := Profile.new(path)
	var loaded := profile.load_profile() == OK
	var bought := profile.buy_part(ENGINE_ID) == Profile.Result.OK
	var previous_cash := profile.cash
	var equipped := profile.equip_part("engine", ENGINE_ID) == Profile.Result.OK
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	if corrupt != null:
		corrupt.store_string("{")
		corrupt.close()
	var restored := Profile.new(path)
	var recovered := restored.load_profile() == OK
	_expect(
		loaded and bought and equipped and corrupt != null and recovered and restored.was_recovered
			and restored.cash == previous_cash and restored.is_owned(ENGINE_ID)
			and restored.get_equipped_id("engine").is_empty(),
		"A corrupt primary profile restores the last valid backup",
		"backup recovered %s, cash %d, installed %s" % [
			restored.was_recovered, restored.cash, restored.get_equipped_id("engine"),
		],
	)
	_remove_fixture(path)


func _measure_launch(car: Car) -> float:
	car.brake = 0.0
	car.throttle = 0.0
	car.steering = 0.0
	car.recover_at(Transform3D(Basis.IDENTITY, STOCK_LAUNCH))
	await _ticks(75)
	car.powertrain.automatic = false
	car.throttle = 0.54
	await _ticks(150)
	var measured := car.linear_velocity.dot(Vector3.FORWARD)
	car.throttle = 0.0
	car.powertrain.automatic = true
	return measured


func _create_district(profile_path := ""):
	var district = Harbor.instantiate()
	district.profile_path = _profile_path if profile_path.is_empty() else profile_path
	district.records_path = _records_path
	root.add_child(district)
	current_scene = district
	district.car.player_controlled = false
	return district


func _body_paint(car: Node, material_name: String) -> Color:
	var body := car.get_node("BodyVisual")
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.get_surface_override_material_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == material_name:
				return material.albedo_color
	return Color.TRANSPARENT


func _select_catalog_part(view: Node, id: String) -> bool:
	var list: ItemList = view.get_node("%Catalog")
	var index := 0
	for slot: String in Catalog.SLOTS:
		for item in Catalog.get_choices(slot):
			if item.id == id:
				list.select(index)
				list.item_selected.emit(index)
				return true
			index += 1
	return false


func _press(view: Node, path: NodePath) -> bool:
	var button: Button = view.get_node(path)
	if button.disabled:
		return false
	button.pressed.emit()
	return true


func _remove_fixture(path: String) -> void:
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _tap_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()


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
