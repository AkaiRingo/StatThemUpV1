class_name SkillTreeService
extends RefCounted

## Handles skill tree node state evaluation, unlocks with auto-equip & exclusive Lv. 25 branches,
## and Library Tab C skill tree resets with safe rune returns and frozen skill-EXP preservation.

enum NodeState {
	UNLOCKED = 0,
	AVAILABLE = 1,
	LOCKED = 2,
	EXCLUDED = 3,
}

const ERROR_INVALID_INPUT: String = "SkillTree.InvalidInput"
const ERROR_ALREADY_UNLOCKED: String = "SkillTree.AlreadyUnlocked"
const ERROR_EXCLUDED: String = "SkillTree.Excluded"
const ERROR_LEVEL_TOO_LOW: String = "SkillTree.LevelTooLow"
const ERROR_PREREQ_MISSING: String = "SkillTree.PrereqMissing"
const ERROR_NO_SKILL_POINTS: String = "SkillTree.NoSkillPoints"
const ERROR_NOTHING_TO_RESET: String = "SkillTree.NothingToReset"
const ERROR_INVENTORY_FULL: String = "SkillTree.InventoryFull"
const ERROR_INSUFFICIENT_AURUM: String = "SkillTree.InsufficientAurum"


static func get_node_state(character: Character, node: SkillTreeNodeDefinition) -> Dictionary:
	if character == null or node == null:
		return {
			"state": NodeState.LOCKED,
			"can_unlock": false,
			"reason_code": ERROR_INVALID_INPUT,
			"reason_text": "",
			"is_specialization_entry": false,
			"required_level": 1,
		}

	if character.is_skill_node_unlocked(node.id):
		return {
			"state": NodeState.UNLOCKED,
			"can_unlock": false,
			"reason_code": ERROR_ALREADY_UNLOCKED,
			"reason_text": str(TranslationServer.translate("SKILLTREE_STATE_UNLOCKED")),
			"is_specialization_entry": false,
			"required_level": node.get_effective_min_level(),
		}

	var chosen_branch: String = ""
	if node.is_exclusive():
		chosen_branch = character.get_chosen_specialization_branch_id(node.exclusive_group_id)
		if not chosen_branch.is_empty() and chosen_branch != node.exclusive_branch_id:
			return {
				"state": NodeState.EXCLUDED,
				"can_unlock": false,
				"reason_code": ERROR_EXCLUDED,
				"reason_text": str(TranslationServer.translate("SKILLTREE_REASON_EXCLUDED")),
				"is_specialization_entry": false,
				"required_level": node.get_effective_min_level(),
			}

	var is_spec_entry: bool = node.is_exclusive() and chosen_branch.is_empty()
	var req_lvl: int = node.get_effective_min_level()
	var char_lvl: int = character.progression.level if character.progression != null else 1
	if char_lvl < req_lvl:
		return {
			"state": NodeState.LOCKED,
			"can_unlock": false,
			"reason_code": ERROR_LEVEL_TOO_LOW,
			"reason_text": str(TranslationServer.translate("SKILLTREE_REASON_LEVEL_FMT")) % req_lvl,
			"is_specialization_entry": is_spec_entry,
			"required_level": req_lvl,
		}

	if not node.prerequisite_node_ids.is_empty():
		var any_prereq_unlocked: bool = false
		for prereq_id: String in node.prerequisite_node_ids:
			if character.is_skill_node_unlocked(prereq_id):
				any_prereq_unlocked = true
				break
		if not any_prereq_unlocked:
			return {
				"state": NodeState.LOCKED,
				"can_unlock": false,
				"reason_code": ERROR_PREREQ_MISSING,
				"reason_text": str(TranslationServer.translate("SKILLTREE_REASON_PREREQ")),
				"is_specialization_entry": is_spec_entry,
				"required_level": req_lvl,
			}

	if character.get_available_skill_points() < 1:
		return {
			"state": NodeState.LOCKED,
			"can_unlock": false,
			"reason_code": ERROR_NO_SKILL_POINTS,
			"reason_text": str(TranslationServer.translate("SKILLTREE_REASON_NO_POINTS")),
			"is_specialization_entry": is_spec_entry,
			"required_level": req_lvl,
		}

	return {
		"state": NodeState.AVAILABLE,
		"can_unlock": true,
		"reason_code": "",
		"reason_text": str(TranslationServer.translate("SKILLTREE_STATE_AVAILABLE")),
		"is_specialization_entry": is_spec_entry,
		"required_level": req_lvl,
	}


