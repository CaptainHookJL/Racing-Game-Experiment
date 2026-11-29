extends SceneTree

const Ground = preload("res://proving_ground.tscn")
const Car = preload("res://vehicle/car.gd")
const Lantern = preload("res://vehicle/lantern.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ground := Ground.instantiate()
	ground.profile_path = ""
	root.add_child(ground)
	var player: Car = ground.get_node("Car")
	player.player_controlled = false
	var commuter := Lantern.instantiate() as Car
	commuter.player_controlled = false
	commuter.position = Vector3(9.0, 0.85, 0.0)
	ground.add_child(commuter)
	var red := _optic(player, "Ruby optic")
	var reverse := _optic(player, "Reverse optic")
	var commuter_red := _optic(commuter, "Ruby optic")
	if red == null or reverse == null or commuter_red == null or red == commuter_red:
		_fail("Both models should have independent imported lamp materials")
		return

	await _ticks(10)
	var running_glow := red.emission_energy_multiplier
	var commuter_glow := commuter_red.emission_energy_multiplier
	player.brake = 0.7
	await _ticks(5)
	if not player.brake_lights_on or red.emission_energy_multiplier < running_glow + 1.0:
		_fail("Applying the service brake did not brighten the Vesper taillamps")
		return

	if not is_equal_approx(commuter_red.emission_energy_multiplier, commuter_glow):
		_fail("One vehicle's braking changed another vehicle's taillamps")
		return

	player.brake = 0.0
	player.powertrain.automatic = false
	player.shift_request = -1
	await _ticks(20)
	if player.powertrain.gear != 0 or reverse.emission_enabled:
		_fail("The reversing optic must remain off in neutral")
		return
	player.shift_request = -1
	await _ticks(20)
	if player.powertrain.gear != -1 or not reverse.emission_enabled:
		_fail("The reversing optic did not turn on in reverse")
		return

	print("5 vehicle visual checks passed: bound optics, braking, material isolation, neutral and reverse.")
	quit()


func _optic(chassis: Car, name_to_find: String) -> StandardMaterial3D:
	for child: Node in chassis.get_node("BodyVisual").find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		for surface in part.get_surface_override_material_count():
			var material := part.get_surface_override_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == name_to_find:
				return material
	return null


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
