class_name ItemQuantityPair
extends RefCounted

## Value pair combining an Item instance with a requested or transferred quantity.

var item: Item = null
var quantity: int = 1


func _init(p_item: Item = null, p_quantity: int = 1) -> void:
	item = p_item
	quantity = p_quantity
