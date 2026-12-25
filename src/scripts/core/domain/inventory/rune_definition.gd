class_name RuneDefinition
extends ItemDefinition

## Resource definition describing a stackable skill-modifier rune with fixed rarity-scaled values and skill tags.

enum EffectKind {
	DAMAGE_PERCENT = 0,
	HEAL_PERCENT = 1,
	SHIELD_PERCENT = 2,
	BONUS_CRIT_CHANCE = 3,
	MANA_COST_REDUCTION_PERCENT = 4,
	COOLDOWN_REDUCTION = 5,
	APPLY_STATUS_CHANCE = 6,
	STATUS_DURATION_BONUS = 7,
	CLEANSE_BONUS = 8,
	LIFESTEAL_PERCENT = 9,
	SPLASH_EXTRA_TARGET_PERCENT = 10,
}

@export var effect_kind: EffectKind = EffectKind.DAMAGE_PERCENT
@export var required_tags: Array[String] = []
@export var match_any_tag: bool = false
@export var values_by_rarity: Dictionary = {}
@export var secondary_values_by_rarity: Dictionary = {}
@export var status_id: String = ""
@export_range(1, 10, 1) var status_duration: int = 2
@export var scrap_profile: ScrapProfile = null


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_description: String = "",
	p_max_stack_size: int = 999,
	p_sell_price_raw: int = 30,
	p_buy_price_raw: int = 80,
	p_thumbnail: Variant = null,
	p_rarity_profile: RarityProfile = null,
	p_effect_kind: EffectKind = EffectKind.DAMAGE_PERCENT,
	p_required_tags: Array[String] = [],
	p_match_any_tag: bool = false,
	p_values_by_rarity: Dictionary = {},
	p_secondary_values_by_rarity: Dictionary = {},
	p_status_id: String = "",
	p_status_duration: int = 2,
	p_scrap_profile: ScrapProfile = null
) -> void:
	super(
		p_id,
		p_display_name,
		p_description,
		p_max_stack_size,
		ItemEnums.ItemCategory.RUNE,
		p_sell_price_raw,
		p_buy_price_raw,
		p_thumbnail,
		p_rarity_profile
	)
	effect_kind = p_effect_kind
	required_tags = p_required_tags.duplicate()
	match_any_tag = p_match_any_tag
	values_by_rarity = p_values_by_rarity.duplicate()
	secondary_values_by_rarity = p_secondary_values_by_rarity.duplicate()
	status_id = p_status_id
	status_duration = maxi(1, p_status_duration)
	scrap_profile = p_scrap_profile


func get_value_for_rarity(rarity_type: ItemEnums.RarityType) -> float:
	return _lookup_rarity_float(values_by_rarity, rarity_type, 0.0)


func get_secondary_value_for_rarity(rarity_type: ItemEnums.RarityType) -> float:
	return _lookup_rarity_float(secondary_values_by_rarity, rarity_type, 0.0)


func is_compatible_with_tags(skill_tags: Array[String]) -> bool:
	if required_tags.is_empty():
		return true
	if match_any_tag:
		for req_tag: String in required_tags:
			if skill_tags.has(req_tag):
				return true
		return false
	for req_tag: String in required_tags:
		if not skill_tags.has(req_tag):
			return false
	return true


func get_localized_effect_summary(rarity_type: ItemEnums.RarityType) -> String:
	var val: float = get_value_for_rarity(rarity_type)
	var sec: float = get_secondary_value_for_rarity(rarity_type)
	match effect_kind:
		EffectKind.DAMAGE_PERCENT:
			return str(TranslationServer.translate("RUNE_FX_DAMAGE_PCT_FMT")) % roundi(val * 100.0)
		EffectKind.HEAL_PERCENT:
			return str(TranslationServer.translate("RUNE_FX_HEAL_PCT_FMT")) % roundi(val * 100.0)
		EffectKind.SHIELD_PERCENT:
			return str(TranslationServer.translate("RUNE_FX_SHIELD_PCT_FMT")) % roundi(val * 100.0)
		EffectKind.BONUS_CRIT_CHANCE:
			return str(TranslationServer.translate("RUNE_FX_CRIT_FMT")) % roundi(val)
		EffectKind.MANA_COST_REDUCTION_PERCENT:
			return str(TranslationServer.translate("RUNE_FX_MANA_REDUCE_FMT")) % roundi(val * 100.0)
		EffectKind.COOLDOWN_REDUCTION:
			var cd_amt: int = maxi(1, roundi(val))
			if sec > 0.001:
				return str(TranslationServer.translate("RUNE_FX_CD_REDUCE_MANA_FMT")) % [cd_amt, roundi(sec * 100.0)]
			return str(TranslationServer.translate("RUNE_FX_CD_REDUCE_FMT")) % cd_amt
		EffectKind.APPLY_STATUS_CHANCE:
			var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(status_id)
			var st_name: String = st_def.get_localized_name() if st_def != null else status_id.capitalize()
			return str(TranslationServer.translate("RUNE_FX_STATUS_CHANCE_FMT")) % [
				roundi(val * 100.0),
				st_name,
				SkillDescriptionFormatter.format_turns(status_duration),
			]
		EffectKind.STATUS_DURATION_BONUS:
			var dur_amt: int = maxi(1, roundi(val))
			return str(TranslationServer.translate("RUNE_FX_DURATION_FMT")) % dur_amt
		EffectKind.CLEANSE_BONUS:
			var cl_amt: int = maxi(1, roundi(val))
			return str(TranslationServer.translate("RUNE_FX_CLEANSE_FMT")) % cl_amt
		EffectKind.LIFESTEAL_PERCENT:
			return str(TranslationServer.translate("RUNE_FX_LIFESTEAL_FMT")) % roundi(val * 100.0)
		EffectKind.SPLASH_EXTRA_TARGET_PERCENT:
			return str(TranslationServer.translate("RUNE_FX_SPLASH_FMT")) % roundi(val * 100.0)
	return ""


