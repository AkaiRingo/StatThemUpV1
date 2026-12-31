class_name LibraryResearchService
extends RefCounted

## Domain service handling Library research tree prerequisites, timed offline UTC slots,
## parallel execution, completion claiming, and safe inventory-checked cancellation refunds.

enum NodeState {
	LOCKED = 0,
	AVAILABLE = 1,
	IN_PROGRESS = 2,
	READY_TO_CLAIM = 3,
	COMPLETED = 4,
}

const ERROR_INVALID_INPUT: String = "LibraryResearch.InvalidInput"
const ERROR_ALREADY_COMPLETED: String = "LibraryResearch.AlreadyCompleted"
const ERROR_ALREADY_IN_PROGRESS: String = "LibraryResearch.AlreadyInProgress"
const ERROR_PREREQUISITES_NOT_MET: String = "LibraryResearch.PrerequisitesNotMet"
const ERROR_NO_FREE_SLOT: String = "LibraryResearch.NoFreeSlot"
const ERROR_INSUFFICIENT_AURUM: String = "LibraryResearch.InsufficientAurum"
const ERROR_INSUFFICIENT_MATERIALS: String = "LibraryResearch.InsufficientMaterials"
const ERROR_SLOT_NOT_FOUND: String = "LibraryResearch.SlotNotFound"
const ERROR_NOT_READY_TO_CLAIM: String = "LibraryResearch.NotReadyToClaim"
const ERROR_INVENTORY_FULL: String = "LibraryResearch.InventoryFull"


static func _resolve_state(state_or_account: Variant) -> LibraryResearchState:
	if state_or_account is LibraryResearchState:
		return state_or_account as LibraryResearchState
	if state_or_account is AccountState:
		return (state_or_account as AccountState).research_state
	return null


static func _resolve_now_utc(now_utc: int = -1) -> int:
	if now_utc >= 0:
		return now_utc
	return int(Time.get_unix_time_from_system())


static func get_max_concurrent_slots(_state_or_account: Variant = null) -> int:
	return GameConfiguration.get_library_base_research_slots()


static func is_node_completed(state_or_account: Variant, node_id: String) -> bool:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	return st != null and st.is_node_completed(node_id)


static func is_feature_unlocked(state_or_account: Variant, feature_id: String) -> bool:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return false
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_for_feature(feature_id)
	if node == null:
		return false
	return st.is_node_completed(node.id)


static func is_recipe_unlocked(state_or_account: Variant, recipe_id: String) -> bool:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return false
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_for_recipe(recipe_id)
	if node == null:
		return false
	return st.is_node_completed(node.id)


static func get_exp_bonus_pct(state_or_account: Variant) -> float:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return 0.0
	var total: float = 0.0
	for node: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		if node != null and st.is_node_completed(node.id):
			total += maxf(0.0, float(node.bonus_effects.get(LibraryResearchNodeDefinition.BONUS_EXP_PCT, 0.0)))
	return total


static func get_aurum_bonus_pct(state_or_account: Variant) -> float:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return 0.0
	var total: float = 0.0
	for node: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		if node != null and st.is_node_completed(node.id):
			total += maxf(0.0, float(node.bonus_effects.get(LibraryResearchNodeDefinition.BONUS_AURUM_PCT, 0.0)))
	return total


static func get_inventory_slot_bonus(state_or_account: Variant) -> int:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return 0
	var total: int = 0
	for node: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		if node != null and st.is_node_completed(node.id):
			total += maxi(0, int(node.bonus_effects.get(LibraryResearchNodeDefinition.BONUS_INVENTORY_SLOTS, 0)))
	return total


static func get_drop_chance_bonus_pct(state_or_account: Variant) -> float:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return 0.0
	var total: float = 0.0
	for node: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		if node != null and st.is_node_completed(node.id):
			total += maxf(0.0, float(node.bonus_effects.get(LibraryResearchNodeDefinition.BONUS_DROP_CHANCE_PCT, 0.0)))
	return total


static func apply_reward_bonus(base_amount: int, bonus_pct: float) -> int:
	if base_amount <= 0:
		return 0
	if bonus_pct <= 0.0:
		return base_amount
	return maxi(base_amount, int(round(float(base_amount) * (1.0 + bonus_pct))))


static func sync_inventory_capacity(inventory: Inventory, state_or_account: Variant) -> bool:
	if inventory == null:
		return false
	return inventory.set_bonus_size(get_inventory_slot_bonus(state_or_account))


static func get_remaining_seconds(slot_entry: Dictionary, now_utc: int = -1) -> int:
	if slot_entry.is_empty():
		return 0
	var started_at: int = maxi(0, int(slot_entry.get("started_at_utc", 0)))
	var dur: int = maxi(0, int(slot_entry.get("duration_seconds", 0)))
	var resolved_now: int = _resolve_now_utc(now_utc)
	return maxi(0, (started_at + dur) - resolved_now)


static func get_progress_ratio(slot_entry: Dictionary, now_utc: int = -1) -> float:
	if slot_entry.is_empty():
		return 0.0
	var dur: int = maxi(0, int(slot_entry.get("duration_seconds", 0)))
	if dur <= 0:
		return 1.0
	var remaining: int = get_remaining_seconds(slot_entry, now_utc)
	var elapsed: int = clampi(dur - remaining, 0, dur)
	return clampf(float(elapsed) / float(dur), 0.0, 1.0)


static func is_slot_ready_to_claim(slot_entry: Dictionary, now_utc: int = -1) -> bool:
	return not slot_entry.is_empty() and get_remaining_seconds(slot_entry, now_utc) <= 0


static func get_ready_to_claim_count(state_or_account: Variant, now_utc: int = -1) -> int:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return 0
	var resolved_now: int = _resolve_now_utc(now_utc)
	var count: int = 0
	for slot_idx: int in st.get_active_slot_indices():
		var entry: Dictionary = st.get_active_slot(slot_idx)
		if is_slot_ready_to_claim(entry, resolved_now):
			count += 1
	return count


static func has_ready_to_claim(state_or_account: Variant, now_utc: int = -1) -> bool:
	return get_ready_to_claim_count(state_or_account, now_utc) > 0


static func get_owned_material_quantity(
	inventory: Inventory,
	item_id: String,
	rarity_type: ItemEnums.RarityType
) -> int:
	if inventory == null or item_id.strip_edges().is_empty():
		return 0
	var total: int = 0
	var target_r: int = int(rarity_type)
	for s: ItemStack in inventory.stacks:
		if s == null or s.item == null or s.item.definition == null:
			continue
		if s.item.definition.id != item_id:
			continue
		var s_r: int = int(s.item.rarity.rarity_type) if s.item.rarity != null else int(ItemEnums.RarityType.COMMON)
		if s_r == target_r:
			total += s.quantity
	return total


static func _find_free_slot_index(state: LibraryResearchState) -> int:
	if state == null:
		return -1
	var max_slots: int = get_max_concurrent_slots(state)
	for idx: int in range(max_slots):
		if not state.active_slots.has(idx):
			return idx
	return -1


static func _build_material_pair(
	registry: ItemRegistry,
	item_id: String,
	rarity_type: ItemEnums.RarityType,
	quantity: int
) -> ItemQuantityPair:
	if registry == null or item_id.is_empty() or quantity <= 0:
		return null
	var item_obj: Item = registry.create_item_from_record(
		GameConfig.generate_id(),
		item_id,
		rarity_type,
		{}
	)
	if item_obj == null:
		return null
	return ItemQuantityPair.new(item_obj, quantity)


static func get_node_status(
	state_or_account: Variant,
	inventory: Inventory,
	node: LibraryResearchNodeDefinition,
	now_utc: int = -1,
	registry: ItemRegistry = null
) -> Dictionary:
	if node == null:
		return {
			"state": NodeState.LOCKED,
			"is_unlocked": false,
			"is_completed": false,
			"is_in_progress": false,
			"is_ready_to_claim": false,
			"slot_index": -1,
			"remaining_seconds": 0,
			"duration_seconds": 0,
			"progress_ratio": 0.0,
			"prereqs_met": false,
			"missing_prereqs": [] as Array[String],
			"has_free_slot": false,
			"has_enough_aurum": false,
			"has_enough_materials": false,
			"material_statuses": [] as Array[Dictionary],
			"can_unlock": false,
			"can_start": false,
			"can_claim": false,
			"can_cancel": false,
			"aurum_cost": 0,
			"error_message": "",
		}

	var st: LibraryResearchState = _resolve_state(state_or_account)
	var resolved_now: int = _resolve_now_utc(now_utc)
	var is_completed: bool = st != null and st.is_node_completed(node.id)
	var active_slot_idx: int = st.find_slot_index_for_node(node.id) if st != null else -1
	var active_entry: Dictionary = st.get_active_slot(active_slot_idx) if (st != null and active_slot_idx >= 0) else {}
	var is_active: bool = (active_slot_idx >= 0 and not active_entry.is_empty())
	var remaining: int = get_remaining_seconds(active_entry, resolved_now) if is_active else node.duration_seconds
	var is_ready: bool = is_active and remaining <= 0
	var prog_ratio: float = get_progress_ratio(active_entry, resolved_now) if is_active else (1.0 if is_completed else 0.0)

	var missing_prereqs: Array[String] = []
	for prereq_id: String in node.prerequisite_node_ids:
		if st == null or not st.is_node_completed(prereq_id):
			missing_prereqs.append(prereq_id)
	var prereqs_met: bool = missing_prereqs.is_empty()

	var aurum_cost: int = maxi(0, node.aurum_cost)
	var has_enough_aurum: bool = (aurum_cost <= 0) or (inventory != null and inventory.wallet != null and inventory.wallet.aurum >= aurum_cost)

	var normalized_mats: Array[Dictionary] = node.get_normalized_material_costs()
	var material_statuses: Array[Dictionary] = []
	var has_enough_materials: bool = true
	for mat_cost: Dictionary in normalized_mats:
		var item_id: String = str(mat_cost["item_id"])
		var req_qty: int = int(mat_cost["quantity"])
		var rarity_val: ItemEnums.RarityType = int(mat_cost["rarity"]) as ItemEnums.RarityType
		var def: ItemDefinition = registry.get_definition(item_id) if registry != null else null
		if def != null:
			var fixed_rt: int = def.get_fixed_rarity_type()
			if fixed_rt > 0:
				rarity_val = fixed_rt as ItemEnums.RarityType
		var owned_qty: int = get_owned_material_quantity(inventory, item_id, rarity_val)
		var satisfied: bool = owned_qty >= req_qty
		if not satisfied:
			has_enough_materials = false
		material_statuses.append({
			"item_id": item_id,
			"definition": def,
			"rarity": rarity_val,
			"required": req_qty,
			"owned": owned_qty,
			"satisfied": satisfied,
		})

	var has_free_slot: bool = node.is_instant() or (st != null and _find_free_slot_index(st) >= 0)

	var n_state: NodeState = NodeState.LOCKED
	var err_msg: String = ""
	if is_completed:
		n_state = NodeState.COMPLETED
	elif is_ready:
		n_state = NodeState.READY_TO_CLAIM
	elif is_active:
		n_state = NodeState.IN_PROGRESS
	elif prereqs_met:
		n_state = NodeState.AVAILABLE
		if not has_free_slot:
			err_msg = str(TranslationServer.translate("LIBRARY_RESEARCH_NO_SLOT_HINT"))
		elif not has_enough_materials:
			err_msg = str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT"))
		elif not has_enough_aurum:
			err_msg = str(TranslationServer.translate("LIBRARY_RESET_LOW_AURUM_HINT"))
	else:
		n_state = NodeState.LOCKED
		var names: Array[String] = []
		for pid: String in missing_prereqs:
			var p_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(pid)
			names.append(p_node.get_localized_name() if p_node != null else pid)
		err_msg = str(TranslationServer.translate("LIBRARY_NODE_PREREQ_HINT_FMT")) % ", ".join(names)

	var can_start: bool = (
		(not is_completed)
		and (not is_active)
		and prereqs_met
		and has_free_slot
		and has_enough_materials
		and has_enough_aurum
		and st != null
	)

	return {
		"state": n_state,
		"is_unlocked": is_completed,
		"is_completed": is_completed,
		"is_in_progress": is_active and not is_ready,
		"is_ready_to_claim": is_ready,
		"slot_index": active_slot_idx,
		"remaining_seconds": remaining,
		"duration_seconds": int(active_entry.get("duration_seconds", node.duration_seconds)) if is_active else node.duration_seconds,
		"progress_ratio": prog_ratio,
		"prereqs_met": prereqs_met,
		"missing_prereqs": missing_prereqs,
		"has_free_slot": has_free_slot,
		"has_enough_aurum": has_enough_aurum,
		"has_enough_materials": has_enough_materials,
		"material_statuses": material_statuses,
		"can_unlock": can_start,
		"can_start": can_start,
		"can_claim": is_ready,
		"can_cancel": is_active and not is_ready,
		"aurum_cost": aurum_cost,
		"error_message": err_msg,
	}


static func try_start_research(
	state_or_account: Variant,
	inventory: Inventory,
	registry: ItemRegistry,
	node_id: String,
	now_utc: int = -1
) -> DomainResult:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
	if st == null or node == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, "Invalid library research node or state.")
	if st.is_node_completed(node.id):
		return DomainResult.fail(ERROR_ALREADY_COMPLETED, str(TranslationServer.translate("LIBRARY_NODE_UNLOCKED_TAG")))
	if st.is_node_in_progress(node.id):
		return DomainResult.fail(ERROR_ALREADY_IN_PROGRESS, str(TranslationServer.translate("LIBRARY_RESEARCH_IN_PROGRESS_TAG")))

	for prereq_id: String in node.prerequisite_node_ids:
		if not st.is_node_completed(prereq_id):
			var p_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(prereq_id)
			var p_name: String = p_node.get_localized_name() if p_node != null else prereq_id
			return DomainResult.fail(ERROR_PREREQUISITES_NOT_MET, str(TranslationServer.translate("LIBRARY_NODE_PREREQ_HINT_FMT")) % p_name)

	var slot_idx: int = -1
	if not node.is_instant():
		slot_idx = _find_free_slot_index(st)
		if slot_idx < 0:
			return DomainResult.fail(ERROR_NO_FREE_SLOT, str(TranslationServer.translate("LIBRARY_RESEARCH_NO_SLOT_HINT")))

	var mat_costs: Array[Dictionary] = node.get_normalized_material_costs()
	var remove_pairs: Array[ItemQuantityPair] = []
	var paid_materials: Array[Dictionary] = []
	if not mat_costs.is_empty():
		if inventory == null or registry == null:
			return DomainResult.fail(ERROR_INSUFFICIENT_MATERIALS, str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT")))
		for mat_cost: Dictionary in mat_costs:
			var item_id: String = str(mat_cost["item_id"])
			var req_qty: int = int(mat_cost["quantity"])
			var rarity_val: ItemEnums.RarityType = int(mat_cost["rarity"]) as ItemEnums.RarityType
			var def: ItemDefinition = registry.get_definition(item_id)
			if def != null:
				var fixed_rt: int = def.get_fixed_rarity_type()
				if fixed_rt > 0:
					rarity_val = fixed_rt as ItemEnums.RarityType
			var pair: ItemQuantityPair = _build_material_pair(registry, item_id, rarity_val, req_qty)
			if pair == null:
				return DomainResult.fail(ERROR_INSUFFICIENT_MATERIALS, str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT")))
			remove_pairs.append(pair)
			paid_materials.append({
				"item_id": item_id,
				"quantity": req_qty,
				"rarity": int(rarity_val),
			})
		if not inventory.has_sufficient_quantities(remove_pairs):
			return DomainResult.fail(ERROR_INSUFFICIENT_MATERIALS, str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT")))

	var aurum_cost: int = maxi(0, node.aurum_cost)
	if aurum_cost > 0:
		if inventory == null or inventory.wallet == null or inventory.wallet.aurum < aurum_cost:
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	# Mutate only after all checks succeed.
	if not remove_pairs.is_empty():
		var empty_add: Array[ItemQuantityPair] = []
		var mat_res: DomainResult = inventory.try_replace_items(remove_pairs, empty_add)
		if mat_res.is_failure():
			return DomainResult.fail(ERROR_INSUFFICIENT_MATERIALS, str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT")))

	if aurum_cost > 0:
		var pay_res: DomainResult = inventory.wallet.try_remove_aurum(aurum_cost)
		if pay_res.is_failure():
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	var resolved_now: int = _resolve_now_utc(now_utc)
	if node.is_instant():
		st.mark_node_completed(node.id, resolved_now)
		return DomainResult.ok({
			"node_id": node.id,
			"feature_id": node.feature_id,
			"unlock_kind": int(node.unlock_kind),
			"unlock_target_id": node.unlock_target_id,
			"aurum_spent": aurum_cost,
			"instant": true,
			"slot_index": -1,
		})

	var paid_costs: Dictionary = {
		"aurum": aurum_cost,
		"materials": paid_materials,
	}
	st.set_active_slot(slot_idx, node.id, resolved_now, node.duration_seconds, paid_costs)
	return DomainResult.ok({
		"node_id": node.id,
		"feature_id": node.feature_id,
		"unlock_kind": int(node.unlock_kind),
		"unlock_target_id": node.unlock_target_id,
		"aurum_spent": aurum_cost,
		"instant": false,
		"slot_index": slot_idx,
		"started_at_utc": resolved_now,
		"duration_seconds": node.duration_seconds,
	})


static func try_claim_research(
	state_or_account: Variant,
	slot_index: int,
	now_utc: int = -1
) -> DomainResult:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, "Invalid library research state.")
	var entry: Dictionary = st.get_active_slot(slot_index)
	if entry.is_empty():
		return DomainResult.fail(ERROR_SLOT_NOT_FOUND, "Research slot not found.")
	var resolved_now: int = _resolve_now_utc(now_utc)
	if not is_slot_ready_to_claim(entry, resolved_now):
		return DomainResult.fail(ERROR_NOT_READY_TO_CLAIM, "Research is not finished yet.")
	var completed_id: String = st.complete_active_slot(slot_index, resolved_now)
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(completed_id)
	return DomainResult.ok({
		"node_id": completed_id,
		"slot_index": slot_index,
		"unlock_kind": int(node.unlock_kind) if node != null else -1,
		"unlock_target_id": node.unlock_target_id if node != null else "",
	})


static func preview_cancel_refund(
	state_or_account: Variant,
	slot_index: int,
	inventory: Inventory,
	registry: ItemRegistry
) -> Dictionary:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return {
			"valid": false,
			"ratio": 0.0,
			"aurum_refund": 0,
			"materials": [] as Array[Dictionary],
			"refund_pairs": [] as Array[ItemQuantityPair],
			"has_inventory_space": false,
		}
	var entry: Dictionary = st.get_active_slot(slot_index)
	if entry.is_empty():
		return {
			"valid": false,
			"ratio": 0.0,
			"aurum_refund": 0,
			"materials": [] as Array[Dictionary],
			"refund_pairs": [] as Array[ItemQuantityPair],
			"has_inventory_space": false,
		}

	var ratio: float = GameConfiguration.get_library_research_cancel_refund_ratio()
	var paid_raw: Variant = entry.get("paid_costs", {})
	var paid_costs: Dictionary = paid_raw as Dictionary if paid_raw is Dictionary else {}
	var paid_aurum: int = maxi(0, int(paid_costs.get("aurum", 0)))
	var aurum_refund: int = int(floor(float(paid_aurum) * ratio))

	var refund_mats: Array[Dictionary] = []
	var refund_pairs: Array[ItemQuantityPair] = []
	var raw_mats: Variant = paid_costs.get("materials", [])
	if raw_mats is Array:
		for raw_m: Variant in raw_mats as Array:
			if not (raw_m is Dictionary):
				continue
			var m_dict: Dictionary = raw_m as Dictionary
			var item_id: String = str(m_dict.get("item_id", "")).strip_edges()
			var paid_qty: int = maxi(0, int(m_dict.get("quantity", 0)))
			var refund_qty: int = int(floor(float(paid_qty) * ratio))
			if item_id.is_empty() or refund_qty <= 0:
				continue
			var rarity_val: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
				m_dict.get("rarity", ItemEnums.RarityType.COMMON),
				ItemEnums.RarityType.COMMON
			)
			refund_mats.append({
				"item_id": item_id,
				"quantity": refund_qty,
				"rarity": rarity_val,
			})
			var pair: ItemQuantityPair = _build_material_pair(registry, item_id, rarity_val, refund_qty)
			if pair != null:
				refund_pairs.append(pair)

	var has_space: bool = true
	if not refund_pairs.is_empty():
		has_space = inventory != null and inventory.has_space_for(refund_pairs)

	return {
		"valid": true,
		"node_id": str(entry.get("node_id", "")),
		"ratio": ratio,
		"aurum_refund": aurum_refund,
		"materials": refund_mats,
		"refund_pairs": refund_pairs,
		"has_inventory_space": has_space,
	}


static func try_cancel_research(
	state_or_account: Variant,
	inventory: Inventory,
	registry: ItemRegistry,
	slot_index: int
) -> DomainResult:
	var st: LibraryResearchState = _resolve_state(state_or_account)
	if st == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, "Invalid library research state.")
	var entry: Dictionary = st.get_active_slot(slot_index)
	if entry.is_empty():
		return DomainResult.fail(ERROR_SLOT_NOT_FOUND, "Research slot not found.")

	var refund_info: Dictionary = preview_cancel_refund(st, slot_index, inventory, registry)
	var refund_pairs: Array[ItemQuantityPair] = refund_info["refund_pairs"] as Array[ItemQuantityPair]
	var aurum_refund: int = int(refund_info["aurum_refund"])

	# Safety rule: check inventory space BEFORE removing the active slot or refunding anything.
	if not refund_pairs.is_empty():
		if inventory == null or not inventory.has_space_for(refund_pairs):
			return DomainResult.fail(ERROR_INVENTORY_FULL, str(TranslationServer.translate("LIBRARY_RESEARCH_CANCEL_INV_FULL")))
		var add_res: DomainResult = inventory.try_add_items(refund_pairs)
		if add_res.is_failure():
			return DomainResult.fail(ERROR_INVENTORY_FULL, str(TranslationServer.translate("LIBRARY_RESEARCH_CANCEL_INV_FULL")))

	if aurum_refund > 0 and inventory != null and inventory.wallet != null:
		inventory.wallet.try_add_aurum(aurum_refund)

	var removed: Dictionary = st.remove_active_slot(slot_index)
	return DomainResult.ok({
		"node_id": str(removed.get("node_id", "")),
		"slot_index": slot_index,
		"aurum_refund": aurum_refund,
		"refunded_materials": refund_info["materials"],
		"refund_ratio": float(refund_info["ratio"]),
	})
