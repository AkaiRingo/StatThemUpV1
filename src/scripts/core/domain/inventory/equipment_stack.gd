class_name EquipmentStack
extends ItemStack

## Single-slot ItemStack specialized for Equipment instances.


func _init(p_item: Equipment = null, p_id: String = "", p_is_new: bool = false) -> void:
	super(p_item, 1, p_id, p_is_new)
