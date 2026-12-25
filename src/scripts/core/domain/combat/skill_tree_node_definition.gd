class_name SkillTreeNodeDefinition
extends Resource

## Resource describing a single node in a class skill tree (Active Skill, Passive Skill, or flat Stat Bonus).

enum NodeType {
	ACTIVE_SKILL = 0,
	PASSIVE_SKILL = 1,
	STAT_BONUS = 2,
}

const STAT_NODE_ICON_PATH: String = "res://assets/icons/icon_skilltree_stat.png"

@export var id: String = ""
@export var node_type: NodeType = NodeType.ACTIVE_SKILL
@export var title_key: String = ""
@export var description_key: String = ""
@export_file("*.png") var icon_path: String = ""
@export var skill_id: String = ""
@export var passive_id: String = ""
@export var stat_bonuses: Dictionary = {}
@export var prerequisite_node_ids: Array[String] = []
@export_range(1, 999, 1) var min_character_level: int = 1
@export var exclusive_group_id: String = ""
@export var exclusive_branch_id: String = ""
@export_range(0, 30, 1) var grid_row: int = 0
@export_range(0, 6, 1) var grid_col: int = 1


func get_skill() -> SkillDefinition:
	if node_type != NodeType.ACTIVE_SKILL or skill_id.is_empty():
		return null
	return SkillDefinition.get_by_id(skill_id)


func get_passive() -> PassiveDefinition:
	if node_type != NodeType.PASSIVE_SKILL or passive_id.is_empty():
		return null
	return PassiveDefinition.get_by_id(passive_id)


func get_localized_title() -> String:
	if not title_key.is_empty():
		return str(TranslationServer.translate(title_key))
	if node_type == NodeType.ACTIVE_SKILL:
		var sk: SkillDefinition = get_skill()
		if sk != null:
			return sk.get_localized_name()
	elif node_type == NodeType.PASSIVE_SKILL:
		var p: PassiveDefinition = get_passive()
		if p != null:
			return p.get_localized_name()
	return id


func get_localized_description(owner: Character = null) -> String:
	if node_type == NodeType.ACTIVE_SKILL:
		var sk: SkillDefinition = get_skill()
		if sk != null:
			return sk.get_localized_description(owner)
	elif node_type == NodeType.PASSIVE_SKILL:
		var p: PassiveDefinition = get_passive()
		if p != null:
			return p.get_localized_description()
	elif node_type == NodeType.STAT_BONUS:
		var summary: String = format_stat_bonuses_summary()
		if not summary.is_empty():
			return summary
	if not description_key.is_empty():
		return str(TranslationServer.translate(description_key))
	return ""


func get_icon_texture() -> Texture2D:
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		return ResourceLoader.load(icon_path) as Texture2D
	if node_type == NodeType.ACTIVE_SKILL:
		var sk: SkillDefinition = get_skill()
		if sk != null:
			return sk.get_icon_texture()
	elif node_type == NodeType.PASSIVE_SKILL:
		var p: PassiveDefinition = get_passive()
		if p != null:
			return p.get_icon_texture()
	elif node_type == NodeType.STAT_BONUS and ResourceLoader.exists(STAT_NODE_ICON_PATH):
		return ResourceLoader.load(STAT_NODE_ICON_PATH) as Texture2D
	return null


func get_stat_bonuses_typed() -> Dictionary:
	var out: Dictionary = {}
	for raw_k: Variant in stat_bonuses.keys():
		var val: int = int(stat_bonuses[raw_k])
		if val == 0:
			continue
		var s_type: StatEnums.Type = int(str(raw_k)) as StatEnums.Type
		out[s_type] = int(out.get(s_type, 0)) + val
	return out


func format_stat_bonuses_summary() -> String:
	var typed: Dictionary = get_stat_bonuses_typed()
	if typed.is_empty():
		return ""
	var parts: Array[String] = []
	for s_type: StatEnums.Type in StatEnums.all_types():
		if not typed.has(s_type):
			continue
		var amt: int = int(typed[s_type])
		if amt == 0:
			continue
		var label: String = StatEnums.get_short_name(s_type)
		if label.is_empty():
			label = StatEnums.get_long_name(s_type)
		var sign_str: String = "+" if amt > 0 else ""
		parts.append("%s%d %s" % [sign_str, amt, label])
	return ", ".join(parts)


func is_exclusive() -> bool:
	return not exclusive_group_id.is_empty() and not exclusive_branch_id.is_empty()


func get_effective_min_level() -> int:
	if is_exclusive() and min_character_level >= 25:
		return GameConfiguration.get_skill_tree_specialization_min_level()
	return maxi(1, min_character_level)
