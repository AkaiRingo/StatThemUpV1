class_name LibraryNodeDefinition
extends RefCounted

## Static catalog definition for Library feature-unlock nodes.

var id: String = ""
var feature_id: String = ""
var name_key: String = ""
var description_key: String = ""
var icon_path: String = ""
var grid_row: int = 0
var grid_col: int = 1
var prerequisite_node_ids: Array[String] = []
var aurum_cost: int = 0

static var _catalog: Array[LibraryNodeDefinition] = []
static var _by_id: Dictionary = {}
static var _by_feature: Dictionary = {}


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return
	var configs: Array[Dictionary] = [
		{
			"id": "lib_unlock_runes",
			"feature_id": "runes",
			"name_key": "LIBRARY_NODE_RUNES_NAME",
			"description_key": "LIBRARY_NODE_RUNES_DESC",
			"icon_path": "res://assets/icons/icon_rune_might.png",
			"grid_row": 0,
			"grid_col": 1,
			"prerequisite_node_ids": [] as Array[String],
			"aurum_cost": 100,
		},
		{
			"id": "lib_unlock_skill_reset",
			"feature_id": "skill_reset",
			"name_key": "LIBRARY_NODE_SKILL_RESET_NAME",
			"description_key": "LIBRARY_NODE_SKILL_RESET_DESC",
			"icon_path": "res://assets/icons/icon_skill_arcane_bolt.png",
			"grid_row": 1,
			"grid_col": 0,
			"prerequisite_node_ids": ["lib_unlock_runes"] as Array[String],
			"aurum_cost": 250,
		},
		{
			"id": "lib_unlock_tree_reset",
			"feature_id": "tree_reset",
			"name_key": "LIBRARY_NODE_TREE_RESET_NAME",
			"description_key": "LIBRARY_NODE_TREE_RESET_DESC",
			"icon_path": "res://assets/icons/icon_skill_iron_bastion.png",
			"grid_row": 1,
			"grid_col": 2,
			"prerequisite_node_ids": ["lib_unlock_runes"] as Array[String],
			"aurum_cost": 500,
		},
		{
			"id": "lib_prestige_unlock",
			"feature_id": "stage_prestige",
			"name_key": "LIBRARY_NODE_PRESTIGE_NAME",
			"description_key": "LIBRARY_NODE_PRESTIGE_DESC",
			"icon_path": "res://assets/icons/icon_status_stage_buff.png",
			"grid_row": 1,
			"grid_col": 1,
			"prerequisite_node_ids": ["lib_unlock_runes"] as Array[String],
			"aurum_cost": 250,
		},
	]
	for cfg: Dictionary in configs:
		var node: LibraryNodeDefinition = LibraryNodeDefinition.new()
		node.id = str(cfg["id"])
		node.feature_id = str(cfg["feature_id"])
		node.name_key = str(cfg["name_key"])
		node.description_key = str(cfg["description_key"])
		node.icon_path = str(cfg["icon_path"])
		node.grid_row = int(cfg["grid_row"])
		node.grid_col = int(cfg["grid_col"])
		var raw_prereqs: Variant = cfg.get("prerequisite_node_ids", [])
		var typed_prereqs: Array[String] = []
		if raw_prereqs is Array:
			for p: Variant in raw_prereqs as Array:
				typed_prereqs.append(str(p))
		node.prerequisite_node_ids = typed_prereqs
		node.aurum_cost = maxi(0, int(cfg["aurum_cost"]))
		_catalog.append(node)
		_by_id[node.id] = node
		_by_feature[node.feature_id] = node


static func all_nodes() -> Array[LibraryNodeDefinition]:
	_ensure_catalog()
	var out: Array[LibraryNodeDefinition] = []
	for node: LibraryNodeDefinition in _catalog:
		out.append(node)
	return out


static func get_by_id(node_id: String) -> LibraryNodeDefinition:
	_ensure_catalog()
	return _by_id.get(node_id.strip_edges(), null) as LibraryNodeDefinition


static func get_for_feature(p_feature_id: String) -> LibraryNodeDefinition:
	_ensure_catalog()
	return _by_feature.get(p_feature_id.strip_edges(), null) as LibraryNodeDefinition


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func get_icon_texture() -> Texture2D:
	if icon_path.is_empty() or not ResourceLoader.exists(icon_path):
		return null
	return ResourceLoader.load(icon_path) as Texture2D
