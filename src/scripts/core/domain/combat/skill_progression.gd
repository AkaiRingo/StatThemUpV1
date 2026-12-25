class_name SkillProgression
extends RefCounted

## Static curve, rune-slot unlocks, scaling bonuses, and EXP calculations for active hero skills (Lv. 1-10).

const MAX_LEVEL: int = 10
const MAX_RUNE_SLOTS: int = 3
const LEVEL_XP_THRESHOLDS: Array[int] = [0, 500, 1000, 1800, 3000, 4500, 6500, 9000, 12500, 17000]
const RUNE_SLOT_UNLOCK_LEVELS: Array[int] = [2, 5, 8]


static func get_max_experience() -> int:
	return LEVEL_XP_THRESHOLDS[MAX_LEVEL - 1]


static func clamp_experience(exp: int) -> int:
	return clampi(exp, 0, get_max_experience())


static func get_xp_for_level(level: int) -> int:
	var clamped_level: int = clampi(level, 1, MAX_LEVEL)
	return LEVEL_XP_THRESHOLDS[clamped_level - 1]


static func get_level_for_xp(exp: int) -> int:
	var safe_exp: int = clamp_experience(exp)
	for lvl: int in range(MAX_LEVEL, 0, -1):
		if safe_exp >= LEVEL_XP_THRESHOLDS[lvl - 1]:
			return lvl
	return 1


static func get_unlocked_rune_slot_count(level: int) -> int:
	var clamped_level: int = clampi(level, 1, MAX_LEVEL)
	var count: int = 0
	for unlock_lvl: int in RUNE_SLOT_UNLOCK_LEVELS:
		if clamped_level >= unlock_lvl:
			count += 1
	return count


static func is_rune_slot_unlocked(level: int, slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= RUNE_SLOT_UNLOCK_LEVELS.size():
		return false
	return clampi(level, 1, MAX_LEVEL) >= RUNE_SLOT_UNLOCK_LEVELS[slot_index]


static func get_rune_slot_unlock_level(slot_index: int) -> int:
	if slot_index < 0 or slot_index >= RUNE_SLOT_UNLOCK_LEVELS.size():
		return MAX_LEVEL
	return RUNE_SLOT_UNLOCK_LEVELS[slot_index]


static func get_scaling_multiplier_for_level(level: int, bonus_per_level_override: float = -1.0) -> float:
	var clamped_level: int = clampi(level, 1, MAX_LEVEL)
	var bonus: float = (
		maxf(0.0, bonus_per_level_override)
		if bonus_per_level_override >= 0.0
		else GameConfiguration.get_skill_scaling_bonus_per_level()
	)
	return 1.0 + float(clamped_level - 1) * bonus


static func get_scaling_bonus_percent(level: int, bonus_per_level_override: float = -1.0) -> int:
	return roundi((get_scaling_multiplier_for_level(level, bonus_per_level_override) - 1.0) * 100.0)


static func format_scaling_bonus_label(skill: SkillDefinition, bonus_pct: int) -> String:
	if skill == null or bonus_pct <= 0:
		return ""
	var has_damage: bool = false
	var has_heal: bool = false
	var has_shield: bool = false
	for fx: SkillEffectData in skill.effects:
		if fx == null or (fx.multiplier <= 0.0 and fx.flat_value <= 0):
			continue
		match fx.kind:
			CombatEnums.SkillEffectKind.DAMAGE:
				has_damage = true
			CombatEnums.SkillEffectKind.HEAL:
				has_heal = true
			CombatEnums.SkillEffectKind.SHIELD:
				has_shield = true
	var labels: Array[String] = []
	if has_damage:
		labels.append(str(TranslationServer.translate("SKILL_SCALING_EFFECT_DAMAGE")))
	if has_heal:
		labels.append(str(TranslationServer.translate("SKILL_SCALING_EFFECT_HEAL")))
	if has_shield:
		labels.append(str(TranslationServer.translate("SKILL_SCALING_EFFECT_SHIELD")))
	if labels.is_empty():
		return ""
	var target_text: String = ""
	if labels.size() == 1:
		target_text = labels[0]
	elif labels.size() == 2:
		target_text = "%s & %s" % [labels[0], labels[1]]
	else:
		target_text = "%s, %s & %s" % [labels[0], labels[1], labels[2]]
	return str(TranslationServer.translate("SKILL_SCALING_BONUS_FMT")) % [bonus_pct, target_text]


static func compute_effective_effect_multiplier(base_multiplier: float, skill_level: int) -> float:
	if base_multiplier <= 0.0:
		return 0.0
	return base_multiplier * get_scaling_multiplier_for_level(skill_level)


static func compute_effective_flat_value(base_flat: int, skill_level: int) -> int:
	if base_flat <= 0:
		return 0
	return maxi(1, roundi(float(base_flat) * get_scaling_multiplier_for_level(skill_level)))


static func compute_victory_skill_exp(character_level: int, stage_recommended_level: int) -> int:
	var base_exp: int = GameConfiguration.get_skill_base_exp_per_victory()
	var grace: int = GameConfiguration.get_skill_exp_grace_levels()
	var decay: float = GameConfiguration.get_skill_exp_decay_factor()
	var min_exp: int = mini(base_exp, GameConfiguration.get_skill_min_exp_per_victory())
	var diff: int = maxi(1, character_level) - maxi(1, stage_recommended_level)
	if diff <= grace:
		return base_exp
	return maxi(min_exp, int(floor(float(base_exp) * pow(decay, float(diff - grace)))))


static func compute_offline_skill_exp_per_victory(
	character_level: int,
	stage_recommended_level: int,
	exp_multiplier_override: float = -1.0,
	extra_buff_bonus: float = 0.0
) -> int:
	var stage_exp: int = compute_victory_skill_exp(character_level, stage_recommended_level)
	var mult: float = AfkService.get_effective_offline_exp_multiplier(exp_multiplier_override, extra_buff_bonus)
	if mult <= 0.0:
		return 0
	return maxi(GameConfiguration.get_skill_min_exp_per_victory(), int(round(float(stage_exp) * mult)))


static func get_progress_info(exp: int) -> Dictionary:
	var safe_exp: int = clamp_experience(exp)
	var lvl: int = get_level_for_xp(safe_exp)
	var is_max: bool = (lvl >= MAX_LEVEL)
	var min_xp: int = get_xp_for_level(lvl)
	var next_xp: int = get_xp_for_level(MAX_LEVEL if is_max else lvl + 1)
	var current_in_lvl: int = 0 if is_max else maxi(0, safe_exp - min_xp)
	var required_for_lvl: int = 1 if is_max else maxi(1, next_xp - min_xp)
	var ratio: float = 1.0 if is_max else clampf(float(current_in_lvl) / float(required_for_lvl), 0.0, 1.0)
	return {
		"experience": safe_exp,
		"level": lvl,
		"max_level": MAX_LEVEL,
		"is_max_level": is_max,
		"current_level_min_xp": min_xp,
		"next_level_max_xp": next_xp,
		"current_in_level": current_in_lvl,
		"required_for_level": required_for_lvl,
		"progress_ratio": ratio,
		"unlocked_rune_slots": get_unlocked_rune_slot_count(lvl),
		"scaling_bonus_percent": get_scaling_bonus_percent(lvl),
	}
