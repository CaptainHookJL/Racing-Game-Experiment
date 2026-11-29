extends Node3D
## Instantiates a body and binds the named optics to this chassis's drive state.

const Car = preload("res://vehicle/car.gd")
const BRAKE_OPTIC := &"Ruby optic"
const REVERSE_OPTIC := &"Reverse optic"
const VESPER_PAINT := &"Vesper | ultramarine metallic"
const LANTERN_PAINT := &"Milled ochre"

@export var model: PackedScene

@onready var _car := get_parent() as Car

var _optics: Dictionary[StringName, StandardMaterial3D] = {}
var _paint: StandardMaterial3D
var _factory_paint: Color
var _body: Node3D


func _ready() -> void:
	if model != null:
		replace_model(model)


func replace_model(replacement: PackedScene) -> void:
	if _body != null and replacement == model:
		return
	if _body != null:
		remove_child(_body)
		_body.queue_free()
	_optics.clear()
	_paint = null
	model = replacement
	_body = model.instantiate() as Node3D
	add_child(_body)
	for candidate: Node in _body.find_children("*", "MeshInstance3D", true, false):
		var part := candidate as MeshInstance3D
		for surface in part.get_surface_override_material_count():
			var material := part.get_active_material(surface) as StandardMaterial3D
			if material == null:
				continue
			var optic := StringName(material.resource_name)
			if optic == VESPER_PAINT or optic == LANTERN_PAINT:
				if _paint == null:
					_paint = material.duplicate()
					_factory_paint = material.albedo_color
				part.set_surface_override_material(surface, _paint)
				continue
			if optic != BRAKE_OPTIC and optic != REVERSE_OPTIC:
				continue
			if not _optics.has(optic):
				_optics[optic] = material.duplicate()
			part.set_surface_override_material(surface, _optics[optic])


func apply_paint(paint: Variant) -> void:
	if _paint != null:
		_paint.albedo_color = paint if paint is Color else _factory_paint


func _process(_delta: float) -> void:
	if _optics.has(BRAKE_OPTIC):
		var brake := _optics[BRAKE_OPTIC]
		brake.emission_enabled = true
		brake.emission = Color(1.0, 0.014, 0.03)
		brake.emission_energy_multiplier = 2.7 if _car.brake_lights_on else 0.62
	if _optics.has(REVERSE_OPTIC):
		var reverse := _optics[REVERSE_OPTIC]
		reverse.emission_enabled = _car.powertrain.gear < 0
		reverse.emission = Color(0.78, 0.9, 1.0)
		reverse.emission_energy_multiplier = 1.8
