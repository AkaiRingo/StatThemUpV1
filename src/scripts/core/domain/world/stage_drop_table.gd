class_name StageDropTable
extends Resource

## Stage- and tier-scaled loot table rolling real ItemQuantityPairs through ItemRegistry.

@export var entries: Array[StageDropEntry] = []
@export var character_drops: Array[CharacterDropEntry] = []
@export var rune_drops: Array[RuneDropEntry] = []
@export var material_chance_drops: Array[MaterialChanceDropEntry] = []
@export_range(1, 20, 1) var base_roll_count: int = 2
@export_range(0, 20, 1) var boss_bonus_rolls: int = 2
@export var rarity_weights_override: Dictionary = {}
var default_map_stage_count: int = 30


func _init(
	p_entries: Array[StageDropEntry] = [],
	p_base_roll_count: int = 2,
	p_boss_bonus_rolls: int = 2,
	p_character_drops: Array[CharacterDropEntry] = [],
	p_rune_drops: Array[RuneDropEntry] = [],
	p_rarity_weights_override: Dictionary = {},
	p_default_map_stage_count: int = 30,
	p_material_chance_drops: Array[MaterialChanceDropEntry] = []
) -> void:
	if not p_entries.is_empty():
		entries = p_entries.duplicate()
	if not p_character_drops.is_empty():
		character_drops = p_character_drops.duplicate()
	if not p_rune_drops.is_empty():
		rune_drops = p_rune_drops.duplicate()
	if not p_material_chance_drops.is_empty():
		material_chance_drops = p_material_chance_drops.duplicate()
	base_roll_count = maxi(1, p_base_roll_count)
	boss_bonus_rolls = maxi(0, p_boss_bonus_rolls)
	if not p_rarity_weights_override.is_empty():
		rarity_weights_override = p_rarity_weights_override.duplicate(true)
	default_map_stage_count = maxi(1, p_default_map_stage_count)


func duplicate_table() -> StageDropTable:
	var cloned_entries: Array[StageDropEntry] = entries.duplicate()
	var cloned_chars: Array[CharacterDropEntry] = character_drops.duplicate()
	var cloned_runes: Array[RuneDropEntry] = rune_drops.duplicate()
	var cloned_mat_chances: Array[MaterialChanceDropEntry] = material_chance_drops.duplicate()
	return StageDropTable.new(
		cloned_entries,
		base_roll_count,
		boss_bonus_rolls,
		cloned_chars,
		cloned_runes,
		rarity_weights_override,
		default_map_stage_count,
		cloned_mat_chances
	)


func get_rarity_weights_for_stage(
	map_tier: int,
	stage_number: int,
	is_boss: bool,
	map_stage_count: int = -1,
	weights_override: Dictionary = {},
	prestige_level: int = 0
) -> Dictionary:
	var eff_override: Dictionary = weights_override if not weights_override.is_empty() else rarity_weights_override
	if not eff_override.is_empty():
		var override_out: Dictionary = {}
		for rt: ItemEnums.RarityType in ItemEnums.all_rarity_types():
			override_out[rt] = 0.0
		for raw_k: Variant in eff_override.keys():
			if StageChapterLoader.is_valid_rarity_value(raw_k):
				var parsed_rt: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(raw_k)
				override_out[parsed_rt] = maxf(0.0, float(eff_override[raw_k]))
		return override_out

	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var eff_stage_count: int = maxi(1, map_stage_count if map_stage_count > 0 else default_map_stage_count)
	var tier: int = maxi(1, map_tier)
	var stage: int = clampi(stage_number, 1, eff_stage_count)
	var denom: float = maxf(1.0, float(eff_stage_count * 3 - 1))
	var base_progress: float = clampf(float((tier - 1) * eff_stage_count + (stage - 1)) / denom, 0.0, 1.0)
	var progress: float = clampf(base_progress + PrestigeScaling.compute_rarity_progress_shift(p), 0.0, 1.0)
	var legendary_stage_gate: int = maxi(1, int(ceil(float(eff_stage_count) * 0.5)))
	var mythic_stage_gate: int = maxi(1, int(ceil(float(eff_stage_count) * (2.0 / 3.0))))

	var rare_unlocked: bool = (tier > 1 or stage >= 3 or is_boss or p >= 1)
	var epic_unlocked: bool = (tier >= 2 or stage >= 10 or is_boss or p >= 3)
	var legendary_unlocked: bool = (tier >= 3 or (tier >= 2 and (stage >= legendary_stage_gate or is_boss)) or p >= 6)
	var mythic_unlocked: bool = ((tier >= 3 and (stage >= mythic_stage_gate or is_boss)) or p >= 8)

	var common_w: float = maxf(0.10, 0.72 - progress * 0.56 - (0.14 if is_boss else 0.0))
	var uncommon_w: float = 0.24 + progress * 0.20 + (0.10 if is_boss else 0.0)
	var rare_w: float = (0.06 + progress * 0.28 + (0.16 if is_boss else 0.0)) if rare_unlocked else 0.0
	var epic_w: float = maxf(0.0, 0.02 + progress * 0.20 + (0.14 if is_boss else 0.0)) if epic_unlocked else 0.0
	var legendary_w: float = maxf(0.005 if p >= 6 else 0.0, (progress - 0.22) * 0.16 + (0.08 if is_boss else 0.0)) if legendary_unlocked else 0.0
	var mythic_w: float = maxf(0.005 if p >= 8 else 0.0, (progress - 0.52) * 0.10 + (0.05 if is_boss else 0.0)) if mythic_unlocked else 0.0

	return {
		ItemEnums.RarityType.COMMON: common_w,
		ItemEnums.RarityType.UNCOMMON: uncommon_w,
		ItemEnums.RarityType.RARE: rare_w,
		ItemEnums.RarityType.EPIC: epic_w,
		ItemEnums.RarityType.LEGENDARY: legendary_w,
		ItemEnums.RarityType.MYTHIC: mythic_w,
	}


