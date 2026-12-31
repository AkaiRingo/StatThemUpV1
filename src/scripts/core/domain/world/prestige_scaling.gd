class_name PrestigeScaling
extends RefCounted

## Pure calculation helper for Stage Prestige scaling, wave reinforcements, overflow conversion,
## 3-lever drop scaling, reward multipliers, formatting, and 5-level milestone first-clear rewards.


static func clamp_prestige(prestige_level: int) -> int:
	return clampi(prestige_level, 0, GameConfiguration.get_max_prestige_level())


static func is_milestone_prestige(prestige_level: int) -> bool:
	var p: int = clamp_prestige(prestige_level)
	var step: int = GameConfiguration.get_prestige_milestone_interval()
	return p > 0 and p == prestige_level and (p % step == 0)


static func get_milestone_for_preview(prestige_level: int) -> int:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 0
	var step: int = GameConfiguration.get_prestige_milestone_interval()
	var max_p: int = GameConfiguration.get_max_prestige_level()
	var next_m: int = int(ceil(float(p) / float(step))) * step
	if next_m > max_p:
		return int(floor(float(max_p) / float(step))) * step
	return next_m


static func format_stage_code(map_tier: int, stage_number: int, prestige_level: int = 0) -> String:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var p: int = maxi(0, prestige_level)
	if p > 0:
		return "%d-%d-%d" % [tier, stage, p]
	return "%d-%d" % [tier, stage]


static func format_stage_label(map_tier: int, stage_number: int, prestige_level: int = 0) -> String:
	var tier_str: String = str(maxi(1, map_tier))
	var stage: int = maxi(1, stage_number)
	var p: int = maxi(0, prestige_level)
	if p > 0:
		return str(TranslationServer.translate("WORLD_MAP_STAGE_PRESTIGE_FMT")) % [tier_str, stage, p]
	return str(TranslationServer.translate("WORLD_MAP_STAGE_FMT")) % [tier_str, stage]


static func compute_extra_enemies_requested(prestige_level: int) -> int:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 0
	var step: int = GameConfiguration.get_prestige_enemy_step_interval()
	return int(floor(float(p) / float(step)))


static func compute_overflow_stat_multiplier(actual_enemy_count: int, overflow_enemies: int) -> float:
	if actual_enemy_count <= 0 or overflow_enemies <= 0:
		return 1.0
	var alpha: float = GameConfiguration.get_prestige_overflow_alpha()
	return pow(1.0 + float(overflow_enemies) / float(actual_enemy_count), alpha)


static func compute_wave_counts(
	base_count: int,
	prestige_level: int,
	has_reinforcement_pool: bool = true
) -> Dictionary:
	var safe_base: int = maxi(0, base_count)
	var max_wave: int = GameConfiguration.get_max_enemies_per_wave()
	var extra_requested: int = compute_extra_enemies_requested(prestige_level)
	var actual_extra: int = 0
	var overflow_enemies: int = 0
	var actual_enemy_count: int = safe_base

	if not has_reinforcement_pool:
		actual_extra = 0
		overflow_enemies = extra_requested
		actual_enemy_count = safe_base
	else:
		actual_extra = clampi(extra_requested, 0, maxi(0, max_wave - safe_base))
		overflow_enemies = maxi(0, extra_requested - actual_extra)
		actual_enemy_count = safe_base + actual_extra

	var overflow_stat_mult: float = compute_overflow_stat_multiplier(actual_enemy_count, overflow_enemies)
	return {
		"extra_requested": extra_requested,
		"actual_extra": actual_extra,
		"overflow_enemies": overflow_enemies,
		"actual_enemy_count": actual_enemy_count,
		"overflow_stat_mult": overflow_stat_mult,
	}


static func compute_base_stat_multiplier(prestige_level: int) -> float:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 1.0
	var linear: float = GameConfiguration.get_prestige_stat_linear_per_level()
	var exp_base: float = GameConfiguration.get_prestige_stat_exp_base()
	return (1.0 + linear * float(p)) * pow(exp_base, float(p))


