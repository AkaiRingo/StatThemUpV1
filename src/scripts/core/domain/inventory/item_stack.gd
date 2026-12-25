class_name ItemStack
extends RefCounted

## Inventory slot entry holding an Item and its current stack quantity.

signal changed()

var id: String = ""
var item: Item = null
var _quantity: int = 1
var _is_new: bool = false

var quantity: int:
	get:
		return _quantity
	set(value):
		_quantity = value
		changed.emit()

var is_new: bool:
	get:
		return _is_new
	set(value):
		if _is_new == value:
			return
		_is_new = value
		changed.emit()


func _init(p_item: Item = null, p_quantity: int = 1, p_id: String = "", p_is_new: bool = false) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	item = p_item
	_is_new = p_is_new

	var max_sz: int = GameConfig.ITEM_MAX_STACK_SIZE
	if item != null and item.definition != null:
		max_sz = item.definition.max_stack_size

	if p_quantity <= 0:
		push_error("ItemStack: quantity must be greater than zero.")
		_quantity = 1
	elif p_quantity > max_sz:
		push_error("ItemStack: quantity %d exceeds max stack size %d." % [p_quantity, max_sz])
		_quantity = max_sz
	else:
		_quantity = p_quantity
