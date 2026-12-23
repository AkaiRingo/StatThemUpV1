class_name Armor
extends Equipment

## Runtime armor equipment instance.


func _init(
	p_definition: ArmorDefinition = null,
	p_rarity: Rarity = null,
	p_stats: StatGroup = null,
	p_id: String = "",
	p_stat_roll_offsets: Dictionary = {}
) -> void:
	super(p_definition, p_rarity, p_stats, p_id, p_stat_roll_offsets)


func clone_item(p_id: String = "") -> Item:
	return Armor.new(definition as ArmorDefinition, rarity, stats.clone_group(), p_id, stat_roll_offsets)
