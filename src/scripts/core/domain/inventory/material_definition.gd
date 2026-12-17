class_name MaterialDefinition
extends ItemDefinition

## ItemDefinition specialization for crafting and loot materials.


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = GameConfig.ITEM_MAX_STACK_SIZE,
	p_sell_price_raw: int = 0,
	p_buy_price_raw: int = 0,
	p_thumbnail_path: Variant = null,
	p_rarity_profile: RarityProfile = null
) -> void:
	super(
		p_id,
		p_display_name,
		p_description,
		p_max_stack_size,
		ItemEnums.ItemCategory.MATERIAL,
		p_sell_price_raw,
		p_buy_price_raw,
		p_thumbnail_path,
		p_rarity_profile
	)
