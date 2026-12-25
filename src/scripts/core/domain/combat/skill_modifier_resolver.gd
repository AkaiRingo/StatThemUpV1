class_name SkillModifierResolver
extends RefCounted

## Derives skill compatibility tags and resolves effective runtime skills with level scaling and socketed runes.

const TAG_DAMAGE: String = "DAMAGE"
const TAG_HEAL: String = "HEAL"
const TAG_SHIELD: String = "SHIELD"
const TAG_BUFF: String = "BUFF"
const TAG_DEBUFF: String = "DEBUFF"
const TAG_SINGLE_TARGET: String = "SINGLE_TARGET"
const TAG_AOE: String = "AOE"
const TAG_COOLDOWN_2_PLUS: String = "COOLDOWN_2_PLUS"
const TAG_ALLY: String = "ALLY"

const ERROR_INVALID_INPUT: String = "SkillRune.InvalidInput"
const ERROR_SLOT_LOCKED: String = "SkillRune.SlotLocked"
const ERROR_INCOMPATIBLE_SKILL: String = "SkillRune.IncompatibleSkill"
const ERROR_DUPLICATE_RUNE: String = "SkillRune.DuplicateRune"

static var _cached_catalog_registry: ItemRegistry = null

const _TAG_KEYS: Dictionary = {
	TAG_DAMAGE: "RUNE_TAG_DAMAGE",
	TAG_HEAL: "RUNE_TAG_HEAL",
	TAG_SHIELD: "RUNE_TAG_SHIELD",
	TAG_BUFF: "RUNE_TAG_BUFF",
	TAG_DEBUFF: "RUNE_TAG_DEBUFF",
	TAG_SINGLE_TARGET: "RUNE_TAG_SINGLE_TARGET",
	TAG_AOE: "RUNE_TAG_AOE",
	TAG_COOLDOWN_2_PLUS: "RUNE_TAG_COOLDOWN_2_PLUS",
	TAG_ALLY: "RUNE_TAG_ALLY",
}


static func get_tag_display_name(tag: String) -> String:
	var key: String = str(_TAG_KEYS.get(tag, ""))
	if not key.is_empty():
		return str(TranslationServer.translate(key))
	return tag.capitalize()


static func get_skill_tags(skill: SkillDefinition) -> Array[String]:
	var tags: Array[String] = []
	if skill == null:
		return tags

	for fx: SkillEffectData in skill.effects:
		if fx == null:
			continue
		match fx.kind:
			CombatEnums.SkillEffectKind.DAMAGE:
				_add_unique_tag(tags, TAG_DAMAGE)
			CombatEnums.SkillEffectKind.HEAL:
				_add_unique_tag(tags, TAG_HEAL)
			CombatEnums.SkillEffectKind.SHIELD:
				_add_unique_tag(tags, TAG_SHIELD)
			CombatEnums.SkillEffectKind.APPLY_STATUS:
				var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(fx.status_id)
				if st_def != null:
					if st_def.is_debuff:
						_add_unique_tag(tags, TAG_DEBUFF)
					else:
						_add_unique_tag(tags, TAG_BUFF)

	match skill.target_type:
		CombatEnums.TargetType.SINGLE_ENEMY:
			_add_unique_tag(tags, TAG_SINGLE_TARGET)
		CombatEnums.TargetType.ALL_ENEMIES:
			_add_unique_tag(tags, TAG_AOE)
		CombatEnums.TargetType.ALL_ALLIES:
			_add_unique_tag(tags, TAG_AOE)
			_add_unique_tag(tags, TAG_ALLY)
		CombatEnums.TargetType.SINGLE_ALLY, CombatEnums.TargetType.LOWEST_HP_ALLY:
			_add_unique_tag(tags, TAG_ALLY)

	if skill.cooldown_turns >= 2:
		_add_unique_tag(tags, TAG_COOLDOWN_2_PLUS)

	return tags


static func resolve_rune_definition(rune_def_id: String, registry: ItemRegistry = null) -> RuneDefinition:
	var clean_id: String = rune_def_id.strip_edges()
	if clean_id.is_empty():
		return null
	if registry != null:
		var reg_def: ItemDefinition = registry.get_definition(clean_id)
		if reg_def is RuneDefinition:
			return reg_def as RuneDefinition
	if GameStateService.instance != null and GameStateService.instance.get_registry() != null:
		var gs_def: ItemDefinition = GameStateService.instance.get_registry().get_definition(clean_id)
		if gs_def is RuneDefinition:
			return gs_def as RuneDefinition
	if _cached_catalog_registry == null:
		var cat: ItemCatalog = ItemRegistry.load_default_catalog()
		if cat != null:
			_cached_catalog_registry = ItemRegistry.from_catalog(cat)
	if _cached_catalog_registry != null:
		var cat_def: ItemDefinition = _cached_catalog_registry.get_definition(clean_id)
		if cat_def is RuneDefinition:
			return cat_def as RuneDefinition
	return null


static func clear_cache() -> void:
	_cached_catalog_registry = null


