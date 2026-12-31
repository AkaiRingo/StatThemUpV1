class_name GameConfiguration
extends Resource

## Central orchestrator Resource bundling catalogs, starter save configs, and gameplay tuning.

const DEFAULT_CONFIG_PATH: String = "res://data/game_configuration.tres"

@export_group("Catalogs")
@export var item_catalog: ItemCatalog = null
@export var enemy_catalog: EnemyCatalog = null
@export var map_catalog: MapCatalog = null
@export var library_research_tree: LibraryResearchTreeDefinition = null
@export var crafting_recipe_catalog: CraftingRecipeCatalog = null

@export_group("Starter Save")
@export var starter_inventory: StarterInventoryConfig = null
@export var starter_team: StarterTeamConfig = null

@export_group("Gameplay Tuning")
@export_range(1, 200, 1) var default_inventory_size: int = GameConfig.INVENTORY_DEFAULT_SIZE
@export_range(1, 20, 1) var stat_points_per_level: int = GameConfig.CHARACTER_STATS_PER_LEVEL
@export_range(1, 24, 1) var default_afk_cap_hours: int = AfkState.DEFAULT_CAP_HOURS
@export_range(0.05, 5.0, 0.05) var offline_exp_multiplier: float = 0.25
@export_range(10.0, 600.0, 5.0) var battle_timer_seconds: float = 60.0
@export_range(0.0, 1.0, 0.05) var cleared_stage_buff_bonus: float = 0.10
@export_range(10.0, 1000.0, 5.0) var crit_rating_k_base: float = 80.0
@export_range(0.0, 200.0, 1.0) var crit_rating_k_per_level: float = 8.0
@export_range(10.0, 1000.0, 5.0) var dodge_rating_k_base: float = 80.0
@export_range(0.0, 200.0, 1.0) var dodge_rating_k_per_level: float = 8.0
@export_range(10.0, 1000.0, 5.0) var initiative_base_speed: float = 100.0
@export_range(0.1, 5.0, 0.05) var initiative_max_speed_bonus: float = 1.0
@export_range(10.0, 1000.0, 5.0) var initiative_rating_k: float = 80.0
@export_range(120.0, 1000.0, 10.0) var max_crit_damage_percent: float = 300.0

@export_group("Skill Progression")
@export_range(1, 10000, 1) var skill_base_exp_per_victory: int = 100
@export_range(0, 50, 1) var skill_exp_grace_levels: int = 3
@export_range(0.1, 1.0, 0.01) var skill_exp_decay_factor: float = 0.85
@export_range(1, 100, 1) var skill_min_exp_per_victory: int = 1
@export_range(0.0, 0.5, 0.01) var skill_scaling_bonus_per_level: float = 0.05

@export_group("Rune Drops")
@export_range(0.0, 100.0, 0.1) var rune_rarity_weight_common: float = 55.0
@export_range(0.0, 100.0, 0.1) var rune_rarity_weight_uncommon: float = 28.0
@export_range(0.0, 100.0, 0.1) var rune_rarity_weight_rare: float = 11.5
@export_range(0.0, 100.0, 0.1) var rune_rarity_weight_epic: float = 4.2
@export_range(0.0, 100.0, 0.1) var rune_rarity_weight_legendary: float = 1.0
@export_range(0.0, 100.0, 0.1) var rune_rarity_weight_mythic: float = 0.3

@export_group("Library & Mastery")
@export_range(1, 10, 1) var library_base_research_slots: int = 1
@export_range(0.0, 1.0, 0.05) var library_research_cancel_refund_ratio: float = 0.80
@export_range(0.0, 1.0, 0.05) var skill_reset_refund_ratio: float = 0.80
@export_range(0.0, 10.0, 0.05) var skill_reset_aurum_per_exp: float = 0.25
@export_range(0, 100000, 10) var skill_reset_min_aurum_cost: int = 50
@export_range(2, 10, 1) var rune_fusion_required_count: int = 3
@export_range(0, 1000000, 50) var rune_fusion_cost_common_to_uncommon: int = 100
@export_range(0, 1000000, 50) var rune_fusion_cost_uncommon_to_rare: int = 300
@export_range(0, 1000000, 50) var rune_fusion_cost_rare_to_epic: int = 900
@export_range(0, 1000000, 100) var rune_fusion_cost_epic_to_legendary: int = 2500
@export_range(0, 1000000, 100) var rune_fusion_cost_legendary_to_mythic: int = 7500

@export_group("Skill Tree")
@export_range(1, 20, 1) var skill_point_level_interval: int = 3
@export_range(1, 100, 1) var skill_tree_specialization_min_level: int = 25
@export_range(0, 100000, 10) var skill_tree_reset_base_aurum: int = 100
@export_range(0, 100000, 10) var skill_tree_reset_aurum_per_point: int = 150

@export_group("Combat Replays")
@export var replay_recording_enabled_default: bool = true
@export_range(1, 50, 1) var replay_recent_history_limit: int = 3
@export_range(0, 50, 1) var replay_max_pinned_count: int = 3
@export_range(1, 100, 1) var replay_schema_version: int = 1

@export_group("Battle Entry")
@export_range(0.0, 2.0, 0.05) var stage_zap_entry_delay_sec: float = 0.30
@export_range(0.1, 2.0, 0.05) var entry_hero_run_duration_sec: float = 0.42
@export_range(0.1, 2.0, 0.05) var entry_enemy_leap_duration_sec: float = 0.48
@export_range(10.0, 240.0, 5.0) var entry_enemy_leap_arc_min_px: float = 70.0
@export_range(10.0, 280.0, 5.0) var entry_enemy_leap_arc_max_px: float = 110.0

@export_group("Stage Prestige")
@export_range(0, 100, 1) var max_prestige_level: int = 10
@export_range(1, 20, 1) var prestige_enemy_step_interval: int = 1
@export_range(1, 20, 1) var prestige_milestone_interval: int = 2
@export_range(1, 20, 1) var prestige_bonus_roll_interval: int = 1
@export_range(1, 12, 1) var max_enemies_per_wave: int = 6
@export_range(0.0, 2.0, 0.05) var prestige_overflow_alpha: float = 0.70
@export_range(0.0, 2.0, 0.01) var prestige_stat_linear_per_level: float = 0.25
@export_range(1.0, 2.0, 0.01) var prestige_stat_exp_base: float = 1.18
@export_range(0.0, 10.0, 0.1) var prestige_rec_level_per_level: float = 3.0
@export_range(0.0, 1.0, 0.01) var prestige_drop_chance_per_level: float = 0.20
@export_range(0.0, 2.0, 0.01) var prestige_reward_mult_per_level: float = 0.35
@export_range(0.0, 0.3, 0.005) var prestige_rarity_progress_shift_per_level: float = 0.06

static var _active: GameConfiguration = null


static func load_default() -> GameConfiguration:
	if ResourceLoader.exists(DEFAULT_CONFIG_PATH):
		return ResourceLoader.load(DEFAULT_CONFIG_PATH) as GameConfiguration
	return null


static func reload_default() -> GameConfiguration:
	if not ResourceLoader.exists(DEFAULT_CONFIG_PATH):
		return null
	var cfg: GameConfiguration = ResourceLoader.load(
		DEFAULT_CONFIG_PATH,
		"",
		ResourceLoader.CACHE_MODE_REPLACE
	) as GameConfiguration
	if cfg != null:
		if cfg.starter_team != null and not cfg.starter_team.resource_path.is_empty() and ResourceLoader.exists(cfg.starter_team.resource_path):
			var reloaded_team: StarterTeamConfig = ResourceLoader.load(
				cfg.starter_team.resource_path,
				"",
				ResourceLoader.CACHE_MODE_REPLACE
			) as StarterTeamConfig
			if reloaded_team != null:
				cfg.starter_team = reloaded_team
		if cfg.starter_inventory != null and not cfg.starter_inventory.resource_path.is_empty() and ResourceLoader.exists(cfg.starter_inventory.resource_path):
			var reloaded_inv: StarterInventoryConfig = ResourceLoader.load(
				cfg.starter_inventory.resource_path,
				"",
				ResourceLoader.CACHE_MODE_REPLACE
			) as StarterInventoryConfig
			if reloaded_inv != null:
				cfg.starter_inventory = reloaded_inv
	return cfg


static func get_active() -> GameConfiguration:
	if _active == null:
		_active = load_default()
	return _active


static func has_active() -> bool:
	return _active != null


static func set_active(config: GameConfiguration) -> void:
	_active = config
	if _active != null:
		_active.apply_catalogs()
	else:
		EnemyDefinition.clear_catalog_cache()
		MapDefinition.clear_catalog_cache()
		SkillTreeDefinition.clear_catalog_cache()
		LibraryResearchTreeDefinition.clear_catalog_cache()
		CraftingService.clear_catalog_cache()


static func get_default_inventory_size() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.default_inventory_size if cfg != null else GameConfig.INVENTORY_DEFAULT_SIZE)


static func get_default_afk_cap_hours() -> int:
	var cfg: GameConfiguration = get_active()
	return clampi(
		cfg.default_afk_cap_hours if cfg != null else AfkState.DEFAULT_CAP_HOURS,
		AfkState.MIN_CAP_HOURS,
		AfkState.MAX_CAP_HOURS
	)


static func get_offline_exp_multiplier(extra_bonus: float = 0.0) -> float:
	var cfg: GameConfiguration = get_active()
	var base_mult: float = cfg.offline_exp_multiplier if cfg != null else 0.25
	return maxf(0.0, base_mult + extra_bonus)


static func get_battle_timer_seconds() -> float:
	var cfg: GameConfiguration = get_active()
	var seconds: float = cfg.battle_timer_seconds if cfg != null else 60.0
	return maxf(1.0, seconds)


static func get_cleared_stage_buff_bonus() -> float:
	var cfg: GameConfiguration = get_active()
	var bonus: float = cfg.cleared_stage_buff_bonus if cfg != null else 0.10
	return maxf(0.0, bonus)


static func get_crit_rating_k_base() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(1.0, cfg.crit_rating_k_base if cfg != null else 80.0)


static func get_crit_rating_k_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.crit_rating_k_per_level if cfg != null else 8.0)


static func get_dodge_rating_k_base() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(1.0, cfg.dodge_rating_k_base if cfg != null else 80.0)


static func get_dodge_rating_k_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.dodge_rating_k_per_level if cfg != null else 8.0)


static func get_initiative_base_speed() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(1.0, cfg.initiative_base_speed if cfg != null else 100.0)


static func get_initiative_max_speed_bonus() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.initiative_max_speed_bonus if cfg != null else 1.0)


static func get_initiative_rating_k() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(1.0, cfg.initiative_rating_k if cfg != null else 80.0)


static func get_max_crit_damage_percent() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(120.0, cfg.max_crit_damage_percent if cfg != null else 300.0)


static func get_skill_base_exp_per_victory() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.skill_base_exp_per_victory if cfg != null else 100)


static func get_skill_exp_grace_levels() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(0, cfg.skill_exp_grace_levels if cfg != null else 3)


static func get_skill_exp_decay_factor() -> float:
	var cfg: GameConfiguration = get_active()
	return clampf(cfg.skill_exp_decay_factor if cfg != null else 0.85, 0.1, 1.0)


static func get_skill_min_exp_per_victory() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.skill_min_exp_per_victory if cfg != null else 1)


static func get_skill_scaling_bonus_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.skill_scaling_bonus_per_level if cfg != null else 0.05)


static func get_rune_rarity_weights() -> Dictionary:
	var cfg: GameConfiguration = get_active()
	if cfg == null:
		return {
			ItemEnums.RarityType.COMMON: 55.0,
			ItemEnums.RarityType.UNCOMMON: 28.0,
			ItemEnums.RarityType.RARE: 11.5,
			ItemEnums.RarityType.EPIC: 4.2,
			ItemEnums.RarityType.LEGENDARY: 1.0,
			ItemEnums.RarityType.MYTHIC: 0.3,
		}
	return {
		ItemEnums.RarityType.COMMON: maxf(0.0, cfg.rune_rarity_weight_common),
		ItemEnums.RarityType.UNCOMMON: maxf(0.0, cfg.rune_rarity_weight_uncommon),
		ItemEnums.RarityType.RARE: maxf(0.0, cfg.rune_rarity_weight_rare),
		ItemEnums.RarityType.EPIC: maxf(0.0, cfg.rune_rarity_weight_epic),
		ItemEnums.RarityType.LEGENDARY: maxf(0.0, cfg.rune_rarity_weight_legendary),
		ItemEnums.RarityType.MYTHIC: maxf(0.0, cfg.rune_rarity_weight_mythic),
	}


static func get_library_base_research_slots() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.library_base_research_slots if cfg != null else 1)


static func get_library_research_cancel_refund_ratio() -> float:
	var cfg: GameConfiguration = get_active()
	return clampf(cfg.library_research_cancel_refund_ratio if cfg != null else 0.80, 0.0, 1.0)


static func get_skill_reset_refund_ratio() -> float:
	var cfg: GameConfiguration = get_active()
	return clampf(cfg.skill_reset_refund_ratio if cfg != null else 0.80, 0.0, 1.0)


static func get_skill_reset_aurum_per_exp() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.skill_reset_aurum_per_exp if cfg != null else 0.25)


static func get_skill_reset_min_aurum_cost() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(0, cfg.skill_reset_min_aurum_cost if cfg != null else 50)


static func get_rune_fusion_required_count() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(2, cfg.rune_fusion_required_count if cfg != null else 3)


