extends CanvasLayer
## Modal garage and isolated Vesper inspection scene.

signal close_requested

const Car = preload("res://vehicle/car.gd")
const Catalog = preload("res://garage/catalog.gd")
const Profile = preload("res://garage/profile.gd")

const STAGE_HEIGHT := 0.18
const TURN_RATE := 0.18
const TURN_STEP := PI / 6.0
const DRAG_SENSITIVITY := 0.011
const FACTORY_SWATCH := Color("#286fa4")

@onready var _catalog: ItemList = %Catalog
@onready var _cash: Label = %Cash
@onready var _name: Label = %SelectionName
@onready var _cost: Label = %SelectionCost
@onready var _description: Label = %SelectionDescription
@onready var _status: Label = %Status
@onready var _buy_button: Button = %BuyButton
@onready var _install_button: Button = %InstallButton
@onready var _remove_button: Button = %RemoveButton
@onready var _close_button: Button = %CloseButton
@onready var _preview: SubViewportContainer = %Preview
@onready var _viewport: SubViewport = %PreviewWorld
@onready var _turntable: Node3D = %Turntable
@onready var _preview_car: Car = %PreviewCar

var _profile: Profile
var _parts: Array[Dictionary] = []
var _selected := 0
var _dragging := false
var _rotation_hold := 0.0
var _transactions_enabled := false
var _notice := ""


func _ready() -> void:
	_catalog.item_selected.connect(_select_part)
	_catalog.item_activated.connect(_focus_transaction)
	_buy_button.pressed.connect(_buy_selected)
	_install_button.pressed.connect(_install_selected)
	_remove_button.pressed.connect(_remove_current)
	_close_button.pressed.connect(close_requested.emit)
	(%RotateLeft as Button).pressed.connect(_rotate_preview.bind(TURN_STEP))
	(%RotateRight as Button).pressed.connect(_rotate_preview.bind(-TURN_STEP))
	_preview.gui_input.connect(_preview_input)
	var camera: Camera3D = %PreviewCamera
	camera.look_at(Vector3(0, 0.84, 0))
	_pose_preview_car()
	close()


func open(profile: Profile, load_error: Error = OK) -> void:
	_profile = profile
	_transactions_enabled = load_error == OK
	_notice = ""
	if not _transactions_enabled:
		_notice = "Save unavailable. Preview only."
	elif _profile.was_recovered:
		_notice = "Recovered previous save."
	_rotation_hold = 0.0
	_turntable.rotation.y = deg_to_rad(-12.0)
	_populate_catalog()
	_select_item("paint", _profile.get_equipped_id("paint"))

	show()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	_catalog.grab_focus()


func close() -> void:
	_dragging = false
	hide()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)


func _process(delta: float) -> void:
	_rotation_hold = maxf(0.0, _rotation_hold - delta)
	if not _dragging and _rotation_hold == 0.0:
		_turntable.rotate_y(delta * TURN_RATE)


func _input(event: InputEvent) -> void:
	if not visible or not _catalog.has_focus() or event.is_echo():
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		_focus_transaction(_selected)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or _keyboard_toggle(event):
		get_viewport().set_input_as_handled()
		close_requested.emit()


func _keyboard_toggle(event: InputEvent) -> bool:
	return event is InputEventKey and event.is_action_pressed("garage_toggle")


func _populate_catalog() -> void:
	_catalog.clear()
	_parts.clear()
	for slot: String in Catalog.SLOTS:
		for part in Catalog.get_choices(slot):
			_parts.append(part)
			var index := _catalog.add_item("")
			if slot == "paint":
				var swatch: Color = part.value if part.value is Color else FACTORY_SWATCH
				var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
				image.fill(swatch)
				_catalog.set_item_icon(index, ImageTexture.create_from_image(image))
	_refresh_catalog()