func get_localized_short_badge(rarity_type: ItemEnums.RarityType) -> String:
	var val: float = get_value_for_rarity(rarity_type)
	match effect_kind:
		EffectKind.DAMAGE_PERCENT:
			return str(TranslationServer.translate("RUNE_BADGE_DAMAGE_PCT_FMT")) % roundi(val * 100.0)
		EffectKind.HEAL_PERCENT:
			return str(TranslationServer.translate("RUNE_BADGE_HEAL_PCT_FMT")) % roundi(val * 100.0)
		EffectKind.SHIELD_PERCENT:
			return str(TranslationServer.translate("RUNE_BADGE_SHIELD_PCT_FMT")) % roundi(val * 100.0)
		EffectKind.BONUS_CRIT_CHANCE:
			return str(TranslationServer.translate("RUNE_BADGE_CRIT_FMT")) % roundi(val)
		EffectKind.MANA_COST_REDUCTION_PERCENT:
			return str(TranslationServer.translate("RUNE_BADGE_MANA_FMT")) % roundi(val * 100.0)
		EffectKind.COOLDOWN_REDUCTION:
			return str(TranslationServer.translate("RUNE_BADGE_CD_FMT")) % maxi(1, roundi(val))
		EffectKind.APPLY_STATUS_CHANCE:
			var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(status_id)
			var st_name: String = st_def.get_localized_name() if st_def != null else status_id.capitalize()
			return str(TranslationServer.translate("RUNE_BADGE_STATUS_FMT")) % [roundi(val * 100.0), st_name]
		EffectKind.STATUS_DURATION_BONUS:
			return str(TranslationServer.translate("RUNE_BADGE_DURATION_FMT")) % maxi(1, roundi(val))
		EffectKind.CLEANSE_BONUS:
			return str(TranslationServer.translate("RUNE_BADGE_CLEANSE_FMT")) % maxi(1, roundi(val))
		EffectKind.LIFESTEAL_PERCENT:
			return str(TranslationServer.translate("RUNE_BADGE_LIFESTEAL_FMT")) % roundi(val * 100.0)
		EffectKind.SPLASH_EXTRA_TARGET_PERCENT:
			return str(TranslationServer.translate("RUNE_BADGE_SPLASH_FMT")) % roundi(val * 100.0)
	return get_localized_name()


func get_localized_required_tags_text() -> String:
	if required_tags.is_empty():
		return str(TranslationServer.translate("RUNE_TAG_ALL"))
	var parts: Array[String] = []
	for tag: String in required_tags:
		parts.append(SkillModifierResolver.get_tag_display_name(tag))
	var sep: String = " / " if match_any_tag else " + "
	return sep.join(parts)


static func _lookup_rarity_float(map: Dictionary, rarity_type: ItemEnums.RarityType, fallback: float) -> float:
	if map.is_empty():
		return fallback
	var target_key: int = int(rarity_type)
	if map.has(target_key):
		return float(map[target_key])
	var target_str: String = str(target_key)
	if map.has(target_str):
		return float(map[target_str])
	var best_key: int = -1
	var best_val: float = fallback
	for raw_k: Variant in map.keys():
		var k_int: int = -1
		if raw_k is int:
			k_int = int(raw_k)
		elif str(raw_k).is_valid_int():
			k_int = str(raw_k).to_int()
		if k_int > 0 and k_int <= target_key and k_int > best_key:
			best_key = k_int
			best_val = float(map[raw_k])
	return best_val
