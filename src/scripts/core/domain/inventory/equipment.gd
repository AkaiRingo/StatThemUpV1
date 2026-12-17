class_name Equipment
extends Item

## Base runtime equipment item computing total stats from definition, upgrades, and rarity.

var stats: StatGroup = null
var _tmp_stats: StatGroup = null
var _total_stats_calculated: bool = false


func _init(
	p_definition: EquipmentDefinition = null,
	p_rarity: Rarity = null,
	p_stats: StatGroup = null,
	p_id: String = ""
) -> void:
	super(p_definition, p_rarity, p_id)
	stats = p_stats if p_stats != null else StatGroup.new(StatEnums.ModifierCategory.EQUIPMENT)
	_tmp_stats = StatGroup.new(StatEnums.ModifierCategory.EQUIPMENT)


func get_total_stats() -> StatGroup:
	if _total_stats_calculated:
		return _tmp_stats

	_tmp_stats.reset()
	var eq_def: EquipmentDefinition = definition as EquipmentDefinition
	if eq_def != null:
		_tmp_stats.add_stat_group(eq_def.get_base_stat_group(), StatEnums.ModifierCategory.BASE)
	_tmp_stats.add_stat_group(stats, StatEnums.ModifierCategory.BASE)
	_apply_rarity_modifiers(_tmp_stats)
	_total_stats_calculated = true
	return _tmp_stats


func upgrade(additional_stats: StatGroup) -> void:
	if additional_stats == null:
		return
	stats.add_stat_group(additional_stats, StatEnums.ModifierCategory.UPGRADE)
	_total_stats_calculated = false


func clone_item(p_id: String = "") -> Item:
	return Equipment.new(definition as EquipmentDefinition, rarity, stats.clone_group(), p_id)


func _apply_rarity_modifiers(stat_group: StatGroup) -> void:
	if rarity == null:
		return
	for stat_obj: Stat in stat_group.values.values():
		stat_obj.multiply(rarity.default_modifier_value, StatEnums.ModifierCategory.RARITY)
	for mod: RarityStatModifier in rarity.rarity_stat_modifiers:
		if mod == null:
			continue
		var target_stat: Stat = stat_group.get_by_type(mod.stat_type)
		if target_stat != null:
			target_stat.multiply(mod.value, StatEnums.ModifierCategory.RARITY)
