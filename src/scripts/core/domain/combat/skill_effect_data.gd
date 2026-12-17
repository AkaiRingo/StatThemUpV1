class_name SkillEffectData
extends RefCounted

## Single effect payload executed by a SkillDefinition (damage, heal, status application, shield, or cleanse).

var kind: CombatEnums.SkillEffectKind = CombatEnums.SkillEffectKind.DAMAGE
var damage_type: CombatEnums.DamageType = CombatEnums.DamageType.PHYSICAL
var scaling_stat: StatEnums.Type = StatEnums.Type.P_DAMAGE
var multiplier: float = 1.0
var flat_value: int = 0
var target_max_hp_ratio: float = 0.0
var bonus_crit_chance: int = 0
var status_id: String = ""
var status_duration: int = 2
var status_chance: float = 1.0
var cleanse_count: int = 1


static func damage(
	p_damage_type: CombatEnums.DamageType,
	p_scaling_stat: StatEnums.Type,
	p_multiplier: float,
	p_flat_value: int = 0,
	p_bonus_crit_chance: int = 0
) -> SkillEffectData:
	var fx: SkillEffectData = SkillEffectData.new()
	fx.kind = CombatEnums.SkillEffectKind.DAMAGE
	fx.damage_type = p_damage_type
	fx.scaling_stat = p_scaling_stat
	fx.multiplier = p_multiplier
	fx.flat_value = p_flat_value
	fx.bonus_crit_chance = p_bonus_crit_chance
	return fx


static func heal(
	p_scaling_stat: StatEnums.Type,
	p_multiplier: float,
	p_target_max_hp_ratio: float = 0.0,
	p_flat_value: int = 0
) -> SkillEffectData:
	var fx: SkillEffectData = SkillEffectData.new()
	fx.kind = CombatEnums.SkillEffectKind.HEAL
	fx.scaling_stat = p_scaling_stat
	fx.multiplier = p_multiplier
	fx.target_max_hp_ratio = p_target_max_hp_ratio
	fx.flat_value = p_flat_value
	return fx


static func apply_status(
	p_status_id: String,
	p_duration: int = 2,
	p_chance: float = 1.0
) -> SkillEffectData:
	var fx: SkillEffectData = SkillEffectData.new()
	fx.kind = CombatEnums.SkillEffectKind.APPLY_STATUS
	fx.status_id = p_status_id
	fx.status_duration = maxi(1, p_duration)
	fx.status_chance = clampf(p_chance, 0.0, 1.0)
	return fx


static func shield(
	p_scaling_stat: StatEnums.Type,
	p_multiplier: float,
	p_duration: int = 2,
	p_flat_value: int = 0
) -> SkillEffectData:
	var fx: SkillEffectData = SkillEffectData.new()
	fx.kind = CombatEnums.SkillEffectKind.SHIELD
	fx.scaling_stat = p_scaling_stat
	fx.multiplier = p_multiplier
	fx.status_id = "shield"
	fx.status_duration = maxi(1, p_duration)
	fx.flat_value = p_flat_value
	return fx


static func cleanse(p_count: int = 1) -> SkillEffectData:
	var fx: SkillEffectData = SkillEffectData.new()
	fx.kind = CombatEnums.SkillEffectKind.CLEANSE
	fx.cleanse_count = maxi(1, p_count)
	return fx
