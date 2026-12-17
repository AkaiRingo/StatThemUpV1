class_name RarityColorMapper
extends RefCounted

## Maps item Rarity tiers to colors and StyleBoxFlat rarity border panels.

const _HEX_BY_RARITY: Dictionary = {
	ItemEnums.RarityType.COMMON: "#FFFFFF",
	ItemEnums.RarityType.UNCOMMON: "#1EFF00",
	ItemEnums.RarityType.RARE: "#0070DD",
	ItemEnums.RarityType.EPIC: "#A335EE",
	ItemEnums.RarityType.LEGENDARY: "#FF8000",
	ItemEnums.RarityType.MYTHIC: "#E74C3C",
}


static func map(rarity: Rarity, alpha: float = 1.0) -> Color:
	var rarity_type: ItemEnums.RarityType = rarity.rarity_type if rarity != null else ItemEnums.RarityType.COMMON
	return map_type(rarity_type, alpha)


static func map_type(rarity_type: ItemEnums.RarityType, alpha: float = 1.0) -> Color:
	var hex: String = str(_HEX_BY_RARITY.get(rarity_type, "#FFFFFF"))
	var color: Color = Color.from_string(hex, Color.WHITE)
	color.a = clampf(alpha, 0.0, 1.0)
	return color


static func create_panel_style(
	rarity: Rarity,
	border_width: int = 4,
	corner_radius: int = 8,
	bg_alpha: float = 0.12
) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = map(rarity, bg_alpha)
	style.border_color = map(rarity, 1.0)
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = corner_radius
	style.corner_radius_top_right = corner_radius
	style.corner_radius_bottom_left = corner_radius
	style.corner_radius_bottom_right = corner_radius
	return style
