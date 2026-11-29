extends CanvasLayer
## Shows Harbor milestones and the latest timed finishes.

signal close_requested

const Events = preload("res://career/harbor_events.gd")
const Profile = preload("res://garage/profile.gd")
const Vehicles = preload("res://garage/vehicle_catalog.gd")

var _milestones: Label
var _latest: Label
var _close: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.027, 0.045, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 720
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#152336")
	style.set_corner_radius_all(10)
	for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 24.0)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	_add_label(column, "Harbor career", 30)
	_milestones = _add_label(column, "", 18)
	_add_label(column, "Recent finishes", 20)
	_latest = _add_label(column, "", 16)
	_close = Button.new()
	_close.text = "Back to Harbor"
	_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_close.pressed.connect(close_requested.emit)
	column.add_child(_close)
	hide()


func open(profile: Profile) -> void:
	var milestones := PackedStringArray()
	var completed := 0
	for id: String in Events.ORDER:
		var status := "Ready"
		if profile.has_reward(id):
			status = "Complete"
			completed += 1
		elif not profile.is_event_unlocked(id):
			status = "Locked until a Sprint finish and a Duel win"
		milestones.append("%s  ·  %s\n%s  ·  $%d first reward" % [
			Events.NAMES[id], status, Events.CONDITIONS[id], Events.REWARDS[id],
		])
	_milestones.text = "%d of %d milestones complete\n\n%s" % [completed, Events.ORDER.size(), "\n\n".join(milestones)]

	var runs := profile.event_history()
	var recent := PackedStringArray()
	for index in range(runs.size() - 1, maxi(-1, runs.size() - 7), -1):
		var run: Dictionary = runs[index]
		var car := Vehicles.get_vehicle(run["vehicle"])
		recent.append("%s  ·  %s  ·  %s  ·  %.3f s" % [
			Events.NAMES[run["event"]], Events.outcome_name(int(run["outcome"])),
			car["name"], float(run["time_ms"]) / 1000.0,
		])
	_latest.text = "\n".join(recent) if not recent.is_empty() else "Complete an event to add it to your history."
	show()
	_close.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("career_toggle")):
		get_viewport().set_input_as_handled()
		close_requested.emit()


func _add_label(parent: VBoxContainer, contents: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = contents
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
