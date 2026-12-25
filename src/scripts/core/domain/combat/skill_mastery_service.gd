class_name SkillMasteryService
extends RefCounted

## Handles skill EXP resets (80% Mastery Essence refund, Aurum cost, safe rune return)
## and targeted Mastery Essence investment with Lv. 10 capping.

const ERROR_INVALID_INPUT: String = "SkillMastery.InvalidInput"
const ERROR_NOTHING_TO_EXTRACT: String = "SkillMastery.NothingToExtract"
const ERROR_INSUFFICIENT_AURUM: String = "SkillMastery.InsufficientAurum"
const ERROR_INVENTORY_FULL: String = "SkillMastery.InventoryFull"
const ERROR_SKILL_ALREADY_MAX: String = "SkillMastery.AlreadyMaxLevel"
const ERROR_INSUFFICIENT_POOL: String = "SkillMastery.InsufficientPool"
const ERROR_INVALID_AMOUNT: String = "SkillMastery.InvalidAmount"


static func compute_extracted_exp(total_skill_exp: int) -> int:
	return int(floor(float(maxi(0, total_skill_exp)) * GameConfiguration.get_skill_reset_refund_ratio()))


static func compute_reset_aurum_cost(extracted_exp: int) -> int:
	var min_cost: int = GameConfiguration.get_skill_reset_min_aurum_cost()
	var per_exp: float = GameConfiguration.get_skill_reset_aurum_per_exp()
	return maxi(min_cost, roundi(float(maxi(0, extracted_exp)) * per_exp))


static func build_socketed_rune_return_pairs(
	character: Character,
	skill_id: String,
	registry: ItemRegistry = null
) -> Array[ItemQuantityPair]:
	var out: Array[ItemQuantityPair] = []
	if character == null or skill_id.strip_edges().is_empty():
		return out

	var socketed: Dictionary = character.get_socketed_runes(skill_id)
	if socketed.is_empty():
		return out

	var resolved_reg: ItemRegistry = _resolve_registry(registry)
	var grouped: Dictionary = {}
	var ordered_keys: Array[String] = []
	var slot_keys: Array[int] = []
	for raw_k: Variant in socketed.keys():
		slot_keys.append(int(raw_k))
	slot_keys.sort()

	for slot_idx: int in slot_keys:
		var raw_entry: Variant = socketed.get(slot_idx, null)
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var rune_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
		var r_type: ItemEnums.RarityType = int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
		var rune_def: RuneDefinition = entry.get("definition", null) as RuneDefinition
		if rune_def == null:
			rune_def = SkillModifierResolver.resolve_rune_definition(rune_id, resolved_reg)
		if rune_def == null:
			continue

		var key: String = "%s:%d" % [rune_def.id, int(r_type)]
		if grouped.has(key):
			var existing: ItemQuantityPair = grouped[key] as ItemQuantityPair
			existing.quantity += 1
		else:
			var rarity_obj: Rarity = _resolve_rarity(rune_def, r_type, resolved_reg)
			var rune_item: RuneItem = RuneItem.new(rune_def, rarity_obj, GameConfig.generate_id())
			var pair: ItemQuantityPair = ItemQuantityPair.new(rune_item, 1)
			grouped[key] = pair
			ordered_keys.append(key)

	for key: String in ordered_keys:
		out.append(grouped[key] as ItemQuantityPair)
	return out


