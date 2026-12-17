class_name MapDefinition
extends RefCounted

## World map chapter definition containing stages, boss cadence (every 10 stages), enemies, and loot pools.

const BOSS_STAGE_INTERVAL: int = 10
const DEFAULT_STAGES_PER_MAP: int = 30

var id: String = ""
var order_index: int = 0
var tier: int = 1
var name_key: String = ""
var description_key: String = ""
var stage_count: int = DEFAULT_STAGES_PER_MAP
var boss_interval: int = BOSS_STAGE_INTERVAL
var min_recommended_level: int = 1
var level_per_stage: float = 0.5
var regular_enemy_ids: Array[String] = []
var boss_enemy_id: String = ""
var drop_table: StageDropTable = null
var accent_color: Color = Color(0.28, 0.72, 0.40, 1)

static var _catalog: Array[MapDefinition] = []
static var _by_id: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	id = str(p_config.get("id", ""))
	order_index = maxi(0, int(p_config.get("order_index", 0)))
	tier = maxi(1, int(p_config.get("tier", 1)))
	name_key = str(p_config.get("name_key", ""))
	description_key = str(p_config.get("description_key", ""))
	stage_count = maxi(1, int(p_config.get("stage_count", DEFAULT_STAGES_PER_MAP)))
	boss_interval = maxi(1, int(p_config.get("boss_interval", BOSS_STAGE_INTERVAL)))
	min_recommended_level = maxi(1, int(p_config.get("min_recommended_level", 1)))
	level_per_stage = maxf(0.1, float(p_config.get("level_per_stage", 0.5)))
	var raw_reg: Variant = p_config.get("regular_enemy_ids", [])
	if raw_reg is Array:
		for eid: Variant in raw_reg as Array:
			regular_enemy_ids.append(str(eid))
	boss_enemy_id = str(p_config.get("boss_enemy_id", ""))
	var raw_table: Variant = p_config.get("drop_table", null)
	drop_table = raw_table as StageDropTable if raw_table is StageDropTable else StageDropTable.create_for_tier(tier)
	var raw_color: Variant = p_config.get("accent_color", accent_color)
	if raw_color is Color:
		accent_color = raw_color as Color


func is_boss_stage(stage_number: int) -> bool:
	return stage_number >= 1 and stage_number <= stage_count and (stage_number % boss_interval == 0)


func get_recommended_level(stage_number: int) -> int:
	var clamped: int = clampi(stage_number, 1, stage_count)
	var rec: int = min_recommended_level + int(floor(float(clamped - 1) * level_per_stage))
	if is_boss_stage(clamped):
		rec += 1
	return maxi(1, rec)


func build_encounter(stage_number: int) -> StageEncounter:
	var clamped: int = clampi(stage_number, 1, stage_count)
	var boss_flag: bool = is_boss_stage(clamped)
	var spawned: Array[EnemyDefinition] = []

	if boss_flag:
		var boss_def: EnemyDefinition = EnemyDefinition.get_by_id(boss_enemy_id)
		if boss_def != null:
			spawned.append(boss_def)
		if not regular_enemy_ids.is_empty():
			for escort_idx: int in range(2):
				var eid: String = regular_enemy_ids[(clamped + escort_idx) % regular_enemy_ids.size()]
				var escort_def: EnemyDefinition = EnemyDefinition.get_by_id(eid)
				if escort_def != null:
					spawned.append(escort_def)
	else:
		var wave_size: int = 4 if (tier >= 2 or clamped >= 11) else 3
		if not regular_enemy_ids.is_empty():
			for slot_idx: int in range(wave_size):
				var eid: String = regular_enemy_ids[(clamped + slot_idx - 1) % regular_enemy_ids.size()]
				var enemy_def: EnemyDefinition = EnemyDefinition.get_by_id(eid)
				if enemy_def != null:
					spawned.append(enemy_def)

	var total_exp: int = 0
	var total_aurum: int = 0
	for enemy: EnemyDefinition in spawned:
		total_exp += enemy.calculate_exp_reward(tier, clamped)
		total_aurum += enemy.calculate_aurum_reward(tier, clamped)

	return StageEncounter.new({
		"map_id": id,
		"map_tier": tier,
		"stage_number": clamped,
		"is_boss_stage": boss_flag,
		"enemies": spawned,
		"recommended_level": get_recommended_level(clamped),
		"exp_reward": total_exp,
		"aurum_reward": total_aurum,
		"drop_table": drop_table,
	})


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


static func all_maps() -> Array[MapDefinition]:
	_ensure_catalog()
	return _catalog.duplicate()


static func get_by_id(map_id: String) -> MapDefinition:
	_ensure_catalog()
	return _by_id.get(map_id, null) as MapDefinition


static func get_first_map() -> MapDefinition:
	_ensure_catalog()
	return _catalog[0] if not _catalog.is_empty() else null


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return

	var configs: Array[Dictionary] = [
		{
			"id": "map_whispering_woods",
			"order_index": 0,
			"tier": 1,
			"name_key": "MAP_WHISPERING_WOODS_NAME",
			"description_key": "MAP_WHISPERING_WOODS_DESC",
			"stage_count": DEFAULT_STAGES_PER_MAP,
			"boss_interval": BOSS_STAGE_INTERVAL,
			"min_recommended_level": 1,
			"level_per_stage": 0.5,
			"regular_enemy_ids": ["goblin_raider", "forest_archer", "swamp_shaman"],
			"boss_enemy_id": "boss_briar_warlord",
			"drop_table": StageDropTable.create_for_tier(1),
			"accent_color": Color(0.28, 0.72, 0.40, 1),
		},
		{
			"id": "map_ashen_crypt",
			"order_index": 1,
			"tier": 2,
			"name_key": "MAP_ASHEN_CRYPT_NAME",
			"description_key": "MAP_ASHEN_CRYPT_DESC",
			"stage_count": DEFAULT_STAGES_PER_MAP,
			"boss_interval": BOSS_STAGE_INTERVAL,
			"min_recommended_level": 16,
			"level_per_stage": 0.6,
			"regular_enemy_ids": ["skeleton_guard", "crypt_assassin", "ash_pyromancer"],
			"boss_enemy_id": "boss_ash_lich",
			"drop_table": StageDropTable.create_for_tier(2),
			"accent_color": Color(0.76, 0.42, 0.90, 1),
		},
		{
			"id": "map_obsidian_citadel",
			"order_index": 2,
			"tier": 3,
			"name_key": "MAP_OBSIDIAN_CITADEL_NAME",
			"description_key": "MAP_OBSIDIAN_CITADEL_DESC",
			"stage_count": DEFAULT_STAGES_PER_MAP,
			"boss_interval": BOSS_STAGE_INTERVAL,
			"min_recommended_level": 34,
			"level_per_stage": 0.8,
			"regular_enemy_ids": ["obsidian_sentinel", "frost_stalker", "ash_pyromancer"],
			"boss_enemy_id": "boss_obsidian_tyrant",
			"drop_table": StageDropTable.create_for_tier(3),
			"accent_color": Color(0.95, 0.52, 0.26, 1),
		},
	]

	for cfg: Dictionary in configs:
		var map_def: MapDefinition = MapDefinition.new(cfg)
		_catalog.append(map_def)
		_by_id[map_def.id] = map_def
