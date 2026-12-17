class_name StarterItemEntry
extends Resource

## Resource entry specifying an initial ItemDefinition, RarityType, and quantity for new players.

@export var definition: ItemDefinition = null
@export var rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export_range(1, 999, 1) var quantity: int = 1


func _init(
	p_definition: ItemDefinition = null,
	p_rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON,
	p_quantity: int = 1
) -> void:
	definition = p_definition
	rarity_type = p_rarity_type
	quantity = maxi(1, p_quantity)
