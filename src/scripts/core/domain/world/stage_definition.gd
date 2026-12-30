class_name StageDefinition
extends RefCounted

## Typed definition of a single map stage (battle or future resource/workstation node).

const TYPE_BATTLE: String = "battle"
const TYPE_RESOURCE: String = "resource"

var stage_number: int = 1
var stage_type: String = TYPE_BATTLE
var name_key: String = ""
var is_boss: bool = false
var recommended_level: int = -1
var enemy_spawns: Array[EnemySpawnSpec] = []
var scale_multiplier: float = 1.0
var effective_scale: float = -1.0
var exp_reward_override: int = -1
var aurum_reward_override: int = -1
var drop_table_ids: Array[String] = []
var drop_table: StageDropTable = null
var first_clear_rewards: Dictionary = {}
var workstation_config: Dictionary = {}
var prestige_reinforcements: Array[String] = []
var prestige_first_clear_overrides: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return

	stage_number = maxi(1, int(p_config.get("stage_number", p_config.get("stage", 1))))
	var raw_type: String = str(p_config.get("stage_type", p_config.get("type", TYPE_BATTLE))).strip_edges().to_lower()
	stage_type = raw_type if not raw_type.is_empty() else TYPE_BATTLE
	name_key = str(p_config.get("name_key", ""))
	is_boss = bool(p_config.get("is_boss", false))
	recommended_level = int(p_config.get("recommended_level", -1))

	var raw_spawns: Variant = p_config.get("enemy_spawns", p_config.get("enemies", []))
	if raw_spawns is Array:
		for item: Variant in raw_spawns as Array:
			if item is EnemySpawnSpec:
				enemy_spawns.append(item as EnemySpawnSpec)
			elif item is EnemyDefinition:
				var e_def: EnemyDefinition = item as EnemyDefinition
				enemy_spawns.append(EnemySpawnSpec.new({"enemy_def": e_def, "enemy_id": e_def.id}))
			elif item is String:
				var eid: String = str(item).strip_edges()
				if not eid.is_empty():
					enemy_spawns.append(EnemySpawnSpec.new({"enemy_id": eid}))
			elif item is Dictionary:
				enemy_spawns.append(EnemySpawnSpec.new(item as Dictionary))

	scale_multiplier = maxf(0.01, float(p_config.get("scale_multiplier", 1.0)))
	var raw_eff_scale: float = float(p_config.get("effective_scale", -1.0))
	effective_scale = raw_eff_scale if raw_eff_scale > 0.0 else -1.0

	if p_config.has("exp_reward_override"):
		exp_reward_override = int(p_config["exp_reward_override"])
	elif p_config.has("exp_reward"):
		exp_reward_override = int(p_config["exp_reward"])

	if p_config.has("aurum_reward_override"):
		aurum_reward_override = int(p_config["aurum_reward_override"])
	elif p_config.has("aurum_reward"):
		aurum_reward_override = int(p_config["aurum_reward"])

	var raw_dt_ids: Variant = p_config.get("drop_table_ids", [])
	if raw_dt_ids is Array:
		for raw_id: Variant in raw_dt_ids as Array:
			var tid: String = str(raw_id).strip_edges()
			if not tid.is_empty():
				drop_table_ids.append(tid)

	var raw_table: Variant = p_config.get("drop_table", null)
	if raw_table is StageDropTable:
		drop_table = raw_table as StageDropTable

	var raw_first_clear: Variant = p_config.get("first_clear_rewards", {})
	if raw_first_clear is Dictionary:
		first_clear_rewards = (raw_first_clear as Dictionary).duplicate(true)

	var raw_workstation: Variant = p_config.get("workstation_config", p_config.get("workstation", {}))
	if raw_workstation is Dictionary:
		workstation_config = (raw_workstation as Dictionary).duplicate(true)

	var raw_reinforcements: Variant = p_config.get("prestige_reinforcements", [])
	if raw_reinforcements is Array:
		for raw_eid: Variant in raw_reinforcements as Array:
			var eid: String = str(raw_eid).strip_edges()
			if not eid.is_empty():
				prestige_reinforcements.append(eid)

	var raw_prestige_fc: Variant = p_config.get("prestige_first_clear_overrides", {})
	if raw_prestige_fc is Dictionary:
		prestige_first_clear_overrides = (raw_prestige_fc as Dictionary).duplicate(true)


func is_battle_stage() -> bool:
	return stage_type == TYPE_BATTLE


func is_resource_stage() -> bool:
	return stage_type == TYPE_RESOURCE


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else ""