static func compute_total_stat_multiplier(prestige_level: int, overflow_stat_mult: float = 1.0) -> float:
	return compute_base_stat_multiplier(prestige_level) * maxf(1.0, overflow_stat_mult)


static func compute_recommended_level(base_recommended_level: int, prestige_level: int) -> int:
	var safe_base: int = maxi(1, base_recommended_level)
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return safe_base
	var rec_per_level: float = GameConfiguration.get_prestige_rec_level_per_level()
	return maxi(1, safe_base + int(ceil(float(p) * rec_per_level)))


static func compute_drop_chance_multiplier(prestige_level: int) -> float:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 1.0
	return 1.0 + float(p) * GameConfiguration.get_prestige_drop_chance_per_level()


static func compute_bonus_rolls(prestige_level: int) -> int:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 0
	var step: int = GameConfiguration.get_prestige_bonus_roll_interval()
	return int(floor(float(p) / float(step)))


static func compute_stackable_max_quantity_bonus(prestige_level: int) -> int:
	return compute_bonus_rolls(prestige_level)


static func compute_stackable_min_quantity_bonus(prestige_level: int) -> int:
	return int(floor(float(compute_bonus_rolls(prestige_level)) * 0.5))


static func compute_rarity_progress_shift(prestige_level: int) -> float:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 0.0
	return float(p) * GameConfiguration.get_prestige_rarity_progress_shift_per_level()


static func compute_reward_multiplier(prestige_level: int) -> float:
	var p: int = clamp_prestige(prestige_level)
	if p <= 0:
		return 1.0
	return 1.0 + float(p) * GameConfiguration.get_prestige_reward_mult_per_level()


static func compute_total_reward_multiplier(prestige_level: int, overflow_stat_mult: float = 1.0) -> float:
	return compute_reward_multiplier(prestige_level) * maxf(1.0, overflow_stat_mult)


static func scale_reward_amount(base_amount: int, prestige_level: int, overflow_stat_mult: float = 1.0) -> int:
	if base_amount <= 0:
		return 0
	var mult: float = compute_total_reward_multiplier(prestige_level, overflow_stat_mult)
	return maxi(1, int(round(float(base_amount) * mult)))


static func build_reinforcement_pool(
	stage_def: StageDefinition,
	base_spawns: Array[EnemySpawnSpec]
) -> Array[EnemyDefinition]:
	var pool: Array[EnemyDefinition] = []
	var seen_ids: Dictionary = {}

	if stage_def != null and not stage_def.prestige_reinforcements.is_empty():
		for eid: String in stage_def.prestige_reinforcements:
			var clean_id: String = eid.strip_edges()
			if clean_id.is_empty():
				continue
			var resolved: EnemyDefinition = EnemyDefinition.get_by_id(clean_id)
			if resolved == null or resolved.is_boss:
				continue
			pool.append(resolved)
		return pool

	for spec: EnemySpawnSpec in base_spawns:
		if spec == null:
			continue
		var resolved_def: EnemyDefinition = spec.resolve_enemy_def()
		if resolved_def == null:
			continue
		if resolved_def.is_boss or spec.resolve_is_boss(resolved_def):
			continue
		if not seen_ids.has(resolved_def.id):
			seen_ids[resolved_def.id] = true
			pool.append(resolved_def)
	return pool


