class_name Job
extends RefCounted

## Runtime class/job wrapper exposing localized display name and aggregated job StatGroup.

var definition: JobDefinition = null
var _total_stats: StatGroup = null


func _init(p_definition: JobDefinition = null) -> void:
	definition = p_definition if p_definition != null else JobDefinition.get_for_class_id(ClassVisualProfile.DEFAULT_CLASS_ID)


func get_display_name() -> String:
	return definition.get_display_name() if definition != null else ""


func get_crest_icon_path() -> String:
	return definition.crest_icon_path if definition != null else ""


func get_crest_icon_texture() -> Texture2D:
	return definition.get_crest_icon_texture() if definition != null else null


func get_skills() -> Array[SkillDefinition]:
	return definition.get_skills() if definition != null else SkillDefinition.get_skills_for_class(ClassVisualProfile.DEFAULT_CLASS_ID)


func get_total_stats() -> StatGroup:
	if _total_stats != null:
		return _total_stats
	_total_stats = StatGroup.new(StatEnums.ModifierCategory.JOB)
	_total_stats.reset()
	if definition != null and definition.stats != null:
		_total_stats.add_stat_group(definition.stats, StatEnums.ModifierCategory.JOB)
	return _total_stats
