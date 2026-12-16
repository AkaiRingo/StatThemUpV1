class_name QuantityButton
extends VBoxContainer

## Reusable quantity selector with Min/Subtract/Add/Max buttons, HSlider,
## optional dynamic total label, and primary action button.

signal pressed(quantity: int)
signal quantity_changed(quantity: int)

@onready var _quantity_slider: HSlider = %QuantityHSlider
@onready var _selected_quantity_label: Label = %CurrentQuantityLabel
@onready var _subtract_button: Button = %SubtractButton
@onready var _add_button: Button = %AddButton
@onready var _min_button: Button = %MinButton
@onready var _max_button: Button = %MaxButton
@onready var _total_label: Label = %TotalLabel
@onready var _action_button: Button = %ActionButton

var _data: QuantityButtonData = null
var _syncing_ui: bool = false


func init(data: QuantityButtonData) -> void:
	if data == null:
		push_warning("QuantityButton.init: data must not be null.")
		return
	_data = data
	_apply_data()


func init_data(data: Variant) -> void:
	if data is QuantityButtonData:
		init(data as QuantityButtonData)
	elif data is Dictionary:
		init(QuantityButtonData.from_dict(data as Dictionary))
	else:
		push_warning("QuantityButton.init_data: expected QuantityButtonData or Dictionary.")


func get_quantity() -> int:
	if is_node_ready() and _quantity_slider != null:
		return int(round(_quantity_slider.value))
	if _data != null:
		return _data.initial_quantity
	return 1


func set_quantity(value: int) -> void:
	if is_node_ready() and _quantity_slider != null:
		var min_q: int = int(round(_quantity_slider.min_value))
		var max_q: int = int(round(_quantity_slider.max_value))
		var clamped: int = clampi(value, min_q, max_q)
		_quantity_slider.value = float(clamped)
		_update_labels()
	elif _data != null:
		_data.initial_quantity = clampi(value, _data.min_quantity, _data.max_quantity)


func get_data() -> QuantityButtonData:
	return _data


func _ready() -> void:
	ButtonFeedback.attach(_min_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_subtract_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_add_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_max_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_action_button, "ui_click", HapticsService.Preset.CONFIRM)

	if not _action_button.pressed.is_connected(_on_action_button_pressed):
		_action_button.pressed.connect(_on_action_button_pressed)
	if not _subtract_button.pressed.is_connected(_on_subtract_button_pressed):
		_subtract_button.pressed.connect(_on_subtract_button_pressed)
	if not _add_button.pressed.is_connected(_on_add_button_pressed):
		_add_button.pressed.connect(_on_add_button_pressed)
	if not _min_button.pressed.is_connected(_on_min_button_pressed):
		_min_button.pressed.connect(_on_min_button_pressed)
	if not _max_button.pressed.is_connected(_on_max_button_pressed):
		_max_button.pressed.connect(_on_max_button_pressed)
	if not _quantity_slider.value_changed.is_connected(_on_quantity_slider_value_changed):
		_quantity_slider.value_changed.connect(_on_quantity_slider_value_changed)

	if _data != null:
		_apply_data()
	else:
		_update_labels()


func _exit_tree() -> void:
	if _action_button != null and is_instance_valid(_action_button) and _action_button.pressed.is_connected(_on_action_button_pressed):
		_action_button.pressed.disconnect(_on_action_button_pressed)
	if _subtract_button != null and is_instance_valid(_subtract_button) and _subtract_button.pressed.is_connected(_on_subtract_button_pressed):
		_subtract_button.pressed.disconnect(_on_subtract_button_pressed)
	if _add_button != null and is_instance_valid(_add_button) and _add_button.pressed.is_connected(_on_add_button_pressed):
		_add_button.pressed.disconnect(_on_add_button_pressed)
	if _min_button != null and is_instance_valid(_min_button) and _min_button.pressed.is_connected(_on_min_button_pressed):
		_min_button.pressed.disconnect(_on_min_button_pressed)
	if _max_button != null and is_instance_valid(_max_button) and _max_button.pressed.is_connected(_on_max_button_pressed):
		_max_button.pressed.disconnect(_on_max_button_pressed)
	if _quantity_slider != null and is_instance_valid(_quantity_slider) and _quantity_slider.value_changed.is_connected(_on_quantity_slider_value_changed):
		_quantity_slider.value_changed.disconnect(_on_quantity_slider_value_changed)


func _apply_data() -> void:
	if not is_node_ready() or _data == null:
		return

	_syncing_ui = true
	var target_min: float = float(_data.min_quantity)
	var target_max: float = float(_data.max_quantity)
	# Update bounds without allowing min_value to temporarily exceed max_value.
	if target_min > _quantity_slider.max_value:
		_quantity_slider.max_value = target_max
		_quantity_slider.min_value = target_min
	else:
		_quantity_slider.min_value = target_min
		_quantity_slider.max_value = target_max
	_quantity_slider.step = 1.0
	_quantity_slider.rounded = true
	_quantity_slider.value = float(_data.initial_quantity)
	_syncing_ui = false

	_action_button.text = _data.text
	_total_label.visible = _data.has_total_func()
	_update_labels()


func _update_labels() -> void:
	if not is_node_ready():
		return

	var quantity: int = get_quantity()
	_selected_quantity_label.text = str(quantity)
	_update_button_states(quantity)

	if _data == null or not _data.has_total_func():
		_total_label.visible = false
		return

	var total: Variant = _data.total_func.call(quantity)
	_total_label.visible = true
	_total_label.text = str(total)


func _update_button_states(quantity: int) -> void:
	var min_q: int = int(round(_quantity_slider.min_value))
	var max_q: int = int(round(_quantity_slider.max_value))
	_min_button.disabled = quantity <= min_q
	_subtract_button.disabled = quantity <= min_q
	_add_button.disabled = quantity >= max_q
	_max_button.disabled = quantity >= max_q
	_quantity_slider.editable = max_q > min_q


func _on_action_button_pressed() -> void:
	pressed.emit(get_quantity())


func _on_quantity_slider_value_changed(_value: float) -> void:
	if _syncing_ui:
		return
	_update_labels()
	quantity_changed.emit(get_quantity())


func _on_subtract_button_pressed() -> void:
	_quantity_slider.value = maxf(_quantity_slider.min_value, _quantity_slider.value - 1.0)


func _on_add_button_pressed() -> void:
	_quantity_slider.value = minf(_quantity_slider.max_value, _quantity_slider.value + 1.0)


func _on_min_button_pressed() -> void:
	_quantity_slider.value = _quantity_slider.min_value


func _on_max_button_pressed() -> void:
	_quantity_slider.value = _quantity_slider.max_value
