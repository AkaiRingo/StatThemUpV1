class_name SkillTreeDefinition
extends Resource

## Resource defining a character class's complete vertical skill tree and specialization branches.

const DEFAULT_TREE_PATHS: Dictionary = {
	"knight": "res://data/skill_trees/skill_tree_knight.tres",
	"mage": "res://data/skill_trees/skill_tree_mage.tres",
	"ranger": "res://data/skill_trees/skill_tree_ranger.tres",
	"cleric": "res://data/skill_trees/skill_tree_cleric.tres",
}

@export var class_id: String = ""
@export var nodes: Array[SkillTreeNodeDefinition] = []
@export var branch_name_keys: Dictionary = {}
@export var branch_desc_keys: Dictionary = {}

static var _cache: Dictionary = {}


func get_node_by_id(node_id: String) -> SkillTreeNodeDefinition:
	var clean_id: String = node_id.strip_edges()
	if clean_id.is_empty():
		return null
	for n: SkillTreeNodeDefinition in nodes:
		if n != null and n.id == clean_id:
			return n
	return null


func find_node_for_skill(p_skill_id: String) -> SkillTreeNodeDefinition:
	var clean_id: String = p_skill_id.strip_edges()
	if clean_id.is_empty():
		return null
	for n: SkillTreeNodeDefinition in nodes:
		if n != null and n.node_type == SkillTreeNodeDefinition.NodeType.ACTIVE_SKILL and n.skill_id == clean_id:
			return n
	return null


func find_node_for_passive(p_passive_id: String) -> SkillTreeNodeDefinition:
	var clean_id: String = p_passive_id.strip_edges()
	if clean_id.is_empty():
		return null
	for n: SkillTreeNodeDefinition in nodes:
		if n != null and n.node_type == SkillTreeNodeDefinition.NodeType.PASSIVE_SKILL and n.passive_id == clean_id:
			return n
	return null


func get_nodes_in_exclusive_group(group_id: String) -> Array[SkillTreeNodeDefinition]:
	var out: Array[SkillTreeNodeDefinition] = []
	if group_id.is_empty():
		return out
	for n: SkillTreeNodeDefinition in nodes:
		if n != null and n.exclusive_group_id == group_id:
			out.append(n)
	return out


func get_exclusive_branch_ids(group_id: String) -> Array[String]:
	var out: Array[String] = []
	for n: SkillTreeNodeDefinition in get_nodes_in_exclusive_group(group_id):
		if not n.exclusive_branch_id.is_empty() and not out.has(n.exclusive_branch_id):
			out.append(n.exclusive_branch_id)
	return out


func get_branch_display_name(branch_id: String) -> String:
	var key: String = str(branch_name_keys.get(branch_id, ""))
	return str(TranslationServer.translate(key)) if not key.is_empty() else branch_id.capitalize()


func get_branch_description(branch_id: String) -> String:
	var key: String = str(branch_desc_keys.get(branch_id, ""))
	return str(TranslationServer.translate(key)) if not key.is_empty() else ""


func get_max_row() -> int:
	var max_r: int = 0
	for n: SkillTreeNodeDefinition in nodes:
		if n != null and n.grid_row > max_r:
			max_r = n.grid_row
	return max_r


func get_max_col() -> int:
	var max_c: int = 0
	for n: SkillTreeNodeDefinition in nodes:
		if n != null and n.grid_col > max_c:
			max_c = n.grid_col
	return max_c


static func get_for_class_id(p_class_id: String) -> SkillTreeDefinition:
	var normalized: String = ClassVisualProfile.normalize_class_id(p_class_id)
	if _cache.has(normalized):
		return _cache[normalized] as SkillTreeDefinition
	var path: String = str(DEFAULT_TREE_PATHS.get(normalized, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var loaded: SkillTreeDefinition = ResourceLoader.load(path) as SkillTreeDefinition
	if loaded != null:
		_cache[normalized] = loaded
	return loaded


static func set_catalog(trees_by_class: Dictionary) -> void:
	_cache.clear()
	for raw_k: Variant in trees_by_class.keys():
		var val: Variant = trees_by_class[raw_k]
		if val is SkillTreeDefinition:
			_cache[ClassVisualProfile.normalize_class_id(str(raw_k))] = val


static func clear_catalog_cache() -> void:
	_cache.clear()
