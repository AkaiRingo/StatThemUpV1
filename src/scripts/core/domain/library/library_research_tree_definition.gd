class_name LibraryResearchTreeDefinition
extends Resource

## Container Resource and catalog loader for LibraryResearchNodeDefinition entries.

const DEFAULT_TREE_PATH: String = "res://data/library_research_tree.tres"

@export var nodes: Array[LibraryResearchNodeDefinition] = []

static var _catalog: Array[LibraryResearchNodeDefinition] = []
static var _by_id: Dictionary = {}
static var _by_feature: Dictionary = {}
static var _by_recipe: Dictionary = {}


static func load_default() -> LibraryResearchTreeDefinition:
	if ResourceLoader.exists(DEFAULT_TREE_PATH):
		return ResourceLoader.load(DEFAULT_TREE_PATH) as LibraryResearchTreeDefinition
	return null


static func set_catalog(p_nodes: Array[LibraryResearchNodeDefinition]) -> void:
	_catalog.clear()
	_by_id.clear()
	_by_feature.clear()
	_by_recipe.clear()
	for node: LibraryResearchNodeDefinition in p_nodes:
		if node == null or node.id.strip_edges().is_empty():
			continue
		var clean_id: String = node.id.strip_edges()
		node.id = clean_id
		_catalog.append(node)
		_by_id[clean_id] = node
		var target_id: String = node.unlock_target_id.strip_edges()
		if target_id.is_empty():
			continue
		if node.unlock_kind == LibraryResearchNodeDefinition.UnlockKind.FEATURE:
			_by_feature[target_id] = node
		elif node.unlock_kind == LibraryResearchNodeDefinition.UnlockKind.CRAFTING_RECIPE:
			_by_recipe[target_id] = node


static func clear_catalog_cache() -> void:
	_catalog.clear()
	_by_id.clear()
	_by_feature.clear()
	_by_recipe.clear()


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return
	var active_cfg: GameConfiguration = GameConfiguration.get_active()
	if active_cfg != null and active_cfg.library_research_tree != null:
		set_catalog(active_cfg.library_research_tree.nodes)
		return
	var tree_def: LibraryResearchTreeDefinition = load_default()
	if tree_def != null:
		set_catalog(tree_def.nodes)


static func all_nodes() -> Array[LibraryResearchNodeDefinition]:
	_ensure_catalog()
	var out: Array[LibraryResearchNodeDefinition] = []
	for node: LibraryResearchNodeDefinition in _catalog:
		out.append(node)
	return out


static func get_by_id(node_id: String) -> LibraryResearchNodeDefinition:
	_ensure_catalog()
	return _by_id.get(node_id.strip_edges(), null) as LibraryResearchNodeDefinition


static func get_for_feature(p_feature_id: String) -> LibraryResearchNodeDefinition:
	_ensure_catalog()
	return _by_feature.get(p_feature_id.strip_edges(), null) as LibraryResearchNodeDefinition


static func get_for_recipe(p_recipe_id: String) -> LibraryResearchNodeDefinition:
	_ensure_catalog()
	return _by_recipe.get(p_recipe_id.strip_edges(), null) as LibraryResearchNodeDefinition
