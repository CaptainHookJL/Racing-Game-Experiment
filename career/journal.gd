extends CanvasLayer
## Displays the ordered career chapters and the most recent event finishes.

signal close_requested

const Events = preload("res://career/harbor_events.gd")
const Profile = preload("res://garage/profile.gd")
const Vehicles = preload("res://garage/vehicle_catalog.gd")

const PANEL_SIZE := Vector2(1080, 668)
const PANEL_GUTTER := Vector2(56, 48)
const STACKED_WIDTH := 900.0
const SCROLL_STEP := 44
const ACCENT := "#83e8d2"
const MUTED := "#b4c6d8"
const AMBER := "#ffc581"
const LOST := "#f2a59b"

var _shade: ColorRect
var _panel: PanelContainer
var _scroll: ScrollContainer
var _panes: BoxContainer
var _milestones: RichTextLabel
var _latest: RichTextLabel
var _close: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	_shade = ColorRect.new()
	_shade.color = Color(0.015, 0.027, 0.045, 0.94)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(center)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#152336")
	style.set_corner_radius_all(10)
	for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 24.0)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 15)
	_panel.add_child(column)
	var title := Label.new()
	title.text = "Harbor career"
	title.add_theme_font_size_override("font_size", 32)
	column.add_child(title)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.focus_mode = Control.FOCUS_ALL
	_scroll.gui_input.connect(_scroll_input)
	column.add_child(_scroll)

	_panes = BoxContainer.new()
	_panes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panes.add_theme_constant_override("separation", 30)
	_scroll.add_child(_panes)
	_milestones = _add_text(1.18)
	_latest = _add_text(0.82)

	_close = Button.new()
	_close.text = "Back to Harbor"
	_close.custom_minimum_size = Vector2(136, 36)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_close.pressed.connect(close_requested.emit)
	column.add_child(_close)
	_close.focus_neighbor_top = _close.get_path_to(_scroll)
	_scroll.focus_next = _scroll.get_path_to(_close)
	_shade.resized.connect(_update_layout)
	_update_layout()
	hide()


func open(profile: Profile) -> void:
	var chapters := PackedStringArray()
	for chapter: Dictionary in Events.CHAPTERS:
		chapters.append(_chapter_text(profile, chapter))
	_milestones.text = "\n\n".join(chapters)

	var runs := profile.event_history()
	var recent := PackedStringArray()
	for index in range(runs.size() - 1, maxi(-1, runs.size() - 7), -1):
		var run: Dictionary = runs[index]
		var car := Vehicles.get_vehicle(run["vehicle"])
		var outcome: int = run["outcome"]
		var outcome_color := ACCENT
		if outcome in [Events.Outcome.LOST, Events.Outcome.TARGET_MISSED]:
			outcome_color = LOST
		elif outcome == Events.Outcome.TIED:
			outcome_color = AMBER
		var result := "[b]%s[/b]  ·  [color=%s]%s[/color]\n[color=%s]%s  ·  %.3f s[/color]" % [
			Events.NAMES[run["event"]], outcome_color, Events.outcome_name(outcome),
			MUTED, car["name"], float(run["time_ms"]) / 1000.0,
		]
		if run["event"] == Events.DRIFT:
			result += "  ·  %d pts" % int(run.get("points", 0))
		recent.append(result)
	var history := "\n\n".join(recent) if not recent.is_empty() else (
		"Complete an event to add it to your history."
	)
	_latest.text = "[font_size=22][b]Recent finishes[/b][/font_size]\n\n" + history
	_scroll.scroll_vertical = 0
	show()
	_close.grab_focus()


func _chapter_text(profile: Profile, chapter: Dictionary) -> String:
	var milestones := PackedStringArray()
	var completed := 0
	for id: String in chapter["events"]:
		var status := "Ready"
		var status_color := MUTED
		if profile.has_reward(id):
			status = "Complete"
			status_color = ACCENT
			completed += 1
		elif not profile.is_event_unlocked(id):
			status = Events.UNLOCK_HINTS[id]
			status_color = AMBER
		milestones.append("[b]%s[/b]  ·  [color=%s]%s[/color]\n[color=%s]%s  ·  $%d first reward[/color]" % [
			Events.NAMES[id], status_color, status, MUTED, Events.CONDITIONS[id], Events.REWARDS[id],
		])

	return "[font_size=22][b]%s[/b][/font_size]\n[color=%s]%d of %d milestones complete[/color]\n\n%s" % [
		chapter["name"], ACCENT, completed, chapter["events"].size(), "\n\n".join(milestones),
	]


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("career_toggle")):
		get_viewport().set_input_as_handled()
		close_requested.emit()


func _scroll_input(event: InputEvent) -> void:
	var direction := int(event.is_action_pressed("ui_down")) - int(event.is_action_pressed("ui_up"))
	if direction != 0 and _scroll.get_v_scroll_bar().visible:
		_scroll.scroll_vertical += direction * SCROLL_STEP
		_scroll.accept_event()


func _update_layout() -> void:
	_panel.custom_minimum_size = (_shade.size - PANEL_GUTTER).clamp(Vector2.ZERO, PANEL_SIZE)
	_panes.vertical = _panel.custom_minimum_size.x < STACKED_WIDTH


func _add_text(stretch: float) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = stretch
	label.add_theme_font_size_override("normal_font_size", 16)
	label.add_theme_font_size_override("bold_font_size", 16)
	label.add_theme_constant_override("line_separation", 1)
	_panes.add_child(label)
	return label
