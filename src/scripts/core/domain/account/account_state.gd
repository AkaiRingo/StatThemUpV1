class_name AccountState
extends RefCounted

## Account-wide progression state storing the global Mastery Essence pool (mastery_exp_pool)
## and unlocked Library feature node IDs.

signal changed()
signal mastery_exp_changed(delta: int)
signal library_nodes_changed()

const ERROR_INVALID_AMOUNT: String = "AccountState.InvalidAmount"
const ERROR_INSUFFICIENT_MASTERY_EXP: String = "AccountState.InsufficientMasteryExp"

var id: String = "player_account"
var mastery_exp_pool: int = 0
var _unlocked_library_node_ids: Array[String] = []


func _init(
	p_mastery_exp_pool: int = 0,
	p_id: String = "player_account",
	p_unlocked_library_nodes: Array[String] = []
) -> void:
	id = p_id if not p_id.is_empty() else "player_account"
	mastery_exp_pool = maxi(0, p_mastery_exp_pool)
	_unlocked_library_node_ids.clear()
	for nid: String in p_unlocked_library_nodes:
		var clean: String = nid.strip_edges()
		if not clean.is_empty() and not _unlocked_library_node_ids.has(clean):
			_unlocked_library_node_ids.append(clean)


func add_mastery_exp(amount: int) -> DomainResult:
	if amount <= 0:
		return DomainResult.fail(ERROR_INVALID_AMOUNT, "Mastery Essence amount must be greater than zero.")
	mastery_exp_pool += amount
	mastery_exp_changed.emit(amount)
	changed.emit()
	return DomainResult.ok(mastery_exp_pool)


func spend_mastery_exp(amount: int) -> DomainResult:
	if amount <= 0:
		return DomainResult.fail(ERROR_INVALID_AMOUNT, "Mastery Essence amount must be greater than zero.")
	if mastery_exp_pool < amount:
		return DomainResult.fail(ERROR_INSUFFICIENT_MASTERY_EXP, "Insufficient Mastery Essence.")
	mastery_exp_pool -= amount
	mastery_exp_changed.emit(-amount)
	changed.emit()
	return DomainResult.ok(mastery_exp_pool)


func format_mastery_exp() -> String:
	return GameConfig.format_number(mastery_exp_pool)


func get_unlocked_library_node_ids() -> Array[String]:
	return _unlocked_library_node_ids.duplicate()


func is_library_node_unlocked(node_id: String) -> bool:
	return _unlocked_library_node_ids.has(node_id.strip_edges())


func unlock_library_node(node_id: String) -> bool:
	var clean: String = node_id.strip_edges()
	if clean.is_empty() or _unlocked_library_node_ids.has(clean):
		return false
	_unlocked_library_node_ids.append(clean)
	library_nodes_changed.emit()
	changed.emit()
	return true


func unlock_all_library_nodes() -> void:
	var did_change: bool = false
	for node: LibraryNodeDefinition in LibraryNodeDefinition.all_nodes():
		if node != null and not _unlocked_library_node_ids.has(node.id):
			_unlocked_library_node_ids.append(node.id)
			did_change = true
	if did_change:
		library_nodes_changed.emit()
		changed.emit()