static func can_socket_rune(
	skill: SkillDefinition,
	rune_def: RuneDefinition,
	socketed_by_slot: Dictionary,
	target_slot: int
) -> DomainResult:
	if skill == null or rune_def == null or rune_def.id.is_empty():
		return DomainResult.fail(ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))
	if target_slot < 0 or target_slot >= SkillProgression.MAX_RUNE_SLOTS:
		return DomainResult.fail(ERROR_SLOT_LOCKED, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))

	var skill_tags: Array[String] = get_skill_tags(skill)
	if not rune_def.is_compatible_with_tags(skill_tags):
		return DomainResult.fail(ERROR_INCOMPATIBLE_SKILL, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))

	for raw_slot: Variant in socketed_by_slot.keys():
		var slot_idx: int = int(raw_slot)
		if slot_idx == target_slot:
			continue
		var raw_entry: Variant = socketed_by_slot[raw_slot]
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var existing_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
		if not existing_id.is_empty() and existing_id == rune_def.id:
			return DomainResult.fail(ERROR_DUPLICATE_RUNE, str(TranslationServer.translate("TOAST_RUNE_DUPLICATE")))

	return DomainResult.ok(true)


static func resolve_skill(
	skill: SkillDefinition,
	owner: Character = null,
	registry: ItemRegistry = null,
	skill_level_override: int = -1
) -> Dictionary:
	if skill == null:
		return {
			"skill": null,
			"skill_level": 1,
			"mana_cost": 0,
			"cooldown_turns": 0,
			"mana_modified": false,
			"cooldown_modified": false,
			"effects": [] as Array[SkillEffectData],
			"extra_status_effects": [] as Array[SkillEffectData],
			"extra_cleanse_without_base": 0,
			"lifesteal_ratio": 0.0,
			"splash_damage_ratio": 0.0,
			"bonus_crit_chance": 0,
			"status_duration_bonus": 0,
			"extra_cleanse_count": 0,
			"applied_runes": [] as Array[Dictionary],
		}

	var skill_level: int = (
		clampi(skill_level_override, 1, SkillProgression.MAX_LEVEL)
		if skill_level_override > 0
		else (owner.get_skill_level(skill.id) if owner != null else 1)
	)
	var damage_bonus_pct: float = 0.0
	var heal_bonus_pct: float = 0.0
	var shield_bonus_pct: float = 0.0
	var bonus_crit_chance: int = 0
	var mana_reduction_pct: float = 0.0
	var mana_surcharge_pct: float = 0.0
	var cooldown_reduction: int = 0
	var status_duration_bonus: int = 0
	var extra_cleanse_count: int = 0
	var lifesteal_ratio: float = 0.0
	var splash_damage_ratio: float = 0.0
	var raw_extra_statuses: Array[SkillEffectData] = []
	var applied_runes: Array[Dictionary] = []

	if owner != null:
		var socketed: Dictionary = owner.get_socketed_runes(skill.id)
		var slot_keys: Array[int] = []
		for raw_k: Variant in socketed.keys():
			slot_keys.append(int(raw_k))
		slot_keys.sort()

		for slot_idx: int in slot_keys:
			if not SkillProgression.is_rune_slot_unlocked(skill_level, slot_idx):
				continue
			var raw_entry: Variant = socketed.get(slot_idx, null)
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry as Dictionary
			var rune_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
			var r_type: ItemEnums.RarityType = int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
			var rune_def: RuneDefinition = entry.get("definition", null) as RuneDefinition
			if rune_def == null:
				rune_def = resolve_rune_definition(rune_id, registry)
			if rune_def == null:
				continue

			var val: float = rune_def.get_value_for_rarity(r_type)
			var sec: float = rune_def.get_secondary_value_for_rarity(r_type)
			applied_runes.append({
				"slot_index": slot_idx,
				"rune_definition_id": rune_def.id,
				"rarity_type": r_type,
				"definition": rune_def,
				"value": val,
				"secondary_value": sec,
			})

			match rune_def.effect_kind:
				RuneDefinition.EffectKind.DAMAGE_PERCENT:
					damage_bonus_pct += val
				RuneDefinition.EffectKind.HEAL_PERCENT:
					heal_bonus_pct += val
				RuneDefinition.EffectKind.SHIELD_PERCENT:
					shield_bonus_pct += val
				RuneDefinition.EffectKind.BONUS_CRIT_CHANCE:
					bonus_crit_chance += roundi(val)
				RuneDefinition.EffectKind.MANA_COST_REDUCTION_PERCENT:
					mana_reduction_pct += val
				RuneDefinition.EffectKind.COOLDOWN_REDUCTION:
					cooldown_reduction += maxi(1, roundi(val))
					if sec > 0.0:
						mana_surcharge_pct += sec
				RuneDefinition.EffectKind.APPLY_STATUS_CHANCE:
					if not rune_def.status_id.is_empty():
						raw_extra_statuses.append(
							SkillEffectData.apply_status(rune_def.status_id, rune_def.status_duration, val)
						)
				RuneDefinition.EffectKind.STATUS_DURATION_BONUS:
					status_duration_bonus += maxi(1, roundi(val))
				RuneDefinition.EffectKind.CLEANSE_BONUS:
					extra_cleanse_count += maxi(1, roundi(val))
				RuneDefinition.EffectKind.LIFESTEAL_PERCENT:
					lifesteal_ratio += val
				RuneDefinition.EffectKind.SPLASH_EXTRA_TARGET_PERCENT:
					splash_damage_ratio += val

	var effective_mana: int = skill.mana_cost
	if skill.mana_cost > 0:
		var mana_factor: float = maxf(0.25, 1.0 - mana_reduction_pct + mana_surcharge_pct)
		effective_mana = maxi(1, roundi(float(skill.mana_cost) * mana_factor))

	var effective_cd: int = skill.cooldown_turns
	if skill.cooldown_turns > 0 and cooldown_reduction > 0:
		effective_cd = maxi(1, skill.cooldown_turns - cooldown_reduction)

	var resolved_effects: Array[SkillEffectData] = []
	var has_base_cleanse: bool = false
	var crit_applied_to_effect: bool = false
	for fx: SkillEffectData in skill.effects:
		if fx == null:
			continue
		var cloned: SkillEffectData = _clone_effect(fx)
		match cloned.kind:
			CombatEnums.SkillEffectKind.DAMAGE:
				var dmg_mult_base: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
				var dmg_flat_base: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
				var dmg_factor: float = maxf(0.0, 1.0 + damage_bonus_pct)
				cloned.multiplier = dmg_mult_base * dmg_factor
				cloned.flat_value = roundi(float(dmg_flat_base) * dmg_factor) if dmg_flat_base > 0 else 0
				if not crit_applied_to_effect and bonus_crit_chance > 0:
					cloned.bonus_crit_chance += bonus_crit_chance
					crit_applied_to_effect = true
			CombatEnums.SkillEffectKind.HEAL:
				var heal_mult_base: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
				var heal_flat_base: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
				var heal_factor: float = maxf(0.0, 1.0 + heal_bonus_pct)
				cloned.multiplier = heal_mult_base * heal_factor
				cloned.flat_value = roundi(float(heal_flat_base) * heal_factor) if heal_flat_base > 0 else 0
			CombatEnums.SkillEffectKind.SHIELD:
				var sh_mult_base: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
				var sh_flat_base: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
				var sh_factor: float = maxf(0.0, 1.0 + shield_bonus_pct)
				cloned.multiplier = sh_mult_base * sh_factor
				cloned.flat_value = roundi(float(sh_flat_base) * sh_factor) if sh_flat_base > 0 else 0
				if status_duration_bonus > 0:
					cloned.status_duration = maxi(1, cloned.status_duration + status_duration_bonus)
			CombatEnums.SkillEffectKind.APPLY_STATUS:
				if status_duration_bonus > 0:
					cloned.status_duration = maxi(1, cloned.status_duration + status_duration_bonus)
			CombatEnums.SkillEffectKind.CLEANSE:
				has_base_cleanse = true
				if extra_cleanse_count > 0:
					cloned.cleanse_count = maxi(1, cloned.cleanse_count + extra_cleanse_count)
		resolved_effects.append(cloned)

	var extra_statuses: Array[SkillEffectData] = []
	for extra_fx: SkillEffectData in raw_extra_statuses:
		var cloned_extra: SkillEffectData = _clone_effect(extra_fx)
		if status_duration_bonus > 0:
			cloned_extra.status_duration = maxi(1, cloned_extra.status_duration + status_duration_bonus)
		extra_statuses.append(cloned_extra)

	var extra_cleanse_without_base: int = extra_cleanse_count if (not has_base_cleanse and extra_cleanse_count > 0) else 0

	return {
		"skill": skill,
		"skill_level": skill_level,
		"mana_cost": effective_mana,
		"cooldown_turns": effective_cd,
		"mana_modified": effective_mana != skill.mana_cost,
		"cooldown_modified": effective_cd != skill.cooldown_turns,
		"effects": resolved_effects,
		"extra_status_effects": extra_statuses,
		"extra_cleanse_without_base": extra_cleanse_without_base,
		"lifesteal_ratio": clampf(lifesteal_ratio, 0.0, 1.0),
		"splash_damage_ratio": maxf(0.0, splash_damage_ratio),
		"bonus_crit_chance": bonus_crit_chance,
		"status_duration_bonus": status_duration_bonus,
		"extra_cleanse_count": extra_cleanse_count,
		"applied_runes": applied_runes,
	}


static func _clone_effect(fx: SkillEffectData) -> SkillEffectData:
	var out: SkillEffectData = SkillEffectData.new()
	out.kind = fx.kind
	out.damage_type = fx.damage_type
	out.scaling_stat = fx.scaling_stat
	out.multiplier = fx.multiplier
	out.flat_value = fx.flat_value
	out.target_max_hp_ratio = fx.target_max_hp_ratio
	out.bonus_crit_chance = fx.bonus_crit_chance
	out.status_id = fx.status_id
	out.status_duration = fx.status_duration
	out.status_chance = fx.status_chance
	out.cleanse_count = fx.cleanse_count
	return out


static func _add_unique_tag(tags: Array[String], tag: String) -> void:
	if not tags.has(tag):
		tags.append(tag)
