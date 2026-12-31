class_name MapDefinition
extends Resource

## World map definition backed by explicit 10-stage chapter JSON files.

const DEFAULT_CATALOG_PATH: String = "res://data/map_catalog.tres"
const DEFAULT_UNLOCK_NEXT_MAP_STAGE: int = 50

enum UnlockMode {
	FREE = 0,
	STAGE_CLEAR = 1,
	KEY_ITEM = 2,
}

@export var id: String = ""
@export_range(0, 999, 1) var order_index: int = 0
@export_range(1, 99, 1) var tier: int = 1
@export var unlock_mode: UnlockMode = UnlockMode.FREE
@export var unlock_key_item_id: String = ""
@export_range(0, 999, 1) var unlock_next_map_stage: int = DEFAULT_UNLOCK_NEXT_MAP_STAGE
@export var name_key: String = ""
@export var description_key: String = ""
@export_range(1, 999, 1) var min_recommended_level: int = 1
@export_range(0.1, 20.0, 0.1) var level_per_stage: float = 0.5
@export var stage_chapter_files: Array[String] = []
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

var stage_count: int:
	get:
		return get_effective_stage_count()

var _inline_chapters: Array[StageChapterDefinition] = []
var _loaded_chapters_cache: Array[StageChapterDefinition] = []
var _loaded_files_signature: String = ""
var _chapters_loaded: bool = false

static var _catalog: Array[MapDefinition] = []
static var _by_id: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	id = str(p_config.get("id", ""))
	order_index = maxi(0, int(p_config.get("order_index", 0)))
	tier = maxi(1, int(p_config.get("tier", 1)))
	if p_config.has("unlock_mode"):
		unlock_mode = int(p_config["unlock_mode"]) as UnlockMode
	else:
		unlock_mode = UnlockMode.STAGE_CLEAR if order_index > 0 else UnlockMode.FREE
	unlock_key_item_id = str(p_config.get("unlock_key_item_id", "")).strip_edges()
	unlock_next_map_stage = maxi(0, int(p_config.get("unlock_next_map_stage", DEFAULT_UNLOCK_NEXT_MAP_STAGE)))
	name_key = str(p_config.get("name_key", ""))
	description_key = str(p_config.get("description_key", ""))
	min_recommended_level = maxi(1, int(p_config.get("min_recommended_level", 1)))
	level_per_stage = maxf(0.1, float(p_config.get("level_per_stage", 0.5)))

	var raw_files: Variant = p_config.get("stage_chapter_files", [])
	if raw_files is Array:
		for f_val: Variant in raw_files as Array:
			var f_str: String = str(f_val).strip_edges()
			if not f_str.is_empty():
				stage_chapter_files.append(f_str)

	var raw_chapters: Variant = p_config.get("chapters", [])
	if raw_chapters is Array:
		for ch_val: Variant in raw_chapters as Array:
			if ch_val is StageChapterDefinition:
				_inline_chapters.append(ch_val as StageChapterDefinition)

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


func get_chapters() -> Array[StageChapterDefinition]:
	if not _inline_chapters.is_empty():
		_sync_drop_table_stage_counts(_inline_chapters)
		return _inline_chapters

	var sig: String = "|".join(stage_chapter_files)
	if _chapters_loaded and _loaded_files_signature == sig:
		return _loaded_chapters_cache

	_loaded_chapters_cache = StageChapterLoader.load_chapters(stage_chapter_files)
	_loaded_files_signature = sig
	_chapters_loaded = true
	_sync_drop_table_stage_counts(_loaded_chapters_cache)
	return _loaded_chapters_cache


func clear_chapter_cache() -> void:
	_loaded_chapters_cache.clear()
	_loaded_files_signature = ""
	_chapters_loaded = false


func get_effective_stage_count() -> int:
	var chapters: Array[StageChapterDefinition] = get_chapters()
	var total: int = 0
	for chapter: StageChapterDefinition in chapters:
		if chapter != null:
			total += chapter.get_stage_count()
	return total


func get_unlock_next_map_stage() -> int:
	var total_stages: int = get_effective_stage_count()
	if total_stages <= 0:
		return 0
	if unlock_next_map_stage <= 0:
		return total_stages
	return mini(unlock_next_map_stage, total_stages)


func get_chapter_for_stage(stage_number: int) -> StageChapterDefinition:
	if stage_number < 1:
		return null
	var chapters: Array[StageChapterDefinition] = get_chapters()
	for chapter: StageChapterDefinition in chapters:
		if chapter != null and chapter.has_stage(stage_number):
			return chapter
	return null


func get_stage_definition(stage_number: int) -> StageDefinition:
	var chapter: StageChapterDefinition = get_chapter_for_stage(stage_number)
	return chapter.get_stage(stage_number) if chapter != null else null


func get_effective_drop_table(stage_number: int = 1) -> StageDropTable:
	var chapter: StageChapterDefinition = get_chapter_for_stage(stage_number)
	if chapter == null:
		return null
	var stage_def: StageDefinition = chapter.get_stage(stage_number)
	if stage_def != null and stage_def.drop_table != null:
		return stage_def.drop_table
	return chapter.default_drop_table


