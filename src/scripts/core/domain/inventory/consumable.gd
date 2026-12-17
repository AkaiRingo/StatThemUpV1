class_name Consumable
extends Item

## Runtime consumable item instance usable from inventory views.


func _init(
	p_definition: ConsumableDefinition = null,
	p_rarity: Rarity = null,
	p_id: String = ""
) -> void:
	super(p_definition, p_rarity, p_id)


func clone_item(p_id: String = "") -> Item:
	return Consumable.new(definition as ConsumableDefinition, rarity, p_id)