static func try_unlock_node(character: Character, node_id: String) -> DomainResult:
	if character == null or node_id.strip_edges().is_empty():
		return DomainResult.fail(ERROR_INVALID_INPUT, str(TranslationServer.translate("SKILLTREE_REASON_PREREQ")))
	var tree: SkillTreeDefinition = character.get_skill_tree()
	var node: SkillTreeNodeDefinition = tree.get_node_by_id(node_id) if tree != null else null
	if node == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, str(TranslationServer.translate("SKILLTREE_REASON_PREREQ")))

	var state_info: Dictionary = get_node_state(character, node)
	if not bool(state_info["can_unlock"]):
		return DomainResult.fail(str(state_info["reason_code"]), str(state_info["reason_text"]))

	var res: Dictionary = character.unlock_skill_node_internal(node.id, true, true)
	if not bool(res.get("ok", false)):
		return DomainResult.fail(ERROR_ALREADY_UNLOCKED, str(TranslationServer.translate("SKILLTREE_STATE_UNLOCKED")))

	return DomainResult.ok({
		"node": node,
		"auto_equipped_active": str(res.get("auto_equipped_active", "")),
		"auto_equipped_passive": str(res.get("auto_equipped_passive", "")),
		"chosen_branch_id": character.get_chosen_specialization_branch_id(node.exclusive_group_id) if node.is_exclusive() else "",
	})


static func compute_tree_reset_aurum_cost(spent_points: int) -> int:
	if spent_points <= 0:
		return 0
	return GameConfiguration.get_skill_tree_reset_base_aurum() + spent_points * GameConfiguration.get_skill_tree_reset_aurum_per_point()


static func build_all_socketed_rune_return_pairs(
	character: Character,
	registry: ItemRegistry = null
) -> Array[ItemQuantityPair]:
	var out: Array[ItemQuantityPair] = []
	if character == null:
		return out
	var all_runes: Dictionary = character.get_all_skill_runes()
	if all_runes.is_empty():
		return out

	var resolved_reg: ItemRegistry = _resolve_registry(registry)
	var grouped: Dictionary = {}
	var ordered_keys: Array[String] = []
	var skill_ids: Array[String] = []
	for raw_sid: Variant in all_runes.keys():
		skill_ids.append(str(raw_sid))
	skill_ids.sort()

	for sid: String in skill_ids:
		var socketed: Dictionary = all_runes[sid] as Dictionary
		var slot_keys: Array[int] = []
		for raw_k: Variant in socketed.keys():
			slot_keys.append(int(raw_k))
		slot_keys.sort()

		for slot_idx: int in slot_keys:
			var entry: Dictionary = socketed[slot_idx] as Dictionary
			var rune_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
			var r_type: ItemEnums.RarityType = int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
			var rune_def: RuneDefinition = entry.get("definition", null) as RuneDefinition
			if rune_def == null:
				rune_def = SkillModifierResolver.resolve_rune_definition(rune_id, resolved_reg)
			if rune_def == null:
				continue
			var key: String = "%s:%d" % [rune_def.id, int(r_type)]
			if grouped.has(key):
				(grouped[key] as ItemQuantityPair).quantity += 1
			else:
				var rarity_obj: Rarity = _resolve_rarity(rune_def, r_type, resolved_reg)
				var rune_item: RuneItem = RuneItem.new(rune_def, rarity_obj, GameConfig.generate_id())
				grouped[key] = ItemQuantityPair.new(rune_item, 1)
				ordered_keys.append(key)

	for key: String in ordered_keys:
		out.append(grouped[key] as ItemQuantityPair)
	return out


