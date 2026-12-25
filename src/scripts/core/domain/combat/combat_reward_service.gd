class_name CombatRewardService
extends RefCounted

## Settles victory progression, hero EXP, wallet Aurum, and ItemRegistry stage drops cleanly.


static func settle_victory(
	encounter: StageEncounter,
	team: Team,
	inventory: Inventory,
	registry: ItemRegistry,
	progress: WorldMapProgress,
	rng: RandomNumberGenerator = null,
	turns_taken: int = 0
) -> CombatResult:
	if encounter == null:
		return CombatResult.new({"outcome": CombatResult.Outcome.VICTORY, "turns_taken": turns_taken})

	if progress != null:
		progress.mark_stage_cleared(encounter.map_id, encounter.stage_number)

	var skill_exp_gains: Dictionary = {}
	if team != null:
		for member: Member in team.active_members:
			if member == null or member.character == null:
				continue
			var ch: Character = member.character
			var char_level_before: int = ch.progression.level if ch.progression != null else 1
			if ch.progression != null and encounter.exp_reward > 0:
				ch.progression.add_experience(encounter.exp_reward)
			var skill_exp: int = SkillProgression.compute_victory_skill_exp(char_level_before, encounter.recommended_level)
			var deltas: Array[Dictionary] = ch.add_experience_to_equipped_skills(skill_exp)
			skill_exp_gains[ch.id] = {
				"character_id": ch.id,
				"skill_exp_per_skill": skill_exp,
				"skills": deltas,
			}

	if inventory != null and inventory.wallet != null and encounter.aurum_reward > 0:
		inventory.wallet.try_add_aurum(encounter.aurum_reward)

	var rolled_pairs: Array[ItemQuantityPair] = []
	var granted_stacks: Array[ItemStack] = []
	var recruited_chars: Array[Character] = []
	var newly_discovered_rune_ids: Array[String] = []
	var overflow_count: int = 0

	if encounter.drop_table != null:
		if registry != null:
			rolled_pairs = encounter.drop_table.roll_drops(
				registry,
				encounter.map_tier,
				encounter.stage_number,
				encounter.is_boss_stage,
				rng
			)
		var rune_pairs: Array[ItemQuantityPair] = encounter.drop_table.roll_rune_drops(
			registry,
			encounter.stage_number,
			encounter.is_boss_stage,
			rng
		)
		for rp: ItemQuantityPair in rune_pairs:
			rolled_pairs.append(rp)
		for pair: ItemQuantityPair in rolled_pairs:
			if pair == null or pair.item == null or pair.quantity <= 0:
				continue
			if inventory != null:
				var add_res: DomainResult = inventory.try_add_item(pair, true)
				if add_res.is_failure():
					overflow_count += 1
					continue
			if pair.item is RuneItem and progress != null and pair.item.definition != null:
				var rune_id: String = pair.item.definition.id
				if progress.mark_rune_discovered(rune_id) and not newly_discovered_rune_ids.has(rune_id):
					newly_discovered_rune_ids.append(rune_id)
			var stack_obj: ItemStack = EquipmentStack.new(pair.item as Equipment) if pair.item is Equipment else ItemStack.new(pair.item, pair.quantity)
			granted_stacks.append(stack_obj)
		var dropped_chars: Array[Character] = encounter.drop_table.roll_character_drops(
			encounter.stage_number,
			encounter.is_boss_stage,
			rng,
			encounter.map_tier,
			registry
		)
		for dropped_ch: Character in dropped_chars:
			if dropped_ch == null:
				continue
			if team != null:
				team.add_character(dropped_ch)
			recruited_chars.append(dropped_ch)

	return CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": encounter.map_id,
		"stage_number": encounter.stage_number,
		"turns_taken": turns_taken,
		"exp_awarded": encounter.exp_reward,
		"aurum_awarded": encounter.aurum_reward,
		"dropped_pairs": rolled_pairs,
		"granted_stacks": granted_stacks,
		"recruited_characters": recruited_chars,
		"inventory_overflow_count": overflow_count,
		"skill_exp_gains": skill_exp_gains,
		"newly_discovered_rune_ids": newly_discovered_rune_ids,
	})
