class_name RuneItem
extends Item

## Runtime stackable skill-modifier rune instance paired with a RuneDefinition and fixed Rarity.


func _init(
	p_definition: RuneDefinition = null,
	p_rarity: Rarity = null,
	p_id: String = ""
) -> void:
	super(p_definition, p_rarity, p_id)


func get_rune_definition() -> RuneDefinition:
	return definition as RuneDefinition


func get_rarity_type() -> ItemEnums.RarityType:
	return rarity.rarity_type if rarity != null else ItemEnums.RarityType.COMMON


func get_effect_value() -> float:
	var rune_def: RuneDefinition = get_rune_definition()
	return rune_def.get_value_for_rarity(get_rarity_type()) if rune_def != null else 0.0


func get_secondary_value() -> float:
	var rune_def: RuneDefinition = get_rune_definition()
	return rune_def.get_secondary_value_for_rarity(get_rarity_type()) if rune_def != null else 0.0


func get_localized_effect_summary() -> String:
	var rune_def: RuneDefinition = get_rune_definition()
	return rune_def.get_localized_effect_summary(get_rarity_type()) if rune_def != null else ""


func get_localized_short_badge() -> String:
	var rune_def: RuneDefinition = get_rune_definition()
	return rune_def.get_localized_short_badge(get_rarity_type()) if rune_def != null else ""


func clone_item(p_id: String = "") -> Item:
	return RuneItem.new(get_rune_definition(), rarity, p_id)
