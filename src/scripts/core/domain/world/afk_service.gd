class_name AfkService
extends RefCounted

## Orchestrates AFK reward previews, fixed cleared-stage target switching, and exact reward settlement.


static func find_highest_cleared_stage(progress: WorldMapProgress) -> Dictionary:
	if progress == null:
		return {}
	var maps: Array[MapDefinition] = MapDefinition.all_maps()
	for i: int in range(maps.size() - 1, -1, -1):
		var map_def: MapDefinition = maps[i]
		var cleared_stage: int = progress.get_highest_cleared_stage(map_def.id)
		if cleared_stage >= 1:
			return {
				"map_id": map_def.id,
				"stage_number": clampi(cleared_stage, 1, map_def.stage_count),
			}
	return {}


static func preview_rewards(afk_state: AfkState, now_utc: int = -1) -> Dictionary:
	if afk_state == null:
		return {
			"is_active": false,
			"map_id": "",
			"stage_number": 1,
			"encounter": null,
			"elapsed_seconds": 0,
			"cap_seconds": AfkState.DEFAULT_CAP_HOURS * AfkState.SECONDS_PER_VICTORY,
			"victories_ready": 0,
			"remainder_seconds": 0,
			"seconds_to_next_victory": AfkState.SECONDS_PER_VICTORY,
			"is_capped": false,
			"exp_per_hour": 0,
			"aurum_per_hour": 0,
			"pending_exp": 0,
			"pending_aurum": 0,
		}

	var prog_info: Dictionary = afk_state.compute_progress(now_utc)
	var map_def: MapDefinition = MapDefinition.get_by_id(afk_state.target_map_id) if bool(prog_info["is_active"]) else null
	var enc: StageEncounter = map_def.build_encounter(afk_state.target_stage) if map_def != null else null
	var exp_hr: int = enc.exp_reward if enc != null else 0
	var aurum_hr: int = enc.aurum_reward if enc != null else 0
	var victories: int = int(prog_info["victories_ready"])

	var out: Dictionary = prog_info.duplicate()
	out["map_id"] = afk_state.target_map_id
	out["stage_number"] = afk_state.target_stage
	out["encounter"] = enc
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
	rng: RandomNumberGenerator = null
) -> AfkClaimResult:
	if afk_state == null:
		return AfkClaimResult.new()

	var resolved_now: int = now_utc if now_utc >= 0 else int(Time.get_unix_time_from_system())
	var pre_info: Dictionary = afk_state.compute_progress(resolved_now)
	if not bool(pre_info["is_active"]) or int(pre_info["victories_ready"]) <= 0:
		return AfkClaimResult.new({
			"map_id": afk_state.target_map_id,
			"stage_number": afk_state.target_stage,
			"remainder_seconds_preserved": int(pre_info.get("remainder_seconds", 0)),
		})

	var map_def: MapDefinition = MapDefinition.get_by_id(afk_state.target_map_id)
	if map_def == null:
		return AfkClaimResult.new()
	var encounter: StageEncounter = map_def.build_encounter(afk_state.target_stage)
	var victories: int = afk_state.consume_claimed_victories(resolved_now)
	if victories <= 0:
		return AfkClaimResult.new({
			"map_id": afk_state.target_map_id,
			"stage_number": afk_state.target_stage,
			"remainder_seconds_preserved": afk_state.remainder_seconds,
		})

	var total_exp: int = victories * encounter.exp_reward
	var total_aurum: int = victories * encounter.aurum_reward

	if team != null and total_exp > 0:
		for member: Member in team.active_members:
			if member != null and member.character != null and member.character.progression != null:
				member.character.progression.add_experience(total_exp)

	if inventory != null and inventory.wallet != null and total_aurum > 0:
		inventory.wallet.try_add_aurum(total_aurum)

	var combined_pairs: Array[ItemQuantityPair] = []
	var merged_stackables: Dictionary = {}
	if encounter.drop_table != null and registry != null:
		for _v: int in range(victories):
			var single_drops: Array[ItemQuantityPair] = encounter.drop_table.roll_drops(
				registry,
				encounter.map_tier,
				encounter.stage_number,
				encounter.is_boss_stage,
				rng
			)
			for pair: ItemQuantityPair in single_drops:
				if pair == null or pair.item == null or pair.item.definition == null or pair.quantity <= 0:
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

	var granted_stacks: Array[ItemStack] = []
	var overflow_count: int = 0
	for pair: ItemQuantityPair in combined_pairs:
		if inventory != null:
			var add_res: DomainResult = inventory.try_add_item(pair)
			if add_res.is_failure():
				overflow_count += 1
				continue
		var st: ItemStack = EquipmentStack.new(pair.item as Equipment) if pair.item is Equipment else ItemStack.new(pair.item, pair.quantity)
		granted_stacks.append(st)

	return AfkClaimResult.new({
		"victories_claimed": victories,
		"map_id": afk_state.target_map_id,
		"stage_number": afk_state.target_stage,
		"elapsed_seconds_consumed": victories * AfkState.SECONDS_PER_VICTORY,
		"remainder_seconds_preserved": afk_state.remainder_seconds,
		"exp_awarded": total_exp,
		"aurum_awarded": total_aurum,
		"dropped_pairs": combined_pairs,
		"granted_stacks": granted_stacks,
		"inventory_overflow_count": overflow_count,
	})


static func switch_target_with_auto_claim(
	afk_state: AfkState,
	new_map_id: String,
	new_stage: int,
	progress: WorldMapProgress,
	team: Team,
	inventory: Inventory,
	registry: ItemRegistry,
	now_utc: int = -1,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if afk_state == null or progress == null or not progress.is_stage_cleared(new_map_id, new_stage):
		return {"ok": false, "auto_claim": null}

	var resolved_now: int = now_utc if now_utc >= 0 else int(Time.get_unix_time_from_system())
	var auto_claim_res: AfkClaimResult = null
	if afk_state.is_active and (afk_state.target_map_id != new_map_id or afk_state.target_stage != new_stage):
		var pre: Dictionary = afk_state.compute_progress(resolved_now)
		if int(pre["victories_ready"]) > 0:
			auto_claim_res = claim_rewards(afk_state, team, inventory, registry, resolved_now, rng)

	var ok: bool = afk_state.start_or_set_target(new_map_id, new_stage, progress, resolved_now)
	return {"ok": ok, "auto_claim": auto_claim_res}
