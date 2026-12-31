class_name LibraryFeatureService
extends RefCounted

## Domain service facade gating and unlocking Library features & recipes via LibraryResearchService.

const FEATURE_RUNES: String = "runes"
const FEATURE_SKILL_RESET: String = "skill_reset"
const FEATURE_TREE_RESET: String = "tree_reset"
const FEATURE_STAGE_PRESTIGE: String = "stage_prestige"

const ERROR_INVALID_INPUT: String = LibraryResearchService.ERROR_INVALID_INPUT
const ERROR_ALREADY_UNLOCKED: String = LibraryResearchService.ERROR_ALREADY_COMPLETED
const ERROR_PREREQUISITES_NOT_MET: String = LibraryResearchService.ERROR_PREREQUISITES_NOT_MET
const ERROR_INSUFFICIENT_AURUM: String = LibraryResearchService.ERROR_INSUFFICIENT_AURUM

enum NodeState {
	LOCKED = 0,
	AVAILABLE = 1,
	IN_PROGRESS = 2,
	READY_TO_CLAIM = 3,
	UNLOCKED = 4,
}


static func is_feature_unlocked(account_state: AccountState, feature_id: String) -> bool:
	return LibraryResearchService.is_feature_unlocked(account_state, feature_id)


static func is_recipe_unlocked(account_state: AccountState, recipe_id: String) -> bool:
	return LibraryResearchService.is_recipe_unlocked(account_state, recipe_id)


static func get_node_state(
	account_state: AccountState,
	inventory: Inventory,
	node: LibraryResearchNodeDefinition,
	now_utc: int = -1,
	registry: ItemRegistry = null
) -> Dictionary:
	return LibraryResearchService.get_node_status(account_state, inventory, node, now_utc, registry)


static func try_unlock_node(
	account_state: AccountState,
	inventory: Inventory,
	node_id: String,
	registry: ItemRegistry = null,
	now_utc: int = -1
) -> DomainResult:
	return LibraryResearchService.try_start_research(account_state, inventory, registry, node_id, now_utc)
