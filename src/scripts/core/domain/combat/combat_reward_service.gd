class_name CombatRewardService
extends RefCounted

## Settles victory progression, hero EXP, wallet Aurum, ItemRegistry stage drops, and first-clear rewards cleanly.


static func settle_victory(
	encounter: StageEncounter,
	team: Team,
	inventory: Inventory,
	registry: ItemRegistry,
	progress: WorldMapProgress,
	rng: RandomNumberGenerator = null,
	turns_taken: int = 0,
	account_state: AccountState = null
) -> CombatResult:
	if encounter == null:
		return CombatResult.new({"outcome": CombatResult.Outcome.VICTORY, "turns_taken": turns_taken})

	var prev_best_prestige: int = (
		progress.get_highest_cleared_prestige(encounter.map_id, encounter.stage_number)
		if (progress != null and not encounter.map_id.is_empty())
		else -1
	)
	var was_first_clear: bool = false
	if progress != null and not encounter.map_id.is_empty():
		if encounter.prestige_level == 0:
			was_first_clear = not progress.is_stage_cleared(encounter.map_id, encounter.stage_number)
		else:
			was_first_clear = (
				PrestigeScaling.is_milestone_prestige(encounter.prestige_level)
				and encounter.prestige_level > prev_best_prestige
			)
	if progress != null:
		progress.mark_stage_prestige_cleared(encounter.map_id, encounter.stage_number, encounter.prestige_level)

	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	var exp_bonus_pct: float = LibraryResearchService.get_exp_bonus_pct(account_state) if account_state != null else encounter.exp_bonus_pct
	var aurum_bonus_pct: float = LibraryResearchService.get_aurum_bonus_pct(account_state) if account_state != null else encounter.aurum_bonus_pct
	var awarded_exp: int = encounter.compute_exp_reward_for_bonus(exp_bonus_pct)
	var awarded_aurum: int = encounter.compute_aurum_reward_for_bonus(aurum_bonus_pct)

	var skill_exp_gains: Dictionary = {}
	if team != null:
		for member: Member in team.active_members:
			if member == null or member.character == null:
				continue
			var ch: Character = member.character
			var char_level_before: int = ch.progression.level if ch.progression != null else 1
			if ch.progression != null and awarded_exp > 0:
				ch.progression.add_experience(awarded_exp)
			var skill_exp: int = SkillProgression.compute_victory_skill_exp(char_level_before, encounter.recommended_level)
			var deltas: Array[Dictionary] = ch.add_experience_to_equipped_skills(skill_exp)
			skill_exp_gains[ch.id] = {
				"character_id": ch.id,
				"skill_exp_per_skill": skill_exp,
				"skills": deltas,
			}

	if inventory != null and inventory.wallet != null and awarded_aurum > 0:
		inventory.wallet.try_add_aurum(awarded_aurum)

	var rolled_pairs: Array[ItemQuantityPair] = []
	var granted_stacks: Array[ItemStack] = []
	var recruited_chars: Array[Character] = []
	var newly_discovered_rune_ids: Array[String] = []
	var overflow_count: int = 0

	var runes_unlocked: bool = (account_state == null or LibraryFeatureService.is_feature_unlocked(account_state, LibraryFeatureService.FEATURE_RUNES))
	var drop_chance_bonus_pct: float = LibraryResearchService.get_drop_chance_bonus_pct(account_state) if account_state != null else encounter.drop_chance_bonus_pct
	if encounter.drop_table != null:
		if registry != null:
			rolled_pairs = encounter.drop_table.roll_drops(
				registry,
				encounter.map_tier,
				encounter.stage_number,
				encounter.is_boss_stage,
				local_rng,
				encounter.map_stage_count,
				encounter.prestige_level
			)
			var mat_chance_pairs: Array[ItemQuantityPair] = encounter.drop_table.roll_material_chance_drops(
				registry,
				encounter.stage_number,
				encounter.is_boss_stage,
				local_rng,
				encounter.prestige_level,
				drop_chance_bonus_pct
			)
			for mp: ItemQuantityPair in mat_chance_pairs:
				rolled_pairs.append(mp)
		if runes_unlocked:
			var rune_pairs: Array[ItemQuantityPair] = encounter.drop_table.roll_rune_drops(
				registry,
				encounter.stage_number,
				encounter.is_boss_stage,
				local_rng,
				encounter.prestige_level,
				drop_chance_bonus_pct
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
			local_rng,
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

	var first_clear_aurum: int = 0
	var first_clear_mastery_exp: int = 0
	var first_clear_granted_stacks: Array[ItemStack] = []
	var first_clear_recruited_chars: Array[Character] = []

	if was_first_clear and not encounter.first_clear_rewards.is_empty():
		var fc: Dictionary = encounter.first_clear_rewards
		first_clear_aurum = maxi(0, int(fc.get("aurum", 0)))
		if first_clear_aurum > 0 and inventory != null and inventory.wallet != null:
			inventory.wallet.try_add_aurum(first_clear_aurum)

		first_clear_mastery_exp = maxi(0, int(fc.get("mastery_exp", 0)))
		if first_clear_mastery_exp > 0 and account_state != null:
			account_state.add_mastery_exp(first_clear_mastery_exp)

		var raw_fc_items: Variant = fc.get("items", [])
		if raw_fc_items is Array and registry != null:
			for raw_item_entry: Variant in raw_fc_items as Array:
				if not (raw_item_entry is Dictionary):
					continue
				var item_entry: Dictionary = raw_item_entry as Dictionary
				var item_id: String = str(item_entry.get("item_id", "")).strip_edges()
				var def: ItemDefinition = registry.get_definition(item_id)
				if def == null:
					continue
				var qty: int = maxi(1, int(item_entry.get("quantity", 1)))
				var rarity_type: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
					item_entry.get("rarity", ItemEnums.RarityType.COMMON),
					ItemEnums.RarityType.COMMON
				)
				if def.is_stackable():
					var clamped_qty: int = clampi(qty, 1, def.max_stack_size)
					var stack_item: Item = registry.create_item_from_record(
						GameConfig.generate_id(),
						item_id,
						rarity_type,
						{}
					)
					if stack_item == null:
						continue
					var s_pair: ItemQuantityPair = ItemQuantityPair.new(stack_item, clamped_qty)
					if inventory != null:
						var s_res: DomainResult = inventory.try_add_item(s_pair, true)
						if s_res.is_failure():
							overflow_count += 1
							continue
					first_clear_granted_stacks.append(ItemStack.new(stack_item, clamped_qty))
				else:
					for _i: int in range(qty):
						var payload: Dictionary = {}
						if def is EquipmentDefinition:
							var offsets: Dictionary = StatRollService.roll_equipment_stat_offsets(
								def as EquipmentDefinition,
								rarity_type,
								local_rng
							)
							if not offsets.is_empty():
								payload["_rolls"] = offsets
						var eq_item: Item = registry.create_item_from_record(
							GameConfig.generate_id(),
							item_id,
							rarity_type,
							payload
						)
						if eq_item == null:
							continue
						var e_pair: ItemQuantityPair = ItemQuantityPair.new(eq_item, 1)
						if inventory != null:
							var e_res: DomainResult = inventory.try_add_item(e_pair, true)
							if e_res.is_failure():
								overflow_count += 1
								continue
						var e_stack: ItemStack = EquipmentStack.new(eq_item as Equipment) if eq_item is Equipment else ItemStack.new(eq_item, 1)
						first_clear_granted_stacks.append(e_stack)

		var raw_fc_runes: Variant = fc.get("runes", [])
		if runes_unlocked and raw_fc_runes is Array and registry != null:
			for raw_rune_entry: Variant in raw_fc_runes as Array:
				if not (raw_rune_entry is Dictionary):
					continue
				var rune_entry: Dictionary = raw_rune_entry as Dictionary
				var rune_id: String = str(rune_entry.get("rune_id", "")).strip_edges()
				if rune_id.is_empty() or not registry.has_definition(rune_id):
					continue
				var rune_qty: int = maxi(1, int(rune_entry.get("quantity", 1)))
				var rune_rarity: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
					rune_entry.get("rarity", ItemEnums.RarityType.COMMON),
					ItemEnums.RarityType.COMMON
				)
				for _ri: int in range(rune_qty):
					var rune_item: Item = registry.create_item_from_record(
						GameConfig.generate_id(),
						rune_id,
						rune_rarity,
						{}
					)
					if rune_item == null:
						continue
					var r_pair: ItemQuantityPair = ItemQuantityPair.new(rune_item, 1)
					if inventory != null:
						var r_res: DomainResult = inventory.try_add_item(r_pair, true)
						if r_res.is_failure():
							overflow_count += 1
							continue
					if progress != null and progress.mark_rune_discovered(rune_id) and not newly_discovered_rune_ids.has(rune_id):
						newly_discovered_rune_ids.append(rune_id)
					first_clear_granted_stacks.append(ItemStack.new(rune_item, 1))

		var raw_fc_chars: Variant = fc.get("characters", [])
		if raw_fc_chars is Array:
			for raw_char_entry: Variant in raw_fc_chars as Array:
				if not (raw_char_entry is Dictionary):
					continue
				var char_entry: Dictionary = raw_char_entry as Dictionary
				var class_id: String = ClassVisualProfile.normalize_class_id(str(char_entry.get("class_id", "ranger")))
				var char_rarity_type: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
					char_entry.get("rarity", ItemEnums.RarityType.COMMON),
					ItemEnums.RarityType.COMMON
				)
				var resolved_rarity: Rarity = registry.get_rarity(char_rarity_type) if registry != null else null
				if resolved_rarity == null:
					resolved_rarity = Rarity.get_default(char_rarity_type)
				var start_exp: int = maxi(0, int(char_entry.get("starting_experience", 0)))
				var char_name: String = str(char_entry.get("name", "")).strip_edges()
				if char_name.is_empty():
					var raw_pool: Variant = CharacterDropEntry.DEFAULT_NAMES_BY_CLASS.get(class_id, ["Hero"])
					var name_pool: Array[String] = []
					if raw_pool is Array:
						for n_var: Variant in raw_pool as Array:
							name_pool.append(str(n_var))
					if name_pool.is_empty():
						name_pool.append(class_id.capitalize())
					char_name = name_pool[local_rng.randi_range(0, name_pool.size() - 1)]
				var new_ch: Character = Character.create_rolled(class_id, char_name, local_rng, start_exp, null, resolved_rarity)
				if new_ch == null:
					continue
				if team != null:
					team.add_character(new_ch)
				first_clear_recruited_chars.append(new_ch)

	return CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": encounter.map_id,
		"stage_number": encounter.stage_number,
		"prestige_level": encounter.prestige_level,
		"turns_taken": turns_taken,
		"exp_awarded": awarded_exp,
		"aurum_awarded": awarded_aurum + first_clear_aurum,
		"dropped_pairs": rolled_pairs,
		"granted_stacks": granted_stacks,
		"recruited_characters": recruited_chars,
		"inventory_overflow_count": overflow_count,
		"skill_exp_gains": skill_exp_gains,
		"newly_discovered_rune_ids": newly_discovered_rune_ids,
		"was_first_clear": was_first_clear,
		"first_clear_aurum_awarded": first_clear_aurum,
		"first_clear_mastery_exp_awarded": first_clear_mastery_exp,
		"first_clear_granted_stacks": first_clear_granted_stacks,
		"first_clear_recruited_characters": first_clear_recruited_chars,
	})
