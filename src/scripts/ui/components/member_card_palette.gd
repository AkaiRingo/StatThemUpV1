class_name MemberCardPalette
extends RefCounted

## Visual color palette for MemberView cards across all rarity tiers and active/inactive states.

const INACTIVE_DIM_TARGET: Color = Color(0.14, 0.16, 0.22, 1.0)

var rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
var is_active: bool = true

var outline: Color = Color.BLACK
var frame_light: Color = Color.WHITE
var frame_mid: Color = Color.GRAY
var frame_dark: Color = Color.DARK_GRAY
var inner_trim: Color = Color.WHITE

var bg_edge: Color = Color.DARK_SLATE_GRAY
var bg_center: Color = Color.SLATE_GRAY
var sigil_color: Color = Color.LIGHT_BLUE
var sigil_core: Color = Color.WHITE
var glow_color: Color = Color.LIGHT_BLUE
var sigil_intensity: float = 1.0
var sigil_points: int = 0

var plaque_bg: Color = Color.LIGHT_GRAY
var plaque_highlight: Color = Color.WHITE
var plaque_shadow: Color = Color.GRAY
var plaque_border: Color = Color.DARK_GRAY
var plaque_text: Color = Color.BLACK
var plaque_text_shadow: Color = Color(1.0, 1.0, 1.0, 0.28)
var rarity_accent: Color = Color.WHITE


static func for_rarity(rarity: Rarity, active: bool = true) -> MemberCardPalette:
	var r_type: ItemEnums.RarityType = rarity.rarity_type if rarity != null else ItemEnums.RarityType.COMMON
	return for_rarity_type(r_type, active)