func get_eligible_entries(stage_number: int, is_boss: bool) -> Array[StageDropEntry]:
	var clamped_stage: int = maxi(1, stage_number)
	var out: Array[StageDropEntry] = []
	for entry: StageDropEntry in entries:
		if entry == null or entry.item_definition_id.is_empty():
			continue
		if clamped_stage < entry.min_stage:
			continue
		if entry.boss_only and not is_boss:
			continue
		out.append(entry)
	return out


func get_preview_entries(
	registry: ItemRegistry,
	map_tier: int,
	stage_number: int,
	is_boss: bool,
	map_stage_count: int = -1,
	prestige_level: int = 0
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var weights: Dictionary = get_rarity_weights_for_stage(map_tier, stage_number, is_boss, map_stage_count, {}, p)
	var eligible: Array[StageDropEntry] = get_eligible_entries(stage_number, is_boss)
	var min_qty_bonus: int = PrestigeScaling.compute_stackable_min_quantity_bonus(p)
	var max_qty_prestige_bonus: int = PrestigeScaling.compute_stackable_max_quantity_bonus(p)

	for entry: StageDropEntry in eligible:
		var def: ItemDefinition = registry.get_definition(entry.item_definition_id) if registry != null else null
		if def == null:
			continue
		var qty_bonus: int = _get_quantity_scale_bonus(def, map_tier, stage_number, is_boss)
		var min_q: int = mini(def.max_stack_size, entry.min_quantity + min_qty_bonus)
		var max_q: int = mini(def.max_stack_size, entry.max_quantity + qty_bonus + max_qty_prestige_bonus)
		if not def.is_stackable():
			min_q = 1
			max_q = 1
		else:
			max_q = maxi(min_q, max_q)

		var fixed_rt: int = def.get_fixed_rarity_type()
		var eff_min_rarity: ItemEnums.RarityType = entry.min_rarity
		var eff_max_rarity: ItemEnums.RarityType = entry.max_rarity
		if fixed_rt > 0:
			eff_min_rarity = fixed_rt as ItemEnums.RarityType
			eff_max_rarity = fixed_rt as ItemEnums.RarityType
		else:
			var unlocked_rarities: Array[ItemEnums.RarityType] = _get_unlocked_rarities_for_entry(entry, weights)
			eff_min_rarity = unlocked_rarities[0]
			eff_max_rarity = unlocked_rarities[unlocked_rarities.size() - 1]
		out.append({
			"item_definition_id": entry.item_definition_id,
			"definition": def,
			"min_quantity": min_q,
			"max_quantity": max_q,
			"min_rarity": eff_min_rarity,
			"max_rarity": eff_max_rarity,
			"boss_only": entry.boss_only,
			"prestige_level": p,
		})
	return out


func get_item_drop_chances(
	registry: ItemRegistry,
	item_definition_id: String,
	map_tier: int,
	stage_number: int,
	is_boss: bool,
	map_stage_count: int = -1,
	prestige_level: int = 0
) -> Dictionary:
	if item_definition_id.is_empty():
		return {}
	var eligible: Array[StageDropEntry] = get_eligible_entries(stage_number, is_boss)
	if eligible.is_empty():
		return {}

	var def: ItemDefinition = registry.get_definition(item_definition_id) if registry != null else null
	if def == null:
		return {}

	var total_weight: float = 0.0
	for entry: StageDropEntry in eligible:
		total_weight += maxf(0.01, entry.weight)
	if total_weight <= 0.0:
		return {}

	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var bonus_rolls: int = PrestigeScaling.compute_bonus_rolls(p)
	var roll_total: int = base_roll_count + (boss_bonus_rolls if is_boss else 0) + bonus_rolls
	var rarity_weights: Dictionary = get_rarity_weights_for_stage(map_tier, stage_number, is_boss, map_stage_count, {}, p)
	var per_roll_by_rarity: Dictionary = {}
	for rt: ItemEnums.RarityType in ItemEnums.all_rarity_types():
		per_roll_by_rarity[rt] = 0.0

	var matched: bool = false
	var min_q: int = 999999
	var max_q: int = 1
	var total_per_roll: float = 0.0
	var qty_bonus: int = _get_quantity_scale_bonus(def, map_tier, stage_number, is_boss)
	var min_qty_bonus: int = PrestigeScaling.compute_stackable_min_quantity_bonus(p)
	var max_qty_prestige_bonus: int = PrestigeScaling.compute_stackable_max_quantity_bonus(p)

	for entry: StageDropEntry in eligible:
		if entry.item_definition_id != item_definition_id:
			continue
		matched = true
		var entry_prob: float = maxf(0.01, entry.weight) / total_weight
		total_per_roll += entry_prob
		if def.is_stackable():
			min_q = mini(min_q, mini(def.max_stack_size, entry.min_quantity + min_qty_bonus))
			max_q = maxi(max_q, mini(def.max_stack_size, entry.max_quantity + qty_bonus + max_qty_prestige_bonus))
		else:
			min_q = 1
			max_q = 1

		var fixed_rt: int = def.get_fixed_rarity_type()
		if fixed_rt > 0:
			var fixed_enum: ItemEnums.RarityType = fixed_rt as ItemEnums.RarityType
			per_roll_by_rarity[fixed_enum] = float(per_roll_by_rarity[fixed_enum]) + entry_prob
		else:
			var unlocked: Array[ItemEnums.RarityType] = _get_unlocked_rarities_for_entry(entry, rarity_weights)
			var sum_rw: float = 0.0
			for rt: ItemEnums.RarityType in unlocked:
				sum_rw += maxf(0.0, float(rarity_weights.get(rt, 0.0)))
			if sum_rw <= 0.0:
				var fallback_rt: ItemEnums.RarityType = unlocked[0]
				per_roll_by_rarity[fallback_rt] = float(per_roll_by_rarity[fallback_rt]) + entry_prob
			else:
				for rt: ItemEnums.RarityType in unlocked:
					var r_share: float = maxf(0.0, float(rarity_weights.get(rt, 0.0))) / sum_rw
					per_roll_by_rarity[rt] = float(per_roll_by_rarity[rt]) + entry_prob * r_share

	if not matched:
		return {}

	var rarity_chances: Array[Dictionary] = []
	for rt: ItemEnums.RarityType in ItemEnums.all_rarity_types():
		var p_roll: float = clampf(float(per_roll_by_rarity.get(rt, 0.0)), 0.0, 1.0)
		if p_roll <= 0.00001:
			continue
		var stage_p: float = 1.0 - pow(1.0 - p_roll, float(roll_total))
		rarity_chances.append({
			"rarity": rt,
			"per_roll_pct": p_roll * 100.0,
			"stage_chance_pct": stage_p * 100.0,
		})

	var overall_p: float = 1.0 - pow(1.0 - clampf(total_per_roll, 0.0, 1.0), float(roll_total))
	var eff_min_q: int = 1 if min_q == 999999 else min_q
	return {
		"item_definition_id": item_definition_id,
		"definition": def,
		"min_quantity": eff_min_q,
		"max_quantity": maxi(eff_min_q, max_q),
		"roll_count": roll_total,
		"overall_chance_pct": overall_p * 100.0,
		"rarity_chances": rarity_chances,
		"prestige_level": p,
		"prestige_bonus_rolls": bonus_rolls,
	}


func get_unique_drop_previews(
	registry: ItemRegistry,
	map_tier: int,
	stage_number: int,
	is_boss: bool,
	map_stage_count: int = -1,
	prestige_level: int = 0
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	var eligible: Array[StageDropEntry] = get_eligible_entries(stage_number, is_boss)
	for entry: StageDropEntry in eligible:
		var item_id: String = entry.item_definition_id
		if item_id.is_empty() or seen.has(item_id):
			continue
		seen[item_id] = true
		var info: Dictionary = get_item_drop_chances(registry, item_id, map_tier, stage_number, is_boss, map_stage_count, prestige_level)
		if not info.is_empty():
			out.append(info)
	return out


func get_eligible_character_drops(stage_number: int, is_boss: bool) -> Array[CharacterDropEntry]:
	var out: Array[CharacterDropEntry] = []
	for c_entry: CharacterDropEntry in character_drops:
		if c_entry != null and c_entry.is_eligible(stage_number, is_boss):
			out.append(c_entry)
	return out


func get_character_drop_previews(
	stage_number: int,
	is_boss: bool,
	map_tier: int = 1,
	map_stage_count: int = -1,
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var mods: GlobalModifiers = GlobalModifiers.safe(modifiers)
	var safe_drop_bonus: float = maxf(0.0, mods.drop_chance_bonus_pct)
	var chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(p) * (1.0 + safe_drop_bonus)
	var rarity_weights: Dictionary = get_rarity_weights_for_stage(map_tier, stage_number, is_boss, map_stage_count, {}, p)
	for c_entry: CharacterDropEntry in get_eligible_character_drops(stage_number, is_boss):
		var eff_chance: float = clampf(c_entry.drop_chance * chance_mult, 0.0, 1.0)
		var unlocked: Array[ItemEnums.RarityType] = _get_unlocked_rarities_for_bounds(
			c_entry.min_rarity,
			c_entry.max_rarity,
			rarity_weights
		)
		var sum_rw: float = 0.0
		for rt: ItemEnums.RarityType in unlocked:
			sum_rw += maxf(0.0, float(rarity_weights.get(rt, 0.0)))
		var rarity_chances: Array[Dictionary] = []
		if sum_rw <= 0.0:
			rarity_chances.append({
				"rarity": unlocked[0],
				"per_roll_pct": eff_chance * 100.0,
				"stage_chance_pct": eff_chance * 100.0,
			})
		else:
			for rt: ItemEnums.RarityType in unlocked:
				var w: float = maxf(0.0, float(rarity_weights.get(rt, 0.0)))
				if w <= 0.0:
					continue
				var p_rt: float = eff_chance * (w / sum_rw)
				rarity_chances.append({
					"rarity": rt,
					"per_roll_pct": p_rt * 100.0,
					"stage_chance_pct": p_rt * 100.0,
				})
		out.append({
			"is_character_drop": true,
			"entry": c_entry,
			"base_class_id": c_entry.base_class_id,
			"display_name": c_entry.get_display_name(),
			"icon": c_entry.get_icon_texture(),
			"drop_chance_pct": eff_chance * 100.0,
			"boss_only": c_entry.boss_only,
			"min_rarity": unlocked[0],
			"max_rarity": unlocked[unlocked.size() - 1],
			"rarity_chances": rarity_chances,
			"prestige_level": p,
			"drop_chance_multiplier": chance_mult,
			"library_drop_chance_bonus_pct": safe_drop_bonus,
		})
	return out


func roll_character_drops(
	stage_number: int,
	is_boss: bool,
	rng: RandomNumberGenerator = null,
	map_tier: int = 1,
	registry: ItemRegistry = null,
	map_stage_count: int = -1,
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> Array[Character]:
	var out: Array[Character] = []
	var eligible: Array[CharacterDropEntry] = get_eligible_character_drops(stage_number, is_boss)
	if eligible.is_empty():
		return out
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var mods: GlobalModifiers = GlobalModifiers.safe(modifiers)
	var safe_drop_bonus: float = maxf(0.0, mods.drop_chance_bonus_pct)
	var chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(p) * (1.0 + safe_drop_bonus)
	var rarity_weights: Dictionary = get_rarity_weights_for_stage(map_tier, stage_number, is_boss, map_stage_count, {}, p)
	for c_entry: CharacterDropEntry in eligible:
		var eff_chance: float = clampf(c_entry.drop_chance * chance_mult, 0.0, 1.0)
		if local_rng.randf() < eff_chance:
			var rolled_rarity: ItemEnums.RarityType = _pick_rarity_for_bounds(
				c_entry.min_rarity,
				c_entry.max_rarity,
				rarity_weights,
				local_rng
			)
			var dropped: Character = c_entry.create_dropped_character(local_rng, int(rolled_rarity), registry)
			if dropped != null:
				out.append(dropped)
	return out


func get_eligible_rune_drops(stage_number: int) -> Array[RuneDropEntry]:
	var out: Array[RuneDropEntry] = []
	for r_entry: RuneDropEntry in rune_drops:
		if r_entry != null and r_entry.is_eligible(stage_number):
			out.append(r_entry)
	return out


func get_rune_drop_previews(
	registry: ItemRegistry,
	stage_number: int,
	is_boss: bool,
	discovered_rune_ids: Dictionary = {},
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var mods: GlobalModifiers = GlobalModifiers.safe(modifiers)
	var safe_drop_bonus: float = maxf(0.0, mods.drop_chance_bonus_pct)
	var chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(p) * (1.0 + safe_drop_bonus)
	var weights: Dictionary = GameConfiguration.get_rune_rarity_weights()
	var total_w: float = 0.0
	for rt: ItemEnums.RarityType in ItemEnums.all_rarity_types():
		total_w += maxf(0.0, float(weights.get(rt, 0.0)))

	for r_entry: RuneDropEntry in get_eligible_rune_drops(stage_number):
		var rune_id: String = r_entry.rune_definition_id
		var rune_def: RuneDefinition = r_entry.rune_definition
		if rune_def == null and registry != null:
			rune_def = registry.get_definition(rune_id) as RuneDefinition
		if rune_def == null:
			rune_def = SkillModifierResolver.resolve_rune_definition(rune_id, registry)
		if rune_def == null:
			continue

		var eff_chance: float = clampf(r_entry.get_effective_drop_chance(is_boss) * chance_mult, 0.0, 1.0)
		var rarity_chances: Array[Dictionary] = []
		for rt: ItemEnums.RarityType in ItemEnums.all_rarity_types():
			var w: float = maxf(0.0, float(weights.get(rt, 0.0)))
			var share: float = (w / total_w) if total_w > 0.0 else 0.0
			var p_rt: float = eff_chance * share
			rarity_chances.append({
				"rarity": rt,
				"per_roll_pct": p_rt * 100.0,
				"stage_chance_pct": p_rt * 100.0,
			})

		out.append({
			"is_rune_drop": true,
			"rune_definition_id": rune_id,
			"item_definition_id": rune_id,
			"definition": rune_def,
			"is_discovered": discovered_rune_ids.has(rune_id),
			"exact_stage": r_entry.exact_stage,
			"overall_chance_pct": eff_chance * 100.0,
			"roll_count": 1,
			"rarity_chances": rarity_chances,
			"prestige_level": p,
			"drop_chance_multiplier": chance_mult,
			"library_drop_chance_bonus_pct": safe_drop_bonus,
		})
	return out


func roll_rune_drops(
	registry: ItemRegistry,
	stage_number: int,
	is_boss: bool,
	rng: RandomNumberGenerator = null,
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> Array[ItemQuantityPair]:
	var out: Array[ItemQuantityPair] = []
	var eligible: Array[RuneDropEntry] = get_eligible_rune_drops(stage_number)
	if eligible.is_empty():
		return out
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var mods: GlobalModifiers = GlobalModifiers.safe(modifiers)
	var safe_drop_bonus: float = maxf(0.0, mods.drop_chance_bonus_pct)
	var chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(p) * (1.0 + safe_drop_bonus)
	var weights: Dictionary = GameConfiguration.get_rune_rarity_weights()
	for r_entry: RuneDropEntry in eligible:
		var eff_chance: float = clampf(r_entry.get_effective_drop_chance(is_boss) * chance_mult, 0.0, 1.0)
		if local_rng.randf() >= eff_chance:
			continue
		var rolled_rarity: ItemEnums.RarityType = _pick_rarity_for_bounds(
			ItemEnums.RarityType.COMMON,
			ItemEnums.RarityType.MYTHIC,
			weights,
			local_rng
		)
		var rune_id: String = r_entry.rune_definition_id
		var rune_item: Item = null
		if registry != null and registry.has_definition(rune_id):
			rune_item = registry.create_item_from_record(
				GameConfig.generate_id(),
				rune_id,
				rolled_rarity,
				{}
			)
		elif r_entry.rune_definition != null:
			var rarity_obj: Rarity = (
				r_entry.rune_definition.rarity_profile.get_rarity_by_type(rolled_rarity)
				if r_entry.rune_definition.rarity_profile != null
				else null
			)
			if rarity_obj == null:
				rarity_obj = Rarity.get_default(rolled_rarity)
			rune_item = RuneItem.new(r_entry.rune_definition, rarity_obj, GameConfig.generate_id())
		if rune_item != null:
			out.append(ItemQuantityPair.new(rune_item, 1))
	return out


func get_eligible_material_chance_drops(stage_number: int, is_boss: bool) -> Array[MaterialChanceDropEntry]:
	var out: Array[MaterialChanceDropEntry] = []
	for m_entry: MaterialChanceDropEntry in material_chance_drops:
		if m_entry != null and m_entry.is_eligible(stage_number, is_boss):
			out.append(m_entry)
	return out


func get_material_chance_drop_previews(
	registry: ItemRegistry,
	stage_number: int,
	is_boss: bool,
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var mods: GlobalModifiers = GlobalModifiers.safe(modifiers)
	var safe_drop_bonus: float = maxf(0.0, mods.drop_chance_bonus_pct)
	var chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(p) * (1.0 + safe_drop_bonus)
	for m_entry: MaterialChanceDropEntry in get_eligible_material_chance_drops(stage_number, is_boss):
		var item_id: String = m_entry.item_definition_id
		var def: ItemDefinition = m_entry.item_definition
		if def == null and registry != null:
			def = registry.get_definition(item_id)
		if def == null:
			continue
		var fixed_rt: int = def.get_fixed_rarity_type()
		var eff_rarity: ItemEnums.RarityType = (fixed_rt as ItemEnums.RarityType) if fixed_rt > 0 else m_entry.rarity
		var eff_chance: float = clampf(m_entry.drop_chance * chance_mult, 0.0, 1.0)
		var min_q: int = 1
		var max_q: int = 1
		if def.is_stackable():
			min_q = clampi(m_entry.min_quantity, 1, def.max_stack_size)
			max_q = clampi(m_entry.max_quantity, min_q, def.max_stack_size)
		out.append({
			"is_material_chance_drop": true,
			"item_definition_id": item_id,
			"definition": def,
			"rarity": eff_rarity,
			"min_quantity": min_q,
			"max_quantity": max_q,
			"overall_chance_pct": eff_chance * 100.0,
			"roll_count": 1,
			"boss_only": m_entry.boss_only,
			"prestige_level": p,
			"drop_chance_multiplier": chance_mult,
			"library_drop_chance_bonus_pct": safe_drop_bonus,
			"rarity_chances": [
				{
					"rarity": eff_rarity,
					"per_roll_pct": eff_chance * 100.0,
					"stage_chance_pct": eff_chance * 100.0,
				}
			],
		})
	return out


func roll_material_chance_drops(
	registry: ItemRegistry,
	stage_number: int,
	is_boss: bool,
	rng: RandomNumberGenerator = null,
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> Array[ItemQuantityPair]:
	var out: Array[ItemQuantityPair] = []
	if registry == null:
		return out
	var eligible: Array[MaterialChanceDropEntry] = get_eligible_material_chance_drops(stage_number, is_boss)
	if eligible.is_empty():
		return out
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var mods: GlobalModifiers = GlobalModifiers.safe(modifiers)
	var safe_drop_bonus: float = maxf(0.0, mods.drop_chance_bonus_pct)
	var chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(p) * (1.0 + safe_drop_bonus)
	var merged_stackables: Dictionary = {}

	for m_entry: MaterialChanceDropEntry in eligible:
		var eff_chance: float = clampf(m_entry.drop_chance * chance_mult, 0.0, 1.0)
		if local_rng.randf() >= eff_chance:
			continue
		var item_id: String = m_entry.item_definition_id
		var def: ItemDefinition = registry.get_definition(item_id)
		if def == null:
			continue
		var fixed_rt: int = def.get_fixed_rarity_type()
		var eff_rarity: ItemEnums.RarityType = (fixed_rt as ItemEnums.RarityType) if fixed_rt > 0 else m_entry.rarity
		var qty: int = 1
		if def.is_stackable():
			var min_q: int = clampi(m_entry.min_quantity, 1, def.max_stack_size)
			var max_q: int = clampi(m_entry.max_quantity, min_q, def.max_stack_size)
			qty = local_rng.randi_range(min_q, max_q)
			var merge_key: String = "%s:%d" % [item_id, int(eff_rarity)]
			if merged_stackables.has(merge_key):
				var existing_pair: ItemQuantityPair = merged_stackables[merge_key] as ItemQuantityPair
				existing_pair.quantity = mini(def.max_stack_size, existing_pair.quantity + qty)
				continue
			var stack_item: Item = registry.create_item_from_record(
				GameConfig.generate_id(),
				item_id,
				eff_rarity,
				{}
			)
			if stack_item != null:
				var pair: ItemQuantityPair = ItemQuantityPair.new(stack_item, qty)
				merged_stackables[merge_key] = pair
				out.append(pair)
		else:
			var roll_payload: Dictionary = {}
			if def is EquipmentDefinition:
				var offsets: Dictionary = StatRollService.roll_equipment_stat_offsets(
					def as EquipmentDefinition,
					eff_rarity,
					local_rng
				)
				if not offsets.is_empty():
					roll_payload["_rolls"] = offsets
			var single_item: Item = registry.create_item_from_record(
				GameConfig.generate_id(),
				item_id,
				eff_rarity,
				roll_payload
			)
			if single_item != null:
				out.append(ItemQuantityPair.new(single_item, 1))
	return out


func roll_drops(
	registry: ItemRegistry,
	map_tier: int,
	stage_number: int,
	is_boss: bool,
	rng: RandomNumberGenerator = null,
	map_stage_count: int = -1,
	prestige_level: int = 0
) -> Array[ItemQuantityPair]:
	var out: Array[ItemQuantityPair] = []
	if registry == null:
		return out

	var eligible: Array[StageDropEntry] = get_eligible_entries(stage_number, is_boss)
	if eligible.is_empty():
		return out

	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var p: int = PrestigeScaling.clamp_prestige(prestige_level)
	var bonus_rolls: int = PrestigeScaling.compute_bonus_rolls(p)
	var min_qty_bonus: int = PrestigeScaling.compute_stackable_min_quantity_bonus(p)
	var max_qty_prestige_bonus: int = PrestigeScaling.compute_stackable_max_quantity_bonus(p)
	var rarity_weights: Dictionary = get_rarity_weights_for_stage(map_tier, stage_number, is_boss, map_stage_count, {}, p)
	var roll_total: int = base_roll_count + (boss_bonus_rolls if is_boss else 0) + bonus_rolls
	var merged_stackables: Dictionary = {}

	for _r: int in range(roll_total):
		var chosen_entry: StageDropEntry = _pick_weighted_entry(eligible, local_rng)
		if chosen_entry == null:
			continue
		var def: ItemDefinition = registry.get_definition(chosen_entry.item_definition_id)
		if def == null:
			continue

		var fixed_rt: int = def.get_fixed_rarity_type()
		var rolled_rarity: ItemEnums.RarityType = (
			(fixed_rt as ItemEnums.RarityType)
			if fixed_rt > 0
			else _pick_rarity_for_entry(chosen_entry, rarity_weights, local_rng)
		)
		var qty_bonus: int = _get_quantity_scale_bonus(def, map_tier, stage_number, is_boss)
		var qty: int = 1
		if def.is_stackable():
			var min_q: int = clampi(chosen_entry.min_quantity + min_qty_bonus, 1, def.max_stack_size)
			var max_q: int = clampi(chosen_entry.max_quantity + qty_bonus + max_qty_prestige_bonus, min_q, def.max_stack_size)
			qty = local_rng.randi_range(min_q, max_q)

		if def.is_stackable():
			var merge_key: String = "%s:%d" % [chosen_entry.item_definition_id, int(rolled_rarity)]
			if merged_stackables.has(merge_key):
				var existing_pair: ItemQuantityPair = merged_stackables[merge_key] as ItemQuantityPair
				existing_pair.quantity = mini(def.max_stack_size, existing_pair.quantity + qty)
				continue
			var stack_item: Item = registry.create_item_from_record(
				GameConfig.generate_id(),
				chosen_entry.item_definition_id,
				rolled_rarity,
				{}
			)
			if stack_item != null:
				var pair: ItemQuantityPair = ItemQuantityPair.new(stack_item, qty)
				merged_stackables[merge_key] = pair
				out.append(pair)
		else:
			var roll_payload: Dictionary = {}
			if def is EquipmentDefinition:
				var offsets: Dictionary = StatRollService.roll_equipment_stat_offsets(
					def as EquipmentDefinition,
					rolled_rarity,
					local_rng
				)
				if not offsets.is_empty():
					roll_payload["_rolls"] = offsets
			var gear_item: Item = registry.create_item_from_record(
				GameConfig.generate_id(),
				chosen_entry.item_definition_id,
				rolled_rarity,
				roll_payload
			)
			if gear_item != null:
				out.append(ItemQuantityPair.new(gear_item, 1))

	return out


func _get_quantity_scale_bonus(
	def: ItemDefinition,
	map_tier: int,
	stage_number: int,
	is_boss: bool
) -> int:
	if def == null or not def.is_stackable():
		return 0
	var tier_bonus: int = maxi(0, map_tier - 1)
	var stage_bonus: int = int(floor(float(maxi(0, stage_number - 1)) / 10.0))
	var boss_extra: int = 1 if is_boss else 0
	return tier_bonus + stage_bonus + boss_extra


func _get_unlocked_rarities_for_bounds(
	min_rarity: ItemEnums.RarityType,
	max_rarity: ItemEnums.RarityType,
	rarity_weights: Dictionary
) -> Array[ItemEnums.RarityType]:
	var active: Array[ItemEnums.RarityType] = []
	for rt: ItemEnums.RarityType in ItemEnums.all_rarity_types():
		if int(rt) < int(min_rarity) or int(rt) > int(max_rarity):
			continue
		if float(rarity_weights.get(rt, 0.0)) > 0.0:
			active.append(rt)
	if active.is_empty():
		active.append(min_rarity)
	return active


func _get_unlocked_rarities_for_entry(
	entry: StageDropEntry,
	rarity_weights: Dictionary
) -> Array[ItemEnums.RarityType]:
	return _get_unlocked_rarities_for_bounds(entry.min_rarity, entry.max_rarity, rarity_weights)


func _pick_weighted_entry(pool: Array[StageDropEntry], rng: RandomNumberGenerator) -> StageDropEntry:
	var total_weight: float = 0.0
	for entry: StageDropEntry in pool:
		total_weight += maxf(0.01, entry.weight)
	if total_weight <= 0.0:
		return pool[0]
	var roll: float = rng.randf() * total_weight
	var accum: float = 0.0
	for entry: StageDropEntry in pool:
		accum += maxf(0.01, entry.weight)
		if roll <= accum:
			return entry
	return pool[pool.size() - 1]


func _pick_rarity_for_bounds(
	min_rarity: ItemEnums.RarityType,
	max_rarity: ItemEnums.RarityType,
	rarity_weights: Dictionary,
	rng: RandomNumberGenerator
) -> ItemEnums.RarityType:
	var unlocked: Array[ItemEnums.RarityType] = _get_unlocked_rarities_for_bounds(min_rarity, max_rarity, rarity_weights)
	var total_w: float = 0.0
	for rt: ItemEnums.RarityType in unlocked:
		total_w += maxf(0.0, float(rarity_weights.get(rt, 0.0)))
	if total_w <= 0.0:
		return unlocked[0]
	var roll: float = rng.randf() * total_w
	var accum: float = 0.0
	for rt: ItemEnums.RarityType in unlocked:
		accum += maxf(0.0, float(rarity_weights.get(rt, 0.0)))
		if roll <= accum:
			return rt
	return unlocked[unlocked.size() - 1]


func _pick_rarity_for_entry(
	entry: StageDropEntry,
	rarity_weights: Dictionary,
	rng: RandomNumberGenerator
) -> ItemEnums.RarityType:
	return _pick_rarity_for_bounds(entry.min_rarity, entry.max_rarity, rarity_weights, rng)


static func create_for_tier(map_tier: int) -> StageDropTable:
	var tier: int = maxi(1, map_tier)
	var helm_min_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
	var helm_max_rarity: ItemEnums.RarityType = ItemEnums.RarityType.RARE
	if tier == 2:
		helm_min_rarity = ItemEnums.RarityType.UNCOMMON
		helm_max_rarity = ItemEnums.RarityType.LEGENDARY
	elif tier >= 3:
		helm_min_rarity = ItemEnums.RarityType.RARE
		helm_max_rarity = ItemEnums.RarityType.MYTHIC

	var entries: Array[StageDropEntry] = [
		StageDropEntry.new({
			"item_definition_id": "mat_apple",
			"weight": 4.0,
			"min_quantity": 1,
			"max_quantity": 2 + (tier - 1),
			"min_stage": 1,
			"boss_only": false,
			"min_rarity": ItemEnums.RarityType.COMMON,
			"max_rarity": ItemEnums.RarityType.UNCOMMON if tier == 1 else ItemEnums.RarityType.RARE,
		}),
		StageDropEntry.new({
			"item_definition_id": "mat_iron_scrap",
			"weight": 3.0,
			"min_quantity": 1,
			"max_quantity": 2 + (tier - 1),
			"min_stage": 1,
			"boss_only": false,
			"min_rarity": ItemEnums.RarityType.COMMON,
			"max_rarity": ItemEnums.RarityType.EPIC if tier >= 2 else ItemEnums.RarityType.RARE,
		}),
		StageDropEntry.new({
			"item_definition_id": "eq_iron_helm",
			"weight": 1.25 + float(tier - 1) * 0.4,
			"min_quantity": 1,
			"max_quantity": 1,
			"min_stage": 3 if tier == 1 else 1,
			"boss_only": false,
			"min_rarity": helm_min_rarity,
			"max_rarity": helm_max_rarity,
		}),
		StageDropEntry.new({
			"item_definition_id": "eq_iron_helm",
			"weight": 2.6,
			"min_quantity": 1,
			"max_quantity": 1,
			"min_stage": 10,
			"boss_only": true,
			"min_rarity": ItemEnums.RarityType.RARE if tier == 1 else ItemEnums.RarityType.EPIC,
			"max_rarity": ItemEnums.RarityType.MYTHIC if tier >= 3 else ItemEnums.RarityType.LEGENDARY,
		}),
	]
	var char_class: String = "ranger"
	var char_chance: float = 0.35
	var char_min_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
	var char_max_rarity: ItemEnums.RarityType = ItemEnums.RarityType.EPIC
	if tier == 2:
		char_class = "cleric"
		char_chance = 0.25
		char_min_rarity = ItemEnums.RarityType.UNCOMMON
		char_max_rarity = ItemEnums.RarityType.LEGENDARY
	elif tier >= 3:
		char_class = "mage"
		char_chance = 0.25
		char_min_rarity = ItemEnums.RarityType.RARE
		char_max_rarity = ItemEnums.RarityType.MYTHIC
	var char_entries: Array[CharacterDropEntry] = [
		CharacterDropEntry.new({
			"base_class_id": char_class,
			"drop_chance": char_chance,
			"min_stage": 10,
			"boss_only": true,
			"min_rarity": char_min_rarity,
			"max_rarity": char_max_rarity,
		}),
	]
	return StageDropTable.new(entries, 2, 2, char_entries)
