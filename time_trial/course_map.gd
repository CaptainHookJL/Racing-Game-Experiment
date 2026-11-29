extends Control
## North-up time trial map. The course is sampled once and projected again on resize.

const SAMPLE_SPACING := 5.0
const PADDING := 14.0
const MARKER_INSET := 9.0
const OUTLINE := Color("#08111d")
const COURSE_COLOR := Color("#90a3b9")
const DRIVER_COLOR := Color("#f2f8ff")
const CHECKPOINT_COLOR := Color("#57e3d3")
const FINISH_COLOR := Color("#ffd27c")
const RIVAL_COLOR := Color("#ff9f75")

var _course := PackedVector2Array()
var _projected_course := PackedVector2Array()
var _bounds := Rect2()
var _scale := 1.0
var _finish_position := Vector2.ZERO
var _has_finish := false
var _driver_position := Vector2.ZERO
var _driver_heading := Vector2.UP
var _has_driver := false
var _target_position := Vector2.ZERO
var _has_target := false
var _target_is_finish := false
var _rival_position := Vector2.ZERO
var _show_rival := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_project_course)


func _get_minimum_size() -> Vector2:
	return Vector2(104.0, 216.0)


func configure(route: Node3D) -> void:
	_course.clear()
	var length: float = route.get_course_length()
	if length <= 0.0:
		_project_course()
		return

	var segments := maxi(3, ceili(length / SAMPLE_SPACING))
	for index in range(segments + 1):
		var frame: Transform3D = route.get_course_transform(length * float(index) / segments)
		_course.append(_ground_position(frame.origin))
	_bounds = Rect2(_course[0], Vector2.ZERO)
	for point in _course:
		_bounds = _bounds.expand(point)

	var gates: Array[Marker3D] = route.get_gates()
	_has_finish = not gates.is_empty()
	if _has_finish:
		_finish_position = _ground_position(gates[0].global_position)
	_project_course()


func update_marker(
	car_transform: Transform3D,
	next_gate_transform: Transform3D,
	active: bool,
	finish: bool = false
) -> void:
	_driver_position = _ground_position(car_transform.origin)
	var forward := _ground_position(-car_transform.basis.z)
	if forward.length_squared() > 0.001:
		_driver_heading = forward.normalized()
	_has_driver = true
	_target_position = _ground_position(next_gate_transform.origin)
	_has_target = active
	_target_is_finish = finish
	queue_redraw()


func _draw() -> void:
	if _projected_course.size() < 2:
		return

	draw_polyline(_projected_course, OUTLINE, 8.0, true)
	draw_polyline(_projected_course, COURSE_COLOR, 3.5, true)
	draw_string(get_theme_default_font(), Vector2(2.0, 13.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COURSE_COLOR)

	var finish_active := _has_target and _target_is_finish
	if _has_finish and not finish_active:
		_draw_finish(_project(_finish_position), DRIVER_COLOR)
	if _has_target:
		var target := _project(_target_position)
		if finish_active:
			_draw_finish(target, FINISH_COLOR)
		else:
			draw_circle(target, 6.5, OUTLINE, true, -1.0, true)
			draw_circle(target, 4.25, CHECKPOINT_COLOR, true, -1.0, true)
	if _show_rival:
		var margin := Vector2.ONE * MARKER_INSET
		var point := _project(_rival_position).clamp(margin, size - margin)
		draw_circle(point, 5.5, OUTLINE, true, -1.0, true)
		draw_circle(point, 3.8, RIVAL_COLOR, true, -1.0, true)
	if _has_driver:
		_draw_driver()


func update_rival(position: Vector3, enabled: bool) -> void:
	_rival_position = _ground_position(position)
	_show_rival = enabled
	queue_redraw()


func _project_course() -> void:
	_projected_course.clear()
	if _course.is_empty():
		queue_redraw()
		return

	var available := (size - Vector2.ONE * PADDING * 2.0).max(Vector2.ONE)
	_scale = minf(
		available.x / maxf(1.0, _bounds.size.x),
		available.y / maxf(1.0, _bounds.size.y)
	)
	for point in _course:
		_projected_course.append(_project(point))
	queue_redraw()


func _project(point: Vector2) -> Vector2:
	return size * 0.5 + (point - _bounds.get_center()) * _scale


func _ground_position(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _draw_finish(center: Vector2, color: Color) -> void:
	var square := Rect2(center - Vector2(4.0, 4.0), Vector2(8.0, 8.0))
	draw_rect(square.grow(1.5), OUTLINE)
	draw_rect(Rect2(square.position, Vector2(4.0, 4.0)), color)
	draw_rect(Rect2(center, Vector2(4.0, 4.0)), color)


func _draw_driver() -> void:
	var inset := Vector2.ONE * MARKER_INSET
	var center := _project(_driver_position).clamp(inset, size - inset)
	var right := _driver_heading.orthogonal()
	var tip := center + _driver_heading * 8.0
	var tail := center - _driver_heading * 5.0
	var vertices := PackedVector2Array([
		tip,
		tail + right * 5.0,
		center - _driver_heading * 2.0,
		tail - right * 5.0,
	])
	draw_colored_polygon(vertices, DRIVER_COLOR)
	vertices.append(tip)
	draw_polyline(vertices, OUTLINE, 1.5, true)
