class_name StatView
extends PanelContainer

## Displays a single Stat label/value row and opens StatContributionsView on tap.

const CONTRIBUTIONS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/stat_contributions_view.tscn")

@onready var _display_name: Label = %DisplayName
@onready var _value: Label = %Value
@onready var _button: TextureButton = %Button

var _stat: Stat = null
var _use_long_name: bool = false
var _is_hidden_on_zero_value: bool = false
var _dialogs_override: DialogService = null


func init(
	stat: Stat,
	use_long_name: bool = false,
	is_hidden_on_zero_value: bool = false
) -> void:
	if _stat != null and _stat != stat and _stat.value_changed.is_connected(_on_stat_value_changed):
		_stat.value_changed.disconnect(_on_stat_value_changed)
	_stat = stat
	_use_long_name = use_long_name
	_is_hidden_on_zero_value = is_hidden_on_zero_value
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Stat:
		init(data as Stat)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var stat_obj: Stat = dict.get("stat", null) as Stat
		init(
			stat_obj,
			bool(dict.get("use_long_name", false)),
			bool(dict.get("is_hidden_on_zero_value", false))
		)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func _ready() -> void:
	if not _button.pressed.is_connected(_on_button_pressed):
		_button.pressed.connect(_on_button_pressed)
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _stat != null:
		_display_name.text = _stat.get_display_name_long() if _use_long_name else _stat.get_display_name_short()


func _exit_tree() -> void:
	if _button != null and is_instance_valid(_button) and _button.pressed.is_connected(_on_button_pressed):
		_button.pressed.disconnect(_on_button_pressed)
	if _stat != null and _stat.value_changed.is_connected(_on_stat_value_changed):
		_stat.value_changed.disconnect(_on_stat_value_changed)


func _apply_data() -> void:
	if not is_node_ready() or _stat == null:
		return
	if not _stat.value_changed.is_connected(_on_stat_value_changed):
		_stat.value_changed.connect(_on_stat_value_changed)
	_display_name.text = _stat.get_display_name_long() if _use_long_name else _stat.get_display_name_short()
	_update_visibility_and_value()


func _update_visibility_and_value() -> void:
	if _stat == null:
		return
	visible = not (_is_hidden_on_zero_value and _stat.get_value() <= 0)
	_value.text = _stat.format_value()


func _on_stat_value_changed(_s: Stat, _delta: int, _cat: StatEnums.ModifierCategory) -> void:
	_update_visibility_and_value()


func _on_button_pressed() -> void:
	if _stat == null:
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		dialogs_svc.open_scene(CONTRIBUTIONS_SCENE, _stat, false)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance
