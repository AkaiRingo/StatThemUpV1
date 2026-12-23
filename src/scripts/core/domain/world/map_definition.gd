class_name MapDefinition
extends Resource

## World map chapter definition containing stages, boss cadence (every 10 stages), enemies, and loot pools.

const DEFAULT_CATALOG_PATH: String = "res://data/map_catalog.tres"
const BOSS_STAGE_INTERVAL: int = 10
const DEFAULT_STAGES_PER_MAP: int = 30

@export var id: String = ""
@export_range(0, 999, 1) var order_index: int = 0
@export_range(1, 99, 1) var tier: int = 1
@export var name_key: String = ""
@export var description_key: String = ""
@export_range(1, 999, 1) var stage_count: int = DEFAULT_STAGES_PER_MAP
@export_range(1, 100, 1) var boss_interval: int = BOSS_STAGE_INTERVAL
@export_range(1, 999, 1) var min_recommended_level: int = 1
@export_range(0.1, 20.0, 0.1) var level_per_stage: float = 0.5
@export var regular_enemies: Array[EnemyDefinition] = []
@export var boss_enemy: EnemyDefinition = null
@export var drop_table: StageDropTable = null
@export var stage_bundles: Array[StageBundleDefinition] = []
@export var accent_color: Color = Color(0.28, 0.72, 0.40, 1)
@export var battle_background: Texture2D = null
@export var arena_lighting_enabled: bool = false
@export var unit_ambient_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var unit_ground_shadow_tint: Color = Color(0.45, 0.55, 0.48, 1.0)
@export_range(0.0, 1.0, 0.05) var unit_ground_shadow_strength: float = 0.45
@export var unit_sky_fill_color: Color = Color(0.55, 0.78, 0.90, 1.0)
@export_range(0.0, 0.5, 0.02) var unit_sky_fill_strength: float = 0.14
@export var unit_depth_mist_color: Color = Color(0.18, 0.30, 0.32, 1.0)
@export_range(0.0, 0.4, 0.02) var unit_depth_mist_strength: float = 0.10
@export var ground_shadow_color: Color = Color(0.04, 0.05, 0.08, 1.0)
@export var atmosphere_light_color: Color = Color(0.52, 0.80, 0.88, 1.0)
@export var atmosphere_mote_color: Color = Color(0.76, 0.96, 0.56, 1.0)

var _legacy_regular_enemy_ids: Array[String] = []
var _legacy_boss_enemy_id: String = ""

var regular_enemy_ids: Array[String]:
	get:
		if not regular_enemies.is_empty():
			var ids: Array[String] = []
			for e: EnemyDefinition in regular_enemies:
				if e != null and not e.id.is_empty():
					ids.append(e.id)
			return ids
		return _legacy_regular_enemy_ids.duplicate()
	set(value):
		_legacy_regular_enemy_ids = value.duplicate()

var boss_enemy_id: String:
	get:
		if boss_enemy != null and not boss_enemy.id.is_empty():
			return boss_enemy.id
		return _legacy_boss_enemy_id
	set(value):
		_legacy_boss_enemy_id = value

static var _catalog: Array[MapDefinition] = []
static var _by_id: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	id = str(p_config.get("id", ""))
	order_index = maxi(0, int(p_config.get("order_index", 0)))
	tier = maxi(1, int(p_config.get("tier", 1)))
	name_key = str(p_config.get("name_key", ""))
	description_key = str(p_config.get("description_key", ""))
	stage_count = maxi(1, int(p_config.get("stage_count", DEFAULT_STAGES_PER_MAP)))
	boss_interval = maxi(1, int(p_config.get("boss_interval", BOSS_STAGE_INTERVAL)))
	min_recommended_level = maxi(1, int(p_config.get("min_recommended_level", 1)))
	level_per_stage = maxf(0.1, float(p_config.get("level_per_stage", 0.5)))
	var raw_reg_objs: Variant = p_config.get("regular_enemies", [])
	if raw_reg_objs is Array:
		for e_obj: Variant in raw_reg_objs as Array:
			if e_obj is EnemyDefinition:
				regular_enemies.append(e_obj as EnemyDefinition)
	var raw_reg: Variant = p_config.get("regular_enemy_ids", [])
	if raw_reg is Array:
		for eid: Variant in raw_reg as Array:
			_legacy_regular_enemy_ids.append(str(eid))
	var raw_boss_obj: Variant = p_config.get("boss_enemy", null)
	if raw_boss_obj is EnemyDefinition:
		boss_enemy = raw_boss_obj as EnemyDefinition
	_legacy_boss_enemy_id = str(p_config.get("boss_enemy_id", ""))
	var raw_table: Variant = p_config.get("drop_table", null)
	drop_table = raw_table as StageDropTable if raw_table is StageDropTable else StageDropTable.create_for_tier(tier)
	var raw_bundles: Variant = p_config.get("stage_bundles", [])
	if raw_bundles is Array:
		for b_obj: Variant in raw_bundles as Array:
			if b_obj is StageBundleDefinition:
				stage_bundles.append(b_obj as StageBundleDefinition)
	if not stage_bundles.is_empty() and not p_config.has("stage_count"):
		stage_count = get_effective_stage_count()
	var raw_color: Variant = p_config.get("accent_color", accent_color)
	if raw_color is Color:
		accent_color = raw_color as Color
	var raw_bg: Variant = p_config.get("battle_background", null)
	if raw_bg is Texture2D:
		battle_background = raw_bg as Texture2D
	arena_lighting_enabled = bool(p_config.get("arena_lighting_enabled", arena_lighting_enabled))
	var raw_amb: Variant = p_config.get("unit_ambient_tint", unit_ambient_tint)
	if raw_amb is Color:
		unit_ambient_tint = raw_amb as Color
	var raw_gst: Variant = p_config.get("unit_ground_shadow_tint", unit_ground_shadow_tint)
	if raw_gst is Color:
		unit_ground_shadow_tint = raw_gst as Color
	unit_ground_shadow_strength = clampf(float(p_config.get("unit_ground_shadow_strength", unit_ground_shadow_strength)), 0.0, 1.0)
	var raw_sfc: Variant = p_config.get("unit_sky_fill_color", unit_sky_fill_color)
	if raw_sfc is Color:
		unit_sky_fill_color = raw_sfc as Color
	unit_sky_fill_strength = clampf(float(p_config.get("unit_sky_fill_strength", unit_sky_fill_strength)), 0.0, 0.5)
	var raw_dmc: Variant = p_config.get("unit_depth_mist_color", unit_depth_mist_color)
	if raw_dmc is Color:
		unit_depth_mist_color = raw_dmc as Color
	unit_depth_mist_strength = clampf(float(p_config.get("unit_depth_mist_strength", unit_depth_mist_strength)), 0.0, 0.4)
	var raw_gsc: Variant = p_config.get("ground_shadow_color", ground_shadow_color)
	if raw_gsc is Color:
		ground_shadow_color = raw_gsc as Color
	var raw_alc: Variant = p_config.get("atmosphere_light_color", atmosphere_light_color)
	if raw_alc is Color:
		atmosphere_light_color = raw_alc as Color
	var raw_amc: Variant = p_config.get("atmosphere_mote_color", atmosphere_mote_color)
	if raw_amc is Color:
		atmosphere_mote_color = raw_amc as Color


func get_arena_lighting_config() -> Dictionary:
	return {
		"enabled": arena_lighting_enabled,
		"ambient_tint": unit_ambient_tint,
		"ground_shadow_tint": unit_ground_shadow_tint,
		"ground_shadow_strength": unit_ground_shadow_strength,
		"sky_fill_color": unit_sky_fill_color,
		"sky_fill_strength": unit_sky_fill_strength,
		"depth_mist_color": unit_depth_mist_color,
		"depth_mist_strength": unit_depth_mist_strength,
		"ground_shadow_color": ground_shadow_color,
		"atmosphere_light_color": atmosphere_light_color,
		"atmosphere_mote_color": atmosphere_mote_color,
	}


func get_regular_enemies() -> Array[EnemyDefinition]:
	var out: Array[EnemyDefinition] = []
	if not regular_enemies.is_empty():
		for e_obj: EnemyDefinition in regular_enemies:
			if e_obj != null:
				out.append(e_obj)
		return out
	for eid: String in _legacy_regular_enemy_ids:
		var enemy_def: EnemyDefinition = EnemyDefinition.get_by_id(eid)
		if enemy_def != null:
			out.append(enemy_def)
	return out


func get_boss_enemy() -> EnemyDefinition:
	if boss_enemy != null:
		return boss_enemy
	if not _legacy_boss_enemy_id.is_empty():
		return EnemyDefinition.get_by_id(_legacy_boss_enemy_id)
	return null


func get_effective_stage_count() -> int:
	if not stage_bundles.is_empty():
		var total: int = 0
		for bundle: StageBundleDefinition in stage_bundles:
			if bundle != null:
				total += bundle.get_total_stage_count()
		if total > 0:
			return total
	return stage_count