static func preview_skill_reset(
	character: Character,
	skill_id: String,
	inventory: Inventory,
	registry: ItemRegistry = null
) -> Dictionary:
	var sid: String = skill_id.strip_edges()
	if character == null or sid.is_empty():
		return {
			"can_reset": false,
			"error_code": ERROR_INVALID_INPUT,
			"error_message": str(TranslationServer.translate("LIBRARY_RESET_AT_MIN_HINT")),
			"current_exp": 0,
			"current_level": 1,
			"extracted_exp": 0,
			"lost_exp": 0,
			"aurum_cost": 0,
			"has_enough_aurum": false,
			"socketed_rune_count": 0,
			"has_inventory_space": true,
		}

	var current_exp: int = character.get_skill_experience(sid)
	var current_level: int = SkillProgression.get_level_for_xp(current_exp)
	var extracted_exp: int = compute_extracted_exp(current_exp)
	var lost_exp: int = maxi(0, current_exp - extracted_exp)
	var aurum_cost: int = compute_reset_aurum_cost(extracted_exp) if current_exp > 0 else 0
	var return_pairs: Array[ItemQuantityPair] = build_socketed_rune_return_pairs(character, sid, registry)
	var socketed_rune_count: int = character.get_socketed_rune_count(sid)
	var has_space: bool = true
	if not return_pairs.is_empty():
		has_space = (inventory != null and inventory.has_space_for(return_pairs))
	var has_aurum: bool = (inventory != null and inventory.wallet != null and inventory.wallet.aurum >= aurum_cost)

	var can_reset: bool = true
	var error_code: String = ""
	var error_message: String = ""
	if current_exp <= 0:
		can_reset = false
		error_code = ERROR_NOTHING_TO_EXTRACT
		error_message = str(TranslationServer.translate("LIBRARY_RESET_AT_MIN_HINT"))
	elif not has_space:
		can_reset = false
		error_code = ERROR_INVENTORY_FULL
		error_message = str(TranslationServer.translate("TOAST_LIBRARY_RESET_INVENTORY_FULL"))
	elif not has_aurum:
		can_reset = false
		error_code = ERROR_INSUFFICIENT_AURUM
		error_message = str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM"))

	return {
		"can_reset": can_reset,
		"error_code": error_code,
		"error_message": error_message,
		"current_exp": current_exp,
		"current_level": current_level,
		"extracted_exp": extracted_exp,
		"lost_exp": lost_exp,
		"aurum_cost": aurum_cost,
		"has_enough_aurum": has_aurum,
		"socketed_rune_count": socketed_rune_count,
		"has_inventory_space": has_space,
	}


static func try_reset_skill(
	character: Character,
	skill_id: String,
	inventory: Inventory,
	account_state: AccountState,
	registry: ItemRegistry = null
) -> DomainResult:
	var sid: String = skill_id.strip_edges()
	if character == null or sid.is_empty() or inventory == null or account_state == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, str(TranslationServer.translate("LIBRARY_RESET_AT_MIN_HINT")))

	var preview: Dictionary = preview_skill_reset(character, sid, inventory, registry)
	if not bool(preview["can_reset"]):
		return DomainResult.fail(str(preview["error_code"]), str(preview["error_message"]))

	var return_pairs: Array[ItemQuantityPair] = build_socketed_rune_return_pairs(character, sid, registry)
	var added_pairs: Array[ItemQuantityPair] = []
	if not return_pairs.is_empty():
		var add_res: DomainResult = inventory.try_add_items(return_pairs)
		if add_res.is_failure():
			return DomainResult.fail(ERROR_INVENTORY_FULL, str(TranslationServer.translate("TOAST_LIBRARY_RESET_INVENTORY_FULL")))
		added_pairs = return_pairs

	var aurum_cost: int = int(preview["aurum_cost"])
	if aurum_cost > 0:
		var pay_res: DomainResult = inventory.wallet.try_remove_aurum(aurum_cost)
		if pay_res.is_failure():
			for pair: ItemQuantityPair in added_pairs:
				inventory.try_remove_item(pair)
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	var socketed_keys: Array[int] = []
	for raw_slot: Variant in character.get_socketed_runes(sid).keys():
		socketed_keys.append(int(raw_slot))
	for slot_idx: int in socketed_keys:
		character.remove_socketed_rune(sid, slot_idx, false)

	var prev_exp: int = int(preview["current_exp"])
	var prev_level: int = int(preview["current_level"])
	var extracted_exp: int = int(preview["extracted_exp"])
	var lost_exp: int = int(preview["lost_exp"])
	var returned_count: int = int(preview["socketed_rune_count"])

	character.set_skill_experience(sid, 0, true)
	if extracted_exp > 0:
		account_state.add_mastery_exp(extracted_exp)

	return DomainResult.ok({
		"skill_id": sid,
		"previous_level": prev_level,
		"previous_exp": prev_exp,
		"extracted_exp": extracted_exp,
		"lost_exp": lost_exp,
		"aurum_spent": aurum_cost,
		"returned_rune_count": returned_count,
	})


static func get_remaining_exp_to_max(character: Character, skill_id: String) -> int:
	if character == null or skill_id.strip_edges().is_empty():
		return 0
	return maxi(0, SkillProgression.get_max_experience() - character.get_skill_experience(skill_id))


static func get_exp_needed_for_next_level(character: Character, skill_id: String) -> int:
	if character == null or skill_id.strip_edges().is_empty():
		return 0
	var cur_exp: int = character.get_skill_experience(skill_id)
	var cur_lvl: int = SkillProgression.get_level_for_xp(cur_exp)
	if cur_lvl >= SkillProgression.MAX_LEVEL:
		return 0
	return maxi(0, SkillProgression.get_xp_for_level(cur_lvl + 1) - cur_exp)


