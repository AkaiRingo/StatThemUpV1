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


static func get_next_level_value_previews(
	skill: SkillDefinition,
	owner: Character,
	registry: ItemRegistry = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if skill == null or owner == null:
		return out
	var cur_lvl: int = owner.get_skill_level(skill.id)
	if cur_lvl >= MAX_LEVEL:
		return out
	var next_lvl: int = cur_lvl + 1
	var step_bonus_pct: int = get_scaling_bonus_percent(next_lvl) - get_scaling_bonus_percent(cur_lvl)
	if step_bonus_pct <= 0:
		return out

	var cur_resolved: Dictionary = SkillModifierResolver.resolve_skill(skill, owner, registry, cur_lvl)
	var next_resolved: Dictionary = SkillModifierResolver.resolve_skill(skill, owner, registry, next_lvl)
	var cur_raw: Variant = cur_resolved.get("effects", [])
	var next_raw: Variant = next_resolved.get("effects", [])
	if not (cur_raw is Array) or not (next_raw is Array):
		return out
	var cur_effects: Array = cur_raw as Array
	var next_effects: Array = next_raw as Array
	var count: int = mini(cur_effects.size(), next_effects.size())
	for i: int in range(count):
		var cur_fx: SkillEffectData = cur_effects[i] as SkillEffectData
		var next_fx: SkillEffectData = next_effects[i] as SkillEffectData
		if cur_fx == null or next_fx == null:
			continue
		if cur_fx.multiplier <= 0.0 and cur_fx.flat_value <= 0:
			continue
		var label_key: String = ""
		match cur_fx.kind:
			CombatEnums.SkillEffectKind.DAMAGE:
				label_key = "SKILL_SCALING_EFFECT_DAMAGE"
			CombatEnums.SkillEffectKind.HEAL:
				label_key = "SKILL_SCALING_EFFECT_HEAL"
			CombatEnums.SkillEffectKind.SHIELD:
				label_key = "SKILL_SCALING_EFFECT_SHIELD"
			_:
				continue
		var cur_val: int = SkillDescriptionFormatter.compute_owner_effect_value(cur_fx, owner, null, 1)
		var next_val: int = SkillDescriptionFormatter.compute_owner_effect_value(next_fx, owner, null, 1)
		if cur_val <= 0 or next_val <= 0:
			continue
		out.append({
			"kind": cur_fx.kind,
			"label_key": label_key,
			"label": str(TranslationServer.translate(label_key)),
			"current_level": cur_lvl,
			"next_level": next_lvl,
			"current_value": cur_val,
			"next_value": next_val,
			"bonus_percent": step_bonus_pct,
		})
	return out


static func format_next_level_preview_label(
	skill: SkillDefinition,
	owner: Character,
	registry: ItemRegistry = null
) -> String:
	var previews: Array[Dictionary] = get_next_level_value_previews(skill, owner, registry)
	if previews.is_empty():
		return ""
	var lines: Array[String] = []
	var fmt: String = str(TranslationServer.translate("SKILL_NEXT_LEVEL_PREVIEW_FMT"))
	for entry: Dictionary in previews:
		lines.append(fmt % [
			str(entry["label"]),
			GameConfig.format_number(int(entry["current_value"])),
			GameConfig.format_number(int(entry["next_value"])),
			int(entry["bonus_percent"]),
		])
	return "\n".join(lines)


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