func _refresh_catalog() -> void:
	_cash.text = "$%d" % _profile.cash
	for index in _parts.size():
		var part := _parts[index]
		var id: String = part.id
		var slot: String = part.slot
		var equipped := _profile.get_equipped_id(slot) == id
		var suffix := ""
		if equipped:
			suffix = "  ·  Installed"
		elif not id.is_empty():
			suffix = "  ·  Owned" if _profile.is_owned(id) else "  ·  $%d" % part.price
		var label := "%s  /  %s%s" % [Catalog.get_slot_name(slot), part.name, suffix]
		_catalog.set_item_text(index, label)
		var color := Color("#77e5cc") if equipped else Color("#d5e4f2")
		_catalog.set_item_custom_fg_color(index, color)


func _select_part(index: int) -> void:
	_selected = index
	_status.text = _notice
	_update_selection()


func _select_item(slot: String, part_id: String) -> void:
	for index in _parts.size():
		var part := _parts[index]
		if part.slot == slot and part.id == part_id:
			_catalog.select(index)
			_catalog.ensure_current_is_visible()
			_select_part(index)
			return


func _update_selection() -> void:
	var part := _parts[_selected]
	var id: String = part.id
	var slot: String = part.slot
	var stock := id.is_empty()
	var installed := _profile.get_equipped_id(slot)
	var owned := not stock and _profile.is_owned(id)
	_name.text = part.name
	_description.text = part.description
	_cost.text = "Factory equipment" if stock else "$%d" % part.price
	if id == installed:
		_cost.text += "  ·  Installed"
	elif owned:
		_cost.text += "  ·  Owned"

	_buy_button.disabled = not _transactions_enabled or stock or owned or _profile.cash < int(part.price)
	_install_button.disabled = not _transactions_enabled or not owned or installed == id
	_remove_button.disabled = not _transactions_enabled or installed.is_empty()
	var paint: Variant = part.value if slot == "paint" else _profile.get_equipped_part("paint").get("value")
	_preview_car.apply_paint(paint)


func _buy_selected() -> void:
	if _buy_button.disabled:
		return
	var part := _parts[_selected]
	_finish_transaction(_profile.buy_part(part.id))


func _install_selected() -> void:
	if _install_button.disabled:
		return
	var part := _parts[_selected]
	_finish_transaction(_profile.equip_part(part.slot, part.id))


func _remove_current() -> void:
	if _remove_button.disabled:
		return
	var had_focus := _remove_button.has_focus()
	var part := _parts[_selected]
	var result := _profile.remove_part(part.slot)
	if result == Profile.Result.OK and part.slot == "paint":
		_select_item(part.slot, "")
		if had_focus:
			_catalog.grab_focus()
	_finish_transaction(result)


func _finish_transaction(result: Profile.Result) -> void:
	var focused := get_viewport().gui_get_focus_owner() as Button
	_refresh_catalog()
	_update_selection()
	_status.text = Profile.result_message(result)
	if focused != null and focused.disabled:
		_focus_transaction(_selected)


func _focus_transaction(_index: int) -> void:
	for button in [_buy_button, _install_button, _remove_button]:
		if not button.disabled:
			button.grab_focus()
			return
	(%RotateLeft as Button).grab_focus()


func _pose_preview_car() -> void:
	var suspension := Car.REST_LENGTH - _preview_car.mass * 9.8 / (Car.SPRING_RATE * 4.0)
	_preview_car.position.y = STAGE_HEIGHT + Car.RADIUS + suspension
	var wheels := _preview_car.get_node("WheelVisuals")
	wheels.set_process(false)
	for index in Car.WHEEL_OFFSETS.size():
		var visual := wheels.get_child(index) as Node3D
		visual.position = Car.WHEEL_OFFSETS[index] + Vector3.DOWN * suspension


func _rotate_preview(angle: float) -> void:
	_turntable.rotate_y(angle)
	_rotation_hold = 3.0


func _preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion:
		_dragging = event.button_mask & MOUSE_BUTTON_MASK_LEFT != 0
		if _dragging:
			_rotate_preview(event.relative.x * DRAG_SENSITIVITY)