static func build_milestone_first_clear_reward(
	map_def: MapDefinition,
	stage_number: int,
	prestige_level: int,
	base_aurum_reward: int = 0,
	drop_table: StageDropTable = null
) -> Dictionary:
	if not is_milestone_prestige(prestige_level):
		return {}

	var p: int = clamp_prestige(prestige_level)
	var stage_def: StageDefinition = map_def.get_stage_definition(stage_number) if map_def != null else null
	if stage_def != null and not stage_def.prestige_first_clear_overrides.is_empty():
		var str_key: String = str(p)
		if stage_def.prestige_first_clear_overrides.has(str_key):
			var raw_ov: Variant = stage_def.prestige_first_clear_overrides[str_key]
			if raw_ov is Dictionary:
				return (raw_ov as Dictionary).duplicate(true)
		if stage_def.prestige_first_clear_overrides.has(p):
			var raw_int_ov: Variant = stage_def.prestige_first_clear_overrides[p]
			if raw_int_ov is Dictionary:
				return (raw_int_ov as Dictionary).duplicate(true)

	var step: int = GameConfiguration.get_prestige_milestone_interval()
	var milestone_idx: int = maxi(1, int(p / step))
	var tier: int = map_def.tier if map_def != null else 1
	var is_boss: bool = stage_def != null and stage_def.is_boss

	var aurum: int = maxi(
		25 * milestone_idx * tier,
		int(round(float(maxi(10, base_aurum_reward)) * (2.0 + float(milestone_idx) * 1.5)))
	)

	var target_rarity_int: int = int(ItemEnums.RarityType.COMMON)
	match milestone_idx:
		1:
			target_rarity_int = int(ItemEnums.RarityType.COMMON)
		2:
			target_rarity_int = int(ItemEnums.RarityType.UNCOMMON)
		3:
			target_rarity_int = int(ItemEnums.RarityType.RARE)
		4:
			target_rarity_int = int(ItemEnums.RarityType.EPIC)
		_:
			target_rarity_int = int(ItemEnums.RarityType.LEGENDARY)

	var items_out: Array[Dictionary] = []
	if drop_table != null:
		var eligible: Array[StageDropEntry] = drop_table.get_eligible_entries(stage_number, is_boss)
		var mat_entries: Array[StageDropEntry] = []
		var seen_mat: Dictionary = {}
		var fallback_entries: Array[StageDropEntry] = []
		var seen_fallback: Dictionary = {}

		for entry: StageDropEntry in eligible:
			if entry == null or entry.item_definition_id.is_empty():
				continue
			var item_id: String = entry.item_definition_id
			if item_id.begins_with("mat_"):
				if not seen_mat.has(item_id):
					seen_mat[item_id] = true
					mat_entries.append(entry)
			else:
				if not seen_fallback.has(item_id):
					seen_fallback[item_id] = true
					fallback_entries.append(entry)

		var chosen_pool: Array[StageDropEntry] = mat_entries if not mat_entries.is_empty() else fallback_entries
		var pick_limit: int = 2 if milestone_idx >= 3 else 1
		var picked_count: int = mini(pick_limit, chosen_pool.size())
		for i: int in range(picked_count):
			var chosen: StageDropEntry = chosen_pool[i]
			var clamped_rarity: ItemEnums.RarityType = clampi(
				target_rarity_int,
				int(chosen.min_rarity),
				int(chosen.max_rarity)
			) as ItemEnums.RarityType
			var qty: int = maxi(1, milestone_idx * 2)
			items_out.append({
				"item_id": chosen.item_definition_id,
				"quantity": qty,
				"rarity": _rarity_to_json_key(clamped_rarity),
			})

	var mastery_exp: int = 0
	if milestone_idx >= 5:
		mastery_exp = 350 * tier
	elif milestone_idx == 4:
		mastery_exp = 200 * tier
	elif milestone_idx == 3:
		mastery_exp = 100 * tier

	var reward: Dictionary = {
		"aurum": aurum,
	}
	if not items_out.is_empty():
		reward["items"] = items_out
	if mastery_exp > 0:
		reward["mastery_exp"] = mastery_exp
	return reward


static func _rarity_to_json_key(rarity: ItemEnums.RarityType) -> String:
	match rarity:
		ItemEnums.RarityType.UNCOMMON:
			return "uncommon"
		ItemEnums.RarityType.RARE:
			return "rare"
		ItemEnums.RarityType.EPIC:
			return "epic"
		ItemEnums.RarityType.LEGENDARY:
			return "legendary"
		ItemEnums.RarityType.MYTHIC:
			return "mythic"
		_:
			return "common"
