class_name StageEncounter
extends RefCounted

## Resolved deterministic enemy wave, rewards, scaling metadata, and drop table for a single map stage.

var map_id: String = ""
var map_tier: int = 1
var stage_number: int = 1
var stage_type: String = StageDefinition.TYPE_BATTLE
var name_key: String = ""
var is_boss_stage: bool = false
var enemies: Array[EnemyDefinition] = []
var enemy_spawns: Array[EnemySpawnSpec] = []
var recommended_level: int = 1
var exp_reward: int = 0
var aurum_reward: int = 0
var drop_table: StageDropTable = null
var stage_scale_multiplier: float = 1.0
var stage_effective_scale: float = -1.0
var scale_base: float = StageChapterDefinition.DEFAULT_SCALE_BASE
var scale_step: float = StageChapterDefinition.DEFAULT_SCALE_STEP
var boss_scale_multiplier: float = StageChapterDefinition.DEFAULT_BOSS_SCALE_MULTIPLIER
var map_stage_count: int = 30
var first_clear_rewards: Dictionary = {}
var workstation_config: Dictionary = {}
var prestige_level: int = 0
var overflow_enemies: int = 0
var overflow_stat_multiplier: float = 1.0
var prestige_stat_multiplier: float = 1.0
var drop_chance_multiplier: float = 1.0
var prestige_bonus_rolls: int = 0
var modifiers: GlobalModifiers = GlobalModifiers.new()
var has_exp_reward_override: bool = false
var has_aurum_reward_override: bool = false

var exp_bonus_pct: float:
	get:
		return modifiers.exp_bonus_pct if modifiers != null else 0.0

var aurum_bonus_pct: float:
	get:
		return modifiers.aurum_bonus_pct if modifiers != null else 0.0

var drop_chance_bonus_pct: float:
	get:
		return modifiers.drop_chance_bonus_pct if modifiers != null else 0.0


func _init(p_config: Dictionary = {}) -> void:
	map_id = str(p_config.get("map_id", ""))
	map_tier = maxi(1, int(p_config.get("map_tier", 1)))
	stage_number = maxi(1, int(p_config.get("stage_number", 1)))
	var raw_type: String = str(p_config.get("stage_type", StageDefinition.TYPE_BATTLE)).strip_edges().to_lower()
	stage_type = raw_type if not raw_type.is_empty() else StageDefinition.TYPE_BATTLE
	name_key = str(p_config.get("name_key", ""))
	is_boss_stage = bool(p_config.get("is_boss_stage", false))

	var raw_enemies: Variant = p_config.get("enemies", [])
	if raw_enemies is Array:
		for item: Variant in raw_enemies as Array:
			if item is EnemyDefinition:
				enemies.append(item as EnemyDefinition)

	var raw_spawns: Variant = p_config.get("enemy_spawns", [])
	if raw_spawns is Array:
		for item: Variant in raw_spawns as Array:
			if item is EnemySpawnSpec:
				enemy_spawns.append(item as EnemySpawnSpec)

	if enemies.is_empty() and not enemy_spawns.is_empty():
		for spec: EnemySpawnSpec in enemy_spawns:
			if spec == null:
				continue
			var resolved_def: EnemyDefinition = spec.resolve_enemy_def()
			if resolved_def != null:
				enemies.append(resolved_def)

	recommended_level = maxi(1, int(p_config.get("recommended_level", 1)))
	exp_reward = maxi(0, int(p_config.get("exp_reward", 0)))
	aurum_reward = maxi(0, int(p_config.get("aurum_reward", 0)))
	var raw_table: Variant = p_config.get("drop_table", null)
	if raw_table is StageDropTable:
		drop_table = raw_table as StageDropTable

	stage_scale_multiplier = maxf(0.01, float(p_config.get("stage_scale_multiplier", 1.0)))
	var raw_eff: float = float(p_config.get("stage_effective_scale", -1.0))
	stage_effective_scale = raw_eff if raw_eff > 0.0 else -1.0
	scale_base = maxf(0.01, float(p_config.get("scale_base", StageChapterDefinition.DEFAULT_SCALE_BASE)))
	scale_step = maxf(0.0, float(p_config.get("scale_step", StageChapterDefinition.DEFAULT_SCALE_STEP)))
	boss_scale_multiplier = maxf(0.01, float(p_config.get("boss_scale_multiplier", StageChapterDefinition.DEFAULT_BOSS_SCALE_MULTIPLIER)))
	map_stage_count = maxi(1, int(p_config.get("map_stage_count", 30)))

	var raw_fc: Variant = p_config.get("first_clear_rewards", {})
	if raw_fc is Dictionary:
		first_clear_rewards = (raw_fc as Dictionary).duplicate(true)
	var raw_ws: Variant = p_config.get("workstation_config", {})
	if raw_ws is Dictionary:
		workstation_config = (raw_ws as Dictionary).duplicate(true)

	prestige_level = maxi(0, int(p_config.get("prestige_level", 0)))
	overflow_enemies = maxi(0, int(p_config.get("overflow_enemies", 0)))
	overflow_stat_multiplier = maxf(1.0, float(p_config.get("overflow_stat_multiplier", 1.0)))
	prestige_stat_multiplier = maxf(0.01, float(p_config.get("prestige_stat_multiplier", 1.0)))
	drop_chance_multiplier = maxf(1.0, float(p_config.get("drop_chance_multiplier", 1.0)))
	prestige_bonus_rolls = maxi(0, int(p_config.get("prestige_bonus_rolls", 0)))
	var raw_mods: Variant = p_config.get("modifiers", null)
	if raw_mods is GlobalModifiers:
		modifiers = (raw_mods as GlobalModifiers).duplicate_mods()
	else:
		modifiers = GlobalModifiers.new()
		modifiers.exp_bonus_pct = maxf(0.0, float(p_config.get("exp_bonus_pct", 0.0)))
		modifiers.aurum_bonus_pct = maxf(0.0, float(p_config.get("aurum_bonus_pct", 0.0)))
		modifiers.drop_chance_bonus_pct = maxf(0.0, float(p_config.get("drop_chance_bonus_pct", 0.0)))
	has_exp_reward_override = bool(p_config.get("has_exp_reward_override", false))
	has_aurum_reward_override = bool(p_config.get("has_aurum_reward_override", false))


