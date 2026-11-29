extends RefCounted
## A finite checkpoint rectangle facing local -Z with extents in metres.

var _world_to_gate := Transform3D.IDENTITY
var _half_width := 0.0
var _half_height := 0.0
var _valid := false


func _init(gate_transform: Transform3D, width: float, height: float) -> void:
	if not gate_transform.is_finite() or absf(gate_transform.basis.determinant()) < 0.000001:
		return
	if not is_finite(width) or not is_finite(height) or width <= 0.0 or height <= 0.0:
		return

	_world_to_gate = gate_transform.orthonormalized().inverse()
	_half_width = width * 0.5
	_half_height = height * 0.5
	_valid = true


func is_valid() -> bool:
	return _valid


## Returns the forward crossing's fraction along the swept segment, or -1.
func crossing_fraction(previous_position: Vector3, position: Vector3) -> float:
	if not _valid or not previous_position.is_finite() or not position.is_finite():
		return -1.0

	var start := _world_to_gate * previous_position
	var end := _world_to_gate * position
	if start.z <= 0.0 or end.z > 0.0:
		return -1.0

	var fraction := start.z / (start.z - end.z)
	var intersection := start.lerp(end, fraction)
	if absf(intersection.x) > _half_width or absf(intersection.y) > _half_height:
		return -1.0
	return fraction
