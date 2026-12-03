extends "res://time_trial/time_trial.gd"
## Southbank entry point: a complete, independent race scene with the shared driving stack.


func _configure_initial_driving() -> void:
	car.recover_at(route.get_start_transform())
	_update_mode_ui()


func _update_mode_ui() -> void:
	controls.text = "T  Start / retry   Esc  Harbor"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("trial_start"):
		get_viewport().set_input_as_handled()
		start_trial()
	elif event.is_action_pressed("trial_leave"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://district/harbor.tscn")
