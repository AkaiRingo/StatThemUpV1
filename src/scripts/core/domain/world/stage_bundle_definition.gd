class_name StageBundleDefinition
extends Resource

## Defines a contiguous group of stages (e.g. 9 normal + 1 boss) from a single Stage 1 template.

@export var id: String = ""
@export var name_key: String = ""
@export_range(1, 50, 1) var normal_stage_count: int = 9
@export var has_boss_stage: bool = true
@export var stage_one_enemies: Array[EnemyDefinition] = []
@export var bonus_enemy_pool: Array[EnemyDefinition] = []
@export var boss_enemy: EnemyDefinition = null
@export var boss_escort_enemies: Array[EnemyDefinition] = []
@export var drop_table: StageDropTable = null
@export_range(0, 4, 1) var max_extra_enemies: int = 1


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	id = str(p_config.get("id", ""))
	name_key = str(p_config.get("name_key", ""))
	normal_stage_count = maxi(1, int(p_config.get("normal_stage_count", 9)))
	has_boss_stage = bool(p_config.get("has_boss_stage", true))
	max_extra_enemies = clampi(int(p_config.get("max_extra_enemies", 1)), 0, 4)
	var raw_stage_one: Variant = p_config.get("stage_one_enemies", [])
	if raw_stage_one is Array:
		for e_obj: Variant in raw_stage_one as Array:
			if e_obj is EnemyDefinition:
				stage_one_enemies.append(e_obj as EnemyDefinition)
	var raw_bonus: Variant = p_config.get("bonus_enemy_pool", [])
	if raw_bonus is Array:
		for e_obj: Variant in raw_bonus as Array:
			if e_obj is EnemyDefinition:
				bonus_enemy_pool.append(e_obj as EnemyDefinition)
	var raw_boss: Variant = p_config.get("boss_enemy", null)
	if raw_boss is EnemyDefinition:
		boss_enemy = raw_boss as EnemyDefinition
	var raw_escorts: Variant = p_config.get("boss_escort_enemies", [])
	if raw_escorts is Array:
		for e_obj: Variant in raw_escorts as Array:
			if e_obj is EnemyDefinition:
				boss_escort_enemies.append(e_obj as EnemyDefinition)
	var raw_table: Variant = p_config.get("drop_table", null)
	if raw_table is StageDropTable:
		drop_table = raw_table as StageDropTable


func get_total_stage_count() -> int:
	return normal_stage_count + (1 if has_boss_stage else 0)


func is_local_boss_stage(local_stage: int) -> bool:
	return has_boss_stage and local_stage == get_total_stage_count()


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func build_enemies_for_local_stage(
	local_stage: int,
	fallback_regular: Array[EnemyDefinition] = [],
	fallback_boss: EnemyDefinition = null
) -> Array[EnemyDefinition]:
	var clamped_local: int = clampi(local_stage, 1, get_total_stage_count())
	var clean_stage_one: Array[EnemyDefinition] = _collect_non_null(stage_one_enemies)
	var clean_bonus: Array[EnemyDefinition] = _collect_non_null(bonus_enemy_pool)
	var clean_fallback_reg: Array[EnemyDefinition] = _collect_non_null(fallback_regular)

	if is_local_boss_stage(clamped_local):
		var boss_wave: Array[EnemyDefinition] = []
		var resolved_boss: EnemyDefinition = boss_enemy if boss_enemy != null else fallback_boss
		if resolved_boss != null:
			boss_wave.append(resolved_boss)
		var clean_escorts: Array[EnemyDefinition] = _collect_non_null(boss_escort_enemies)
		if not clean_escorts.is_empty():
			for escort: EnemyDefinition in clean_escorts:
				boss_wave.append(escort)
		else:
			var escort_source: Array[EnemyDefinition] = clean_stage_one
			if escort_source.is_empty():
				escort_source = clean_bonus if not clean_bonus.is_empty() else clean_fallback_reg
			if not escort_source.is_empty():
				var escort_count: int = mini(2, escort_source.size())
				for idx: int in range(escort_count):
					boss_wave.append(escort_source[idx])
		return boss_wave

	var base_wave: Array[EnemyDefinition] = clean_stage_one.duplicate()
	if base_wave.is_empty() and not clean_fallback_reg.is_empty():
		for idx: int in range(3):
			base_wave.append(clean_fallback_reg[idx % clean_fallback_reg.size()])
	if base_wave.is_empty() or clamped_local <= 1:
		return base_wave

	var wave: Array[EnemyDefinition] = base_wave.duplicate()
	if not clean_bonus.is_empty() and clamped_local >= 4:
		var replace_idx: int = (clamped_local - 4) % wave.size()
		wave[replace_idx] = clean_bonus[(clamped_local - 4) % clean_bonus.size()]

	if max_extra_enemies > 0 and clamped_local >= 6:
		var extra_count: int = mini(max_extra_enemies, 1 + (1 if (clamped_local >= 8 and max_extra_enemies >= 2) else 0))
		var extra_pool: Array[EnemyDefinition] = clean_bonus if not clean_bonus.is_empty() else base_wave
		for e_idx: int in range(extra_count):
			wave.append(extra_pool[(clamped_local + e_idx) % extra_pool.size()])

	return wave


func _collect_non_null(source: Array[EnemyDefinition]) -> Array[EnemyDefinition]:
	var out: Array[EnemyDefinition] = []
	for enemy: EnemyDefinition in source:
		if enemy != null:
			out.append(enemy)
	return out