func is_battle_stage() -> bool:
	return stage_type == StageDefinition.TYPE_BATTLE


func is_resource_stage() -> bool:
	return stage_type == StageDefinition.TYPE_RESOURCE


func has_overflow_enemies() -> bool:
	return overflow_enemies > 0 and overflow_stat_multiplier > 1.0001


func compute_exp_reward_for_modifiers(p_mods: GlobalModifiers) -> int:
	var target_mods: GlobalModifiers = GlobalModifiers.safe(p_mods)
	var safe_bonus: float = maxf(0.0, target_mods.exp_bonus_pct)
	var current_bonus: float = exp_bonus_pct
	if is_equal_approx(safe_bonus, current_bonus):
		return exp_reward
	if has_exp_reward_override or enemies.is_empty():
		var base_val: float = float(exp_reward) / (1.0 + current_bonus)
		return maxi(0, int(round(base_val * (1.0 + safe_bonus))))
	var total_reward_mult: float = PrestigeScaling.compute_total_reward_multiplier(prestige_level, overflow_stat_multiplier)
	var exp_mult: float = total_reward_mult * (1.0 + safe_bonus)
	var sum_exp: int = 0
	for enemy: EnemyDefinition in enemies:
		if enemy != null:
			sum_exp += enemy.calculate_exp_reward(map_tier, stage_number, exp_mult)
	return sum_exp


func compute_aurum_reward_for_modifiers(p_mods: GlobalModifiers) -> int:
	var target_mods: GlobalModifiers = GlobalModifiers.safe(p_mods)
	var safe_bonus: float = maxf(0.0, target_mods.aurum_bonus_pct)
	var current_bonus: float = aurum_bonus_pct
	if is_equal_approx(safe_bonus, current_bonus):
		return aurum_reward
	if has_aurum_reward_override or enemies.is_empty():
		var base_val: float = float(aurum_reward) / (1.0 + current_bonus)
		return maxi(0, int(round(base_val * (1.0 + safe_bonus))))
	var total_reward_mult: float = PrestigeScaling.compute_total_reward_multiplier(prestige_level, overflow_stat_multiplier)
	var aurum_mult: float = total_reward_mult * (1.0 + safe_bonus)
	var sum_aurum: int = 0
	for enemy: EnemyDefinition in enemies:
		if enemy != null:
			sum_aurum += enemy.calculate_aurum_reward(map_tier, stage_number, aurum_mult)
	return sum_aurum


func compute_exp_reward_for_bonus(p_exp_bonus_pct: float) -> int:
	var tmp: GlobalModifiers = GlobalModifiers.new()
	tmp.exp_bonus_pct = maxf(0.0, p_exp_bonus_pct)
	return compute_exp_reward_for_modifiers(tmp)


func compute_aurum_reward_for_bonus(p_aurum_bonus_pct: float) -> int:
	var tmp: GlobalModifiers = GlobalModifiers.new()
	tmp.aurum_bonus_pct = maxf(0.0, p_aurum_bonus_pct)
	return compute_aurum_reward_for_modifiers(tmp)