func is_boss_stage(stage_number: int) -> bool:
	var stage_def: StageDefinition = get_stage_definition(stage_number)
	return stage_def != null and stage_def.is_boss


func is_battle_stage(stage_number: int) -> bool:
	var stage_def: StageDefinition = get_stage_definition(stage_number)
	return stage_def != null and stage_def.is_battle_stage()


func get_recommended_level(stage_number: int, prestige_level: int = 0) -> int:
	var total_stages: int = get_effective_stage_count()
	var clamped: int = clampi(stage_number, 1, maxi(1, total_stages))
	var stage_def: StageDefinition = get_stage_definition(clamped)
	var base_rec: int = 1
	if stage_def != null and stage_def.recommended_level > 0:
		base_rec = stage_def.recommended_level
	else:
		base_rec = min_recommended_level + int(floor(float(clamped - 1) * level_per_stage))
		if stage_def != null and stage_def.is_boss:
			base_rec += 1
		base_rec = maxi(1, base_rec)
	return PrestigeScaling.compute_recommended_level(base_rec, prestige_level)


func build_encounter(
	stage_number: int,
	prestige_level: int = 0,
	exp_bonus_pct: float = 0.0,
	aurum_bonus_pct: float = 0.0,
	drop_chance_bonus_pct: float = 0.0
) -> StageEncounter:
	var total_stages: int = get_effective_stage_count()
	var clamped: int = clampi(stage_number, 1, maxi(1, total_stages))
	var chapter: StageChapterDefinition = get_chapter_for_stage(clamped)
	var stage_def: StageDefinition = chapter.get_stage(clamped) if chapter != null else null

	var eff_stage_type: String = stage_def.stage_type if stage_def != null else StageDefinition.TYPE_BATTLE
	var eff_name_key: String = stage_def.name_key if stage_def != null else ""
	var boss_flag: bool = stage_def != null and stage_def.is_boss
	var scale_base: float = chapter.scale_base if chapter != null else StageChapterDefinition.DEFAULT_SCALE_BASE
	var scale_step: float = chapter.scale_step if chapter != null else StageChapterDefinition.DEFAULT_SCALE_STEP
	var boss_scale_mult: float = chapter.boss_scale_multiplier if chapter != null else StageChapterDefinition.DEFAULT_BOSS_SCALE_MULTIPLIER
	var stage_scale_mult: float = stage_def.scale_multiplier if stage_def != null else 1.0
	var stage_eff_scale: float = stage_def.effective_scale if stage_def != null else -1.0
	var eff_prestige: int = PrestigeScaling.clamp_prestige(prestige_level) if (stage_def != null and stage_def.is_battle_stage()) else 0

	var resolved_enemies: Array[EnemyDefinition] = []
	var resolved_spawns: Array[EnemySpawnSpec] = []
	if stage_def != null and stage_def.is_battle_stage():
		for spec: EnemySpawnSpec in stage_def.enemy_spawns:
			if spec == null:
				continue
			var enemy_def: EnemyDefinition = spec.resolve_enemy_def()
			if enemy_def == null:
				continue
			resolved_enemies.append(enemy_def)
			resolved_spawns.append(spec.with_resolved_enemy_def(enemy_def))

	var base_aurum: int = 0
	if stage_def != null and stage_def.aurum_reward_override >= 0:
		base_aurum = stage_def.aurum_reward_override
	else:
		for enemy: EnemyDefinition in resolved_enemies:
			base_aurum += enemy.calculate_aurum_reward(tier, clamped)

	var eff_drop_table: StageDropTable = get_effective_drop_table(clamped)
	if eff_drop_table != null and total_stages > 0:
		eff_drop_table.default_map_stage_count = total_stages

	var overflow_enemies: int = 0
	var overflow_stat_mult: float = 1.0
	var prestige_stat_mult: float = 1.0
	var safe_drop_bonus: float = maxf(0.0, drop_chance_bonus_pct)
	var drop_chance_mult: float = PrestigeScaling.compute_drop_chance_multiplier(eff_prestige) * (1.0 + safe_drop_bonus)
	var bonus_rolls: int = PrestigeScaling.compute_bonus_rolls(eff_prestige)
	var first_clear: Dictionary = stage_def.first_clear_rewards if stage_def != null else {}
	var workstation_cfg: Dictionary = stage_def.workstation_config if stage_def != null else {}

	if eff_prestige > 0 and stage_def != null and stage_def.is_battle_stage():
		var reinforcement_pool: Array[EnemyDefinition] = PrestigeScaling.build_reinforcement_pool(stage_def, resolved_spawns)
		var wave_info: Dictionary = PrestigeScaling.compute_wave_counts(
			resolved_spawns.size(),
			eff_prestige,
			not reinforcement_pool.is_empty()
		)
		var actual_extra: int = int(wave_info["actual_extra"])
		overflow_enemies = int(wave_info["overflow_enemies"])
		overflow_stat_mult = float(wave_info["overflow_stat_mult"])
		prestige_stat_mult = PrestigeScaling.compute_total_stat_multiplier(eff_prestige, overflow_stat_mult)

		if actual_extra > 0 and not reinforcement_pool.is_empty():
			var base_spawn_scale_by_id: Dictionary = {}
			for b_spec: EnemySpawnSpec in resolved_spawns:
				if b_spec != null and b_spec.enemy_def != null and not b_spec.resolve_is_boss(b_spec.enemy_def):
					if not base_spawn_scale_by_id.has(b_spec.enemy_def.id):
						base_spawn_scale_by_id[b_spec.enemy_def.id] = b_spec.scale_mult
			for k: int in range(actual_extra):
				var reinf_def: EnemyDefinition = reinforcement_pool[k % reinforcement_pool.size()]
				var reinf_scale_mult: float = float(base_spawn_scale_by_id.get(reinf_def.id, 1.0))
				resolved_enemies.append(reinf_def)
				resolved_spawns.append(EnemySpawnSpec.new({
					"enemy_id": reinf_def.id,
					"enemy_def": reinf_def,
					"scale_mult": reinf_scale_mult,
				}))

		first_clear = PrestigeScaling.build_milestone_first_clear_reward(
			self,
			clamped,
			eff_prestige,
			base_aurum,
			eff_drop_table
		)

	var safe_exp_bonus: float = maxf(0.0, exp_bonus_pct)
	var safe_aurum_bonus: float = maxf(0.0, aurum_bonus_pct)
	var total_reward_mult: float = PrestigeScaling.compute_total_reward_multiplier(eff_prestige, overflow_stat_mult)
	var exp_reward_mult: float = total_reward_mult * (1.0 + safe_exp_bonus)
	var aurum_reward_mult: float = total_reward_mult * (1.0 + safe_aurum_bonus)
	var has_exp_override: bool = (stage_def != null and stage_def.exp_reward_override >= 0)
	var has_aurum_override: bool = (stage_def != null and stage_def.aurum_reward_override >= 0)
	var total_exp: int = 0
	if has_exp_override:
		total_exp = LibraryResearchService.apply_reward_bonus(
			PrestigeScaling.scale_reward_amount(stage_def.exp_reward_override, eff_prestige, overflow_stat_mult),
			safe_exp_bonus
		)
	else:
		for enemy: EnemyDefinition in resolved_enemies:
			total_exp += enemy.calculate_exp_reward(tier, clamped, exp_reward_mult)

	var total_aurum: int = 0
	if has_aurum_override:
		total_aurum = LibraryResearchService.apply_reward_bonus(
			PrestigeScaling.scale_reward_amount(stage_def.aurum_reward_override, eff_prestige, overflow_stat_mult),
			safe_aurum_bonus
		)
	else:
		for enemy: EnemyDefinition in resolved_enemies:
			total_aurum += enemy.calculate_aurum_reward(tier, clamped, aurum_reward_mult)

	return StageEncounter.new({
		"map_id": id,
		"map_tier": tier,
		"stage_number": clamped,
		"stage_type": eff_stage_type,
		"name_key": eff_name_key,
		"is_boss_stage": boss_flag,
		"enemies": resolved_enemies,
		"enemy_spawns": resolved_spawns,
		"recommended_level": get_recommended_level(clamped, eff_prestige),
		"exp_reward": total_exp,
		"aurum_reward": total_aurum,
		"drop_table": eff_drop_table,
		"stage_scale_multiplier": stage_scale_mult,
		"stage_effective_scale": stage_eff_scale,
		"scale_base": scale_base,
		"scale_step": scale_step,
		"boss_scale_multiplier": boss_scale_mult,
		"map_stage_count": maxi(1, total_stages),
		"first_clear_rewards": first_clear,
		"workstation_config": workstation_cfg,
		"prestige_level": eff_prestige,
		"overflow_enemies": overflow_enemies,
		"overflow_stat_multiplier": overflow_stat_mult,
		"prestige_stat_multiplier": prestige_stat_mult,
		"drop_chance_multiplier": drop_chance_mult,
		"prestige_bonus_rolls": bonus_rolls,
		"exp_bonus_pct": safe_exp_bonus,
		"aurum_bonus_pct": safe_aurum_bonus,
		"drop_chance_bonus_pct": safe_drop_bonus,
		"has_exp_reward_override": has_exp_override,
		"has_aurum_reward_override": has_aurum_override,
	})


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func _sync_drop_table_stage_counts(chapters: Array[StageChapterDefinition]) -> void:
	var total: int = 0
	for ch: StageChapterDefinition in chapters:
		if ch != null:
			total += ch.get_stage_count()
	if total <= 0:
		return
	for ch: StageChapterDefinition in chapters:
		if ch == null:
			continue
		if ch.default_drop_table != null:
			ch.default_drop_table.default_map_stage_count = total
		for stage_def: StageDefinition in ch.stages:
			if stage_def != null and stage_def.drop_table != null:
				stage_def.drop_table.default_map_stage_count = total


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
	for map_def: MapDefinition in _catalog:
		if map_def != null:
			map_def.clear_chapter_cache()
	_catalog.clear()
	_by_id.clear()
	StageChapterLoader.clear_cache()
	DropTableLoader.clear_cache()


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
