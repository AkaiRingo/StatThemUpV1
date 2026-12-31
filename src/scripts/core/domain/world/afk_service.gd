class_name AfkService
extends RefCounted

## Orchestrates automatic offline AFK reward previews, current-stage offline session start,
## auto-claiming banked victories across stage changes, and reward settlement.


static func _find_highest_cleared_battle_stage(map_def: MapDefinition, max_cleared: int) -> int:
	if map_def == null or max_cleared <= 0:
		return 0
	var total_stages: int = map_def.get_effective_stage_count()
	if total_stages <= 0:
		return 0
	var start_stage: int = mini(max_cleared, total_stages)
	for s: int in range(start_stage, 0, -1):
		if map_def.is_battle_stage(s):
			return s
	return 0


static func _resolve_current_progress_stage(progress: WorldMapProgress) -> Dictionary:
	if progress == null:
		return {}
	if not progress.selected_map_id.is_empty():
		var sel_map: MapDefinition = MapDefinition.get_by_id(progress.selected_map_id)
		if sel_map != null:
			var sel_total: int = sel_map.get_effective_stage_count()
			if sel_total > 0:
				var sel_stage: int = clampi(progress.selected_stage, 1, sel_total)
				if progress.is_stage_cleared(sel_map.id, sel_stage) and sel_map.is_battle_stage(sel_stage):
					var highest_p: int = maxi(0, progress.get_highest_cleared_prestige(sel_map.id, sel_stage))
					var eff_p: int = clampi(progress.selected_prestige, 0, highest_p)
					return {
						"map_id": sel_map.id,
						"stage_number": sel_stage,
						"prestige_level": eff_p,
					}
				var highest_in_sel: int = progress.get_highest_cleared_stage(sel_map.id)
				var highest_battle_in_sel: int = _find_highest_cleared_battle_stage(sel_map, highest_in_sel)
				if highest_battle_in_sel > 0:
					return {
						"map_id": sel_map.id,
						"stage_number": highest_battle_in_sel,
						"prestige_level": maxi(0, progress.get_highest_cleared_prestige(sel_map.id, highest_battle_in_sel)),
					}
	var maps: Array[MapDefinition] = MapDefinition.all_maps()
	for idx: int in range(maps.size() - 1, -1, -1):
		var m: MapDefinition = maps[idx]
		var cleared: int = progress.get_highest_cleared_stage(m.id)
		var highest_battle: int = _find_highest_cleared_battle_stage(m, cleared)
		if highest_battle > 0:
			return {
				"map_id": m.id,
				"stage_number": highest_battle,
				"prestige_level": maxi(0, progress.get_highest_cleared_prestige(m.id, highest_battle)),
			}
	return {}


static func resolve_effective_stage(afk_state: AfkState, progress: WorldMapProgress) -> Dictionary:
	if afk_state != null and (afk_state.is_away or afk_state.accumulated_seconds > 0) and not afk_state.target_map_id.is_empty():
		var afk_map: MapDefinition = MapDefinition.get_by_id(afk_state.target_map_id)
		if afk_map != null:
			var afk_total: int = afk_map.get_effective_stage_count()
			if afk_total > 0:
				var clamped_stage: int = clampi(afk_state.target_stage, 1, afk_total)
				var target_p: int = PrestigeScaling.clamp_prestige(afk_state.target_prestige)
				if afk_map.is_battle_stage(clamped_stage) and (progress == null or progress.is_stage_cleared(afk_map.id, clamped_stage)):
					var eff_p: int = target_p
					if progress != null:
						eff_p = clampi(target_p, 0, maxi(0, progress.get_highest_cleared_prestige(afk_map.id, clamped_stage)))
					return {
						"map_id": afk_map.id,
						"stage_number": clamped_stage,
						"prestige_level": eff_p,
					}
	return _resolve_current_progress_stage(progress)


static func get_effective_offline_exp_multiplier(
	exp_multiplier_override: float = -1.0,
	extra_buff_bonus: float = 0.0
) -> float:
	if exp_multiplier_override >= 0.0:
		return maxf(0.0, exp_multiplier_override + extra_buff_bonus)
	return GameConfiguration.get_offline_exp_multiplier(extra_buff_bonus)


static func compute_offline_exp_per_victory(
	base_exp: int,
	exp_multiplier_override: float = -1.0,
	extra_buff_bonus: float = 0.0
) -> int:
	if base_exp <= 0:
		return 0
	var mult: float = get_effective_offline_exp_multiplier(exp_multiplier_override, extra_buff_bonus)
	if mult <= 0.0:
		return 0
	return maxi(1, int(round(float(base_exp) * mult)))