static func preview_invest_mastery(
	character: Character,
	skill_id: String,
	requested_amount: int,
	account_state: AccountState
) -> Dictionary:
	var sid: String = skill_id.strip_edges()
	if character == null or sid.is_empty() or account_state == null:
		return {
			"can_invest": false,
			"error_code": ERROR_INVALID_INPUT,
			"error_message": "",
			"pool_available": 0,
			"remaining_to_max": 0,
			"max_investable": 0,
			"effective_amount": 0,
			"exp_before": 0,
			"exp_after": 0,
			"level_before": 1,
			"level_after": 1,
			"unlocked_slots_before": 0,
			"unlocked_slots_after": 0,
			"newly_unlocked_slots": 0,
		}

	var exp_before: int = character.get_skill_experience(sid)
	var lvl_before: int = SkillProgression.get_level_for_xp(exp_before)
	var slots_before: int = SkillProgression.get_unlocked_rune_slot_count(lvl_before)
	var remaining_to_max: int = maxi(0, SkillProgression.get_max_experience() - exp_before)
	var pool_available: int = maxi(0, account_state.mastery_exp_pool)
	var max_investable: int = mini(remaining_to_max, pool_available)
	var effective_amount: int = mini(maxi(0, requested_amount), max_investable)
	var exp_after: int = exp_before + effective_amount
	var lvl_after: int = SkillProgression.get_level_for_xp(exp_after)
	var slots_after: int = SkillProgression.get_unlocked_rune_slot_count(lvl_after)

	var can_invest: bool = true
	var error_code: String = ""
	var error_message: String = ""
	if remaining_to_max <= 0:
		can_invest = false
		error_code = ERROR_SKILL_ALREADY_MAX
		error_message = str(TranslationServer.translate("SKILL_LEVEL_MAX_TAG"))
	elif pool_available <= 0:
		can_invest = false
		error_code = ERROR_INSUFFICIENT_POOL
		error_message = "Insufficient Mastery Essence."
	elif effective_amount <= 0:
		can_invest = false
		error_code = ERROR_INVALID_AMOUNT
		error_message = "Investment amount must be greater than zero."

	return {
		"can_invest": can_invest,
		"error_code": error_code,
		"error_message": error_message,
		"pool_available": pool_available,
		"remaining_to_max": remaining_to_max,
		"max_investable": max_investable,
		"effective_amount": effective_amount,
		"exp_before": exp_before,
		"exp_after": exp_after,
		"level_before": lvl_before,
		"level_after": lvl_after,
		"unlocked_slots_before": slots_before,
		"unlocked_slots_after": slots_after,
		"newly_unlocked_slots": maxi(0, slots_after - slots_before),
	}


static func try_invest_mastery(
	character: Character,
	skill_id: String,
	requested_amount: int,
	account_state: AccountState
) -> DomainResult:
	var preview: Dictionary = preview_invest_mastery(character, skill_id, requested_amount, account_state)
	if not bool(preview["can_invest"]):
		return DomainResult.fail(str(preview["error_code"]), str(preview["error_message"]))

	var effective_amount: int = int(preview["effective_amount"])
	var spend_res: DomainResult = account_state.spend_mastery_exp(effective_amount)
	if spend_res.is_failure():
		return spend_res

	var delta: Dictionary = character.add_skill_experience(skill_id, effective_amount, true)
	var lvl_before: int = int(delta["level_before"])
	var lvl_after: int = int(delta["level_after"])
	var slots_before: int = int(delta["unlocked_slots_before"])
	var slots_after: int = int(delta["unlocked_slots_after"])
	return DomainResult.ok({
		"skill_id": skill_id.strip_edges(),
		"invested_exp": effective_amount,
		"exp_before": int(delta["exp_before"]),
		"exp_after": int(delta["exp_after"]),
		"level_before": lvl_before,
		"level_after": lvl_after,
		"unlocked_slots_before": slots_before,
		"unlocked_slots_after": slots_after,
		"newly_unlocked_slots": maxi(0, slots_after - slots_before),
	})


static func _resolve_registry(registry: ItemRegistry) -> ItemRegistry:
	if registry != null:
		return registry
	if GameStateService.instance != null:
		return GameStateService.instance.get_registry()
	return null


static func _resolve_rarity(
	rune_def: RuneDefinition,
	rarity_type: ItemEnums.RarityType,
	registry: ItemRegistry
) -> Rarity:
	var rarity_obj: Rarity = null
	if rune_def != null and rune_def.rarity_profile != null:
		rarity_obj = rune_def.rarity_profile.get_rarity_by_type(rarity_type)
	if rarity_obj == null and registry != null:
		rarity_obj = registry.get_rarity(rarity_type)
	if rarity_obj == null:
		rarity_obj = Rarity.get_default(rarity_type)
	return rarity_obj