static func get_rune_fusion_aurum_cost(source_rarity: ItemEnums.RarityType) -> int:
	var cfg: GameConfiguration = get_active()
	match source_rarity:
		ItemEnums.RarityType.COMMON:
			return maxi(0, cfg.rune_fusion_cost_common_to_uncommon if cfg != null else 100)
		ItemEnums.RarityType.UNCOMMON:
			return maxi(0, cfg.rune_fusion_cost_uncommon_to_rare if cfg != null else 300)
		ItemEnums.RarityType.RARE:
			return maxi(0, cfg.rune_fusion_cost_rare_to_epic if cfg != null else 900)
		ItemEnums.RarityType.EPIC:
			return maxi(0, cfg.rune_fusion_cost_epic_to_legendary if cfg != null else 2500)
		ItemEnums.RarityType.LEGENDARY:
			return maxi(0, cfg.rune_fusion_cost_legendary_to_mythic if cfg != null else 7500)
	return -1


static func get_skill_point_level_interval() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.skill_point_level_interval if cfg != null else 3)


static func get_skill_tree_specialization_min_level() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.skill_tree_specialization_min_level if cfg != null else 25)


static func get_skill_tree_reset_base_aurum() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(0, cfg.skill_tree_reset_base_aurum if cfg != null else 100)


static func get_skill_tree_reset_aurum_per_point() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(0, cfg.skill_tree_reset_aurum_per_point if cfg != null else 150)


static func get_replay_recording_enabled_default() -> bool:
	var cfg: GameConfiguration = get_active()
	return cfg.replay_recording_enabled_default if cfg != null else true


static func get_replay_recent_history_limit(_battle_mode: String = "") -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.replay_recent_history_limit if cfg != null else 3)


static func get_replay_max_pinned_count() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(0, cfg.replay_max_pinned_count if cfg != null else 3)


static func get_replay_schema_version() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.replay_schema_version if cfg != null else 1)


static func get_stage_zap_entry_delay_sec() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.stage_zap_entry_delay_sec if cfg != null else 0.30)


static func get_entry_hero_run_duration_sec() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.1, cfg.entry_hero_run_duration_sec if cfg != null else 0.42)


static func get_entry_enemy_leap_duration_sec() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.1, cfg.entry_enemy_leap_duration_sec if cfg != null else 0.48)


static func get_entry_enemy_leap_arc_min_px() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.entry_enemy_leap_arc_min_px if cfg != null else 70.0)


static func get_entry_enemy_leap_arc_max_px() -> float:
	var cfg: GameConfiguration = get_active()
	var min_arc: float = get_entry_enemy_leap_arc_min_px()
	var max_arc: float = cfg.entry_enemy_leap_arc_max_px if cfg != null else 110.0
	return maxf(min_arc, max_arc)


static func get_max_prestige_level() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(0, cfg.max_prestige_level if cfg != null else 10)


static func get_prestige_enemy_step_interval() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.prestige_enemy_step_interval if cfg != null else 1)


static func get_prestige_milestone_interval() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.prestige_milestone_interval if cfg != null else 2)


static func get_prestige_bonus_roll_interval() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.prestige_bonus_roll_interval if cfg != null else 1)


static func get_max_enemies_per_wave() -> int:
	var cfg: GameConfiguration = get_active()
	return maxi(1, cfg.max_enemies_per_wave if cfg != null else 6)


static func get_prestige_overflow_alpha() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.prestige_overflow_alpha if cfg != null else 0.70)


static func get_prestige_stat_linear_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.prestige_stat_linear_per_level if cfg != null else 0.25)


static func get_prestige_stat_exp_base() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(1.0, cfg.prestige_stat_exp_base if cfg != null else 1.18)


static func get_prestige_rec_level_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.prestige_rec_level_per_level if cfg != null else 3.0)


static func get_prestige_drop_chance_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.prestige_drop_chance_per_level if cfg != null else 0.20)


static func get_prestige_reward_mult_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.prestige_reward_mult_per_level if cfg != null else 0.35)


static func get_prestige_rarity_progress_shift_per_level() -> float:
	var cfg: GameConfiguration = get_active()
	return maxf(0.0, cfg.prestige_rarity_progress_shift_per_level if cfg != null else 0.06)


static func reset_active() -> void:
	_active = null
	EnemyDefinition.clear_catalog_cache()
	MapDefinition.clear_catalog_cache()
	SkillTreeDefinition.clear_catalog_cache()
	LibraryResearchTreeDefinition.clear_catalog_cache()
	CraftingService.clear_catalog_cache()


func apply_catalogs() -> void:
	if enemy_catalog != null:
		EnemyDefinition.set_catalog(enemy_catalog.enemies)
	if map_catalog != null:
		MapDefinition.set_catalog(map_catalog.maps)
	if library_research_tree != null:
		LibraryResearchTreeDefinition.set_catalog(library_research_tree.nodes)
	if crafting_recipe_catalog != null:
		CraftingService.set_catalog(crafting_recipe_catalog.recipes)
