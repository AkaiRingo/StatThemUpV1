class_name ConsumableDefinition
extends ItemDefinition

## ItemDefinition specialization for usable consumable items (potions, food, scrolls, etc.).


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = GameConfig.ITEM_MAX_STACK_SIZE,
	p_sell_price_raw: int = 0,
	p_buy_price_raw: int = 0,
	p_thumbnail: Variant = null,
	p_rarity_profile: RarityProfile = null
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
