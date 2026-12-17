class_name JobDefinition
extends RefCounted

## Static class/job archetype definition providing localized title, job bonus stats, and StatScaling.

const FILTER_ALL: String = ""
const ALL_CLASSES_ICON_PATH: String = "res://assets/icons/icon_category_all.png"

const _CREST_ICON_PATHS: Dictionary = {
	"knight": "res://assets/icons/icon_crest_knight.png",
	"mage": "res://assets/icons/icon_crest_mage.png",
	"ranger": "res://assets/icons/icon_crest_ranger.png",
	"cleric": "res://assets/icons/icon_crest_cleric.png",
}

var id: String = ClassVisualProfile.DEFAULT_CLASS_ID
var display_name_key: String = "CLASS_KNIGHT"
var crest_icon_path: String = ""
var stats: StatGroup = null
var scaling: StatScaling = null

static var _cache: Dictionary = {}


func _init(
	p_id: String = ClassVisualProfile.DEFAULT_CLASS_ID,
	p_display_name_key: String = "CLASS_KNIGHT",
	p_stats: StatGroup = null,
	p_scaling: StatScaling = null
) -> void:
	id = p_id
	display_name_key = p_display_name_key
	crest_icon_path = get_crest_icon_path(id)
	stats = p_stats if p_stats != null else StatGroup.new(StatEnums.ModifierCategory.JOB)
	scaling = p_scaling if p_scaling != null else StatScaling.new()


func get_display_name() -> String:
	return str(TranslationServer.translate(display_name_key))


func get_crest_icon_texture() -> Texture2D:
	if crest_icon_path.is_empty() or not ResourceLoader.exists(crest_icon_path):
		return null
	return ResourceLoader.load(crest_icon_path) as Texture2D


func get_skills() -> Array[SkillDefinition]:
	return SkillDefinition.get_skills_for_class(id)


static func all_class_ids() -> Array[String]:
	var out: Array[String] = []
	for cid: String in ClassVisualProfile.KNOWN_CLASSES:
		out.append(cid)
	return out


static func get_crest_icon_path(class_id: String) -> String:
	if class_id.strip_edges().is_empty():
		return ALL_CLASSES_ICON_PATH
	var normalized: String = ClassVisualProfile.normalize_class_id(class_id)
	return str(_CREST_ICON_PATHS.get(normalized, ALL_CLASSES_ICON_PATH))


static func get_filter_label(class_filter: String) -> String:
	if class_filter.strip_edges().is_empty():
		return str(TranslationServer.translate("TEAM_FILTER_ALL"))
	return get_for_class_id(class_filter).get_display_name()


static func get_for_class_id(class_id: String) -> JobDefinition:
	var normalized: String = ClassVisualProfile.normalize_class_id(class_id)
	if _cache.has(normalized):
		return _cache[normalized] as JobDefinition

	var def_obj: JobDefinition = null
	match normalized:
		"mage":
			def_obj = JobDefinition.new(
				"mage",
				"CLASS_MAGE",
				StatGroup.new(StatEnums.ModifierCategory.JOB, {
					StatEnums.Type.INTELLIGENCE: 8,
					StatEnums.Type.WISDOM: 5,
					StatEnums.Type.MAX_HEALTH: 30,
					StatEnums.Type.MAX_MANA: 40,
					StatEnums.Type.M_DAMAGE: 18,
					StatEnums.Type.M_DEFENSE: 6,
				}),
				StatScaling.new()
			)
		"ranger":
			def_obj = JobDefinition.new(
				"ranger",
				"CLASS_RANGER",
				StatGroup.new(StatEnums.ModifierCategory.JOB, {
					StatEnums.Type.DEXTERITY: 7,
					StatEnums.Type.STRENGTH: 4,
					StatEnums.Type.MAX_HEALTH: 40,
					StatEnums.Type.P_DAMAGE: 12,
					StatEnums.Type.CRIT_CHANCE: 8,
					StatEnums.Type.AIM: 10,
				}),
				StatScaling.new()
			)
		"cleric":
			def_obj = JobDefinition.new(
				"cleric",
				"CLASS_CLERIC",
				StatGroup.new(StatEnums.ModifierCategory.JOB, {
					StatEnums.Type.WISDOM: 7,
					StatEnums.Type.ENDURANCE: 4,
					StatEnums.Type.MAX_HEALTH: 45,
					StatEnums.Type.MAX_MANA: 35,
					StatEnums.Type.M_DEFENSE: 8,
					StatEnums.Type.MANA_REGENERATION: 3,
				}),
				StatScaling.new()
			)
		_:
			def_obj = JobDefinition.new(
				"knight",
				"CLASS_KNIGHT",
				StatGroup.new(StatEnums.ModifierCategory.JOB, {
					StatEnums.Type.ENDURANCE: 6,
					StatEnums.Type.STRENGTH: 4,
					StatEnums.Type.MAX_HEALTH: 60,
					StatEnums.Type.P_DEFENSE: 8,
					StatEnums.Type.BLOCK_CHANCE: 5,
				}),
				StatScaling.new()
			)

	_cache[normalized] = def_obj
	return def_obj
