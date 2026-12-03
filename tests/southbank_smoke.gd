extends SceneTree

const Southbank = preload("res://district/southbank.tscn")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var district = Southbank.instantiate()
	district.records_path = "user://southbank_smoke_%d.cfg" % Time.get_ticks_usec()
	root.add_child(district)
	current_scene = district
	await _ticks(90)

	_expect(district.route.get_course_length() > 400.0,
		"Southbank has an expanded racing route",
		"length %.2f m" % district.route.get_course_length())
	_expect(district.route.get_gates().size() >= 9,
		"Southbank exposes ordered race checkpoints",
		"%d gates" % district.route.get_gates().size())
	_expect(district.course_id == "southbank_sprint_v1" and district.time_limit_seconds == 95.0,
		"Southbank uses its own race record and time limit",
		"course %s, limit %.1f s" % [district.course_id, district.time_limit_seconds])
	_expect(district.get_node_or_null("SouthbankScenery") != null,
		"Southbank loads its original scenery",
		"scenery node present")

	district.queue_free()
	await process_frame
	print("Southbank checks: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _expect(condition: bool, label: String, evidence: String) -> void:
	if condition:
		_passed += 1
		print("PASS %s (%s)" % [label, evidence])
	else:
		_failed += 1
		printerr("FAIL %s (%s)" % [label, evidence])
