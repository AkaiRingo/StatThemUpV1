class_name ScrapYieldEntry
extends Resource

## Resource entry defining a base material reward inside a ScrapProfile.

@export var item_definition: ItemDefinition = null
@export var rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export_range(1, 999, 1) var quantity: int = 1


func _init(
	p_item_definition: ItemDefinition = null,
	p_rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON,
	p_quantity: int = 1
) -> void:
	item_definition = p_item_definition
	rarity_type = p_rarity_type
	quantity = maxi(1, p_quantity)
