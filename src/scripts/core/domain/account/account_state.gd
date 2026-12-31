class_name AccountState
extends RefCounted

## Account-wide progression state storing the global Mastery Essence pool (mastery_exp_pool)
## and Library research state (completed nodes & active timed slots).

signal changed()
signal mastery_exp_changed(delta: int)
signal library_nodes_changed()

const ERROR_INVALID_AMOUNT: String = "AccountState.InvalidAmount"
const ERROR_INSUFFICIENT_MASTERY_EXP: String = "AccountState.InsufficientMasteryExp"

var id: String = "player_account"
var mastery_exp_pool: int = 0
var research_state: LibraryResearchState = null


func _init(
	p_mastery_exp_pool: int = 0,
	p_id: String = "player_account",
	p_unlocked_library_nodes: Array[String] = [],
	p_research_state: LibraryResearchState = null
) -> void:
	id = p_id if not p_id.is_empty() else "player_account"
	mastery_exp_pool = maxi(0, p_mastery_exp_pool)
	research_state = p_research_state if p_research_state != null else LibraryResearchState.new()
	for nid: String in p_unlocked_library_nodes:
		var clean: String = nid.strip_edges()
		if not clean.is_empty() and not research_state.completed_node_ids.has(clean):
			research_state.completed_node_ids[clean] = 0
	if not research_state.changed.is_connected(_on_research_state_changed):
		research_state.changed.connect(_on_research_state_changed)


func _on_research_state_changed() -> void:
	library_nodes_changed.emit()
	changed.emit()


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
	if research_state == null:
		return []
	return research_state.get_completed_node_ids()


func is_library_node_unlocked(node_id: String) -> bool:
	return research_state != null and research_state.is_node_completed(node_id)


func unlock_library_node(node_id: String) -> bool:
	if research_state == null:
		return false
	return research_state.mark_node_completed(node_id)


func unlock_all_library_nodes() -> void:
	if research_state == null:
		return
	var did_change: bool = false
	var now_ts: int = int(Time.get_unix_time_from_system())
	for node: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		if node != null and not research_state.completed_node_ids.has(node.id):
			research_state.completed_node_ids[node.id] = now_ts
			did_change = true
	if did_change:
		research_state.changed.emit()
