extends RefCounted
## Scores sustained chassis slip over new route distance. Only a sector gate banks points.

const MIN_FORWARD_SPEED := 7.0
const MIN_PLANAR_SPEED := 9.0
const MIN_ROUTE_SPEED := 2.0
const MIN_CONTACT_WHEELS := 3
const MIN_SLIP_DEGREES := 13.0
const MAX_SLIP_DEGREES := 55.0
const SPIN_DEGREES := 62.0
const SPIN_MIN_SPEED := 3.5
const MIN_SLIDE_SECONDS := 0.30
const MIN_SLIDE_DISTANCE := 2.4
const DISTANCE_TOLERANCE := 0.75
const MAX_ROUTE_SPEED_RATIO := 1.25

var score := 0
var pending := 0.0
var is_scoring := false
var slip_degrees := 0.0

var _has_station := false
var _previous_station := 0.0
var _furthest_station := 0.0
var _slide_seconds := 0.0
var _slide_distance := 0.0
var _unconfirmed_points := 0.0


func reset() -> void:
	score = 0
	slip_degrees = 0.0
	_has_station = false
	_previous_station = 0.0
	_furthest_station = 0.0
	penalize()


## Route progress is an unwrapped station in metres. It may decrease when the car reverses.
## Both speeds are measured in the car's horizontal frame, with forward positive.
func step(
	delta: float, forward_speed: float, lateral_speed: float,
	grounded_wheels: int, progress: float, eligible: bool,
) -> void:
	if not is_finite(delta) or not is_finite(progress):
		penalize()
		return
	if not is_finite(forward_speed) or not is_finite(lateral_speed):
		penalize()
		return
	if delta <= 0.0:
		return

	var speed := Vector2(forward_speed, lateral_speed).length()
	slip_degrees = rad_to_deg(atan2(absf(lateral_speed), forward_speed)) if speed > 0.0 else 0.0
	if not _has_station:
		_has_station = true
		_previous_station = progress
		_furthest_station = progress

	var travel := progress - _previous_station
	var new_distance := maxf(0.0, progress - _furthest_station)
	_previous_station = progress
	_furthest_station = maxf(progress, _furthest_station)
	var plausible_distance := speed * delta * MAX_ROUTE_SPEED_RATIO

	var spun := speed >= SPIN_MIN_SPEED and slip_degrees >= SPIN_DEGREES
	if not eligible or spun or absf(travel) > plausible_distance + DISTANCE_TOLERANCE:
		penalize()
		return

	var distance := minf(new_distance, plausible_distance)
	if not _qualifies(forward_speed, speed, grounded_wheels) or distance < MIN_ROUTE_SPEED * delta:
		_end_slide()
		return

	_slide_seconds += delta
	_slide_distance += distance
	_unconfirmed_points += distance * _points_per_metre(speed)
	if _slide_seconds >= MIN_SLIDE_SECONDS and _slide_distance >= MIN_SLIDE_DISTANCE:
		is_scoring = true
		pending += _unconfirmed_points
		_unconfirmed_points = 0.0


## A confirmed slide can carry over a sector boundary. Unconfirmed movement cannot.
func bank_sector() -> int:
	var earned := roundi(pending)
	score += earned
	pending = 0.0
	if not is_scoring:
		_end_slide()
	return earned


## Drop current sector points when the driver spins, leaves the course or hits a barrier.
func penalize() -> void:
	pending = 0.0
	_end_slide()


func _end_slide() -> void:
	is_scoring = false
	_slide_seconds = 0.0
	_slide_distance = 0.0
	_unconfirmed_points = 0.0


func _qualifies(forward_speed: float, speed: float, grounded_wheels: int) -> bool:
	return (
		forward_speed >= MIN_FORWARD_SPEED and speed >= MIN_PLANAR_SPEED
		and grounded_wheels >= MIN_CONTACT_WHEELS
		and slip_degrees >= MIN_SLIP_DEGREES and slip_degrees <= MAX_SLIP_DEGREES
	)


func _points_per_metre(speed: float) -> float:
	var angle_quality := smoothstep(MIN_SLIP_DEGREES, 42.0, slip_degrees)
	var speed_quality := smoothstep(MIN_PLANAR_SPEED, 20.0, speed)
	return lerpf(4.0, 15.0, angle_quality) * lerpf(0.85, 1.30, speed_quality)
