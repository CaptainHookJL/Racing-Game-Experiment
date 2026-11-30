extends RefCounted
## Times a run through ordered gates. Gate zero completes the lap or point-to-point run.

const RaceGate = preload("res://races/race_gate.gd")
const FALSE_START_DISTANCE := 1.5
const TIME_EPSILON := 0.000001

enum State { READY, COUNTDOWN, RUNNING, FINISHED, FAILED }

var state := State.READY
var countdown_remaining := 0.0
var elapsed := 0.0
var completed_laps := 0
var lap_times: Array[float] = []
var next_gate_index := 1
var lap_count := 1
var time_limit := 0.0
var failure_reason := ""

var _gates: Array[RaceGate] = []
var _countdown_duration := 3.0
var _previous_position := Vector3.ZERO
var _start_position := Vector3.ZERO
var _last_lap_crossing := 0.0


func configure(
	gates: Array[RaceGate],
	laps: int = 1,
	time_limit_seconds: float = 0.0,
	countdown_seconds: float = 3.0,
) -> bool:
	if is_active() or gates.size() < 2 or laps < 1:
		return false
	if not is_finite(time_limit_seconds) or time_limit_seconds < 0.0:
		return false
	if not is_finite(countdown_seconds) or countdown_seconds < 0.0:
		return false
	for gate in gates:
		if gate == null or not gate.is_valid():
			return false

	_gates = gates.duplicate()
	lap_count = laps
	time_limit = time_limit_seconds
	_countdown_duration = countdown_seconds
	reset()
	return true


func reset() -> void:
	state = State.READY
	countdown_remaining = 0.0
	elapsed = 0.0
	completed_laps = 0
	lap_times.clear()
	_last_lap_crossing = 0.0
	next_gate_index = 1
	failure_reason = ""
	_previous_position = Vector3.ZERO
	_start_position = Vector3.ZERO


func is_active() -> bool:
	return state == State.COUNTDOWN or state == State.RUNNING


func start(position: Vector3) -> bool:
	if state != State.READY or _gates.is_empty() or not position.is_finite():
		return false

	_previous_position = position
	_start_position = position
	countdown_remaining = _countdown_duration
	state = State.COUNTDOWN if countdown_remaining > 0.0 else State.RUNNING
	return true


## Call on external repositioning or cancellation to prevent a swept teleport from scoring.
func invalidate(reason: String) -> void:
	if not is_active():
		return
	state = State.FAILED
	countdown_remaining = 0.0
	failure_reason = reason


func step(delta: float, position: Vector3) -> void:
	if not is_active():
		return
	if not is_finite(delta) or not position.is_finite():
		invalidate("Invalid race sample.")
		return
	if delta <= 0.0:
		return

	if state == State.COUNTDOWN:
		var countdown_step := minf(delta, countdown_remaining)
		var countdown_position := _previous_position.lerp(position, countdown_step / delta)
		var offset := countdown_position - _start_position
		if Vector2(offset.x, offset.z).length_squared() > FALSE_START_DISTANCE * FALSE_START_DISTANCE:
			invalidate("False start.")
			return

		_previous_position = countdown_position
		countdown_remaining -= countdown_step
		if countdown_remaining > TIME_EPSILON:
			return
		countdown_remaining = 0.0
		state = State.RUNNING
		delta -= countdown_step
		if delta <= 0.0:
			return

	_advance_run(delta, position)


func _advance_run(delta: float, position: Vector3) -> void:
	var gate_fraction := _gates[next_gate_index].crossing_fraction(_previous_position, position)
	_previous_position = position

	var tick_budget := delta
	if time_limit > 0.0:
		tick_budget = minf(delta, time_limit - elapsed)
	if gate_fraction >= 0.0 and gate_fraction * delta <= tick_budget + TIME_EPSILON:
		if next_gate_index == 0:
			var crossing := elapsed + minf(gate_fraction * delta, tick_budget)
			lap_times.append(crossing - _last_lap_crossing)
			_last_lap_crossing = crossing
			completed_laps += 1
			if completed_laps == lap_count:
				elapsed = crossing
				state = State.FINISHED
				return
		next_gate_index = (next_gate_index + 1) % _gates.size()

	elapsed += tick_budget
	if time_limit > 0.0 and elapsed >= time_limit - TIME_EPSILON:
		elapsed = time_limit
		invalidate("Time limit reached.")
