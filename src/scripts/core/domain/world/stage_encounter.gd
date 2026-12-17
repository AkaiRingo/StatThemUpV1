class_name StageEncounter
extends RefCounted

## Resolved deterministic enemy wave, rewards, and drop table for a single map stage.

var map_id: String = ""
var map_tier: int = 1
var stage_number: int = 1
var is_boss_stage: bool = false
var enemies: Array[EnemyDefinition] = []
var recommended_level: int = 1
var exp_reward: int = 0
var aurum_reward: int = 0
var drop_table: StageDropTable = null


func _init(p_config: Dictionary = {}) -> void:
	map_id = str(p_config.get("map_id", ""))
	map_tier = maxi(1, int(p_config.get("map_tier", 1)))
	stage_number = maxi(1, int(p_config.get("stage_number", 1)))
	is_boss_stage = bool(p_config.get("is_boss_stage", false))
	var raw_enemies: Variant = p_config.get("enemies", [])
	if raw_enemies is Array:
		for item: Variant in raw_enemies as Array:
			if item is EnemyDefinition:
				enemies.append(item as EnemyDefinition)
	recommended_level = maxi(1, int(p_config.get("recommended_level", 1)))
	exp_reward = maxi(0, int(p_config.get("exp_reward", 0)))
	aurum_reward = maxi(0, int(p_config.get("aurum_reward", 0)))
	var raw_table: Variant = p_config.get("drop_table", null)
	if raw_table is StageDropTable:
		drop_table = raw_table as StageDropTable