static func preview_rewards(
	afk_state: AfkState,
	progress: WorldMapProgress = null,
	now_utc: int = -1,
	exp_multiplier_override: float = -1.0,
	extra_buff_bonus: float = 0.0,
	account_state: AccountState = null
) -> Dictionary:
	var eff_exp_mult: float = get_effective_offline_exp_multiplier(exp_multiplier_override, extra_buff_bonus)
	var stage_info: Dictionary = resolve_effective_stage(afk_state, progress)
	var has_cleared_stage: bool = not stage_info.is_empty()
	if not has_cleared_stage:
		return {
			"has_cleared_stage": false,
			"is_away": false,
			"map_id": "",
			"stage_number": 0,
			"prestige_level": 0,
			"encounter": null,
			"elapsed_seconds": 0,
			"raw_elapsed_seconds": 0,
			"cap_seconds": afk_state.get_cap_seconds() if afk_state != null else AfkState.DEFAULT_CAP_HOURS * AfkState.SECONDS_PER_VICTORY,
			"victories_ready": 0,
			"remainder_seconds": 0,
			"seconds_to_next_victory": AfkState.SECONDS_PER_VICTORY,
			"is_capped": false,
			"exp_multiplier": eff_exp_mult,
			"base_exp_per_hour": 0,
			"exp_per_hour": 0,
			"aurum_per_hour": 0,
			"pending_exp": 0,
			"pending_aurum": 0,
		}

	var eff_map_id: String = str(stage_info.get("map_id", ""))
	var eff_stage: int = maxi(1, int(stage_info.get("stage_number", 1)))
	var eff_prestige: int = PrestigeScaling.clamp_prestige(int(stage_info.get("prestige_level", 0)))
	var map_def: MapDefinition = MapDefinition.get_by_id(eff_map_id) if not eff_map_id.is_empty() else null
	var exp_bonus_pct: float = LibraryResearchService.get_exp_bonus_pct(account_state)
	var aurum_bonus_pct: float = LibraryResearchService.get_aurum_bonus_pct(account_state)
	var drop_chance_bonus_pct: float = LibraryResearchService.get_drop_chance_bonus_pct(account_state)
	var enc: StageEncounter = map_def.build_encounter(eff_stage, eff_prestige, exp_bonus_pct, aurum_bonus_pct, drop_chance_bonus_pct) if map_def != null else null
	var base_exp_hr: int = enc.exp_reward if enc != null else 0
	var exp_hr: int = compute_offline_exp_per_victory(base_exp_hr, exp_multiplier_override, extra_buff_bonus)
	var aurum_hr: int = enc.aurum_reward if enc != null else 0

	if afk_state == null:
		return {
			"has_cleared_stage": true,
			"is_away": false,
			"map_id": eff_map_id,
			"stage_number": eff_stage,
			"prestige_level": eff_prestige,
			"encounter": enc,
			"elapsed_seconds": 0,
			"raw_elapsed_seconds": 0,
			"cap_seconds": AfkState.DEFAULT_CAP_HOURS * AfkState.SECONDS_PER_VICTORY,
			"victories_ready": 0,
			"remainder_seconds": 0,
			"seconds_to_next_victory": AfkState.SECONDS_PER_VICTORY,
			"is_capped": false,
			"exp_multiplier": eff_exp_mult,
			"base_exp_per_hour": base_exp_hr,
			"exp_per_hour": exp_hr,
			"aurum_per_hour": aurum_hr,
			"pending_exp": 0,
			"pending_aurum": 0,
		}

	var prog_info: Dictionary = afk_state.compute_progress(now_utc)
	var victories: int = int(prog_info["victories_ready"])

	var out: Dictionary = prog_info.duplicate()
	out["has_cleared_stage"] = true
	out["map_id"] = eff_map_id
	out["stage_number"] = eff_stage
	out["prestige_level"] = eff_prestige
	out["encounter"] = enc
	out["exp_multiplier"] = eff_exp_mult
	out["base_exp_per_hour"] = base_exp_hr
	out["exp_per_hour"] = exp_hr
	out["aurum_per_hour"] = aurum_hr
	out["pending_exp"] = victories * exp_hr
	out["pending_aurum"] = victories * aurum_hr
	return out


