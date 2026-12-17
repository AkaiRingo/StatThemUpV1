class_name ArmorDefinition
extends EquipmentDefinition

## EquipmentDefinition specialization fixed to ItemEnums.ItemCategory.ARMOR.


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = 1,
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
		ItemEnums.ItemCategory.ARMOR,
		p_sell_price_raw,
		p_buy_price_raw,
		p_thumbnail,
		p_stats,
		p_slot,
		p_model_path,
		p_rarity_profile,
		p_scrap_profile,
		p_visual
	)
