class_name StatEnums
extends RefCounted

## Stat categories, modifier categories, stat types, and display metadata helpers.

enum Category {
	PRIMARY,
	VITALITY,
	OFFENSIVE,
	DEFENSIVE,
	ELEMENTAL,
	UTILITY,
}

enum ModifierCategory {
	BASE,
	JOB,
	EQUIPMENT,
	PASSIVE,
	BUFF,
	PRIMARY,
	STAT_SPENDING,
	GENERIC,
	RARITY,
	UPGRADE,
}

enum Type {
	MAX_HEALTH,
	MAX_MANA,
	HEALTH_REGENERATION,
	MANA_REGENERATION,
	P_DAMAGE,
	M_DAMAGE,
	CRIT_CHANCE,
	CRIT_DAMAGE,
	ATTACK_SPEED,
	AIM,
	P_DEFENSE,
	M_DEFENSE,
	CRIT_RESISTANCE,
	BLOCK_CHANCE,
	EVASION,
	INITIATIVE,
	STRENGTH,
	ENDURANCE,
	INTELLIGENCE,
	WISDOM,
	DEXTERITY,
	FIRE_DAMAGE,
	FIRE_RESISTANCE,
	POISON_DAMAGE,
	POISON_RESISTANCE,
}

const _STAT_METADATA: Dictionary = {
	Type.MAX_HEALTH: {"long_key": "STAT_MAX_HEALTH_LONG", "short_key": "STAT_MAX_HEALTH_SHORT", "desc_key": "STAT_MAX_HEALTH_DESC", "category": Category.VITALITY},
	Type.MAX_MANA: {"long_key": "STAT_MAX_MANA_LONG", "short_key": "STAT_MAX_MANA_SHORT", "desc_key": "STAT_MAX_MANA_DESC", "category": Category.VITALITY},
	Type.HEALTH_REGENERATION: {"long_key": "STAT_HEALTH_REGENERATION_LONG", "short_key": "STAT_HEALTH_REGENERATION_SHORT", "desc_key": "STAT_HEALTH_REGENERATION_DESC", "category": Category.VITALITY},
	Type.MANA_REGENERATION: {"long_key": "STAT_MANA_REGENERATION_LONG", "short_key": "STAT_MANA_REGENERATION_SHORT", "desc_key": "STAT_MANA_REGENERATION_DESC", "category": Category.VITALITY},
	Type.P_DAMAGE: {"long_key": "STAT_P_DAMAGE_LONG", "short_key": "STAT_P_DAMAGE_SHORT", "desc_key": "STAT_P_DAMAGE_DESC", "category": Category.OFFENSIVE},
	Type.M_DAMAGE: {"long_key": "STAT_M_DAMAGE_LONG", "short_key": "STAT_M_DAMAGE_SHORT", "desc_key": "STAT_M_DAMAGE_DESC", "category": Category.OFFENSIVE},
	Type.CRIT_CHANCE: {"long_key": "STAT_CRIT_CHANCE_LONG", "short_key": "STAT_CRIT_CHANCE_SHORT", "desc_key": "STAT_CRIT_CHANCE_DESC", "category": Category.OFFENSIVE},
	Type.CRIT_DAMAGE: {"long_key": "STAT_CRIT_DAMAGE_LONG", "short_key": "STAT_CRIT_DAMAGE_SHORT", "desc_key": "STAT_CRIT_DAMAGE_DESC", "category": Category.OFFENSIVE},
	Type.ATTACK_SPEED: {"long_key": "STAT_ATTACK_SPEED_LONG", "short_key": "STAT_ATTACK_SPEED_SHORT", "desc_key": "STAT_ATTACK_SPEED_DESC", "category": Category.OFFENSIVE},
	Type.AIM: {"long_key": "STAT_AIM_LONG", "short_key": "STAT_AIM_SHORT", "desc_key": "STAT_AIM_DESC", "category": Category.OFFENSIVE},
	Type.P_DEFENSE: {"long_key": "STAT_P_DEFENSE_LONG", "short_key": "STAT_P_DEFENSE_SHORT", "desc_key": "STAT_P_DEFENSE_DESC", "category": Category.DEFENSIVE},
	Type.M_DEFENSE: {"long_key": "STAT_M_DEFENSE_LONG", "short_key": "STAT_M_DEFENSE_SHORT", "desc_key": "STAT_M_DEFENSE_DESC", "category": Category.DEFENSIVE},
	Type.CRIT_RESISTANCE: {"long_key": "STAT_CRIT_RESISTANCE_LONG", "short_key": "STAT_CRIT_RESISTANCE_SHORT", "desc_key": "STAT_CRIT_RESISTANCE_DESC", "category": Category.DEFENSIVE},
	Type.BLOCK_CHANCE: {"long_key": "STAT_BLOCK_CHANCE_LONG", "short_key": "STAT_BLOCK_CHANCE_SHORT", "desc_key": "STAT_BLOCK_CHANCE_DESC", "category": Category.DEFENSIVE},
	Type.EVASION: {"long_key": "STAT_EVASION_LONG", "short_key": "STAT_EVASION_SHORT", "desc_key": "STAT_EVASION_DESC", "category": Category.DEFENSIVE},
	Type.INITIATIVE: {"long_key": "STAT_INITIATIVE_LONG", "short_key": "STAT_INITIATIVE_SHORT", "desc_key": "STAT_INITIATIVE_DESC", "category": Category.UTILITY},
	Type.STRENGTH: {"long_key": "STAT_STRENGTH_LONG", "short_key": "STAT_STRENGTH_SHORT", "desc_key": "STAT_STRENGTH_DESC", "category": Category.PRIMARY},
	Type.ENDURANCE: {"long_key": "STAT_ENDURANCE_LONG", "short_key": "STAT_ENDURANCE_SHORT", "desc_key": "STAT_ENDURANCE_DESC", "category": Category.PRIMARY},
	Type.INTELLIGENCE: {"long_key": "STAT_INTELLIGENCE_LONG", "short_key": "STAT_INTELLIGENCE_SHORT", "desc_key": "STAT_INTELLIGENCE_DESC", "category": Category.PRIMARY},
	Type.WISDOM: {"long_key": "STAT_WISDOM_LONG", "short_key": "STAT_WISDOM_SHORT", "desc_key": "STAT_WISDOM_DESC", "category": Category.PRIMARY},
	Type.DEXTERITY: {"long_key": "STAT_DEXTERITY_LONG", "short_key": "STAT_DEXTERITY_SHORT", "desc_key": "STAT_DEXTERITY_DESC", "category": Category.PRIMARY},
	Type.FIRE_DAMAGE: {"long_key": "STAT_FIRE_DAMAGE_LONG", "short_key": "STAT_FIRE_DAMAGE_SHORT", "desc_key": "STAT_FIRE_DAMAGE_DESC", "category": Category.ELEMENTAL},
	Type.FIRE_RESISTANCE: {"long_key": "STAT_FIRE_RESISTANCE_LONG", "short_key": "STAT_FIRE_RESISTANCE_SHORT", "desc_key": "STAT_FIRE_RESISTANCE_DESC", "category": Category.ELEMENTAL},
	Type.POISON_DAMAGE: {"long_key": "STAT_POISON_DAMAGE_LONG", "short_key": "STAT_POISON_DAMAGE_SHORT", "desc_key": "STAT_POISON_DAMAGE_DESC", "category": Category.ELEMENTAL},
	Type.POISON_RESISTANCE: {"long_key": "STAT_POISON_RESISTANCE_LONG", "short_key": "STAT_POISON_RESISTANCE_SHORT", "desc_key": "STAT_POISON_RESISTANCE_DESC", "category": Category.ELEMENTAL},
}

