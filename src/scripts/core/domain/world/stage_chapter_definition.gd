class_name StageChapterDefinition
extends RefCounted

## Holds metadata, inherited scaling/drop defaults, and stage entries for a 10-stage chapter JSON.

const SCHEMA_VERSION: int = 1
const CHAPTER_STAGE_COUNT: int = 10
const DEFAULT_SCALE_BASE: float = 1.0
const DEFAULT_SCALE_STEP: float = 0.10
const DEFAULT_BOSS_SCALE_MULTIPLIER: float = 1.35

var schema_version: int = SCHEMA_VERSION
var map_id: String = ""
var chapter_id: String = ""
var chapter_index: int = 1
var name_key: String = ""
var source_path: String = ""
var scale_base: float = DEFAULT_SCALE_BASE
var scale_step: float = DEFAULT_SCALE_STEP
var boss_scale_multiplier: float = DEFAULT_BOSS_SCALE_MULTIPLIER
var rarity_weights_override: Dictionary = {}
var default_drop_table_ids: Array[String] = []
var default_drop_table: StageDropTable = null
var stages: Array[StageDefinition] = []
var _stages_by_number: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return

	schema_version = maxi(1, int(p_config.get("schema_version", SCHEMA_VERSION)))
	map_id = str(p_config.get("map_id", "")).strip_edges()
	chapter_id = str(p_config.get("chapter_id", "")).strip_edges()
	chapter_index = maxi(1, int(p_config.get("chapter_index", 1)))
	name_key = str(p_config.get("name_key", ""))
	source_path = str(p_config.get("source_path", ""))
	scale_base = maxf(0.01, float(p_config.get("scale_base", DEFAULT_SCALE_BASE)))
	scale_step = maxf(0.0, float(p_config.get("scale_step", DEFAULT_SCALE_STEP)))
	boss_scale_multiplier = maxf(0.01, float(p_config.get("boss_scale_multiplier", DEFAULT_BOSS_SCALE_MULTIPLIER)))

	var raw_weights: Variant = p_config.get("rarity_weights_override", {})
	if raw_weights is Dictionary:
		rarity_weights_override = (raw_weights as Dictionary).duplicate(true)

	var raw_default_ids: Variant = p_config.get("default_drop_table_ids", [])
	if raw_default_ids is Array:
		for raw_id: Variant in raw_default_ids as Array:
			var tid: String = str(raw_id).strip_edges()
			if not tid.is_empty():
				default_drop_table_ids.append(tid)

	var raw_table: Variant = p_config.get("default_drop_table", p_config.get("drop_table", null))
	if raw_table is StageDropTable:
		default_drop_table = raw_table as StageDropTable

	var raw_stages: Variant = p_config.get("stages", [])
	if raw_stages is Array:
		for item: Variant in raw_stages as Array:
			var stage_def: StageDefinition = null
			if item is StageDefinition:
				stage_def = item as StageDefinition
			elif item is Dictionary:
				stage_def = StageDefinition.new(item as Dictionary)
			if stage_def == null:
				continue
			if stage_def.drop_table == null and default_drop_table != null:
				stage_def.drop_table = default_drop_table
			stages.append(stage_def)
			_stages_by_number[stage_def.stage_number] = stage_def


func get_stage_count() -> int:
	return stages.size()


func get_stage(stage_number: int) -> StageDefinition:
	return _stages_by_number.get(stage_number, null) as StageDefinition


func has_stage(stage_number: int) -> bool:
	return _stages_by_number.has(stage_number)


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else chapter_id
