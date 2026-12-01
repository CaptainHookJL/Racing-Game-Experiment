extends Control
## Multi-touch driving and contextual actions in viewport coordinates.

const LEFT := &"drive_left"
const RIGHT := &"drive_right"
const HOLD_ACTIONS := [
	LEFT, RIGHT, &"drive_throttle", &"drive_brake", &"drive_handbrake", &"drive_nitrous",
]
const DRIVE_TAPS := [
	&"drive_reset", &"drive_toggle_transmission", &"drive_shift_down", &"drive_shift_up",
]

class Finger:
	var action: StringName
	var hold := false
	var steer := false

@export var force_touch := false

var _enabled := false
var _suspended := false
var _driving := true
var _automatic := true
var _navigation: Dictionary = {}
var _buttons: Dictionary[StringName, Rect2] = {}
var _labels: Dictionary[StringName, String] = {}
var _fingers: Dictionary[int, Finger] = {}
var _pulse_end: Dictionary[StringName, int] = {}
var _normal_style: StyleBoxFlat
var _pressed_style: StyleBoxFlat
var _disabled_style: StyleBoxFlat
var _scale := 1.0


func _ready() -> void:
	_enabled = (
		force_touch or OS.has_feature("android") or DisplayServer.is_touchscreen_available()
		or "--touch" in OS.get_cmdline_user_args()
	)
	_normal_style = _button_style(Color("#0c1a28aa"), Color("#a5c4d397"))
	_pressed_style = _button_style(Color("#457f83d9"), Color("#95f8dc"))
	_disabled_style = _button_style(Color("#0c1a2877"), Color("#a5c4d347"))
	resized.connect(_on_layout_changed)
	set_process(_enabled)
	set_physics_process(_enabled)
	set_process_input(_enabled)
	visible = _enabled
	if _enabled:
		_layout()


func is_enabled() -> bool:
	return _enabled


func get_button_rect(action: StringName) -> Rect2:
	return _buttons.get(action, Rect2()) if visible else Rect2()


func present_context(navigation: Dictionary, automatic: bool, driving: bool) -> void:
	if not _enabled:
		return
	if driving != _driving:
		_driving = driving
		if not driving:
			_release_all()
		queue_redraw()
	if navigation != _navigation or automatic != _automatic:
		_navigation = navigation.duplicate()
		_automatic = automatic
		_layout()


func _process(_delta: float) -> void:
	_refresh_visibility()


func _refresh_visibility() -> void:
	var should_show := _enabled and not _suspended and not get_tree().paused
	if visible != should_show:
		visible = should_show
		if not should_show:
			_release_all()


func _physics_process(_delta: float) -> void:
	var frame := Engine.get_physics_frames()
	for action: StringName in _pulse_end.keys():
		if frame >= _pulse_end[action]:
			_pulse_end.erase(action)
			_emit_action(action, false)


func _notification(what: int) -> void:
	if not _enabled or not is_inside_tree():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_suspended = true
			_refresh_visibility()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_suspended = false
			_refresh_visibility()


func _exit_tree() -> void:
	_release_all()


func _input(event: InputEvent) -> void:
	if not visible or _suspended or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var handled: bool
		if event.pressed and not event.is_canceled():
			handled = _press(event.index, event.position)
		else:
			handled = _release(event.index, event.position, event.is_canceled())
		if handled:
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var finger := _fingers[event.index]
		if finger.steer:
			var action := _action_at(event.position)
			_set_hold(finger, action if action in [LEFT, RIGHT] else &"")
		get_viewport().set_input_as_handled()


func _press(index: int, point: Vector2) -> bool:
	var action := _action_at(point)
	if action.is_empty() or _fingers.has(index):
		return false
	var finger := Finger.new()
	finger.hold = action in HOLD_ACTIONS
	if finger.hold and not _driving:
		return true
	finger.steer = action in [LEFT, RIGHT]
	_fingers[index] = finger
	if finger.hold:
		_set_hold(finger, action)
	else:
		finger.action = action
	queue_redraw()
	return true


func _release(index: int, point: Vector2, canceled: bool) -> bool:
	if not _fingers.has(index):
		return false
	var finger := _fingers[index]
	var action := finger.action
	_fingers.erase(index)
	if finger.hold:
		if not action.is_empty() and not _is_held(action):
			_emit_action(action, false)
	elif not canceled and get_button_rect(action).has_point(point):
		_tap(action)
	queue_redraw()
	return true


func _set_hold(finger: Finger, action: StringName) -> void:
	var previous := finger.action
	if action == previous:
		return
	var already_held := _is_held(action)
	finger.action = action
	if not previous.is_empty() and not _is_held(previous):
		_emit_action(previous, false)
	if not action.is_empty() and not already_held:
		_emit_action(action, true)
	queue_redraw()