static func claim_rewards(
	afk_state: AfkState,
	team: Team,
	inventory: Inventory,
	registry: ItemRegistry,
	now_utc: int = -1,
	rng: RandomNumberGenerator = null,
	progress: WorldMapProgress = null,
	exp_multiplier_override: float = -1.0,
	extra_buff_bonus: float = 0.0,
	account_state: AccountState = null
) -> AfkClaimResult:
	var stage_info: Dictionary = resolve_effective_stage(afk_state, progress)
	if afk_state == null or stage_info.is_empty():
		return AfkClaimResult.new()
	var eff_map_id: String = str(stage_info.get("map_id", ""))
	var eff_stage: int = maxi(1, int(stage_info.get("stage_number", 1)))
	var eff_prestige: int = PrestigeScaling.clamp_prestige(int(stage_info.get("prestige_level", 0)))

	var resolved_now: int = now_utc if now_utc >= 0 else int(Time.get_unix_time_from_system())
	var pre_info: Dictionary = afk_state.compute_progress(resolved_now)
	if int(pre_info["victories_ready"]) <= 0:
		return AfkClaimResult.new({
			"map_id": eff_map_id,
			"stage_number": eff_stage,
			"prestige_level": eff_prestige,
			"remainder_seconds_preserved": int(pre_info.get("remainder_seconds", 0)),
		})

	var map_def: MapDefinition = MapDefinition.get_by_id(eff_map_id)
	if map_def == null:
		return AfkClaimResult.new()
	var exp_bonus_pct: float = LibraryResearchService.get_exp_bonus_pct(account_state)
	var aurum_bonus_pct: float = LibraryResearchService.get_aurum_bonus_pct(account_state)
	var drop_chance_bonus_pct: float = LibraryResearchService.get_drop_chance_bonus_pct(account_state)
	var encounter: StageEncounter = map_def.build_encounter(eff_stage, eff_prestige, exp_bonus_pct, aurum_bonus_pct, drop_chance_bonus_pct)
	var total_afk_sec: int = int(pre_info.get("elapsed_seconds", 0))
	var was_capped: bool = bool(pre_info.get("is_capped", false))
	var victories: int = afk_state.consume_claimed_victories(resolved_now)
	if victories <= 0:
		return AfkClaimResult.new({
			"map_id": eff_map_id,
			"stage_number": eff_stage,
			"prestige_level": eff_prestige,
			"remainder_seconds_preserved": afk_state.accumulated_seconds,
		})

	var exp_per_victory: int = compute_offline_exp_per_victory(
		encounter.exp_reward,
		exp_multiplier_override,
		extra_buff_bonus
	)
	var total_exp: int = victories * exp_per_victory
	var total_aurum: int = victories * encounter.aurum_reward

	var skill_exp_gains: Dictionary = {}
	if team != null:
		for member: Member in team.active_members:
			if member == null or member.character == null:
				continue
			var ch: Character = member.character
			var char_level_before: int = ch.progression.level if ch.progression != null else 1
			if ch.progression != null and total_exp > 0:
				ch.progression.add_experience(total_exp)
			var per_vic_skill_exp: int = SkillProgression.compute_offline_skill_exp_per_victory(
				char_level_before,
				encounter.recommended_level,
				exp_multiplier_override,
				extra_buff_bonus
			)
			var total_skill_exp: int = victories * per_vic_skill_exp
			var deltas: Array[Dictionary] = ch.add_experience_to_equipped_skills(total_skill_exp)
			skill_exp_gains[ch.id] = {
				"character_id": ch.id,
				"skill_exp_per_skill": total_skill_exp,
				"skills": deltas,
			}

	if inventory != null and inventory.wallet != null and total_aurum > 0:
		inventory.wallet.try_add_aurum(total_aurum)

	var combined_pairs: Array[ItemQuantityPair] = []
	var recruited_chars: Array[Character] = []
	var newly_discovered_rune_ids: Array[String] = []
	var merged_stackables: Dictionary = {}
	var runes_unlocked: bool = (account_state == null or LibraryFeatureService.is_feature_unlocked(account_state, LibraryFeatureService.FEATURE_RUNES))
	if encounter.drop_table != null:
		for _v: int in range(victories):
			var single_drops: Array[ItemQuantityPair] = []
			if registry != null:
				single_drops = encounter.drop_table.roll_drops(
					registry,
					encounter.map_tier,
					encounter.stage_number,
					encounter.is_boss_stage,
					rng,
					encounter.map_stage_count,
					encounter.prestige_level
				)
				var mat_chance_drops: Array[ItemQuantityPair] = encounter.drop_table.roll_material_chance_drops(
					registry,
					encounter.stage_number,
					encounter.is_boss_stage,
					rng,
					encounter.prestige_level,
					drop_chance_bonus_pct
				)
				for md: ItemQuantityPair in mat_chance_drops:
					single_drops.append(md)
			if runes_unlocked:
				var rune_drops: Array[ItemQuantityPair] = encounter.drop_table.roll_rune_drops(
					registry,
					encounter.stage_number,
					encounter.is_boss_stage,
					rng,
					encounter.prestige_level,
					drop_chance_bonus_pct
				)
				for rd: ItemQuantityPair in rune_drops:
					single_drops.append(rd)
			for pair: ItemQuantityPair in single_drops:
				if pair == null or pair.item == null or pair.quantity <= 0:
					continue
				if pair.item.definition.is_stackable():
					var rarity_num: int = int(pair.item.rarity.rarity_type) if pair.item.rarity != null else int(ItemEnums.RarityType.COMMON)
					var merge_key: String = "%s:%d" % [pair.item.definition.id, rarity_num]
					if merged_stackables.has(merge_key):
						var existing: ItemQuantityPair = merged_stackables[merge_key] as ItemQuantityPair
						existing.quantity += pair.quantity
					else:
						var cloned_pair: ItemQuantityPair = ItemQuantityPair.new(pair.item, pair.quantity)
						merged_stackables[merge_key] = cloned_pair
						combined_pairs.append(cloned_pair)
				else:
					combined_pairs.append(pair)
			var dropped_chars: Array[Character] = encounter.drop_table.roll_character_drops(
				encounter.stage_number,
				encounter.is_boss_stage,
				rng,
				encounter.map_tier,
				registry,
				encounter.map_stage_count,
				encounter.prestige_level,
				drop_chance_bonus_pct
			)
			for dropped_ch: Character in dropped_chars:
				if dropped_ch == null:
					continue
				if team != null:
					team.add_character(dropped_ch)
				recruited_chars.append(dropped_ch)

	var granted_stacks: Array[ItemStack] = []
	var overflow_count: int = 0
	for pair: ItemQuantityPair in combined_pairs:
		if inventory != null:
			var add_res: DomainResult = inventory.try_add_item(pair, true)
			if add_res.is_failure():
				overflow_count += 1
				continue
		if pair.item is RuneItem and progress != null and pair.item.definition != null:
			var rune_id: String = pair.item.definition.id
			if progress.mark_rune_discovered(rune_id) and not newly_discovered_rune_ids.has(rune_id):
				newly_discovered_rune_ids.append(rune_id)
		var st: ItemStack = EquipmentStack.new(pair.item as Equipment) if pair.item is Equipment else ItemStack.new(pair.item, pair.quantity)
		granted_stacks.append(st)

	return AfkClaimResult.new({
		"victories_claimed": victories,
		"map_id": eff_map_id,
		"stage_number": eff_stage,
		"prestige_level": eff_prestige,
		"elapsed_seconds_consumed": victories * AfkState.SECONDS_PER_VICTORY,
		"remainder_seconds_preserved": afk_state.accumulated_seconds,
		"total_afk_seconds": total_afk_sec,
		"was_capped": was_capped,
		"exp_awarded": total_exp,
		"aurum_awarded": total_aurum,
		"dropped_pairs": combined_pairs,
		"granted_stacks": granted_stacks,
		"recruited_characters": recruited_chars,
		"inventory_overflow_count": overflow_count,
		"skill_exp_gains": skill_exp_gains,
		"newly_discovered_rune_ids": newly_discovered_rune_ids,
	})


