class_name LibraryFeatureService
extends RefCounted

## Domain service gating and unlocking Library features (Runes, Skill Reset, Tree Reset) via Aurum nodes.

const FEATURE_RUNES: String = "runes"
const FEATURE_SKILL_RESET: String = "skill_reset"
const FEATURE_TREE_RESET: String = "tree_reset"
const FEATURE_STAGE_PRESTIGE: String = "stage_prestige"

const ERROR_INVALID_INPUT: String = "LibraryFeature.InvalidInput"
const ERROR_ALREADY_UNLOCKED: String = "LibraryFeature.AlreadyUnlocked"
const ERROR_PREREQUISITES_NOT_MET: String = "LibraryFeature.PrerequisitesNotMet"
const ERROR_INSUFFICIENT_AURUM: String = "LibraryFeature.InsufficientAurum"

enum NodeState {
	LOCKED = 0,
	AVAILABLE = 1,
	UNLOCKED = 2,
}


static func is_feature_unlocked(account_state: AccountState, feature_id: String) -> bool:
	if account_state == null:
		return false
	var node: LibraryNodeDefinition = LibraryNodeDefinition.get_for_feature(feature_id)
	if node == null:
		return false
	return account_state.is_library_node_unlocked(node.id)


static func get_node_state(
	account_state: AccountState,
	inventory: Inventory,
	node: LibraryNodeDefinition
) -> Dictionary:
	if node == null:
		return {
			"state": NodeState.LOCKED,
			"is_unlocked": false,
			"prereqs_met": false,
			"missing_prereqs": [] as Array[String],
			"has_enough_aurum": false,
			"can_unlock": false,
			"aurum_cost": 0,
			"error_message": "",
		}

	var is_unlocked: bool = account_state != null and account_state.is_library_node_unlocked(node.id)
	var missing_prereqs: Array[String] = []
	for prereq_id: String in node.prerequisite_node_ids:
		if account_state == null or not account_state.is_library_node_unlocked(prereq_id):
			missing_prereqs.append(prereq_id)
	var prereqs_met: bool = missing_prereqs.is_empty()
	var aurum_cost: int = node.aurum_cost
	var has_enough_aurum: bool = (aurum_cost <= 0) or (inventory != null and inventory.wallet != null and inventory.wallet.aurum >= aurum_cost)

	var state: NodeState = NodeState.LOCKED
	var error_msg: String = ""
	if is_unlocked:
		state = NodeState.UNLOCKED
	elif prereqs_met:
		state = NodeState.AVAILABLE
		if not has_enough_aurum:
			error_msg = str(TranslationServer.translate("LIBRARY_RESET_LOW_AURUM_HINT"))
	else:
		state = NodeState.LOCKED
		var names: Array[String] = []
		for pid: String in missing_prereqs:
			var p_node: LibraryNodeDefinition = LibraryNodeDefinition.get_by_id(pid)
			names.append(p_node.get_localized_name() if p_node != null else pid)
		error_msg = str(TranslationServer.translate("LIBRARY_NODE_PREREQ_HINT_FMT")) % ", ".join(names)

	return {
		"state": state,
		"is_unlocked": is_unlocked,
		"prereqs_met": prereqs_met,
		"missing_prereqs": missing_prereqs,
		"has_enough_aurum": has_enough_aurum,
		"can_unlock": (not is_unlocked) and prereqs_met and has_enough_aurum and account_state != null,
		"aurum_cost": aurum_cost,
		"error_message": error_msg,
	}


static func try_unlock_node(
	account_state: AccountState,
	inventory: Inventory,
	node_id: String
) -> DomainResult:
	var node: LibraryNodeDefinition = LibraryNodeDefinition.get_by_id(node_id)
	if account_state == null or node == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, "Invalid library node or account state.")
	if account_state.is_library_node_unlocked(node.id):
		return DomainResult.fail(ERROR_ALREADY_UNLOCKED, str(TranslationServer.translate("LIBRARY_NODE_UNLOCKED_TAG")))
	for prereq_id: String in node.prerequisite_node_ids:
		if not account_state.is_library_node_unlocked(prereq_id):
			var p_node: LibraryNodeDefinition = LibraryNodeDefinition.get_by_id(prereq_id)
			var p_name: String = p_node.get_localized_name() if p_node != null else prereq_id
			return DomainResult.fail(ERROR_PREREQUISITES_NOT_MET, str(TranslationServer.translate("LIBRARY_NODE_PREREQ_HINT_FMT")) % p_name)
	if node.aurum_cost > 0:
		if inventory == null or inventory.wallet == null:
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))
		var pay_res: DomainResult = inventory.wallet.try_remove_aurum(node.aurum_cost)
		if pay_res.is_failure():
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))
	account_state.unlock_library_node(node.id)
	return DomainResult.ok({
		"node_id": node.id,
		"feature_id": node.feature_id,
		"aurum_spent": node.aurum_cost,
	})