static func for_rarity_type(p_rarity_type: ItemEnums.RarityType, active: bool = true) -> MemberCardPalette:
	var palette: MemberCardPalette = MemberCardPalette.new()
	palette.rarity_type = p_rarity_type
	palette.is_active = active
	palette.rarity_accent = RarityColorMapper.map_type(p_rarity_type, 1.0)

	match p_rarity_type:
		ItemEnums.RarityType.UNCOMMON:
			palette.sigil_points = 2
			palette.outline = _hex("#0d2616")
			palette.frame_light = _hex("#96eb9e")
			palette.frame_mid = _hex("#449e56")
			palette.frame_dark = _hex("#216131")
			palette.inner_trim = _hex("#74d680")
			palette.bg_edge = _hex("#1c4c34")
			palette.bg_center = _hex("#2a7048")
			palette.sigil_color = _hex("#6ef58d")
			palette.sigil_core = _hex("#ccffd8")
			palette.glow_color = _hex("#4de678")
			palette.plaque_bg = _hex("#8cdf92")
			palette.plaque_highlight = _hex("#baf5bf")
			palette.plaque_shadow = _hex("#61b669")
			palette.plaque_border = _hex("#1a4a24")
			palette.plaque_text = _hex("#0e2114")
		ItemEnums.RarityType.RARE:
			palette.sigil_points = 3
			palette.outline = _hex("#0b1930")
			palette.frame_light = _hex("#8ecaff")
			palette.frame_mid = _hex("#357dd4")
			palette.frame_dark = _hex("#1a4585")
			palette.inner_trim = _hex("#6cb4f8")
			palette.bg_edge = _hex("#17345c")
			palette.bg_center = _hex("#24508a")
			palette.sigil_color = _hex("#6ec4ff")
			palette.sigil_core = _hex("#cfeeff")
			palette.glow_color = _hex("#4ca8ff")
			palette.plaque_bg = _hex("#9cd0fc")
			palette.plaque_highlight = _hex("#cce8ff")
			palette.plaque_shadow = _hex("#6ea8df")
			palette.plaque_border = _hex("#173a6b")
			palette.plaque_text = _hex("#0e1b2e")
		ItemEnums.RarityType.EPIC:
			palette.sigil_points = 4
			palette.outline = _hex("#1d0d2e")
			palette.frame_light = _hex("#d8a6ff")
			palette.frame_mid = _hex("#8c46cf")
			palette.frame_dark = _hex("#502080")
			palette.inner_trim = _hex("#ba7cf7")
			palette.bg_edge = _hex("#341852")
			palette.bg_center = _hex("#4f267a")
			palette.sigil_color = _hex("#cc88ff")
			palette.sigil_core = _hex("#f0d6ff")
			palette.glow_color = _hex("#b366ff")
			palette.plaque_bg = _hex("#cca3f7")
			palette.plaque_highlight = _hex("#e8cfff")
			palette.plaque_shadow = _hex("#a472da")
			palette.plaque_border = _hex("#421a69")
			palette.plaque_text = _hex("#1c0e2b")
		ItemEnums.RarityType.LEGENDARY:
			palette.sigil_points = 5
			palette.outline = _hex("#2e1708")
			palette.frame_light = _hex("#f9cf88")
			palette.frame_mid = _hex("#cf7e36")
			palette.frame_dark = _hex("#874817")
			palette.inner_trim = _hex("#edb264")
			palette.bg_edge = _hex("#5e3316")
			palette.bg_center = _hex("#8a5022")
			palette.sigil_color = _hex("#ffbc5e")
			palette.sigil_core = _hex("#ffe4a3")
			palette.glow_color = _hex("#ff9e3d")
			palette.plaque_bg = _hex("#f4be72")
			palette.plaque_highlight = _hex("#ffe1a3")
			palette.plaque_shadow = _hex("#d49644")
			palette.plaque_border = _hex("#61310c")
			palette.plaque_text = _hex("#261408")
		ItemEnums.RarityType.MYTHIC:
			palette.sigil_points = 8
			palette.outline = _hex("#2c0d10")
			palette.frame_light = _hex("#f49c8c")
			palette.frame_mid = _hex("#c44741")
			palette.frame_dark = _hex("#7a2323")
			palette.inner_trim = _hex("#e8766a")
			palette.bg_edge = _hex("#561b1e")
			palette.bg_center = _hex("#7e2b2d")
			palette.sigil_color = _hex("#ff7d6e")
			palette.sigil_core = _hex("#ffc2b8")
			palette.glow_color = _hex("#ff594d")
			palette.plaque_bg = _hex("#f2a899")
			palette.plaque_highlight = _hex("#ffd2c7")
			palette.plaque_shadow = _hex("#d47b70")
			palette.plaque_border = _hex("#5e1d1c")
			palette.plaque_text = _hex("#231012")
		_:
			palette.sigil_points = 0
			palette.outline = _hex("#1a212c")
			palette.frame_light = _hex("#e8f1fa")
			palette.frame_mid = _hex("#96a7bc")
			palette.frame_dark = _hex("#536173")
			palette.inner_trim = _hex("#c7d8ea")
			palette.bg_edge = _hex("#3d4b5e")
			palette.bg_center = _hex("#56687f")
			palette.sigil_color = _hex("#bce0ff")
			palette.sigil_core = _hex("#f0f8ff")
			palette.glow_color = _hex("#9ad0ff")
			palette.plaque_bg = _hex("#d3e0ec")
			palette.plaque_highlight = _hex("#eff6fd")
			palette.plaque_shadow = _hex("#abbdcf")
			palette.plaque_border = _hex("#3c4a5c")
			palette.plaque_text = _hex("#161c24")

	if active:
		palette.sigil_intensity = 1.0
		palette.plaque_text_shadow = Color(1.0, 1.0, 1.0, 0.28)
	else:
		palette.frame_light = palette.frame_light.lerp(INACTIVE_DIM_TARGET, 0.30)
		palette.frame_mid = palette.frame_mid.lerp(INACTIVE_DIM_TARGET, 0.32)
		palette.frame_dark = palette.frame_dark.lerp(INACTIVE_DIM_TARGET, 0.28)
		palette.inner_trim = palette.inner_trim.lerp(INACTIVE_DIM_TARGET, 0.35)
		palette.bg_edge = palette.bg_edge.lerp(INACTIVE_DIM_TARGET, 0.36)
		palette.bg_center = palette.bg_center.lerp(INACTIVE_DIM_TARGET, 0.36)
		palette.sigil_color = palette.sigil_color.lerp(INACTIVE_DIM_TARGET, 0.30)
		palette.sigil_core = palette.sigil_core.lerp(INACTIVE_DIM_TARGET, 0.30)
		palette.glow_color = palette.glow_color.lerp(INACTIVE_DIM_TARGET, 0.35)
		palette.plaque_bg = palette.plaque_bg.lerp(INACTIVE_DIM_TARGET, 0.20)
		palette.plaque_highlight = palette.plaque_highlight.lerp(INACTIVE_DIM_TARGET, 0.22)
		palette.plaque_shadow = palette.plaque_shadow.lerp(INACTIVE_DIM_TARGET, 0.22)
		palette.sigil_intensity = 0.0
		palette.plaque_text_shadow = Color(1.0, 1.0, 1.0, 0.16)

	return palette


static func _hex(code: String) -> Color:
	return Color.from_string(code, Color.WHITE)
