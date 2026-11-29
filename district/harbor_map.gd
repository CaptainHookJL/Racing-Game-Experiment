extends Control
## North-up overview of Harbor's streets and sprint entry.

const Streets = preload("res://district/harbor_streets.gd")

const EDGE := Streets.BARRIER_LIMIT
const MARGIN := 12.0
const ROAD_COLOR := Color("#8296af")
const PLAYER_COLOR := Color("#f4f8ff")
const EVENT_COLOR := Color("#64f1d9")
const GARAGE_COLOR := Color("#ffb060")

var _player := Vector2.ZERO
var _forward := Vector2.UP
var _event := Vector2.ZERO
var _garage := Vector2.ZERO
var _breakwater := Vector2.ZERO
var _breakwater_open := false


func _get_minimum_size() -> Vector2:
	return Vector2(104.0, 104.0)


func update_markers(
	player: Transform3D, event_position: Vector3, garage_position: Vector3,
	breakwater_position: Vector3, breakwater_open: bool
) -> void:
	_player = Vector2(player.origin.x, player.origin.z)
	_event = Vector2(event_position.x, event_position.z)
	_garage = Vector2(garage_position.x, garage_position.z)
	_breakwater = Vector2(breakwater_position.x, breakwater_position.z)
	_breakwater_open = breakwater_open
	var forward := Vector2(-player.basis.z.x, -player.basis.z.z)
	if forward.length_squared() > 0.04:
		_forward = forward.normalized()
	queue_redraw()


func _draw() -> void:
	var scale := maxf(1.0, minf(size.x, size.y) - MARGIN * 2.0) / (EDGE * 2.0)
	var center := size * 0.5
	for axis: float in Streets.STREET_CENTERS:
		draw_line(center + Vector2(-EDGE, axis) * scale, center + Vector2(EDGE, axis) * scale, ROAD_COLOR, 2.0, true)
		draw_line(center + Vector2(axis, -EDGE) * scale, center + Vector2(axis, EDGE) * scale, ROAD_COLOR, 2.0, true)

	draw_string(get_theme_default_font(), Vector2(1, 11), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, ROAD_COLOR)
	draw_circle(center + _event * scale, 4.5, EVENT_COLOR, true, -1.0, true)
	if _breakwater_open:
		draw_circle(center + _breakwater * scale, 4.5, Color("#bd9cff"), true, -1.0, true)
	var garage_marker := center + _garage * scale
	draw_colored_polygon(PackedVector2Array([
		garage_marker + Vector2.UP * 4.5,
		garage_marker + Vector2.RIGHT * 4.5,
		garage_marker + Vector2.DOWN * 4.5,
		garage_marker + Vector2.LEFT * 4.5,
	]), GARAGE_COLOR)
	var point := center + _player.clamp(-Vector2.ONE * EDGE, Vector2.ONE * EDGE) * scale
	var side := _forward.orthogonal() * 4.0
	draw_colored_polygon(PackedVector2Array([
		point + _forward * 8.0,
		point - _forward * 4.0 + side,
		point - _forward * 2.0,
		point - _forward * 4.0 - side,
	]), PLAYER_COLOR)