func resolve_bundle_for_stage(stage_number: int) -> Dictionary:
	if stage_bundles.is_empty() or stage_number < 1:
		return {}
	var cursor: int = 1
	for idx: int in range(stage_bundles.size()):
		var bundle: StageBundleDefinition = stage_bundles[idx]
		if bundle == null:
			continue
		var count: int = bundle.get_total_stage_count()
		if stage_number >= cursor and stage_number < cursor + count:
			return {
				"bundle": bundle,
				"bundle_index": idx,
				"local_stage": stage_number - cursor + 1,
			}
		cursor += count
	return {}


func get_effective_drop_table(stage_number: int = 1) -> StageDropTable:
	var bundle_info: Dictionary = resolve_bundle_for_stage(stage_number)
	if not bundle_info.is_empty():
		var bundle: StageBundleDefinition = bundle_info["bundle"] as StageBundleDefinition
		if bundle != null and bundle.drop_table != null:
			return bundle.drop_table
	if drop_table != null:
		return drop_table
	return StageDropTable.create_for_tier(tier)


func is_boss_stage(stage_number: int) -> bool:
	var total_stages: int = get_effective_stage_count()
	if stage_number < 1 or stage_number > total_stages:
		return false
	var bundle_info: Dictionary = resolve_bundle_for_stage(stage_number)
	if not bundle_info.is_empty():
		var bundle: StageBundleDefinition = bundle_info["bundle"] as StageBundleDefinition
		return bundle != null and bundle.is_local_boss_stage(int(bundle_info["local_stage"]))
	return stage_number % boss_interval == 0


func get_recommended_level(stage_number: int) -> int:
	var clamped: int = clampi(stage_number, 1, get_effective_stage_count())
	var rec: int = min_recommended_level + int(floor(float(clamped - 1) * level_per_stage))
	if is_boss_stage(clamped):
		rec += 1
	return maxi(1, rec)


func build_encounter(stage_number: int) -> StageEncounter:
	var clamped: int = clampi(stage_number, 1, get_effective_stage_count())
	var boss_flag: bool = is_boss_stage(clamped)
	var spawned: Array[EnemyDefinition] = []
	var reg_pool: Array[EnemyDefinition] = get_regular_enemies()
	var bundle_info: Dictionary = resolve_bundle_for_stage(clamped)

	if not bundle_info.is_empty():
		var bundle: StageBundleDefinition = bundle_info["bundle"] as StageBundleDefinition
		spawned = bundle.build_enemies_for_local_stage(
			int(bundle_info["local_stage"]),
			reg_pool,
			get_boss_enemy()
		)
	elif boss_flag:
		var boss_def: EnemyDefinition = get_boss_enemy()
		if boss_def != null:
			spawned.append(boss_def)
		if not reg_pool.is_empty():
			for escort_idx: int in range(2):
				var escort_def: EnemyDefinition = reg_pool[(clamped + escort_idx) % reg_pool.size()]
				if escort_def != null:
					spawned.append(escort_def)
	else:
		var wave_size: int = 4 if (tier >= 2 or clamped >= 11) else 3
		if not reg_pool.is_empty():
			for slot_idx: int in range(wave_size):
				var enemy_def: EnemyDefinition = reg_pool[(clamped + slot_idx - 1) % reg_pool.size()]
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
		"drop_table": get_effective_drop_table(clamped),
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


static func set_catalog(maps: Array[MapDefinition]) -> void:
	_catalog.clear()
	_by_id.clear()
	var sorted_maps: Array[MapDefinition] = []
	for map_def: MapDefinition in maps:
		if map_def != null and not map_def.id.is_empty():
			sorted_maps.append(map_def)
	sorted_maps.sort_custom(func(a: MapDefinition, b: MapDefinition) -> bool:
		return a.order_index < b.order_index
	)
	for map_def: MapDefinition in sorted_maps:
		_catalog.append(map_def)
		_by_id[map_def.id] = map_def


static func clear_catalog_cache() -> void:
	_catalog.clear()
	_by_id.clear()


static func load_default_catalog() -> MapCatalog:
	if ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		return ResourceLoader.load(DEFAULT_CATALOG_PATH) as MapCatalog
	return null


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return
	var active_cfg: GameConfiguration = GameConfiguration.get_active()
	if active_cfg != null and active_cfg.map_catalog != null:
		set_catalog(active_cfg.map_catalog.maps)
		return
	var cat: MapCatalog = load_default_catalog()
	if cat != null:
		set_catalog(cat.maps)
