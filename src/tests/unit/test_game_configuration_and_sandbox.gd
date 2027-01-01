extends GutTest

## Unit & integration tests for Resource-backed Enemy/Map catalogs,
## GameConfiguration central orchestrator strategy swapping, SkillDummySandbox,
## and DebugOverlayService Sandbox navigation button.

const TEST_DB: String = "user://test_game_config_ap2.db"
const SANDBOX_SCENE: PackedScene = preload("res://scenes/tests/skill_dummy_sandbox.tscn")
const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	await get_tree().process_frame


func after_each() -> void:
	GameConfiguration.reset_active()
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func test_enemy_and_map_resources_load_with_complete_catalogs() -> void:
	var enemy_cat: EnemyCatalog = ResourceLoader.load(EnemyDefinition.DEFAULT_CATALOG_PATH) as EnemyCatalog
	assert_not_null(enemy_cat)
	assert_eq(enemy_cat.enemies.size(), 21)
	var boss_count: int = 0
	for enemy: EnemyDefinition in enemy_cat.enemies:
		assert_not_null(enemy)
		assert_false(enemy.id.is_empty())
		assert_not_null(enemy.sprite_texture)
		assert_eq(enemy.sprite_texture.get_size(), Vector2(64.0, 64.0))
		if enemy.is_boss:
			boss_count += 1
	assert_eq(boss_count, 7)
	var green_slime: EnemyDefinition = EnemyDefinition.get_by_id("green_slime")
	var purple_slime: EnemyDefinition = EnemyDefinition.get_by_id("purple_slime")
	var boss_slime: EnemyDefinition = EnemyDefinition.get_by_id("boss_slime_king")
	var wolf: EnemyDefinition = EnemyDefinition.get_by_id("wolf")
	var boss_alpha_wolf: EnemyDefinition = EnemyDefinition.get_by_id("boss_alpha_wolf")
	var mushroom: EnemyDefinition = EnemyDefinition.get_by_id("mushroom")
	var boss_elite_mushroom: EnemyDefinition = EnemyDefinition.get_by_id("boss_elite_mushroom")
	var razor_weed: EnemyDefinition = EnemyDefinition.get_by_id("razor_weed")
	var dandelion_healer: EnemyDefinition = EnemyDefinition.get_by_id("dandelion_healer")
	var boss_elite_razor_weed: EnemyDefinition = EnemyDefinition.get_by_id("boss_elite_razor_weed")
	assert_not_null(green_slime)
	assert_not_null(purple_slime)
	assert_not_null(boss_slime)
	assert_not_null(wolf)
	assert_not_null(boss_alpha_wolf)
	assert_not_null(mushroom)
	assert_not_null(boss_elite_mushroom)
	assert_not_null(razor_weed)
	assert_not_null(dandelion_healer)
	assert_not_null(boss_elite_razor_weed)
	assert_true(boss_slime.is_boss)
	assert_true(boss_alpha_wolf.is_boss)
	assert_true(boss_elite_mushroom.is_boss)
	assert_true(boss_elite_razor_weed.is_boss)
	assert_false(razor_weed.is_boss)
	assert_false(dandelion_healer.is_boss)
	assert_not_null(green_slime.sprite_texture)
	assert_not_null(purple_slime.sprite_texture)
	assert_not_null(boss_slime.sprite_texture)
	assert_not_null(wolf.sprite_texture)
	assert_not_null(boss_alpha_wolf.sprite_texture)
	assert_not_null(mushroom.sprite_texture)
	assert_not_null(boss_elite_mushroom.sprite_texture)
	assert_not_null(razor_weed.sprite_texture)
	assert_not_null(dandelion_healer.sprite_texture)
	assert_not_null(boss_elite_razor_weed.sprite_texture)
	assert_eq(green_slime.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(purple_slime.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(boss_slime.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(wolf.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(boss_alpha_wolf.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(mushroom.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(boss_elite_mushroom.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(razor_weed.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(dandelion_healer.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_eq(boss_elite_razor_weed.sprite_texture.get_size(), Vector2(64.0, 64.0))
	assert_ne(green_slime.sprite_texture, purple_slime.sprite_texture)
	assert_ne(boss_slime.sprite_texture, green_slime.sprite_texture)
	assert_ne(wolf.sprite_texture, boss_alpha_wolf.sprite_texture)
	assert_ne(mushroom.sprite_texture, boss_elite_mushroom.sprite_texture)
	assert_ne(razor_weed.sprite_texture, dandelion_healer.sprite_texture)
	assert_ne(razor_weed.sprite_texture, boss_elite_razor_weed.sprite_texture)

	var item_reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var map_cat: MapCatalog = ResourceLoader.load(MapDefinition.DEFAULT_CATALOG_PATH) as MapCatalog
	assert_not_null(map_cat)
	assert_eq(map_cat.maps.size(), 2)
	for map_def: MapDefinition in map_cat.maps:
		assert_not_null(map_def)
		assert_false(map_def.stage_chapter_files.is_empty())
		var expected_chapters: int = 4 if map_def.id == "map_whispering_woods" else 3
		assert_eq(map_def.get_chapters().size(), expected_chapters)
		assert_eq(map_def.get_effective_stage_count(), expected_chapters * 10)
		var enc_1: StageEncounter = map_def.build_encounter(1)
		assert_not_null(enc_1)
		assert_false(enc_1.enemies.is_empty())
		assert_not_null(enc_1.drop_table)
		assert_false(enc_1.drop_table.entries.is_empty())
		for entry: StageDropEntry in enc_1.drop_table.entries:
			assert_not_null(entry)
			assert_not_null(item_reg.get_definition(entry.item_definition_id))
		var enc_10: StageEncounter = map_def.build_encounter(10)
		assert_true(enc_10.is_boss_stage)
		assert_false(enc_10.enemies.is_empty())

	var game_cfg: GameConfiguration = ResourceLoader.load(GameConfiguration.DEFAULT_CONFIG_PATH) as GameConfiguration
	assert_not_null(game_cfg)
	assert_not_null(game_cfg.item_catalog)
	assert_not_null(game_cfg.enemy_catalog)
	assert_not_null(game_cfg.map_catalog)
	assert_not_null(game_cfg.starter_inventory)
	assert_not_null(game_cfg.starter_team)
	assert_eq(game_cfg.starter_team.resource_path, "res://data/starter_team_default.tres")
	assert_eq(game_cfg.starter_team.members.size(), 1)
	assert_eq(EnemyDefinition.all_definitions().size(), 21)
	assert_eq(MapDefinition.all_maps().size(), 2)
	assert_almost_eq(game_cfg.offline_exp_multiplier, 0.25, 0.001)
	assert_almost_eq(game_cfg.battle_timer_seconds, 60.0, 0.001)
	assert_almost_eq(game_cfg.cleared_stage_buff_bonus, 0.10, 0.001)
	assert_almost_eq(game_cfg.initiative_base_speed, 100.0, 0.001)
	assert_almost_eq(game_cfg.initiative_max_speed_bonus, 1.0, 0.001)
	assert_almost_eq(game_cfg.initiative_rating_k, 80.0, 0.001)
	assert_almost_eq(game_cfg.max_crit_damage_percent, 300.0, 0.001)


func test_game_configuration_strategy_swap_controls_catalogs_and_game_state_service() -> void:
	var custom_enemy: EnemyDefinition = EnemyDefinition.new({
		"id": "custom_slime",
		"name_key": "ENEMY_GOBLIN_RAIDER_NAME",
		"archetype_class_id": "knight",
		"is_boss": true,
		"base_stats": {StatEnums.Type.MAX_HEALTH: 555},
	})
	var custom_enemy_cat: EnemyCatalog = EnemyCatalog.new()
	custom_enemy_cat.enemies = [custom_enemy]

	var custom_chapter: StageChapterDefinition = StageChapterDefinition.new({
		"schema_version": 1,
		"map_id": "custom_meadow",
		"chapter_id": "custom_ch01",
		"chapter_index": 1,
		"default_drop_table": StageDropTable.create_for_tier(1),
		"stages": [
			StageDefinition.new({
				"stage_number": 1,
				"is_boss": true,
				"enemy_spawns": [EnemySpawnSpec.new({"enemy_id": "custom_slime", "enemy_def": custom_enemy})],
			})
		],
	})
	var custom_map: MapDefinition = MapDefinition.new({
		"id": "custom_meadow",
		"order_index": 0,
		"tier": 1,
		"name_key": "MAP_WHISPERING_WOODS_NAME",
		"chapters": [custom_chapter],
	})
	var custom_map_cat: MapCatalog = MapCatalog.new()
	custom_map_cat.maps = [custom_map]

	var custom_cfg: GameConfiguration = GameConfiguration.new()
	custom_cfg.item_catalog = ResourceLoader.load("res://data/item_catalog.tres") as ItemCatalog
	custom_cfg.enemy_catalog = custom_enemy_cat
	custom_cfg.map_catalog = custom_map_cat
	custom_cfg.starter_inventory = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	custom_cfg.starter_team = ResourceLoader.load("res://data/starter_team_default.tres") as StarterTeamConfig

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_DB, audio_svc, haptics_svc)
	var gs: GameStateService = GameStateService.new(
		settings_svc,
		null,
		InventoryRepository.PLAYER_INVENTORY_ID,
		null,
		TeamRepository.PLAYER_TEAM_ID,
		null,
		WorldAfkRepository.PLAYER_WORLD_ID,
		WorldAfkRepository.PLAYER_AFK_ID,
		Callable(),
		custom_cfg
	)
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(gs)
	await get_tree().process_frame

	assert_eq(gs.get_game_configuration(), custom_cfg)
	assert_eq(gs.get_team().members.size(), 1)
	assert_eq(EnemyDefinition.all_definitions().size(), 1)
	assert_eq(EnemyDefinition.get_by_id("custom_slime"), custom_enemy)
	assert_eq(MapDefinition.all_maps().size(), 1)
	assert_eq(MapDefinition.get_by_id("custom_meadow"), custom_map)

	GameConfiguration.reset_active()
	assert_eq(EnemyDefinition.all_definitions().size(), 21)
	assert_eq(MapDefinition.all_maps().size(), 2)
	assert_null(EnemyDefinition.get_by_id("custom_slime"))


func test_skill_dummy_sandbox_casts_skills_switches_classes_and_applies_status_vfx() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1920.0)
	host.size = Vector2(1080.0, 1920.0)
	add_child_autofree(host)

	var sandbox: SkillDummySandbox = SANDBOX_SCENE.instantiate() as SkillDummySandbox
	host.add_child(sandbox)
	await get_tree().process_frame

	assert_not_null(sandbox.get_hero_token())
	assert_eq(sandbox.get_dummy_tokens().size(), 1)
	assert_not_null(sandbox.cast_basic_attack())

	for cid: String in ["mage", "ranger", "cleric", "knight"]:
		sandbox.select_hero_class(cid)
		assert_eq(sandbox.get_hero_token().get_unit().character.base_class_id, cid)

	sandbox.select_hero_class("mage")
	assert_not_null(sandbox.cast_skill_by_id("mage_fireball"))

	sandbox.set_dummy_count(3)
	assert_eq(sandbox.get_dummy_tokens().size(), 3)
	sandbox.select_hero_class("knight")
	var cleave_evt: CombatActionEvent = sandbox.cast_skill_by_id("knight_valiant_cleave")
	assert_not_null(cleave_evt)
	assert_eq(cleave_evt.targets.size(), 3)

	var burn_inst: StatusEffectInstance = sandbox.apply_debug_status("burn", false)
	var shield_inst: StatusEffectInstance = sandbox.apply_debug_status("shield", false)
	assert_not_null(burn_inst)
	assert_not_null(shield_inst)
	var vfx_names: Array[String] = sandbox.get_dummy_tokens()[0].get_active_status_vfx_names()
	assert_true(vfx_names.has("vfx_status_burn"))
	assert_true(vfx_names.has("vfx_status_shield"))

	var prev_burn_turns: int = burn_inst.remaining_turns
	sandbox.tick_debug_turn()
	assert_eq(burn_inst.remaining_turns, prev_burn_turns - 1)

	sandbox.reset_sandbox()
	assert_true(sandbox.get_dummy_tokens()[0].get_unit().status_effects.is_empty())
	assert_true(sandbox.get_dummy_tokens()[0].get_active_status_vfx_names().is_empty())


func test_debug_overlay_exposes_sandbox_button() -> void:
	var dbg: DebugOverlayService = DebugOverlayService.new()
	add_child_autofree(dbg)
	dbg.set_force_available_for_tests(true)
	await get_tree().process_frame

	var sandbox_btn: Button = dbg.get_canvas_layer().find_child("SandboxButton", true, false) as Button
	assert_not_null(sandbox_btn)
	assert_eq(sandbox_btn.text, "Sandbox")


func test_db_reset_reapplies_current_game_configuration_and_resets_battle_stage() -> void:
	var cfg: GameConfiguration = GameConfiguration.new()
	cfg.item_catalog = ResourceLoader.load("res://data/item_catalog.tres") as ItemCatalog
	cfg.enemy_catalog = ResourceLoader.load("res://data/enemy_catalog.tres") as EnemyCatalog
	cfg.map_catalog = ResourceLoader.load("res://data/map_catalog.tres") as MapCatalog
	cfg.starter_inventory = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	cfg.starter_team = ResourceLoader.load("res://data/starter_team.tres") as StarterTeamConfig

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_DB, audio_svc, haptics_svc)
	var gs: GameStateService = GameStateService.new(
		settings_svc,
		null,
		InventoryRepository.PLAYER_INVENTORY_ID,
		null,
		TeamRepository.PLAYER_TEAM_ID,
		null,
		WorldAfkRepository.PLAYER_WORLD_ID,
		WorldAfkRepository.PLAYER_AFK_ID,
		Callable(),
		cfg
	)
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(gs)
	await get_tree().process_frame

	assert_eq(gs.get_team().members.size(), 10)
	assert_eq(gs.get_team().active_member_count, 3)

	var acct: AccountState = gs.get_account_state()
	acct.unlock_library_node("lib_unlock_runes")
	acct.unlock_library_node("lib_prestige_unlock")
	var prog: WorldMapProgress = gs.get_world_map_progress()
	prog.mark_stage_cleared("map_whispering_woods", 5)
	prog.mark_stage_prestige_cleared("map_whispering_woods", 5, 2)
	assert_true(prog.select_stage("map_whispering_woods", 5, 2))

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1500.0)
	host.size = Vector2(1040.0, 1500.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame
	battle_stage.bind_services(null, gs)
	battle_stage.load_stage_preview("map_whispering_woods", 5, BattleArenaView.EntryMode.NONE, false, 2)
	await get_tree().process_frame
	assert_eq(battle_stage.get_engine().encounter.stage_number, 5)
	assert_eq(battle_stage.get_current_prestige(), 2)
	assert_eq(battle_stage.get_hero_tokens().size(), 3)

	# Swap starter_team to solo Mona and reset DB -> must re-apply current config and reset BattleStageView
	cfg.starter_team = ResourceLoader.load("res://data/starter_team_default.tres") as StarterTeamConfig
	assert_true(settings_svc.reset_all_settings())
	await get_tree().process_frame

	assert_eq(gs.get_team().members.size(), 1)
	assert_eq(gs.get_team().active_member_count, 1)
	assert_eq(gs.get_team().members[0].character.display_name, "Mona")
	assert_eq(battle_stage.get_engine().encounter.stage_number, 1)
	assert_eq(battle_stage.get_current_prestige(), 0)
	assert_eq(battle_stage.get_hero_tokens().size(), 1)

	# Setting starter_team = null must NOT silently fall back to the 10-hero dev roster
	cfg.starter_team = null
	assert_true(settings_svc.reset_all_settings())
	await get_tree().process_frame
	assert_eq(gs.get_team().members.size(), 0)

	# Re-seed with starter_team_default.tres and verify persistence on a fresh GameStateService reload
	cfg.starter_team = ResourceLoader.load("res://data/starter_team_default.tres") as StarterTeamConfig
	assert_true(settings_svc.reset_all_settings())
	await get_tree().process_frame

	host.remove_child(battle_stage)
	battle_stage.queue_free()
	remove_child(gs)
	remove_child(settings_svc)

	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB, audio_b, haptics_b)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		null,
		InventoryRepository.PLAYER_INVENTORY_ID,
		null,
		TeamRepository.PLAYER_TEAM_ID,
		null,
		WorldAfkRepository.PLAYER_WORLD_ID,
		WorldAfkRepository.PLAYER_AFK_ID,
		Callable(),
		cfg
	)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)
	await get_tree().process_frame

	assert_eq(gs_b.get_team().members.size(), 1)
	assert_eq(gs_b.get_team().active_member_count, 1)
	assert_eq(gs_b.get_team().members[0].character.display_name, "Mona")

	var reloaded_default: GameConfiguration = GameConfiguration.reload_default()
	assert_not_null(reloaded_default)
	assert_not_null(reloaded_default.starter_team)
	assert_eq(reloaded_default.starter_team.resource_path, "res://data/starter_team_default.tres")
	assert_eq(reloaded_default.starter_team.members.size(), 1)
