class_name PrimaryStatView
extends HBoxContainer

## Primary stat row pairing an interactive StatView with Min, -5, -, +, +5, and Max stat point allocation controls.

signal value_changed(stat: Stat, spent_points: int)

const STEP_FIVE: int = 5

@onready var _stat_view: StatView = %StatView
@onready var _min_button: Button = %MinButton
@onready var _subtract_five_button: Button = %SubtractFiveButton
@onready var _subtract_button: Button = %SubtractButton
@onready var _spent_label: Label = %SpentStatPointsLabel
@onready var _add_button: Button = %AddButton
@onready var _add_five_button: Button = %AddFiveButton
@onready var _max_button: Button = %MaxButton

var _character: Character = null
var _stat: Stat = null
var _use_long_name: bool = false
var _spent: int = 0
var _remaining_available_points: int = 0
var _dialogs_override: DialogService = null


func init(
	character: Character,
	stat: Stat,
	use_long_name: bool = false
) -> void:
	_character = character
	_stat = stat
	_use_long_name = use_long_name
	_spent = 0
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(
			dict.get("character", null) as Character,
			dict.get("stat", null) as Stat,
			bool(dict.get("use_long_name", false))
		)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _stat_view != null:
		_stat_view.set_dialog_service(service)


func get_stat() -> Stat:
	return _stat


func get_stat_view() -> StatView:
	return _stat_view


func get_spent_points() -> int:
	return _spent


func set_remaining_available_points(remaining: int) -> void:
	_remaining_available_points = maxi(0, remaining)
	set_add_disabled(_remaining_available_points <= 0)


func set_add_disabled(disabled: bool) -> void:
	if is_node_ready():
		if _add_button != null:
			_add_button.disabled = disabled
		if _add_five_button != null:
			_add_five_button.disabled = disabled
		if _max_button != null:
			_max_button.disabled = disabled


func set_subtract_disabled(disabled: bool) -> void:
	if is_node_ready():
		if _subtract_button != null:
			_subtract_button.disabled = disabled
		if _subtract_five_button != null:
			_subtract_five_button.disabled = disabled
		if _min_button != null:
			_min_button.disabled = disabled


func add_points(amount: int) -> void:
	if _character == null or _character.progression == null or _stat == null:
		return
	var clamped: int = mini(maxi(0, amount), _remaining_available_points)
	if clamped <= 0:
		return
	_spent += clamped
	_remaining_available_points = maxi(0, _remaining_available_points - clamped)
	_spent_label.text = str(_spent)
	set_subtract_disabled(_spent <= 0)
	set_add_disabled(_remaining_available_points <= 0)
	if _stat_view != null:
		var preview_delta: int = (
			_character.get_projected_primary_stat_delta(_stat.type, _spent)
			if _character != null and _stat != null
			else _spent
		)
		_stat_view.set_preview_delta(preview_delta)
	value_changed.emit(_stat, _spent)


func subtract_points(amount: int) -> void:
	if _stat == null or _spent <= 0:
		return
	var clamped: int = mini(maxi(0, amount), _spent)
	if clamped <= 0:
		return
	_spent -= clamped
	if _character != null and _character.progression != null:
		_remaining_available_points = mini(_character.progression.available_stat_points, _remaining_available_points + clamped)
	else:
		_remaining_available_points += clamped
	if is_node_ready():
		_spent_label.text = str(_spent)
		set_subtract_disabled(_spent <= 0)
		set_add_disabled(_remaining_available_points <= 0)
	if _stat_view != null:
		var preview_delta: int = (
			_character.get_projected_primary_stat_delta(_stat.type, _spent)
			if _character != null and _stat != null
			else _spent
		)
		_stat_view.set_preview_delta(preview_delta)
	value_changed.emit(_stat, _spent)


func reset() -> void:
	_spent = 0
	if _character != null and _character.progression != null:
		_remaining_available_points = maxi(0, _character.progression.available_stat_points)
	else:
		_remaining_available_points = 0
	if not is_node_ready():
		return
	_spent_label.text = "0"
	set_subtract_disabled(true)
	set_add_disabled(_remaining_available_points <= 0)
	if _stat_view != null:
		_stat_view.set_preview_delta(0)


func _ready() -> void:
	ButtonFeedback.attach(_min_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_subtract_five_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_subtract_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_add_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_add_five_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_max_button, "ui_click", HapticsService.Preset.TAP)
	if not _min_button.pressed.is_connected(_on_min_pressed):
		_min_button.pressed.connect(_on_min_pressed)
	if not _subtract_five_button.pressed.is_connected(_on_subtract_five_pressed):
		_subtract_five_button.pressed.connect(_on_subtract_five_pressed)
	if not _subtract_button.pressed.is_connected(_on_subtract_pressed):
		_subtract_button.pressed.connect(_on_subtract_pressed)
	if not _add_button.pressed.is_connected(_on_add_pressed):
		_add_button.pressed.connect(_on_add_pressed)
	if not _add_five_button.pressed.is_connected(_on_add_five_pressed):
		_add_five_button.pressed.connect(_on_add_five_pressed)
	if not _max_button.pressed.is_connected(_on_max_pressed):
		_max_button.pressed.connect(_on_max_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _min_button != null and is_instance_valid(_min_button) and _min_button.pressed.is_connected(_on_min_pressed):
		_min_button.pressed.disconnect(_on_min_pressed)
	if _subtract_five_button != null and is_instance_valid(_subtract_five_button) and _subtract_five_button.pressed.is_connected(_on_subtract_five_pressed):
		_subtract_five_button.pressed.disconnect(_on_subtract_five_pressed)
	if _subtract_button != null and is_instance_valid(_subtract_button) and _subtract_button.pressed.is_connected(_on_subtract_pressed):
		_subtract_button.pressed.disconnect(_on_subtract_pressed)
	if _add_button != null and is_instance_valid(_add_button) and _add_button.pressed.is_connected(_on_add_pressed):
		_add_button.pressed.disconnect(_on_add_pressed)
	if _add_five_button != null and is_instance_valid(_add_five_button) and _add_five_button.pressed.is_connected(_on_add_five_pressed):
		_add_five_button.pressed.disconnect(_on_add_five_pressed)
	if _max_button != null and is_instance_valid(_max_button) and _max_button.pressed.is_connected(_on_max_pressed):
		_max_button.pressed.disconnect(_on_max_pressed)


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _stat_view != null:
		_stat_view.set_dialog_service(_dialogs_override)
		_stat_view.set_owner_character(_character)
		if _stat != null:
			_stat_view.init(_stat, _use_long_name, false)
	reset()


func _on_add_pressed() -> void:
	add_points(1)


func _on_add_five_pressed() -> void:
	add_points(STEP_FIVE)


func _on_max_pressed() -> void:
	add_points(_remaining_available_points)


func _on_min_pressed() -> void:
	subtract_points(_spent)


func _on_subtract_five_pressed() -> void:
	subtract_points(STEP_FIVE)


func _on_subtract_pressed() -> void:
	subtract_points(1)
