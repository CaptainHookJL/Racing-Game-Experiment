extends RefCounted
## Vehicles offered by Dockside Customs and their factory configurations.

const STARTER_ID := "vesper"
const IDS: Array[String] = [STARTER_ID, "lantern"]

const VEHICLES := {
	STARTER_ID: {
		"name": "Vesper Coupe",
		"description": "A low, rear-wheel-drive coupe. More torque and a lower centre of mass than the Lantern.",
		"drivetrain": "RWD",
		"mass": 1250.0,
		"center_of_mass": Vector3(0, -0.17, 0),
		"tyre_grip": 1.10,
		"price": 0,
		"unlock_event": "",
		"unlock_description": "",
		"spec": null,
		"model": preload("res://vehicle/art/vesper_coupe.glb"),
	},
	"lantern": {
		"name": "Lantern Hatchback",
		"description": "A lighter five-door hatchback with front-wheel drive and shorter gearing.",
		"drivetrain": "FWD",
		"mass": 1130.0,
		"center_of_mass": Vector3(0, -0.10, 0),
		"tyre_grip": 1.10,
		"price": 1400,
		"unlock_event": "harbor_sprint_v1",
		"unlock_description": "Finish the solo Harbor Sprint to unlock the Lantern.",
		"spec": preload("res://vehicle/presets/lantern_fleet.tres"),
		"model": preload("res://vehicle/art/lantern.glb"),
	},
}


static func get_vehicle(id: String) -> Dictionary:
	if not VEHICLES.has(id):
		return {}
	var vehicle: Dictionary = VEHICLES[id].duplicate()
	vehicle["id"] = id
	return vehicle


static func get_choices() -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for id in IDS:
		choices.append(get_vehicle(id))
	return choices
