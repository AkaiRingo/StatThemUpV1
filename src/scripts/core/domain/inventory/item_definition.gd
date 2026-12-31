class_name ItemDefinition
extends Resource

## Resource definition describing an item's identity, category, stacking, prices, thumbnail, and rarity profile.

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export_range(1, 9999, 1) var max_stack_size: int = 1
@export var category: ItemEnums.ItemCategory = ItemEnums.ItemCategory.MISC
@export_range(0, 999999999, 1) var sell_price_raw: int = 0
@export_range(0, 999999999, 1) var buy_price_raw: int = 0
@export var thumbnail: Texture2D = null
@export var rarity_profile: RarityProfile = null

var thumbnail_path: String = ""


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = 1,
	p_category: ItemEnums.ItemCategory = ItemEnums.ItemCategory.MISC,
	p_sell_price_raw: int = 0,
	p_buy_price_raw: int = 0,
	p_thumbnail: Variant = null,
	p_rarity_profile: RarityProfile = null
) -> void:
	id = p_id
	display_name = p_display_name
	description = p_description
	max_stack_size = maxi(1, p_max_stack_size)
	category = p_category
	sell_price_raw = maxi(0, p_sell_price_raw)
	buy_price_raw = maxi(0, p_buy_price_raw)
	if p_thumbnail is Texture2D:
		thumbnail = p_thumbnail as Texture2D
	elif p_thumbnail is String:
		thumbnail_path = str(p_thumbnail)
	rarity_profile = p_rarity_profile


func is_stackable() -> bool:
	return max_stack_size > 1


func get_fixed_rarity_type() -> int:
	if rarity_profile != null and rarity_profile.rarities.size() == 1 and rarity_profile.rarities[0] != null:
		return int(rarity_profile.rarities[0].rarity_type)
	return -1


func get_localized_name() -> String:
	return str(TranslationServer.translate(display_name)) if not display_name.is_empty() else ""


func get_localized_description() -> String:
	return str(TranslationServer.translate(description)) if not description.is_empty() else ""


func get_thumbnail() -> Texture2D:
	if thumbnail != null:
		return thumbnail
	if not thumbnail_path.is_empty() and ResourceLoader.exists(thumbnail_path):
		return ResourceLoader.load(thumbnail_path) as Texture2D
	return null
