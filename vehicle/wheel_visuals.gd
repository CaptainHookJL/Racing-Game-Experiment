extends Node3D
## Applies the four simulated hub poses to the wheel models.

const Car = preload("res://vehicle/car.gd")

@onready var car := get_parent() as Car


func _process(_delta: float) -> void:
	for visual in get_children():
		var hub := visual as Node3D
		hub.transform = car.wheel_pose(hub.get_index())
