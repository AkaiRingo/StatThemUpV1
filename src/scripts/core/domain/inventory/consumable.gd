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


func get_consumable_definition() -> ConsumableDefinition:
	return definition as ConsumableDefinition


func has_effect() -> bool:
	var con_def: ConsumableDefinition = get_consumable_definition()
	return con_def != null and con_def.has_effect()


func get_buff_stat_group() -> StatGroup:
	var con_def: ConsumableDefinition = get_consumable_definition()
	if con_def == null:
		return StatGroup.new(StatEnums.ModifierCategory.BUFF)
	return con_def.get_buff_stat_group()
