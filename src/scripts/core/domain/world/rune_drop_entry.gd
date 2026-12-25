class_name RuneDropEntry
extends Resource

## Stage-exclusive rune drop rule bound to a single exact stage number.

@export var rune_definition: RuneDefinition = null
@export_range(1, 999, 1) var exact_stage: int = 1
@export_range(0.0, 1.0, 0.01) var drop_chance: float = 0.25
@export_range(1.0, 10.0, 0.1) var boss_drop_multiplier: float = 1.0

var _legacy_rune_definition_id: String = ""

var rune_definition_id: String:
	get:
		if rune_definition != null and not rune_definition.id.is_empty():
			return rune_definition.id
		return _legacy_rune_definition_id
	set(value):
		_legacy_rune_definition_id = value.strip_edges()


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	var raw_def: Variant = p_config.get("rune_definition", null)
	if raw_def is RuneDefinition:
		rune_definition = raw_def as RuneDefinition
	_legacy_rune_definition_id = str(p_config.get("rune_definition_id", "")).strip_edges()
	exact_stage = maxi(1, int(p_config.get("exact_stage", 1)))
	drop_chance = clampf(float(p_config.get("drop_chance", 0.25)), 0.0, 1.0)
	boss_drop_multiplier = maxf(1.0, float(p_config.get("boss_drop_multiplier", 1.0)))


func is_eligible(stage_number: int) -> bool:
	return not rune_definition_id.is_empty() and stage_number == exact_stage and drop_chance > 0.0


func get_effective_drop_chance(is_boss: bool) -> float:
	return clampf(drop_chance * (boss_drop_multiplier if is_boss else 1.0), 0.0, 1.0)
