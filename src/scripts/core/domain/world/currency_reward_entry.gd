class_name CurrencyRewardEntry
extends RefCounted

## Lightweight non-inventory reward entry representing guaranteed EXP or Aurum tiles in loot grids and stage previews.

enum Kind {
	EXP = 0,
	AURUM = 1,
	MASTERY_EXP = 2,
}

const EXP_ICON_PATH: String = "res://assets/icons/icon_reward_exp.png"
const AURUM_ICON_PATH: String = "res://assets/icons/icon_reward_aurum.png"
const MASTERY_EXP_ICON_PATH: String = "res://assets/icons/icon_skilltree_stat.png"
const EXP_BORDER_COLOR: Color = Color(0.32, 0.86, 0.56, 0.96)
const AURUM_BORDER_COLOR: Color = Color(0.95, 0.78, 0.30, 0.96)
const MASTERY_EXP_BORDER_COLOR: Color = Color(0.58, 0.46, 0.96, 0.96)
const EXP_BG_COLOR: Color = Color(0.09, 0.19, 0.15, 0.95)
const AURUM_BG_COLOR: Color = Color(0.20, 0.16, 0.09, 0.95)
const MASTERY_EXP_BG_COLOR: Color = Color(0.14, 0.11, 0.24, 0.95)

var kind: Kind = Kind.AURUM
var amount: int = 0
var icon: Texture2D = null
var border_color: Color = AURUM_BORDER_COLOR
var bg_color: Color = AURUM_BG_COLOR
var title_key: String = ""
var description_key: String = ""
var is_first_clear: bool = false


func _init(
	p_kind: Kind = Kind.AURUM,
	p_amount: int = 0,
	p_icon: Texture2D = null,
	p_border_color: Color = AURUM_BORDER_COLOR,
	p_bg_color: Color = AURUM_BG_COLOR,
	p_title_key: String = "",
	p_description_key: String = "",
	p_is_first_clear: bool = false
) -> void:
	kind = p_kind
	amount = maxi(0, p_amount)
	icon = p_icon
	border_color = p_border_color
	bg_color = p_bg_color
	title_key = p_title_key
	description_key = p_description_key
	is_first_clear = p_is_first_clear


static func create_exp(p_amount: int, p_is_first_clear: bool = false) -> CurrencyRewardEntry:
	return CurrencyRewardEntry.new(
		Kind.EXP,
		p_amount,
		_load_texture_safe(EXP_ICON_PATH),
		EXP_BORDER_COLOR,
		EXP_BG_COLOR,
		"REWARD_EXP_NAME",
		"REWARD_EXP_DESC",
		p_is_first_clear
	)


static func create_aurum(p_amount: int, p_is_first_clear: bool = false) -> CurrencyRewardEntry:
	return CurrencyRewardEntry.new(
		Kind.AURUM,
		p_amount,
		_load_texture_safe(AURUM_ICON_PATH),
		AURUM_BORDER_COLOR,
		AURUM_BG_COLOR,
		"REWARD_AURUM_NAME",
		"REWARD_AURUM_DESC",
		p_is_first_clear
	)


static func create_mastery_exp(p_amount: int, p_is_first_clear: bool = false) -> CurrencyRewardEntry:
	return CurrencyRewardEntry.new(
		Kind.MASTERY_EXP,
		p_amount,
		_load_texture_safe(MASTERY_EXP_ICON_PATH),
		MASTERY_EXP_BORDER_COLOR,
		MASTERY_EXP_BG_COLOR,
		"REWARD_MASTERY_EXP_NAME",
		"REWARD_MASTERY_EXP_DESC",
		p_is_first_clear
	)


func get_localized_title() -> String:
	return str(TranslationServer.translate(title_key)) if not title_key.is_empty() else ""


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func format_amount() -> String:
	return GameConfig.format_number(amount)


func to_drop_preview_dict() -> Dictionary:
	return {
		"is_currency_reward": true,
		"entry": self,
		"overall_chance_pct": 100.0,
	}


static func _load_texture_safe(path: String) -> Texture2D:
	if not path.is_empty() and ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null
