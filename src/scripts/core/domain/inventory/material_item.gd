class_name MaterialItem
extends Item

## Runtime material item instance (named MaterialItem to avoid colliding with Godot's Material).


func _init(
	p_definition: MaterialDefinition = null,
	p_rarity: Rarity = null,
	p_id: String = ""
) -> void:
	super(p_definition, p_rarity, p_id)


func clone_item(p_id: String = "") -> Item:
	return MaterialItem.new(definition as MaterialDefinition, rarity, p_id)
