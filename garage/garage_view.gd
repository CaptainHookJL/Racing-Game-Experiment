extends CanvasLayer
## Modal garage and isolated vehicle inspection scene.

signal close_requested

const Car = preload("res://vehicle/car.gd")
const Catalog = preload("res://garage/catalog.gd")
const Profile = preload("res://garage/profile.gd")
const VehicleCatalog = preload("res://garage/vehicle_catalog.gd")

const STAGE_HEIGHT := 0.18
const TURN_RATE := 0.18
const TURN_STEP := PI / 6.0
const DRAG_SENSITIVITY := 0.011

enum Section { PARTS, VEHICLES }

@onready var _catalog: ItemList = %Catalog
@onready var _parts_tab: Button = %PartsTab
@onready var _vehicles_tab: Button = %VehiclesTab
@onready var _cash: Label = %Cash
@onready var _name: Label = %SelectionName
@onready var _vehicle_name: Label = %VehicleName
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
var _items: Array[Dictionary] = []
var _section := Section.PARTS
var _selected := 0
var _dragging := false
var _rotation_hold := 0.0
var _transactions_enabled := false
var _notice := ""


func _ready() -> void:
	_catalog.item_selected.connect(_select_entry)
	_catalog.item_activated.connect(_focus_transaction)
	_parts_tab.pressed.connect(_show_section.bind(Section.PARTS))
	_vehicles_tab.pressed.connect(_show_section.bind(Section.VEHICLES))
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
	_show_section(Section.PARTS)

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
	elif _selected == 0 and event.is_action_pressed("ui_up"):
		get_viewport().set_input_as_handled()
		var tab := _parts_tab if _section == Section.PARTS else _vehicles_tab
		tab.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or _keyboard_toggle(event):
		get_viewport().set_input_as_handled()
		close_requested.emit()


func _keyboard_toggle(event: InputEvent) -> bool:
	return event is InputEventKey and event.is_action_pressed("garage_toggle")


func _show_section(section: Section) -> void:
	_section = section
	var show_parts := section == Section.PARTS
	_parts_tab.set_pressed_no_signal(show_parts)
	_vehicles_tab.set_pressed_no_signal(not show_parts)
	_description.custom_minimum_size.y = 24.0 if show_parts else 75.0
	_install_button.text = "Install" if show_parts else "Select vehicle"
	_remove_button.visible = show_parts
	_populate_catalog()
	if show_parts:
		_select_item(_profile.get_equipped_id("paint"), "paint")
	else:
		_select_item(_profile.active_vehicle_id)
	if visible:
		_catalog.grab_focus()


func _populate_catalog() -> void:
	_catalog.clear()
	_items.clear()
	if _section == Section.PARTS:
		for slot: String in Catalog.SLOTS:
			_items.append_array(Catalog.get_choices(slot))
	else:
		_items = VehicleCatalog.get_choices()
	for item in _items:
		var index := _catalog.add_item("")
		var swatch: Variant = item.get("value")
		if swatch is Color:
			var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
			image.fill(swatch)
			_catalog.set_item_icon(index, ImageTexture.create_from_image(image))
	_refresh_catalog()


func _refresh_catalog() -> void:
	_cash.text = "$%d" % _profile.cash
	if _section == Section.PARTS:
		_refresh_part_rows()
	else:
		_refresh_vehicle_rows()


func _refresh_part_rows() -> void:
	for index in _items.size():
		var part := _items[index]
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


func _refresh_vehicle_rows() -> void:
	for index in _items.size():
		var item := _items[index]
		var id: String = item.id
		var suffix := "$%d" % item.price
		var color := Color("#d5e4f2")
		if id == _profile.active_vehicle_id:
			suffix = "Active"
			color = Color("#77e5cc")
		elif _profile.owns_vehicle(id):
			suffix = "Owned"
		elif not _profile.is_vehicle_unlocked(id):
			suffix = "Locked"
			color = Color("#9daebc")
		_catalog.set_item_text(index, "%s  ·  %s" % [item.name, suffix])
		_catalog.set_item_custom_fg_color(index, color)


func _select_entry(index: int) -> void:
	_selected = index
	_status.text = _notice
	_update_selection()


func _select_item(id: String, slot: String = "") -> void:
	for index in _items.size():
		var item := _items[index]
		if item.id == id and (slot.is_empty() or item.slot == slot):
			_catalog.select(index)
			_catalog.ensure_current_is_visible()
			_select_entry(index)
			return


func _update_selection() -> void:
	var item := _items[_selected]
	if _section == Section.PARTS:
		_update_part_selection(item)
	else:
		_update_vehicle_selection(item)


func _update_part_selection(part: Dictionary) -> void:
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
	var paint: Variant = _preview_part_value(part, "paint")
	var underglow: Variant = _preview_part_value(part, "underglow")
	_show_vehicle(_profile.active_vehicle_id, paint, underglow)


func _preview_part_value(part: Dictionary, slot: String) -> Variant:
	return part.value if part.slot == slot else _profile.get_equipped_part(slot).get("value")


func _update_vehicle_selection(item: Dictionary) -> void:
	var id: String = item.id
	var owned := _profile.owns_vehicle(id)
	var unlocked := _profile.is_vehicle_unlocked(id)
	_name.text = item.name
	_cost.text = "Starter vehicle" if item.price == 0 else "$%d" % item.price
	if id == _profile.active_vehicle_id:
		_cost.text += "  ·  Active"
	elif owned:
		_cost.text += "  ·  Owned"
	elif not unlocked:
		_cost.text += "  ·  Locked"
	_description.text = "%s\n%s  ·  %d kg" % [item.description, item.drivetrain, int(item.mass)]
	if not owned and not item.unlock_event.is_empty():
		_description.text += "\n" + item.unlock_description

	_buy_button.disabled = not _transactions_enabled or owned or not unlocked or _profile.cash < int(item.price)
	_install_button.disabled = not _transactions_enabled or not owned or id == _profile.active_vehicle_id
	_remove_button.disabled = true
	var paint: Variant = _profile.get_vehicle_equipped_part(id, "paint").get("value")
	var underglow: Variant = _profile.get_vehicle_equipped_part(id, "underglow").get("value")
	_show_vehicle(id, paint, underglow)


func _show_vehicle(id: String, paint: Variant, underglow: Variant) -> void:
	if _preview_car.vehicle_id != id and _preview_car.apply_vehicle(id):
		_pose_preview_car()
	_vehicle_name.text = VehicleCatalog.get_vehicle(id).name
	_preview_car.apply_paint(paint)
	_preview_car.apply_underglow(underglow)


func _buy_selected() -> void:
	if _buy_button.disabled:
		return
	var item := _items[_selected]
	var result := _profile.buy_part(item.id) if _section == Section.PARTS else _profile.buy_vehicle(item.id)
	_finish_transaction(result)


func _install_selected() -> void:
	if _install_button.disabled:
		return
	var item := _items[_selected]
	if _section == Section.PARTS:
		_finish_transaction(_profile.equip_part(item.slot, item.id))
		return
	var result := _profile.select_vehicle(item.id)
	if result == Profile.Result.OK:
		_show_section(Section.PARTS)
	_finish_transaction(result)


func _remove_current() -> void:
	if _remove_button.disabled:
		return
	var had_focus := _remove_button.has_focus()
	var part := _items[_selected]
	var result := _profile.remove_part(part.slot)
	if result == Profile.Result.OK and part.slot in ["paint", "underglow"]:
		_select_item("", part.slot)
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
