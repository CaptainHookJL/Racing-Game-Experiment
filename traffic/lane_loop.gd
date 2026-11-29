extends RefCounted
## A clockwise loop following the right-hand lane through four authored approaches.

const LANE_OFFSET := 3.66
const TURN_RADIUS := 6.35
const QUARTER_CIRCLE_HANDLE := 0.55228475
const STOP_POSITION := 15.5

class Approach:
	var intersection: Vector2
	var heading: Vector2
	var station: float

var curve := Curve3D.new()
var approaches: Array[Approach] = []
var length := 0.0


func _init(corners: PackedVector2Array) -> void:
	curve.bake_interval = 0.42
	var first_entry := Vector3.ZERO
	for index in corners.size():
		var center := corners[index]
		var incoming := (center - corners[posmod(index - 1, corners.size())]).normalized()
		var outgoing := (corners[(index + 1) % corners.size()] - center).normalized()
		var in_lane := _right(incoming) * LANE_OFFSET
		var out_lane := _right(outgoing) * LANE_OFFSET
		var corner := center + in_lane + out_lane
		var entry := _from_plane(corner - incoming * TURN_RADIUS)
		var exit := _from_plane(corner + outgoing * TURN_RADIUS)
		var handle := TURN_RADIUS * QUARTER_CIRCLE_HANDLE
		curve.add_point(entry, Vector3.ZERO, _from_plane(incoming * handle))
		curve.add_point(exit, _from_plane(-outgoing * handle))
		if index == 0:
			first_entry = entry

		var approach := Approach.new()
		approach.intersection = center
		approach.heading = incoming
		approaches.append(approach)
	curve.add_point(first_entry)
	length = curve.get_baked_length()
	for approach in approaches:
		var stop := approach.intersection - approach.heading * STOP_POSITION
		stop += _right(approach.heading) * LANE_OFFSET
		approach.station = curve.get_closest_offset(_from_plane(stop))


func closest_station(position: Vector3) -> float:
	return curve.get_closest_offset(position)


func position_at(station: float) -> Vector3:
	return curve.sample_baked(fposmod(station, length), true)


func heading_at(station: float) -> Vector3:
	return (position_at(station + 0.42) - position_at(station - 0.42)).normalized()


func distance_ahead(station: float, other_station: float) -> float:
	return fposmod(other_station - station, length)


func _right(heading: Vector2) -> Vector2:
	return Vector2(-heading.y, heading.x)


func _from_plane(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y)
