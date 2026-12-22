class_name ItemStackCompareView
extends VBoxContainer

## Dialog view stacking two ItemStackDetailView panels to compare equipped vs candidate items.

@onready var _item_a: ItemStackDetailView = %ItemA
@onready var _item_b: ItemStackDetailView = %ItemB

var _item_a_payload: Variant = null
var _item_b_payload: Variant = null
var _dialogs_override: DialogService = null


func init(item_a_payload: Dictionary, item_b_payload: Dictionary) -> void:
	_item_a_payload = item_a_payload
	_item_b_payload = item_b_payload
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		_item_a_payload = dict.get("item_a", null)
		_item_b_payload = dict.get("item_b", null)
		_apply_data()


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready():
		_item_a.set_dialog_service(service)
		_item_b.set_dialog_service(service)


func _ready() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _dialogs_override != null:
		_item_a.set_dialog_service(_dialogs_override)
		_item_b.set_dialog_service(_dialogs_override)
	if _item_a_payload != null:
		_item_a.init_data(_item_a_payload)
	if _item_b_payload != null:
		var stack_a: ItemStack = _extract_stack(_item_a_payload)
		if stack_a != null and _item_b_payload is Dictionary:
			var b_dict: Dictionary = (_item_b_payload as Dictionary).duplicate()
			if not b_dict.has("compare_stack"):
				b_dict["compare_stack"] = stack_a
			_item_b.init_data(b_dict)
		elif stack_a != null and _item_b_payload is ItemStack:
			_item_b.init(_item_b_payload as ItemStack, [], stack_a)
		else:
			_item_b.init_data(_item_b_payload)


func _extract_stack(payload: Variant) -> ItemStack:
	if payload is ItemStack:
		return payload as ItemStack
	if payload is Dictionary:
		return (payload as Dictionary).get("stack", null) as ItemStack
	return null