func _is_held(action: StringName) -> bool:
	for finger in _fingers.values():
		if finger.hold and finger.action == action:
			return true
	return false


func _tap(action: StringName) -> void:
	_emit_action(action, true)
	if action in DRIVE_TAPS:
		_pulse_end[action] = Engine.get_physics_frames() + 2
	else:
		_emit_action(action, false)


func _emit_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


func _release_all() -> void:
	var actions: Array[StringName] = []
	for finger in _fingers.values():
		if finger.hold and not finger.action.is_empty() and not actions.has(finger.action):
			actions.append(finger.action)
	for action: StringName in _pulse_end:
		actions.append(action)
	_fingers.clear()
	_pulse_end.clear()
	for action in actions:
		_emit_action(action, false)
	if not actions.is_empty():
		queue_redraw()


func _action_at(point: Vector2) -> StringName:
	for action in _buttons:
		if _buttons[action].has_point(point):
			return action
	return &""


func _on_layout_changed() -> void:
	if _enabled:
		_release_all()
		_layout()


func _layout() -> void:
	_buttons.clear()
	_labels.clear()
	_scale = clampf(minf(size.x / 1280.0, size.y / 720.0), 0.58, 1.24)
	var margin := 24.0 * _scale
	var gap := 10.0 * _scale
	var pedal := Vector2(108.0, 84.0) * _scale
	var steer := Vector2(91.0, 84.0) * _scale
	var small := Vector2(91.0, 56.0) * _scale
	var bottom := size.y - margin
	var drive_y := bottom - steer.y
	var support_y := drive_y - gap - small.y
	var gear_y := support_y - gap - small.y
	var left_two := margin + steer.x + gap
	var right_two := size.x - margin - pedal.x
	var right_one := right_two - pedal.x - gap

	_place(LEFT, "←", Vector2(margin, drive_y), steer)
	_place(RIGHT, "→", Vector2(left_two, drive_y), steer)
	_place(&"drive_reset", "Reset", Vector2(margin, support_y), small)
	var mode := "Auto" if _automatic else "Manual"
	_place(&"drive_toggle_transmission", mode, Vector2(left_two, support_y), small)
	if not _automatic:
		_place(&"drive_shift_down", "Gear −", Vector2(margin, gear_y), small)
		_place(&"drive_shift_up", "Gear +", Vector2(left_two, gear_y), small)

	_place(&"drive_brake", "Brake", Vector2(right_one, drive_y), pedal)
	_place(&"drive_throttle", "Throttle", Vector2(right_two, drive_y), pedal)
	_place(&"drive_handbrake", "Handbrake", Vector2(right_one, support_y), Vector2(pedal.x, small.y))
	_place(&"drive_nitrous", "Boost", Vector2(right_two, support_y), Vector2(pedal.x, small.y))

	_layout_navigation(left_two + steer.x + gap, right_one - gap, bottom, small.y, gap)
	queue_redraw()


func _layout_navigation(left: float, right: float, bottom: float, height: float, gap: float) -> void:
	var count := _navigation.size()
	if count == 0:
		return
	var space := maxf(0.0, right - left)
	var width := minf(140.0 * _scale, (space - gap * (count - 1)) / count)
	if width <= 0.0:
		return
	var row_width := width * count + gap * (count - 1)
	var x := left + (space - row_width) * 0.5
	for action: StringName in _navigation:
		_place(action, _navigation[action], Vector2(x, bottom - height), Vector2(width, height))
		x += width + gap


func _place(action: StringName, label: String, origin: Vector2, dimensions: Vector2) -> void:
	_buttons[action] = Rect2(origin, dimensions)
	_labels[action] = label


func _draw() -> void:
	var font := get_theme_default_font()
	for action in _buttons:
		var rect := _buttons[action]
		var down := false
		for finger in _fingers.values():
			if finger.action == action:
				down = true
				break
		var disabled := not _driving and action in HOLD_ACTIONS
		var style := _normal_style
		if down:
			style = _pressed_style
		elif disabled:
			style = _disabled_style
		draw_style_box(style, rect)
		var font_size := roundi((31.0 if action in [LEFT, RIGHT] else 18.0) * _scale)
		var label := _labels[action]
		while font_size > 9 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > rect.size.x - 8.0:
			font_size -= 1
		var baseline := rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5
		baseline += font.get_ascent(font_size)
		var color := Color("#e5f4ff85") if disabled else Color("#e5f4ff")
		draw_string(font, Vector2(rect.position.x, baseline), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)


func _button_style(fill: Color, outline: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(2)
	style.set_corner_radius_all(13)
	return style
