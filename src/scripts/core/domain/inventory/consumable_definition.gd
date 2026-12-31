class_name ConsumableDefinition
extends ItemDefinition

## ItemDefinition specialization for usable consumable items (potions, food, scrolls, etc.).

enum TargetScope {
	TEAM = 0,
	SINGLE_CHARACTER = 1,
}

@export var target_scope: TargetScope = TargetScope.TEAM
@export var stat_bonuses: Dictionary[StatEnums.Type, int] = {}
@export_range(0, 9999, 1) var duration_turns: int = 0
@export var unlock_map_id: String = ""


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = GameConfig.ITEM_MAX_STACK_SIZE,
	p_sell_price_raw: int = 0,
	p_buy_price_raw: int = 0,
	p_thumbnail: Variant = null,
	p_rarity_profile: RarityProfile = null,
	p_stat_bonuses: Dictionary = {},
	p_duration_turns: int = 0,
	p_target_scope: TargetScope = TargetScope.TEAM,
	p_unlock_map_id: String = ""
) -> void:
	super(
		p_id,
		p_display_name,
		p_description,
		p_max_stack_size,
		ItemEnums.ItemCategory.CONSUMABLE,
		p_sell_price_raw,
		p_buy_price_raw,
		p_thumbnail,
		p_rarity_profile
	)
	for raw_key: Variant in p_stat_bonuses.keys():
		var stat_type: StatEnums.Type = int(raw_key) as StatEnums.Type
		var raw_val: Variant = p_stat_bonuses[raw_key]
		var val: int = (raw_val as Stat).get_value() if raw_val is Stat else int(raw_val)
		if val > 0:
			stat_bonuses[stat_type] = val
	duration_turns = maxi(0, p_duration_turns)
	target_scope = p_target_scope
	unlock_map_id = p_unlock_map_id.strip_edges()


func is_map_unlock_key() -> bool:
	return not unlock_map_id.strip_edges().is_empty()


func has_effect() -> bool:
	return is_map_unlock_key() or (duration_turns > 0 and not stat_bonuses.is_empty())


func get_buff_stat_group() -> StatGroup:
	return StatGroup.new(StatEnums.ModifierCategory.BUFF, stat_bonuses)


func get_thumbnail_path() -> String:
	if thumbnail != null and not thumbnail.resource_path.is_empty():
		return thumbnail.resource_path
	return thumbnail_path
