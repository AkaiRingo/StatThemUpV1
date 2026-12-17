class_name Rarity
extends Resource

## Rarity tier resource controlling drop weight, price multiplier, and stat scaling modifiers.

@export var rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export_range(0.0, 1000.0, 0.01) var drop_weight: float = 1.0
@export var rarity_stat_modifiers: Array[RarityStatModifier] = []
@export_range(0.01, 100.0, 0.05) var default_modifier_value: float = 1.0
@export_range(0.01, 100.0, 0.1) var price_modifier: float = 1.0


func _init(
	p_rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON,
	p_drop_weight: float = 1.0,
	p_rarity_stat_modifiers: Array[RarityStatModifier] = [],
	p_default_modifier_value: float = 1.0,
	p_price_modifier: float = 1.0
) -> void:
	rarity_type = p_rarity_type
	drop_weight = p_drop_weight
	rarity_stat_modifiers = p_rarity_stat_modifiers.duplicate()
	default_modifier_value = p_default_modifier_value
	price_modifier = p_price_modifier


func get_display_name() -> String:
	return ItemEnums.get_rarity_name(rarity_type)


func equals_rarity(other: Rarity) -> bool:
	return other != null and rarity_type == other.rarity_type
