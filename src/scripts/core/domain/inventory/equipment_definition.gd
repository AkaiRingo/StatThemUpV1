class_name EquipmentDefinition
extends ItemDefinition

## ItemDefinition specialization for equippable gear with Inspector-editable base stats, slot, and scrap profile.

@export var base_stats: Dictionary[StatEnums.Type, int] = {}
@export var slot: ItemEnums.EquipmentSlot = ItemEnums.EquipmentSlot.HEAD
@export_file("*.tscn") var model_path: String = ""
@export var scrap_profile: ScrapProfile = null
@export var visual: EquipmentVisual = null


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = 1,
	p_category: ItemEnums.ItemCategory = ItemEnums.ItemCategory.ARMOR,
	p_sell_price_raw: int = 0,
	p_buy_price_raw: int = 0,
	p_thumbnail: Variant = null,
	p_stats: Variant = null,
	p_slot: ItemEnums.EquipmentSlot = ItemEnums.EquipmentSlot.HEAD,
	p_model_path: String = "",
	p_rarity_profile: RarityProfile = null,
	p_scrap_profile: ScrapProfile = null,
	p_visual: EquipmentVisual = null
) -> void:
	super(
		p_id,
		p_display_name,
		p_description,
		p_max_stack_size,
		p_category,
		p_sell_price_raw,
		p_buy_price_raw,
		p_thumbnail,
		p_rarity_profile
	)
	if p_stats is StatGroup:
		for stat_obj: Stat in (p_stats as StatGroup).get_all_stats():
			if stat_obj != null and stat_obj.get_value() > 0:
				base_stats[stat_obj.type] = stat_obj.get_value()
	elif p_stats is Dictionary:
		var dict: Dictionary = p_stats as Dictionary
		for raw_key: Variant in dict.keys():
			var stat_type: StatEnums.Type = int(raw_key) as StatEnums.Type
			var raw_val: Variant = dict[raw_key]
			var val: int = (raw_val as Stat).get_value() if raw_val is Stat else int(raw_val)
			if val > 0:
				base_stats[stat_type] = val
	slot = p_slot
	model_path = p_model_path
	scrap_profile = p_scrap_profile
	visual = p_visual


func get_base_stat_group() -> StatGroup:
	return StatGroup.new(StatEnums.ModifierCategory.BASE, base_stats)


func get_visual() -> EquipmentVisual:
	return visual