static func begin_offline_at_current_stage(
	afk_state: AfkState,
	progress: WorldMapProgress,
	team: Team,
	inventory: Inventory,
	registry: ItemRegistry,
	now_utc: int = -1,
	rng: RandomNumberGenerator = null,
	account_state: AccountState = null
) -> Dictionary:
	if afk_state == null:
		return {"ok": false, "auto_claim": null}
	if afk_state.is_away:
		return {"ok": true, "auto_claim": null}

	var cur_info: Dictionary = _resolve_current_progress_stage(progress)
	if cur_info.is_empty():
		return {"ok": false, "auto_claim": null}

	var cur_map_id: String = str(cur_info["map_id"])
	var cur_stage: int = int(cur_info["stage_number"])
	var cur_prestige: int = PrestigeScaling.clamp_prestige(int(cur_info.get("prestige_level", 0)))
	var resolved_now: int = now_utc if now_utc >= 0 else int(Time.get_unix_time_from_system())

	var auto_claim_res: AfkClaimResult = null
	if (
		afk_state.accumulated_seconds >= AfkState.SECONDS_PER_VICTORY
		and not afk_state.target_map_id.is_empty()
		and (
			afk_state.target_map_id != cur_map_id
			or afk_state.target_stage != cur_stage
			or afk_state.target_prestige != cur_prestige
		)
	):
		auto_claim_res = claim_rewards(afk_state, team, inventory, registry, resolved_now, rng, progress, -1.0, 0.0, account_state)

	var ok: bool = afk_state.begin_offline_session(cur_map_id, cur_stage, resolved_now, cur_prestige)
	return {"ok": ok, "auto_claim": auto_claim_res}
