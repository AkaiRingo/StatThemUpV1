class_name CombatEnums
extends RefCounted

## Shared combat enumerations for skill targeting, damage channels, status effects, and enemy AI preferences.

enum TargetType {
	SINGLE_ENEMY,
	ALL_ENEMIES,
	SELF,
	SINGLE_ALLY,
	LOWEST_HP_ALLY,
	ALL_ALLIES,
}

enum DamageType {
	PHYSICAL,
	MAGICAL,
	FIRE,
	ICE,
	LIGHTNING,
	POISON,
	TRUE,
}

enum SkillEffectKind {
	DAMAGE,
	HEAL,
	APPLY_STATUS,
	SHIELD,
	CLEANSE,
}

enum TargetPreference {
	FRONT_FIRST,
	BACKLINE_FIRST,
	LOWEST_HP,
	HIGHEST_DAMAGE,
	HIGHEST_INITIATIVE,
	RANDOM,
}

enum StatusKind {
	TAUNT,
	DEF_UP,
	ATK_UP,
	HASTE,
	REGEN,
	SHIELD,
	STUN,
	BURN,
	POISON,
	SLOW,
	DEF_DOWN,
	ATK_DOWN,
	STAGE_BUFF,
	SPORE_POISON,
}

enum StackBehavior {
	REFRESH_DURATION,
	STACK_INTENSITY,
	REPLACE_STRONGER,
}

const _TARGET_PREFERENCE_KEYS: Dictionary = {
	TargetPreference.FRONT_FIRST: "TARGET_PREF_FRONT_FIRST",
	TargetPreference.BACKLINE_FIRST: "TARGET_PREF_BACKLINE_FIRST",
	TargetPreference.LOWEST_HP: "TARGET_PREF_LOWEST_HP",
	TargetPreference.HIGHEST_DAMAGE: "TARGET_PREF_HIGHEST_DAMAGE",
	TargetPreference.HIGHEST_INITIATIVE: "TARGET_PREF_HIGHEST_INITIATIVE",
	TargetPreference.RANDOM: "TARGET_PREF_RANDOM",
}

const _TARGET_TYPE_KEYS: Dictionary = {
	TargetType.SINGLE_ENEMY: "TARGET_TYPE_SINGLE_ENEMY",
	TargetType.ALL_ENEMIES: "TARGET_TYPE_ALL_ENEMIES",
	TargetType.SELF: "TARGET_TYPE_SELF",
	TargetType.SINGLE_ALLY: "TARGET_TYPE_SINGLE_ALLY",
	TargetType.LOWEST_HP_ALLY: "TARGET_TYPE_LOWEST_HP_ALLY",
	TargetType.ALL_ALLIES: "TARGET_TYPE_ALL_ALLIES",
}

const _DAMAGE_TYPE_KEYS: Dictionary = {
	DamageType.PHYSICAL: "DAMAGE_TYPE_PHYSICAL",
	DamageType.MAGICAL: "DAMAGE_TYPE_MAGICAL",
	DamageType.FIRE: "DAMAGE_TYPE_FIRE",
	DamageType.ICE: "DAMAGE_TYPE_ICE",
	DamageType.LIGHTNING: "DAMAGE_TYPE_LIGHTNING",
	DamageType.POISON: "DAMAGE_TYPE_POISON",
	DamageType.TRUE: "DAMAGE_TYPE_TRUE",
}


static func get_target_preference_key(pref: TargetPreference) -> String:
	return str(_TARGET_PREFERENCE_KEYS.get(pref, "TARGET_PREF_FRONT_FIRST"))


static func get_target_preference_name(pref: TargetPreference) -> String:
	return str(TranslationServer.translate(get_target_preference_key(pref)))


static func get_target_type_key(target_type: TargetType) -> String:
	return str(_TARGET_TYPE_KEYS.get(target_type, "TARGET_TYPE_SINGLE_ENEMY"))


static func get_target_type_name(target_type: TargetType) -> String:
	return str(TranslationServer.translate(get_target_type_key(target_type)))


static func get_damage_type_key(damage_type: DamageType) -> String:
	return str(_DAMAGE_TYPE_KEYS.get(damage_type, "DAMAGE_TYPE_PHYSICAL"))


static func get_damage_type_name(damage_type: DamageType) -> String:
	return str(TranslationServer.translate(get_damage_type_key(damage_type)))
