extends SceneTree

const Harbor = preload("res://district/harbor.tscn")
const Car = preload("res://vehicle/car.gd")
const RaceSession = preload("res://races/race_session.gd")
const Catalog = preload("res://garage/catalog.gd")
const Profile = preload("res://garage/profile.gd")
const VehicleCatalog = preload("res://garage/vehicle_catalog.gd")
const Records = preload("res://time_trial/records.gd")

const VESPER := "vesper"
const LANTERN := "lantern"
const SPRINT_ID := "harbor_sprint_v1"
const LEGACY_CASH := 3200
const SPRINT_REWARD := 500
const LANTERN_PRICE := 1400
const ENGINE := "engine_stage_1"
const VESPER_PAINT := "oxide_red"
const LANTERN_PAINT := "ion_green"
const LANTERN_GLOW := "cyan_underglow"
const VESPER_MATERIAL := "Vesper | ultramarine metallic"
const LANTERN_MATERIAL := "Milled ochre"
const ROAD_START := Vector3(-180, 0.85, 150)
const GARAGE_APPROACH := Vector3(-169, 0.85, 163)
const EVENT_APPROACH := Vector3(-180, 0.85, 120)

var _profile_path: String
var _records_path: String
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var run_id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_profile_path = "user://roster_smoke_%s.json" % run_id
	_records_path = "user://roster_smoke_%s.cfg" % run_id
	_test_legacy_migration()

	var district = _create_district()
	var player: Car = district.car
	var profile: Profile = district.profile
	var seed_torque := player.powertrain.spec.peak_torque
	var vesper_speed := await _measure_launch(player)
	_expect(
		player.vehicle_id == VESPER and player.mass > 1200.0
			and _model_path(player).ends_with("vesper_coupe.glb")
			and _body_color(player, VESPER_MATERIAL).is_equal_approx(Catalog.get_part(VESPER_PAINT).value),
		"Harbor loads the migrated Vesper body, mass, and installed paint",
		"%s, %.0f kg, %.1f Nm" % [player.vehicle_id, player.mass, seed_torque],
	)

	await _test_locked_showroom(district)
	var first_finished := await _sprint_from_roam(district)
	var old_record_key := _vesper_record_key()
	var vesper_record := Records.new(_records_path).best_time(old_record_key)
	var version := _saved_version()
	_expect(
		first_finished and profile.has_reward(SPRINT_ID) and profile.is_vehicle_unlocked(LANTERN)
			and profile.cash == LEGACY_CASH + SPRINT_REWARD and version == 2 and vesper_record > 0.0
			and profile.event_history().size() == 1 and profile.event_history()[0]["event"] == SPRINT_ID,
		"Finishing Harbor Sprint earns cash, unlocks Lantern, and writes migrated v2 state",
		"ready %s, profile v%d, cash %d, retained Vesper record key %s" % [
			profile.is_vehicle_unlocked(LANTERN), version, profile.cash, old_record_key,
		],
	)

	if district.in_event:
		await _tap_key(KEY_ESCAPE)
	var view := await _open_garage(district)
	if view != null:
		_test_purchase_and_selection(district, view)
		_test_car_loadouts(district, view, seed_torque)
		await _tap_key(KEY_ESCAPE)
	else:
		_expect(false, "Unlocked Lantern can be purchased and selected in the showroom", "Garage unavailable")

	var lantern_speed := await _measure_launch(player)
	_expect(
		player.vehicle_id == LANTERN and absf(lantern_speed - vesper_speed) > 0.5
			and lantern_speed > 2.0 and vesper_speed > 2.0,
		"Vesper and Lantern respond differently to the same measured launch",
		"after 2.5 s, Vesper %.2f m/s, Lantern %.2f m/s" % [vesper_speed, lantern_speed],
	)

	district.queue_free()
	paused = false
	await process_frame
	await _test_reload_and_records(vesper_record)
	_remove_fixture(_profile_path)
	_remove_fixture(_records_path)
	print("Roster checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_legacy_migration() -> void:
	var payload := {
		"version": 1,
		"cash": LEGACY_CASH,
		"owned": [ENGINE, VESPER_PAINT],
		"equipped": {"engine": ENGINE, "paint": VESPER_PAINT},
		"rewarded": ["harbor_duel_v1"],
	}
	var file := FileAccess.open(_profile_path, FileAccess.WRITE)
	if file == null:
		_expect(false, "A v1 save migrates its existing Vesper inventory", "Fixture write failed")
		return
	var original := JSON.stringify(payload)
	file.store_string(original)
	file.close()
	var legacy := Profile.new(_profile_path)
	var loaded := legacy.load_profile() == OK
	_expect(
		loaded and legacy.active_vehicle_id == VESPER and legacy.owns_vehicle(VESPER)
			and legacy.is_owned(ENGINE) and legacy.get_equipped_id("paint") == VESPER_PAINT
			and legacy.has_reward("harbor_duel_v1") and legacy.cash == LEGACY_CASH
			and FileAccess.get_file_as_string(_profile_path) == original,
		"A v1 save maps parts and reward history to Vesper before any disk rewrite",
		"active %s, cash %d, disk version %d" % [legacy.active_vehicle_id, legacy.cash, _saved_version()],
	)
	var rejected := legacy.buy_vehicle(LANTERN)
	var rejected_select := legacy.select_vehicle(LANTERN)
	_expect(
		rejected == Profile.Result.VEHICLE_LOCKED and rejected_select == Profile.Result.VEHICLE_NOT_OWNED
			and not legacy.owns_vehicle(LANTERN) and legacy.cash == LEGACY_CASH
			and FileAccess.get_file_as_string(_profile_path) == original,
		"Cash alone cannot buy or select the Sprint-locked Lantern",
		"buy code %d, select code %d, cash %d" % [rejected, rejected_select, legacy.cash],
	)


func _test_locked_showroom(district) -> void:
	var view := await _open_garage(district)
	if view == null:
		_expect(false, "The showroom can preview the locked Lantern", "Garage unavailable")
		return
	var selected := _select_vehicle_row(view, LANTERN)
	var preview: Car = view.get_node("%PreviewCar")
	var buy: Button = view.get_node("%BuyButton")
	var activate: Button = view.get_node("%InstallButton")
	_expect(
		selected and preview.vehicle_id == LANTERN and _model_path(preview).ends_with("lantern.glb")
			and buy.disabled and activate.disabled and district.car.vehicle_id == VESPER,
		"The showroom previews Lantern's distinct model while disabling locked actions",
		"preview %s, buy disabled %s, select disabled %s" % [
			_model_path(preview), buy.disabled, activate.disabled,
		],
	)
	await _tap_key(KEY_ESCAPE)


func _test_purchase_and_selection(district, view: Node) -> void:
	var profile: Profile = district.profile
	var player: Car = district.car
	var cash_before := profile.cash
	var chosen := _select_vehicle_row(view, LANTERN)
	var bought := _press(view, "%BuyButton")
	var purchase_bytes := FileAccess.get_file_as_string(_profile_path)
	var repeated := profile.buy_vehicle(LANTERN)
	_expect(
		chosen and bought and profile.owns_vehicle(LANTERN) and profile.cash == cash_before - LANTERN_PRICE
			and profile.active_vehicle_id == VESPER and player.vehicle_id == VESPER
			and repeated == Profile.Result.VEHICLE_ALREADY_OWNED
			and FileAccess.get_file_as_string(_profile_path) == purchase_bytes,
		"Buying Lantern charges once and leaves Vesper active until selection",
		"before $%d, after $%d, duplicate code %d" % [cash_before, profile.cash, repeated],
	)
	var activated := _press(view, "%InstallButton")
	_expect(
		activated and profile.active_vehicle_id == LANTERN and player.vehicle_id == LANTERN
			and is_equal_approx(player.mass, 1130.0)
			and is_equal_approx(player.powertrain.spec.front_torque_fraction, 1.0)
			and is_equal_approx(player.powertrain.spec.peak_torque, 154.0)
			and _model_path(player).ends_with("lantern.glb") and profile.cash == cash_before - LANTERN_PRICE,
		"Selecting Lantern applies its own body, mass, and stock FWD drivetrain in Harbor",
		"active %s, %.0f kg, %.1f Nm, front fraction %.2f" % [
			player.vehicle_id, player.mass, player.powertrain.spec.peak_torque,
			player.powertrain.spec.front_torque_fraction,
		],
	)


func _test_car_loadouts(district, view: Node, vesper_torque: float) -> void:
	var profile: Profile = district.profile
	var player: Car = district.car
	var commuter: Car = district.get_node("Traffic").cars[0]
	var commuter_paint := _body_color(commuter, LANTERN_MATERIAL)
	var commuter_torque := commuter.powertrain.spec.peak_torque
	var started_stock := (
		not profile.is_owned(ENGINE) and not profile.is_owned(VESPER_PAINT)
		and profile.get_equipped_id("engine").is_empty() and profile.get_equipped_id("paint").is_empty()
	)
	var painted := _buy_and_install_part(view, LANTERN_PAINT)
	var tuned := _buy_and_install_part(view, ENGINE)
	var installed_glow := _buy_and_install_part(view, LANTERN_GLOW)
	var lantern_color: Color = Catalog.get_part(LANTERN_PAINT).value
	var lantern_torque := 154.0 * float(Catalog.get_part(ENGINE).value)
	_expect(
		started_stock and painted and tuned and profile.is_owned(ENGINE)
			and profile.get_equipped_id("paint") == LANTERN_PAINT
			and is_equal_approx(player.powertrain.spec.peak_torque, lantern_torque)
			and _body_color(player, LANTERN_MATERIAL).is_equal_approx(lantern_color),
		"Lantern starts with its own stock loadout and accepts independent paint and parts",
		"paint %s, upgraded torque %.2f Nm" % [
			profile.get_equipped_id("paint"), player.powertrain.spec.peak_torque,
		],
	)
	var back_to_vesper := _select_vehicle_row(view, VESPER) and _press(view, "%InstallButton")
	var restored_vesper := (
		player.vehicle_id == VESPER and profile.get_equipped_id("paint") == VESPER_PAINT
		and profile.get_equipped_id("engine") == ENGINE
		and not (player.get_node("Underglow") as OmniLight3D).visible
		and is_equal_approx(player.powertrain.spec.peak_torque, vesper_torque)
		and _body_color(player, VESPER_MATERIAL).is_equal_approx(Catalog.get_part(VESPER_PAINT).value)
	)
	var back_to_lantern := _select_vehicle_row(view, LANTERN) and _press(view, "%InstallButton")
	_expect(
		back_to_vesper and restored_vesper and back_to_lantern
			and profile.get_equipped_id("paint") == LANTERN_PAINT
			and _body_color(player, LANTERN_MATERIAL).is_equal_approx(lantern_color)
			and is_equal_approx(player.powertrain.spec.peak_torque, lantern_torque),
		"Switching cars restores each installed setup without multiplying upgrades",
		"active %s, Vesper restored %s, Lantern torque %.2f Nm" % [
			player.vehicle_id, restored_vesper, player.powertrain.spec.peak_torque,
		],
	)
	_expect(
		is_equal_approx(commuter.powertrain.spec.peak_torque, commuter_torque)
			and _body_color(commuter, LANTERN_MATERIAL).is_equal_approx(commuter_paint)
			and not commuter_paint.is_equal_approx(lantern_color),
		"Traffic Lanterns retain their own factory tuning and body material",
		"civilian %.2f Nm and %s" % [commuter.powertrain.spec.peak_torque, commuter_paint],
	)
	_expect(
		installed_glow and profile.get_equipped_id("underglow") == LANTERN_GLOW
			and _has_lantern_glow(player) and not (commuter.get_node("Underglow") as OmniLight3D).visible,
		"Paid underglow lights the selected Lantern and stays isolated from civilian cars",
		"equipped %s, light %s" % [
			profile.get_equipped_id("underglow"), (player.get_node("Underglow") as OmniLight3D).light_color,
		],
	)


func _test_reload_and_records(vesper_record: float) -> void:
	var district = _create_district()
	var profile: Profile = district.profile
	var player: Car = district.car
	var expected_cash := (
		LEGACY_CASH + SPRINT_REWARD - LANTERN_PRICE
		- int(Catalog.get_part(LANTERN_PAINT).price) - int(Catalog.get_part(ENGINE).price)
		- int(Catalog.get_part(LANTERN_GLOW).price)
	)
	var expected_torque := 154.0 * float(Catalog.get_part(ENGINE).value)
	await _ticks(75)
	_expect(
		profile.active_vehicle_id == LANTERN and profile.owns_vehicle(VESPER) and profile.owns_vehicle(LANTERN)
			and profile.get_equipped_id("paint") == LANTERN_PAINT
			and profile.get_vehicle_equipped_part(VESPER, "paint").id == VESPER_PAINT
			and player.vehicle_id == LANTERN and is_equal_approx(player.mass, 1130.0)
			and is_equal_approx(player.powertrain.spec.peak_torque, expected_torque)
			and _has_lantern_glow(player)
			and profile.cash == expected_cash,
		"A fresh Harbor scene restores both owned cars and Lantern's selected loadout",
		"active %s, %.1f Nm, cash %d" % [player.vehicle_id, player.powertrain.spec.peak_torque, profile.cash],
	)
	await _test_lantern_gear_controls(district, player)
	var finished := await _sprint_from_roam(district)
	var records := Records.new(_records_path)
	var lantern_record := records.best_time(SPRINT_ID + "_lantern")
	var original_bucket := records.best_time(_vesper_record_key())
	_expect(
		finished and lantern_record > 0.0 and is_equal_approx(lantern_record, district.session.elapsed)
			and is_equal_approx(original_bucket, vesper_record) and profile.cash == expected_cash,
		"Lantern finishes into its own Sprint record bucket without replaying the reward",
		"Vesper %.3f s, Lantern %.3f s, cash %d" % [original_bucket, lantern_record, profile.cash],
	)
	district.queue_free()
	await process_frame


func _test_lantern_gear_controls(district, player: Car) -> void:
	var indicator: Label = district.engine
	player.player_controlled = true
	await _tap_key(KEY_M)
	var manual_selected := not player.powertrain.automatic and indicator.text.begins_with("Manual")
	await _tap_key(KEY_Q)
	await _ticks(14)
	var neutral_selected := player.powertrain.gear == 0 and indicator.text.contains("·  N  ·")
	await _tap_key(KEY_E)
	await _ticks(14)
	_expect(
		manual_selected and neutral_selected and player.powertrain.gear == 1
			and indicator.text.contains("·  1  ·") and player.vehicle_id == LANTERN,
		"Lantern responds to the same manual-shift keys and updates the gear display",
		indicator.text,
	)
	await _tap_key(KEY_M)
	player.player_controlled = false


func _sprint_from_roam(district) -> bool:
	var player: Car = district.car
	player.recover_at(Transform3D(Basis.IDENTITY, EVENT_APPROACH))
	await _ticks(75)
	await _tap_key(KEY_T)
	var course = district.route
	var length: float = course.get_course_length()
	for tick in 230:
		if district.session.state == RaceSession.State.RUNNING:
			break
		await physics_frame
	for tick in 5200:
		if district.session.state != RaceSession.State.RUNNING:
			break
		var station: float = course.get_course_station(player.global_position)
		var aim := station + 8.0
		var goal: Transform3D = course.get_course_transform(minf(aim, length))
		var offset := goal.origin - goal.basis.z * maxf(0.0, aim - length) - player.global_position
		offset.y = 0.0
		var direction := -player.global_basis.z
		direction.y = 0.0
		direction = direction.normalized()
		var error := direction.signed_angle_to(offset.normalized(), Vector3.UP)
		var speed := player.linear_velocity.dot(direction)
		var target_speed := lerpf(14.0, 7.0, clampf(absf(error) / 0.65, 0.0, 1.0))
		player.steering = clampf(error * 2.4, -1.0, 1.0)
		player.throttle = clampf((target_speed - speed) * 0.45, 0.0, 1.0)
		player.brake = clampf((speed - target_speed) * 0.4, 0.0, 1.0)
		await physics_frame
	player.throttle = 0.0
	player.brake = 0.0
	player.steering = 0.0
	return district.session.state == RaceSession.State.FINISHED


func _measure_launch(player: Car) -> float:
	player.recover_at(Transform3D(Basis.IDENTITY, ROAD_START))
	await _ticks(75)
	player.powertrain.automatic = false
	player.throttle = 0.54
	await _ticks(150)
	var speed := player.linear_velocity.dot(Vector3.FORWARD)
	player.throttle = 0.0
	player.powertrain.automatic = true
	return speed


func _open_garage(district) -> Node:
	var player: Car = district.car
	player.recover_at(Transform3D(Basis.IDENTITY, GARAGE_APPROACH))
	await _ticks(75)
	await _tap_key(KEY_B)
	return district.get_node_or_null("GarageView") if district.garage_open else null


func _select_vehicle_row(view: Node, vehicle_id: String) -> bool:
	_press(view, "%VehiclesTab")
	var options := VehicleCatalog.get_choices()
	for index in options.size():
		if options[index].id == vehicle_id:
			_select_row(view, index)
			return true
	return false


func _buy_and_install_part(view: Node, part_id: String) -> bool:
	var tab: Button = view.get_node("%PartsTab")
	if not tab.button_pressed:
		_press(view, "%PartsTab")
	var index := 0
	for slot: String in Catalog.SLOTS:
		for row in Catalog.get_choices(slot):
			if row.id == part_id:
				_select_row(view, index)
				return _press(view, "%BuyButton") and _press(view, "%InstallButton")
			index += 1
	return false


func _select_row(view: Node, index: int) -> void:
	var list: ItemList = view.get_node("%Catalog")
	list.select(index)
	list.item_selected.emit(index)


func _press(view: Node, path: NodePath) -> bool:
	var button: Button = view.get_node(path)
	if button.disabled:
		return false
	button.pressed.emit()
	return true


func _create_district():
	var district = Harbor.instantiate()
	district.profile_path = _profile_path
	district.records_path = _records_path
	root.add_child(district)
	current_scene = district
	district.car.player_controlled = false
	return district


func _saved_version() -> int:
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(_profile_path))
	return int(payload.version) if payload is Dictionary else -1


func _vesper_record_key() -> String:
	var args := OS.get_cmdline_user_args()
	if "--drive=fwd" in args:
		return SPRINT_ID + "_fwd"
	if "--drive=awd" in args:
		return SPRINT_ID + "_awd"
	return SPRINT_ID


func _model_path(car: Node) -> String:
	var model: PackedScene = car.get_node("BodyVisual").model
	return model.resource_path if model != null else ""


func _has_lantern_glow(player: Car) -> bool:
	var light := player.get_node("Underglow") as OmniLight3D
	return light.visible and light.light_color.is_equal_approx(Catalog.get_part(LANTERN_GLOW).value)


func _body_color(car: Node, material_name: String) -> Color:
	for node in car.get_node("BodyVisual").find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.get_surface_override_material_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == material_name:
				return material.albedo_color
	return Color.TRANSPARENT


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