const _MODIFIER_KEYS: Dictionary = {
	ModifierCategory.BASE: "MOD_BASE",
	ModifierCategory.JOB: "MOD_JOB",
	ModifierCategory.EQUIPMENT: "MOD_EQUIPMENT",
	ModifierCategory.PASSIVE: "MOD_PASSIVE",
	ModifierCategory.BUFF: "MOD_BUFF",
	ModifierCategory.PRIMARY: "MOD_PRIMARY",
	ModifierCategory.STAT_SPENDING: "MOD_STAT_SPENDING",
	ModifierCategory.GENERIC: "MOD_GENERIC",
	ModifierCategory.RARITY: "MOD_RARITY",
	ModifierCategory.UPGRADE: "MOD_UPGRADE",
}


static func get_long_name_key(stat_type: Type) -> String:
	var meta: Dictionary = _STAT_METADATA.get(stat_type, {}) as Dictionary
	return str(meta.get("long_key", ""))


static func get_short_name_key(stat_type: Type) -> String:
	var meta: Dictionary = _STAT_METADATA.get(stat_type, {}) as Dictionary
	return str(meta.get("short_key", ""))


static func get_long_name(stat_type: Type) -> String:
	var key: String = get_long_name_key(stat_type)
	return str(TranslationServer.translate(key)) if not key.is_empty() else ""


static func get_short_name(stat_type: Type) -> String:
	var key: String = get_short_name_key(stat_type)
	return str(TranslationServer.translate(key)) if not key.is_empty() else ""


static func get_description_key(stat_type: Type) -> String:
	var meta: Dictionary = _STAT_METADATA.get(stat_type, {}) as Dictionary
	return str(meta.get("desc_key", ""))


static func get_description(stat_type: Type) -> String:
	var key: String = get_description_key(stat_type)
	return str(TranslationServer.translate(key)) if not key.is_empty() else ""


static func get_category(stat_type: Type) -> Category:
	var meta: Dictionary = _STAT_METADATA.get(stat_type, {}) as Dictionary
	return int(meta.get("category", Category.UTILITY)) as Category


static func get_modifier_name_key(mod_cat: ModifierCategory) -> String:
	return str(_MODIFIER_KEYS.get(mod_cat, ""))


static func get_modifier_name(mod_cat: ModifierCategory) -> String:
	var key: String = get_modifier_name_key(mod_cat)
	return str(TranslationServer.translate(key)) if not key.is_empty() else "Unknown"


static func all_types() -> Array[Type]:
	return [
		Type.MAX_HEALTH,
		Type.MAX_MANA,
		Type.HEALTH_REGENERATION,
		Type.MANA_REGENERATION,
		Type.P_DAMAGE,
		Type.M_DAMAGE,
		Type.CRIT_CHANCE,
		Type.CRIT_DAMAGE,
		Type.ATTACK_SPEED,
		Type.AIM,
		Type.P_DEFENSE,
		Type.M_DEFENSE,
		Type.CRIT_RESISTANCE,
		Type.BLOCK_CHANCE,
		Type.EVASION,
		Type.INITIATIVE,
		Type.STRENGTH,
		Type.ENDURANCE,
		Type.INTELLIGENCE,
		Type.WISDOM,
		Type.DEXTERITY,
		Type.FIRE_DAMAGE,
		Type.FIRE_RESISTANCE,
		Type.POISON_DAMAGE,
		Type.POISON_RESISTANCE,
	]
