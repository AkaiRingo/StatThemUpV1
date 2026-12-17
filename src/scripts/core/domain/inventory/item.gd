class_name Item
extends RefCounted

## Base runtime item instance pairing an ItemDefinition with a concrete Rarity.

var id: String = ""
var definition: ItemDefinition = null
var rarity: Rarity = null


func _init(
	p_definition: ItemDefinition = null,
	p_rarity: Rarity = null,
	p_id: String = ""
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	definition = p_definition

	if definition != null and definition.rarity_profile != null:
		if p_rarity != null:
			if not definition.rarity_profile.contains_rarity(p_rarity):
				push_error(
					"Item: provided rarity '%s' is not valid for definition '%s'." % [
						p_rarity.get_display_name(),
						definition.display_name,
					]
				)
			rarity = p_rarity
		elif definition.rarity_profile.rarities.size() == 1:
			rarity = definition.rarity_profile.rarities[0]
		else:
			push_error("Item: rarity must be provided when multiple or zero rarities are available.")
			if not definition.rarity_profile.rarities.is_empty():
				rarity = definition.rarity_profile.rarities[0]
	else:
		rarity = p_rarity


func get_sell_price() -> int:
	if definition == null:
		return 0
	var modifier: float = rarity.price_modifier if rarity != null else 1.0
	return int(float(definition.sell_price_raw) * modifier)


func get_buy_price() -> int:
	if definition == null:
		return 0
	var modifier: float = rarity.price_modifier if rarity != null else 1.0
	return int(float(definition.buy_price_raw) * modifier)


func clone_item(p_id: String = "") -> Item:
	return Item.new(definition, rarity, p_id)
