class_name RarityProfile
extends Resource

## Reusable set of allowed Rarity tiers for an ItemDefinition.

@export var rarities: Array[Rarity] = []


func _init(p_rarities: Array[Rarity] = []) -> void:
	rarities = p_rarities.duplicate()


func is_valid() -> bool:
	return not rarities.is_empty()


func get_rarity_by_type(rarity_type: ItemEnums.RarityType) -> Rarity:
	for r: Rarity in rarities:
		if r != null and r.rarity_type == rarity_type:
			return r
	return null


func get_total_drop_weight() -> float:
	var total: float = 0.0
	for r: Rarity in rarities:
		if r != null:
			total += r.drop_weight
	return total


func contains_rarity(rarity: Rarity) -> bool:
	if rarity == null:
		return false
	for r: Rarity in rarities:
		if r != null and r.equals_rarity(rarity):
			return true
	return false
