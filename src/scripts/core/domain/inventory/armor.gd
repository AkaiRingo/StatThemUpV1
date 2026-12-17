class_name Armor
extends Equipment

## Runtime armor equipment instance.


func _init(
	p_definition: ArmorDefinition = null,
	p_rarity: Rarity = null,
	p_stats: StatGroup = null,
	p_id: String = ""
) -> void:
	super(p_definition, p_rarity, p_stats, p_id)


func clone_item(p_id: String = "") -> Item:
	return Armor.new(definition as ArmorDefinition, rarity, stats.clone_group(), p_id)
