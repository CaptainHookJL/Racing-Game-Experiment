extends RefCounted
## Garage parts. Performance values multiply the selected car's factory setting.

const SLOTS: Array[String] = ["paint", "engine", "tyres", "brakes", "underglow"]
const SLOT_NAMES := {
	"paint": "Paint",
	"engine": "Engine",
	"tyres": "Tyres",
	"brakes": "Brakes",
	"underglow": "Underglow",
}

const PARTS := {
	"oxide_red": {
		"slot": "paint", "name": "Oxide Red", "price": 260,
		"description": "Deep red metallic body paint.", "value": Color("#a52d3e"),
	},
	"ion_green": {
		"slot": "paint", "name": "Ion Green", "price": 320,
		"description": "Lime green metallic body paint.", "value": Color("#71ba4e"),
	},
	"engine_stage_1": {
		"slot": "engine", "name": "Stage 1 Tune", "price": 950,
		"description": "Increases engine torque by 18%.", "value": 1.18,
	},
	"engine_stage_2": {
		"slot": "engine", "name": "Stage 2 Tune", "price": 1500,
		"description": "Increases engine torque by 28%.", "value": 1.28,
	},
	"tyres_street_sport": {
		"slot": "tyres", "name": "Street Sport Tyres", "price": 650,
		"description": "Increases tyre grip by 14%.", "value": 1.14,
	},
	"tyres_track": {
		"slot": "tyres", "name": "Track Tyres", "price": 1000,
		"description": "Increases tyre grip by 24%.", "value": 1.24,
	},
	"brakes_fast_road": {
		"slot": "brakes", "name": "Fast Road Brakes", "price": 560,
		"description": "Increases service brake torque by 16%. Stopping distance still depends on grip.",
		"value": 1.16,
	},
	"brakes_track": {
		"slot": "brakes", "name": "Track Brakes", "price": 1050,
		"description": "Increases service brake torque by 27%. Stopping distance still depends on grip.",
		"value": 1.27,
	},
	"cyan_underglow": {
		"slot": "underglow", "name": "Quay Cyan", "price": 280,
		"description": "Cyan neon illuminates the pavement beneath the car.", "value": Color("#47e9f5"),
	},
	"violet_underglow": {
		"slot": "underglow", "name": "Static Violet", "price": 310,
		"description": "Violet neon illuminates the pavement beneath the car.", "value": Color("#b76eff"),
	},
}


static func get_slot_name(slot: String) -> String:
	return SLOT_NAMES.get(slot, "")


static func get_part(part_id: String) -> Dictionary:
	if not PARTS.has(part_id):
		return {}
	var part: Dictionary = PARTS[part_id].duplicate()
	part["id"] = part_id
	return part


static func get_stock(slot: String) -> Dictionary:
	if not SLOTS.has(slot):
		return {}
	var visual := slot == "paint" or slot == "underglow"
	var description := "Original %s." % get_slot_name(slot).to_lower()
	if slot == "underglow":
		description = "Factory fit without underbody lighting."
	return {
		"id": "",
		"slot": slot,
		"name": "Stock",
		"price": 0,
		"description": description,
		"value": null if visual else 1.0,
	}


static func get_choices(slot: String) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var stock := get_stock(slot)
	if stock.is_empty():
		return options
	options.append(stock)
	for part_id: String in PARTS:
		if PARTS[part_id]["slot"] == slot:
			options.append(get_part(part_id))
	return options