static func preview_tree_reset(
	character: Character,
	inventory: Inventory,
	registry: ItemRegistry = null
) -> Dictionary:
	if character == null:
		return {
			"can_reset": false,
			"error_code": ERROR_INVALID_INPUT,
			"error_message": str(TranslationServer.translate("LIBRARY_TREE_RESET_NONE_HINT")),
			"spent_points": 0,
			"specialization_branch_id": "",
			"specialization_name": "",
			"aurum_cost": 0,
			"has_enough_aurum": false,
			"socketed_rune_count": 0,
			"has_inventory_space": true,
			"frozen_exp_skill_count": 0,
		}

	var spent_points: int = character.get_spent_skill_points()
	var branch_id: String = character.get_chosen_specialization_branch_id()
	var branch_name: String = character.get_chosen_specialization_name()
	var aurum_cost: int = compute_tree_reset_aurum_cost(spent_points)
	var return_pairs: Array[ItemQuantityPair] = build_all_socketed_rune_return_pairs(character, registry)
	var rune_count: int = character.get_total_socketed_rune_count()
	var has_space: bool = true
	if not return_pairs.is_empty():
		has_space = (inventory != null and inventory.has_space_for(return_pairs))
	var has_aurum: bool = (inventory != null and inventory.wallet != null and inventory.wallet.aurum >= aurum_cost)

	var exp_skill_count: int = 0
	var all_exp: Dictionary = character.get_all_skill_experience()
	for raw_k: Variant in all_exp.keys():
		if int(all_exp[raw_k]) > 0:
			exp_skill_count += 1

	var can_reset: bool = true
	var error_code: String = ""
	var error_message: String = ""
	if spent_points <= 0:
		can_reset = false
		error_code = ERROR_NOTHING_TO_RESET
		error_message = str(TranslationServer.translate("LIBRARY_TREE_RESET_NONE_HINT"))
	elif not has_space:
		can_reset = false
		error_code = ERROR_INVENTORY_FULL
		error_message = str(TranslationServer.translate("TOAST_LIBRARY_TREE_RESET_INV_FULL"))
	elif not has_aurum:
		can_reset = false
		error_code = ERROR_INSUFFICIENT_AURUM
		error_message = str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM"))

	return {
		"can_reset": can_reset,
		"error_code": error_code,
		"error_message": error_message,
		"spent_points": spent_points,
		"specialization_branch_id": branch_id,
		"specialization_name": branch_name,
		"aurum_cost": aurum_cost,
		"has_enough_aurum": has_aurum,
		"socketed_rune_count": rune_count,
		"has_inventory_space": has_space,
		"frozen_exp_skill_count": exp_skill_count,
	}


static func try_reset_tree(
	character: Character,
	inventory: Inventory,
	registry: ItemRegistry = null
) -> DomainResult:
	if character == null or inventory == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, str(TranslationServer.translate("LIBRARY_TREE_RESET_NONE_HINT")))

	var preview: Dictionary = preview_tree_reset(character, inventory, registry)
	if not bool(preview["can_reset"]):
		return DomainResult.fail(str(preview["error_code"]), str(preview["error_message"]))

	var return_pairs: Array[ItemQuantityPair] = build_all_socketed_rune_return_pairs(character, registry)
	var added_pairs: Array[ItemQuantityPair] = []
	if not return_pairs.is_empty():
		var add_res: DomainResult = inventory.try_add_items(return_pairs)
		if add_res.is_failure():
			return DomainResult.fail(ERROR_INVENTORY_FULL, str(TranslationServer.translate("TOAST_LIBRARY_TREE_RESET_INV_FULL")))
		added_pairs = return_pairs

	var aurum_cost: int = int(preview["aurum_cost"])
	if aurum_cost > 0:
		var pay_res: DomainResult = inventory.wallet.try_remove_aurum(aurum_cost)
		if pay_res.is_failure():
			for pair: ItemQuantityPair in added_pairs:
				inventory.try_remove_item(pair)
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	var all_runes: Dictionary = character.get_all_skill_runes()
	for raw_sid: Variant in all_runes.keys():
		var sid: String = str(raw_sid)
		var slot_map: Dictionary = all_runes[raw_sid] as Dictionary
		var slot_keys: Array[int] = []
		for raw_slot: Variant in slot_map.keys():
			slot_keys.append(int(raw_slot))
		for slot_idx: int in slot_keys:
			character.remove_socketed_rune(sid, slot_idx, false)

	var refunded_points: int = int(preview["spent_points"])
	var cleared_spec: String = str(preview["specialization_branch_id"])
	var returned_runes: int = int(preview["socketed_rune_count"])
	character.reset_skill_tree_internal(true)

	return DomainResult.ok({
		"refunded_points": refunded_points,
		"aurum_spent": aurum_cost,
		"returned_rune_count": returned_runes,
		"cleared_specialization": cleared_spec,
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
