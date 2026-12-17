class_name KeyValuePairView
extends HBoxContainer

## Two-column key/value row displaying a label on the left and a right-aligned value.

@onready var _key_label: Label = %KeyLabel
@onready var _value_label: Label = %ValueLabel

var _key_text: String = ""
var _value_text: String = ""
var _has_data: bool = false


func init(p_key: String, p_value: String) -> void:
	_key_text = p_key
	_value_text = p_value
	_has_data = true
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(str(dict.get("key", "")), str(dict.get("value", "")))


func _ready() -> void:
	if _has_data:
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_key_label.text = _key_text
	_value_label.text = _value_text
