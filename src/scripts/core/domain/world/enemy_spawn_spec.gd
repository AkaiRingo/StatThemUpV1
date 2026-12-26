class_name EnemySpawnSpec
extends RefCounted

## Single enemy spawn slot within a stage wave with optional stat, level, boss, and formation overrides.

var enemy_id: String = ""
var enemy_def: EnemyDefinition = null
var scale_mult: float = 1.0
var effective_scale: float = -1.0
var level_override: int = -1
var formation_pos_override: Vector2 = Vector2.ZERO
var has_formation_override: bool = false
var has_is_boss_override: bool = false
var is_boss_override: bool = false


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return

	var raw_def: Variant = p_config.get("enemy_def", null)
	if raw_def is EnemyDefinition:
		enemy_def = raw_def as EnemyDefinition

	if p_config.has("enemy_id"):
		enemy_id = str(p_config["enemy_id"]).strip_edges()
	elif p_config.has("id"):
		enemy_id = str(p_config["id"]).strip_edges()
	elif enemy_def != null:
		enemy_id = enemy_def.id

	scale_mult = maxf(0.01, float(p_config.get("scale_mult", 1.0)))

	var raw_eff_scale: float = float(p_config.get("effective_scale", -1.0))
	effective_scale = raw_eff_scale if raw_eff_scale > 0.0 else -1.0

	var raw_level: Variant = p_config.get("level_override", p_config.get("level", -1))
	level_override = int(raw_level)

	var explicit_has_pos: bool = bool(p_config.get("has_formation_override", true))
	if explicit_has_pos and (p_config.has("formation_pos_override") or p_config.has("formation_pos")):
		var raw_pos: Variant = p_config.get("formation_pos_override", p_config.get("formation_pos", null))
		if raw_pos is Vector2:
			formation_pos_override = raw_pos as Vector2
			has_formation_override = true
		elif raw_pos is Array:
			var pos_arr: Array = raw_pos as Array
			if pos_arr.size() >= 2:
				formation_pos_override = Vector2(float(pos_arr[0]), float(pos_arr[1]))
				has_formation_override = true

	if p_config.has("is_boss_override"):
		has_is_boss_override = true
		is_boss_override = bool(p_config["is_boss_override"])
	elif p_config.has("is_boss"):
		has_is_boss_override = true
		is_boss_override = bool(p_config["is_boss"])


func resolve_enemy_def() -> EnemyDefinition:
	if enemy_def != null:
		return enemy_def
	if not enemy_id.is_empty():
		return EnemyDefinition.get_by_id(enemy_id)
	return null


func resolve_is_boss(resolved_def: EnemyDefinition = null) -> bool:
	if has_is_boss_override:
		return is_boss_override
	var target_def: EnemyDefinition = resolved_def if resolved_def != null else resolve_enemy_def()
	return target_def != null and target_def.is_boss


func with_resolved_enemy_def(resolved_def: EnemyDefinition) -> EnemySpawnSpec:
	var copy: EnemySpawnSpec = EnemySpawnSpec.new()
	copy.enemy_id = enemy_id if not enemy_id.is_empty() else (resolved_def.id if resolved_def != null else "")
	copy.enemy_def = resolved_def
	copy.scale_mult = scale_mult
	copy.effective_scale = effective_scale
	copy.level_override = level_override
	copy.formation_pos_override = formation_pos_override
	copy.has_formation_override = has_formation_override
	copy.has_is_boss_override = has_is_boss_override
	copy.is_boss_override = is_boss_override
	return copy
