extends GutTest

## Comprehensive unit & UI integration tests for Stage Prestige (P1..P10):
## - GameConfiguration params & runtime overrides
## - PrestigeScaling formulas, formatting (EN/DE), and milestone rewards
## - Wave reinforcement scaling (1..6), overflow conversion, boss non-duplication, solo-boss overflow
## - Custom prestige_reinforcements & prestige_first_clear_overrides
## - 6-slot enemy formation grid spacing
## - 3-lever drop scaling (independent chance cap 100%, bonus rolls + stackables, rarity shift & unlocks)
## - Library unlock gate (lib_prestige_unlock), sequential unlocks, exact (map, stage, prestige) buff
## - 5-level milestone first-clear rewards (incl. mastery_exp on P15+) strictly once
## - SQLite v18 -> v19 migration, roundtrip persistence, and reset
## - UI integration (MapStagesDialogView, DropChancesDialogView, BattleStageView)
## - 3-layer Overflow Enemy highlighting (Layer 1a/1b, Layer 2 live+replay, Layer 3 BattleUnitToken)
## - CombatBalancingSimulator prestige sweeps & report formatting

const MAP_STAGES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const ENEMY_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn")
const DROP_CHANCES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/drop_chances_dialog_view.tscn")
const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const BATTLE_REPLAY_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_replay_dialog_view.tscn")
const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const TEST_DB: String = "user://test_stage_prestige.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	await get_tree().process_frame
	DatabaseService.remove_database_files(TEST_DB)


func _make_unlocked_account() -> AccountState:
	var acct: AccountState = AccountState.new()
	acct.unlock_library_node("lib_unlock_runes")
	acct.unlock_library_node("lib_prestige_unlock")
	return acct


func _make_test_team() -> Team:
	var k: Character = Character.new("sp_k", "Mona", 10000, "", 0, "knight")
	var m: Character = Character.new("sp_m", "Aria", 10000, "", 0, "mage")
	return Team.new([Member.new(k, true, 0), Member.new(m, true, 1)])


func test_game_configuration_and_prestige_scaling_formulas() -> void:
	assert_eq(GameConfiguration.get_max_prestige_level(), 10)
	assert_eq(GameConfiguration.get_prestige_enemy_step_interval(), 1)
	assert_eq(GameConfiguration.get_prestige_milestone_interval(), 2)
	assert_eq(GameConfiguration.get_prestige_bonus_roll_interval(), 1)
	assert_eq(GameConfiguration.get_max_enemies_per_wave(), 6)
	assert_almost_eq(GameConfiguration.get_prestige_overflow_alpha(), 0.70, 0.0001)

	# Formatting (EN / DE)
	assert_eq(PrestigeScaling.format_stage_code(1, 1, 0), "1-1")
	assert_eq(PrestigeScaling.format_stage_code(1, 1, 7), "1-1-7")
	TranslationServer.set_locale("en")
	assert_eq(PrestigeScaling.format_stage_label(1, 1, 0), "Stage 1-1")
	assert_eq(PrestigeScaling.format_stage_label(1, 1, 7), "Stage 1-1-7")
	TranslationServer.set_locale("de")
	assert_eq(PrestigeScaling.format_stage_label(1, 1, 0), "Abschnitt 1-1")
	assert_eq(PrestigeScaling.format_stage_label(1, 1, 7), "Abschnitt 1-1-7")
	TranslationServer.set_locale("en")

	# Scaling curves across P0..P10
	assert_almost_eq(PrestigeScaling.compute_base_stat_multiplier(0), 1.0, 0.0001)
	assert_almost_eq(PrestigeScaling.compute_base_stat_multiplier(1), 1.25 * 1.18, 0.0001)
	var prev_mult: float = 0.0
	for p: int in [0, 1, 2, 4, 6, 8, 10]:
		var cur_mult: float = PrestigeScaling.compute_base_stat_multiplier(p)
		assert_gt(cur_mult, prev_mult)
		prev_mult = cur_mult
		assert_eq(PrestigeScaling.compute_bonus_rolls(p), p)
		assert_almost_eq(PrestigeScaling.compute_reward_multiplier(p), 1.0 + float(p) * 0.35, 0.0001)
		assert_almost_eq(PrestigeScaling.compute_total_reward_multiplier(p, 1.5), PrestigeScaling.compute_reward_multiplier(p) * 1.5, 0.0001)
		assert_almost_eq(PrestigeScaling.compute_drop_chance_multiplier(p), 1.0 + float(p) * 0.20, 0.0001)
		assert_almost_eq(PrestigeScaling.compute_rarity_progress_shift(p), float(p) * 0.06, 0.0001)

	assert_eq(PrestigeScaling.scale_reward_amount(100, 2, 1.5), int(round(100.0 * 1.70 * 1.5)))

	assert_eq(PrestigeScaling.clamp_prestige(-3), 0)
	assert_eq(PrestigeScaling.clamp_prestige(99), 10)
	assert_true(PrestigeScaling.is_milestone_prestige(2))
	assert_true(PrestigeScaling.is_milestone_prestige(4))
	assert_true(PrestigeScaling.is_milestone_prestige(6))
	assert_true(PrestigeScaling.is_milestone_prestige(8))
	assert_true(PrestigeScaling.is_milestone_prestige(10))
	assert_false(PrestigeScaling.is_milestone_prestige(0))
	assert_false(PrestigeScaling.is_milestone_prestige(5))
	assert_eq(PrestigeScaling.get_milestone_for_preview(1), 2)
	assert_eq(PrestigeScaling.get_milestone_for_preview(2), 2)
	assert_eq(PrestigeScaling.get_milestone_for_preview(5), 6)
	assert_eq(PrestigeScaling.get_milestone_for_preview(10), 10)

	# Runtime config override works
	var custom_cfg: GameConfiguration = GameConfiguration.load_default().duplicate(false) as GameConfiguration
	custom_cfg.max_prestige_level = 15
	custom_cfg.max_enemies_per_wave = 5
	custom_cfg.prestige_overflow_alpha = 0.50
	GameConfiguration.set_active(custom_cfg)
	assert_eq(GameConfiguration.get_max_prestige_level(), 15)
	assert_eq(PrestigeScaling.clamp_prestige(20), 15)
	assert_almost_eq(PrestigeScaling.compute_overflow_stat_multiplier(5, 5), pow(2.0, 0.50), 0.0001)
	GameConfiguration.reset_active()


func test_wave_reinforcements_overflow_boss_non_duplication_and_6_slot_spacing() -> void:
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	assert_not_null(map_def)

	# Stage 1-1: base 1 enemy -> P0..P5 = 1..6 (0 overflow), P6..P10 = 6 (overflow 1..5)
	for p: int in range(0, 11):
		var enc_1: StageEncounter = map_def.build_encounter(1, p)
		var expected_cnt: int = mini(6, 1 + p)
		var expected_ov: int = maxi(0, (1 + p) - 6)
		assert_eq(enc_1.enemies.size(), expected_cnt, "1-1 P%d enemy count" % p)
		assert_eq(enc_1.overflow_enemies, expected_ov, "1-1 P%d overflow" % p)
		assert_eq(enc_1.has_overflow_enemies(), expected_ov > 0)
		if expected_ov == 0:
			assert_almost_eq(enc_1.overflow_stat_multiplier, 1.0, 0.0001)
		else:
			assert_almost_eq(enc_1.overflow_stat_multiplier, pow(1.0 + float(expected_ov) / 6.0, 0.70), 0.001)

	# Stage 1-14 P2: 3 base + 2 reinforcements = 5 enemies (0 overflow); rewards equal exact per-enemy sum
	var enc_14_p2: StageEncounter = map_def.build_encounter(14, 2)
	assert_eq(enc_14_p2.enemies.size(), 5)
	assert_eq(enc_14_p2.overflow_enemies, 0)
	var exp_14_sum: int = 0
	var aurum_14_sum: int = 0
	var mult_14_p2: float = PrestigeScaling.compute_total_reward_multiplier(2, enc_14_p2.overflow_stat_multiplier)
	for e_def_14: EnemyDefinition in enc_14_p2.enemies:
		exp_14_sum += e_def_14.calculate_exp_reward(1, 14, mult_14_p2)
		aurum_14_sum += e_def_14.calculate_aurum_reward(1, 14, mult_14_p2)
	assert_eq(enc_14_p2.exp_reward, 457)
	assert_eq(enc_14_p2.aurum_reward, 213)
	assert_eq(enc_14_p2.exp_reward, exp_14_sum)
	assert_eq(enc_14_p2.aurum_reward, aurum_14_sum)

	# Stage 1-6 P10: base 4 -> capped at 6 enemies, overflow = 8, mult = (1 + 8/6)^0.70 ≈ 1.8091
	var enc_6_p10: StageEncounter = map_def.build_encounter(6, 10)
	assert_eq(enc_6_p10.enemies.size(), 6)
	assert_eq(enc_6_p10.overflow_enemies, 8)
	assert_true(enc_6_p10.has_overflow_enemies())
	assert_almost_eq(enc_6_p10.overflow_stat_multiplier, pow(1.0 + 8.0 / 6.0, 0.70), 0.001)
	var mult_6_p10_total: float = PrestigeScaling.compute_total_reward_multiplier(10, enc_6_p10.overflow_stat_multiplier)
	var mult_6_p10_base: float = PrestigeScaling.compute_reward_multiplier(10)
	var exp_6_sum: int = 0
	var aurum_6_sum: int = 0
	var exp_6_no_ov: int = 0
	var aurum_6_no_ov: int = 0
	for e_def_6: EnemyDefinition in enc_6_p10.enemies:
		exp_6_sum += e_def_6.calculate_exp_reward(1, 6, mult_6_p10_total)
		aurum_6_sum += e_def_6.calculate_aurum_reward(1, 6, mult_6_p10_total)
		exp_6_no_ov += e_def_6.calculate_exp_reward(1, 6, mult_6_p10_base)
		aurum_6_no_ov += e_def_6.calculate_aurum_reward(1, 6, mult_6_p10_base)
	assert_eq(enc_6_p10.exp_reward, exp_6_sum)
	assert_eq(enc_6_p10.aurum_reward, aurum_6_sum)
	assert_gt(enc_6_p10.exp_reward, exp_6_no_ov)
	assert_gt(enc_6_p10.aurum_reward, aurum_6_no_ov)

	# Boss non-duplication on Stage 1-10 P10
	var enc_10_p10: StageEncounter = map_def.build_encounter(10, 10)
	assert_eq(enc_10_p10.enemies.size(), 6)
	assert_eq(enc_10_p10.overflow_enemies, 7)
	var boss_count: int = 0
	for e_def: EnemyDefinition in enc_10_p10.enemies:
		if e_def != null and e_def.is_boss:
			boss_count += 1
	assert_eq(boss_count, 1, "Boss must never be duplicated by prestige reinforcements.")

	# Solo-boss stage converts all requested extra enemies into overflow
	var custom_chapter: StageChapterDefinition = StageChapterLoader.parse_chapter_dict({
		"schema_version": 1,
		"map_id": "test_solo_boss_map",
		"chapter_id": "tsb_ch01",
		"chapter_index": 1,
		"defaults": {"drop_table_ids": ["dt_t1_materials"]},
		"stages": [
			{
				"stage": 1,
				"type": "battle",
				"is_boss": true,
				"enemies": ["boss_slime_king"],
			},
			{
				"stage": 2,
				"type": "battle",
				"enemies": ["green_slime"],
				"prestige_reinforcements": ["purple_slime"],
				"prestige_first_clear_overrides": {
					"2": {"aurum": 777, "mastery_exp": 55}
				}
			}
		],
	}, "mem.json")
	var custom_map: MapDefinition = MapDefinition.new({
		"id": "test_solo_boss_map",
		"tier": 1,
		"chapters": [custom_chapter],
	})
	var solo_p3: StageEncounter = custom_map.build_encounter(1, 3)
	assert_eq(solo_p3.enemies.size(), 1)
	assert_eq(solo_p3.overflow_enemies, 3)
	assert_true(solo_p3.has_overflow_enemies())
	assert_almost_eq(solo_p3.overflow_stat_multiplier, pow(4.0, 0.70), 0.001)
	var solo_total_mult: float = PrestigeScaling.compute_total_reward_multiplier(3, solo_p3.overflow_stat_multiplier)
	var solo_base_mult: float = PrestigeScaling.compute_reward_multiplier(3)
	assert_eq(solo_p3.exp_reward, solo_p3.enemies[0].calculate_exp_reward(1, 1, solo_total_mult))
	assert_eq(solo_p3.aurum_reward, solo_p3.enemies[0].calculate_aurum_reward(1, 1, solo_total_mult))
	assert_gt(solo_p3.exp_reward, solo_p3.enemies[0].calculate_exp_reward(1, 1, solo_base_mult))
	assert_gt(solo_p3.aurum_reward, solo_p3.enemies[0].calculate_aurum_reward(1, 1, solo_base_mult))

	# Custom prestige_reinforcements & prestige_first_clear_overrides
	var custom_s2_p2: StageEncounter = custom_map.build_encounter(2, 2)
	assert_eq(custom_s2_p2.enemies.size(), 3)
	assert_eq(custom_s2_p2.enemies[0].id, "green_slime")
	assert_eq(custom_s2_p2.enemies[1].id, "purple_slime")
	assert_eq(custom_s2_p2.enemies[2].id, "purple_slime")
	assert_eq(int(custom_s2_p2.first_clear_rewards.get("aurum", 0)), 777)
	assert_eq(int(custom_s2_p2.first_clear_rewards.get("mastery_exp", 0)), 55)

	# 6-slot spacing >= Team.MIN_SPAWN_SPACING on CombatEngine spawn
	var team: Team = _make_test_team()
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc_6_p10, RandomNumberGenerator.new())
	assert_eq(engine.enemies.size(), 6)
	for i: int in range(engine.enemies.size()):
		assert_true(engine.enemies[i].has_overflow_boost())
		for j: int in range(i + 1, engine.enemies.size()):
			var d: float = engine.enemies[i].formation_position.distance_to(engine.enemies[j].formation_position)
			assert_gte(d, Team.MIN_SPAWN_SPACING, "Enemy slots %d and %d must maintain MIN_SPAWN_SPACING" % [i, j])


func test_three_lever_drop_scaling() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var enc10_p0: StageEncounter = map_def.build_encounter(10, 0)
	var enc10_p10: StageEncounter = map_def.build_encounter(10, 10)
	var dt: StageDropTable = enc10_p0.drop_table
	assert_not_null(dt)

	# Lever 1: independent character/rune drop chance scaled by mult and capped at 100%
	var chars_p0: Array[Dictionary] = dt.get_character_drop_previews(10, true, 1, 10, 0)
	var chars_p10: Array[Dictionary] = dt.get_character_drop_previews(10, true, 1, 10, 10)
	assert_false(chars_p0.is_empty())
	var c0_pct: float = float(chars_p0[0]["drop_chance_pct"])
	var c10_pct: float = float(chars_p10[0]["drop_chance_pct"])
	assert_almost_eq(c10_pct, minf(100.0, c0_pct * 3.0), 0.05)

	# Cap test on guaranteed high drop chance
	var enc2_p0: StageEncounter = map_def.build_encounter(2, 0)
	var r0: Array[Dictionary] = enc2_p0.drop_table.get_rune_drop_previews(reg, 2, false, {}, 0)
	var r10: Array[Dictionary] = enc2_p0.drop_table.get_rune_drop_previews(reg, 2, false, {}, 10)
	assert_false(r0.is_empty())
	assert_almost_eq(float(r10[0]["overall_chance_pct"]), minf(100.0, float(r0[0]["overall_chance_pct"]) * 3.0), 0.05)

	# Lever 2: bonus rolls (+1 per level) + stackable min/max qty bonuses clamped to max_stack_size
	var mat_p0: Dictionary = enc10_p0.drop_table.get_item_drop_chances(reg, "mat_green_slime", 1, 10, true, 10, 0)
	var mat_p10: Dictionary = enc10_p10.drop_table.get_item_drop_chances(reg, "mat_green_slime", 1, 10, true, 10, 10)
	assert_eq(int(mat_p10["roll_count"]), int(mat_p0["roll_count"]) + 10)
	assert_gt(int(mat_p10["max_quantity"]), int(mat_p0["max_quantity"]))
	assert_gte(int(mat_p10["min_quantity"]), int(mat_p0["min_quantity"]))
	var slime_def: ItemDefinition = reg.get_definition("mat_green_slime")
	assert_lte(int(mat_p10["max_quantity"]), slime_def.max_stack_size)

	# Lever 3: rarity progress shift & earlier tier unlocks at P6/P8
	var w_p0: Dictionary = dt.get_rarity_weights_for_stage(1, 1, false, 10, {}, 0)
	var w_p6: Dictionary = dt.get_rarity_weights_for_stage(1, 1, false, 10, {}, 6)
	var w_p8: Dictionary = dt.get_rarity_weights_for_stage(1, 1, false, 10, {}, 8)
	assert_gt(float(w_p6.get(ItemEnums.RarityType.LEGENDARY, 0.0)), float(w_p0.get(ItemEnums.RarityType.LEGENDARY, 0.0)))
	assert_gt(float(w_p8.get(ItemEnums.RarityType.MYTHIC, 0.0)), float(w_p0.get(ItemEnums.RarityType.MYTHIC, 0.0)))


func test_library_gate_sequential_unlock_exact_buff_and_milestone_first_clears() -> void:
	var node_def: LibraryResearchNodeDefinition = LibraryNodeDefinition.get_by_id("lib_prestige_unlock")
	assert_not_null(node_def)
	assert_eq(node_def.feature_id, LibraryFeatureService.FEATURE_STAGE_PRESTIGE)

	var locked_acct: AccountState = AccountState.new()
	var unlocked_acct: AccountState = _make_unlocked_account()
	var prog: WorldMapProgress = WorldMapProgress.new()
	assert_eq(prog.get_highest_cleared_prestige("map_whispering_woods", 1), -1)
	assert_false(prog.is_prestige_unlocked("map_whispering_woods", 1, 1, unlocked_acct))

	prog.mark_stage_cleared("map_whispering_woods", 1)
	assert_eq(prog.get_highest_cleared_prestige("map_whispering_woods", 1), 0)
	assert_false(prog.is_prestige_unlocked("map_whispering_woods", 1, 1, locked_acct))
	assert_eq(prog.get_max_selectable_prestige("map_whispering_woods", 1, locked_acct), 0)
	assert_true(prog.is_prestige_unlocked("map_whispering_woods", 1, 1, unlocked_acct))
	assert_false(prog.is_prestige_unlocked("map_whispering_woods", 1, 2, unlocked_acct))
	assert_eq(prog.get_max_selectable_prestige("map_whispering_woods", 1, unlocked_acct), 1)

	# Cleared-stage buff requires lib_stage_cleared_buff and applies strictly to (map, stage, prestige)
	assert_true(prog.select_stage("map_whispering_woods", 1, 0))
	assert_true(prog.is_selected_stage_cleared())
	assert_eq(prog.get_active_stage_buff_bonus(), 0.0)
	assert_eq(prog.get_active_stage_buff_bonus(unlocked_acct), 0.0)
	unlocked_acct.unlock_library_node("lib_stage_cleared_buff")
	assert_gt(prog.get_active_stage_buff_bonus(unlocked_acct), 0.0)
	assert_true(prog.select_stage("map_whispering_woods", 1, 1))
	assert_false(prog.is_selected_stage_cleared())
	assert_eq(prog.get_active_stage_buff_bonus(unlocked_acct), 0.0)

	# Even-level milestone first-clear rewards incl. mastery_exp at P6+, strictly one-time
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var team: Team = _make_test_team()
	var inv: Inventory = Inventory.new(40, Wallet.new(0))
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1234

	var enc_p6: StageEncounter = map_def.build_encounter(1, 6)
	assert_gt(int(enc_p6.first_clear_rewards.get("mastery_exp", 0)), 0)
	prog.mark_stage_prestige_cleared("map_whispering_woods", 1, 5)
	var before_mastery: int = unlocked_acct.mastery_exp_pool
	var res_first: CombatResult = CombatRewardService.settle_victory(enc_p6, team, inv, reg, prog, rng, 5, unlocked_acct)
	assert_true(res_first.was_first_clear)
	assert_eq(res_first.prestige_level, 6)
	assert_gt(res_first.first_clear_mastery_exp_awarded, 0)
	assert_eq(unlocked_acct.mastery_exp_pool, before_mastery + res_first.first_clear_mastery_exp_awarded)
	assert_eq(prog.get_highest_cleared_prestige("map_whispering_woods", 1), 6)

	# Second clear of P6 grants NO milestone reward again
	var res_repeat: CombatResult = CombatRewardService.settle_victory(enc_p6, team, inv, reg, prog, rng, 4, unlocked_acct)
	assert_false(res_repeat.was_first_clear)
	assert_eq(res_repeat.first_clear_mastery_exp_awarded, 0)
	assert_eq(res_repeat.first_clear_aurum_awarded, 0)
	assert_eq(unlocked_acct.mastery_exp_pool, before_mastery + res_first.first_clear_mastery_exp_awarded)


func test_sqlite_v18_to_v19_migration_and_roundtrip() -> void:
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(18))
	assert_eq(db.get_schema_version(), 18)
	db.close()

	assert_true(db.open(19))
	assert_eq(db.get_schema_version(), 19)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 19)

	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_prestige_cleared("map_whispering_woods", 1, 10)
	assert_true(prog.select_stage("map_whispering_woods", 1, 10))
	assert_true(WorldAfkRepository.save_world_progress(db, prog, WorldAfkRepository.PLAYER_WORLD_ID))

	var afk: AfkState = AfkState.new()
	assert_true(afk.begin_offline_session("map_whispering_woods", 1, 1_700_000_000, 10))
	assert_true(WorldAfkRepository.save_afk_state(db, afk, WorldAfkRepository.PLAYER_AFK_ID))

	var loaded_prog: WorldMapProgress = WorldAfkRepository.load_world_progress(db, WorldAfkRepository.PLAYER_WORLD_ID)
	var loaded_afk: AfkState = WorldAfkRepository.load_afk_state(db, WorldAfkRepository.PLAYER_AFK_ID)
	assert_eq(loaded_prog.get_highest_cleared_prestige("map_whispering_woods", 1), 10)
	assert_eq(loaded_prog.selected_prestige, 10)
	assert_eq(loaded_afk.target_prestige, 10)
	db.close()


func test_ui_prestige_gates_steppers_and_three_layer_overflow_highlighting() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var team: Team = _make_test_team()
	var inv: Inventory = Inventory.new(40, Wallet.new(0))
	var locked_acct: AccountState = AccountState.new()
	var unlocked_acct: AccountState = _make_unlocked_account()
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 6)
	prog.mark_stage_prestige_cleared("map_whispering_woods", 6, 9)
	assert_true(prog.select_stage("map_whispering_woods", 6, 0))

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1500.0)
	host.size = Vector2(1040.0, 1500.0)
	add_child_autofree(host)

	# 1. Locked account hides Prestige stepper in MapStagesDialogView
	var stages_view: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	stages_view.set_account_state(locked_acct)
	stages_view.init("map_whispering_woods", prog, reg, local_dialogs, 6)
	host.add_child(stages_view)
	await get_tree().process_frame
	assert_false(stages_view.is_prestige_stepper_visible())

	# Unlocking reveals bottom PrestigeSection; verify bottom placement, slider, MAX, and violet overflow card without icon badge
	stages_view.set_account_state(unlocked_acct)
	await get_tree().process_frame
	assert_true(stages_view.is_prestige_stepper_visible())
	var prestige_section: Control = stages_view.get_node("%PrestigeSection") as Control
	var grid_scroll: Control = stages_view.get_node("%StageGridScroll") as Control
	var go_to_btn: Control = stages_view.get_node("%GoToButton") as Control
	assert_gt(prestige_section.global_position.y, grid_scroll.global_position.y, "PrestigeSection must sit below StageGridScroll.")
	assert_lt(prestige_section.global_position.y, go_to_btn.global_position.y, "PrestigeSection must sit above GoToButton.")

	stages_view.get_prestige_slider().value = 5.0
	await get_tree().process_frame
	assert_eq(stages_view.get_selected_prestige(), 5)
	stages_view.get_prestige_max_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(stages_view.get_selected_prestige(), 10)
	assert_lte(stages_view.get_combined_minimum_size().y, 1550.0)
	assert_true((stages_view.get_node("%MapTitleLabel") as Label).text.contains("1-6-10"))
	assert_true(stages_view.get_current_encounter().has_overflow_enemies())

	var card0: PanelContainer = stages_view.get_node("%EnemiesList").get_child(0) as PanelContainer
	assert_not_null(card0)
	assert_null(card0.find_child("OverflowBadge", true, false))
	var card_style: StyleBoxFlat = card0.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_not_null(card_style)
	assert_gt(card_style.border_color.b, card_style.border_color.g)

	# Layer 1b: EnemyDetailView displays overflow badge & overflow-boosted rewards matching StageEncounter sum
	var ui_enc_6_p10: StageEncounter = stages_view.get_current_encounter()
	var ui_total_mult: float = PrestigeScaling.compute_total_reward_multiplier(10, ui_enc_6_p10.overflow_stat_multiplier)
	var ui_enemy_exp_sum: int = 0
	var ui_enemy_aurum_sum: int = 0
	for e_idx: int in range(ui_enc_6_p10.enemies.size()):
		stages_view.get_enemy_buttons()[e_idx].pressed.emit()
		await get_tree().process_frame
		var enemy_dlg: EnemyDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as EnemyDetailView
		assert_not_null(enemy_dlg)
		var expected_e_exp: int = ui_enc_6_p10.enemies[e_idx].calculate_exp_reward(1, 6, ui_total_mult)
		var expected_e_aurum: int = ui_enc_6_p10.enemies[e_idx].calculate_aurum_reward(1, 6, ui_total_mult)
		assert_eq(enemy_dlg.get_rewards_text(), tr("ENEMY_INFO_REWARDS_FMT") % [expected_e_exp, expected_e_aurum])
		ui_enemy_exp_sum += expected_e_exp
		ui_enemy_aurum_sum += expected_e_aurum
		if e_idx == 0:
			assert_true(enemy_dlg.is_overflow_badge_visible())
			assert_true(enemy_dlg.get_overflow_badge_text().contains("+8"))
			TranslationServer.set_locale("de")
			await get_tree().process_frame
			assert_true(enemy_dlg.get_overflow_badge_text().contains("Overflow +8"))
			TranslationServer.set_locale("en")
		local_dialogs.close_all()
		await get_tree().process_frame
	assert_eq(ui_enemy_exp_sum, ui_enc_6_p10.exp_reward)
	assert_eq(ui_enemy_aurum_sum, ui_enc_6_p10.aurum_reward)

	# DropChancesDialogView shows prestige bonus label
	var mat_info: Dictionary = stages_view.get_current_encounter().drop_table.get_item_drop_chances(reg, "mat_green_slime", 1, 6, false, 10, 10)
	var dc_view: DropChancesDialogView = DROP_CHANCES_SCENE.instantiate() as DropChancesDialogView
	dc_view.init(mat_info, "Stage 1-6-10")
	host.add_child(dc_view)
	await get_tree().process_frame
	var pb_lbl: Label = dc_view.get_node("%PrestigeBonusLabel") as Label
	assert_true(pb_lbl.visible)
	assert_true(pb_lbl.text.contains("P10"))
	host.remove_child(dc_view)
	dc_view.queue_free()

	host.remove_child(stages_view)
	stages_view.queue_free()
	await get_tree().process_frame

	# 1b. detail_only mode keeps PrestigeSection below StageDetailPanel in thumb zone
	var detail_view: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	detail_view.set_account_state(unlocked_acct)
	detail_view.init("map_whispering_woods", prog, reg, local_dialogs, 6, true, 10)
	host.add_child(detail_view)
	await get_tree().process_frame
	assert_true(detail_view.is_prestige_stepper_visible())
	var d_panel: Control = detail_view.get_node("%StageDetailPanel") as Control
	var d_prestige: Control = detail_view.get_node("%PrestigeSection") as Control
	assert_gt(d_prestige.global_position.y, d_panel.global_position.y)
	host.remove_child(detail_view)
	detail_view.queue_free()
	await get_tree().process_frame

	# 2. BattleStageView: header is display-only, [prev][p-1][Battle][p+1][next] in CenterHudGroup, Layer 2/3 intact
	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame
	battle_stage.bind_services(null, null, local_dialogs, team, inv, reg, prog)
	assert_null(battle_stage.get_node_or_null("%PrestigePrevButton"))
	assert_null(battle_stage.get_node_or_null("%PrestigeNextButton"))
	assert_null(battle_stage.get_node_or_null("%PrestigeButton"))
	battle_stage.set_account_state(locked_acct)
	battle_stage.load_stage_preview("map_whispering_woods", 6, BattleArenaView.EntryMode.NONE, false, 10)
	await get_tree().process_frame
	assert_eq(battle_stage.get_current_prestige(), 0)
	var p_down_btn: Button = battle_stage.get_prestige_down_button()
	var p_up_btn: Button = battle_stage.get_prestige_up_button()
	assert_not_null(p_down_btn)
	assert_not_null(p_up_btn)
	assert_false(p_down_btn.visible)
	assert_false(p_up_btn.visible)
	assert_eq(p_down_btn.icon.resource_path, "res://assets/sprites/ui_arrow_down_btn.png")
	assert_eq(p_up_btn.icon.resource_path, "res://assets/sprites/ui_arrow_up.png")

	battle_stage.set_account_state(unlocked_acct)
	battle_stage.load_stage_preview("map_whispering_woods", 6, BattleArenaView.EntryMode.NONE, false, 10)
	await get_tree().process_frame
	assert_eq(battle_stage.get_current_prestige(), 10)
	assert_true((battle_stage.get_node("%StageTitleLabel") as Label).text.contains("1-6-10"))
	assert_true(p_down_btn.visible and not p_down_btn.disabled)
	assert_true(p_up_btn.visible and p_up_btn.disabled)

	var hud_row: Control = battle_stage.get_node("%HudRow") as Control
	var prev_btn: Button = battle_stage.get_node("%PrevStageButton") as Button
	var action_btn: Button = battle_stage.get_node("%ActionButton") as Button
	var next_btn: Button = battle_stage.get_node("%NextStageButton") as Button
	assert_lt(prev_btn.global_position.x, p_down_btn.global_position.x)
	assert_lt(p_down_btn.global_position.x, action_btn.global_position.x)
	assert_lt(action_btn.global_position.x, p_up_btn.global_position.x)
	assert_lt(p_up_btn.global_position.x, next_btn.global_position.x)
	assert_almost_eq(p_down_btn.global_position.y, action_btn.global_position.y, 1.0)
	assert_almost_eq(p_up_btn.global_position.y, action_btn.global_position.y, 1.0)
	assert_almost_eq(action_btn.global_position.x + action_btn.size.x * 0.5, hud_row.global_position.x + hud_row.size.x * 0.5, 2.0)

	# Stepping down and up updates prestige live
	p_down_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(battle_stage.get_current_prestige(), 9)
	assert_true(p_up_btn.visible and not p_up_btn.disabled)
	p_up_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(battle_stage.get_current_prestige(), 10)

	# Opening StageDetailButton opens MapStagesDialogView (detail_only) as pure preview without changing live stage
	var live_detail: MapStagesDialogView = battle_stage.open_current_stage_details()
	assert_not_null(live_detail)
	await get_tree().process_frame
	assert_true(live_detail.is_detail_only())
	assert_true(live_detail.is_prestige_stepper_visible())
	live_detail.get_prestige_slider().value = 4.0
	await get_tree().process_frame
	assert_eq(live_detail.get_selected_prestige(), 4)
	assert_true((live_detail.get_node("%MapTitleLabel") as Label).text.contains("1-6-4"))
	assert_eq(battle_stage.get_current_prestige(), 10, "Stage detail slider must not mutate live battlefield prestige.")
	assert_eq(prog.selected_prestige, 10, "Stage detail slider must not mutate WorldMapProgress.selected_prestige.")
	local_dialogs.close_all()
	await get_tree().process_frame

	# Layer 2: live CombatDamageMeterView enemies column shows OverflowBadge & leaves UnitNameLabel unchanged
	var meter_enemies: VBoxContainer = battle_stage.get_damage_meter().get_node("%EnemiesRows") as VBoxContainer
	assert_eq(meter_enemies.get_child_count(), 6)
	var m_row0: PanelContainer = meter_enemies.get_child(0) as PanelContainer
	assert_not_null(m_row0.find_child("OverflowBadge", true, false))
	var m_name0: Label = m_row0.find_child("UnitNameLabel", true, false) as Label
	assert_true(m_name0.text.begins_with("#1 "))
	assert_false(m_name0.text.contains("x1."))

	# Layer 3: BattleUnitToken overflow highlight, ring, '+' label suffix, violet HP color, scale
	var tok0: BattleUnitToken = battle_stage.get_enemy_tokens()[0]
	assert_true(tok0.is_overflow_highlighted())
	assert_true(tok0.is_overflow_ring_visible())
	assert_true((tok0.get_node("%NameLabel") as Label).text.ends_with("+"))
	assert_almost_eq(tok0.get_visual_scale_magnitude(), BattleUnitToken.OVERFLOW_SCALE_MAG, 0.01)

	# Starting battle hides prestige arrow buttons symmetrically; flee preserves prestige
	battle_stage.start_battle()
	await get_tree().process_frame
	assert_false(p_down_btn.visible)
	assert_false(p_up_btn.visible)
	battle_stage.flee_battle()
	await get_tree().process_frame
	assert_eq(battle_stage.get_current_prestige(), 10, "Flee must preserve prestige level.")

	# Horizontal navigation lands on the highest cleared ("last won") prestige of target stage
	var nav_prog: WorldMapProgress = WorldMapProgress.new()
	nav_prog.mark_stage_cleared("map_whispering_woods", 2)
	nav_prog.mark_stage_prestige_cleared("map_whispering_woods", 1, 9)
	nav_prog.mark_stage_prestige_cleared("map_whispering_woods", 2, 1)
	battle_stage.bind_services(null, null, local_dialogs, team, inv, reg, nav_prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1, BattleArenaView.EntryMode.NONE, false, 9)
	await get_tree().process_frame
	assert_eq(battle_stage.get_current_prestige(), 9)
	next_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(nav_prog.selected_stage, 2)
	assert_eq(battle_stage.get_current_prestige(), 1, "Navigating to 1-2 must land on last won prestige P1.")
	prev_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(nav_prog.selected_stage, 1)
	assert_eq(battle_stage.get_current_prestige(), 9, "Returning to 1-1 must land on last won prestige P9.")
	next_btn.pressed.emit()
	await get_tree().process_frame
	next_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(nav_prog.selected_stage, 3)
	assert_eq(battle_stage.get_current_prestige(), 0, "Uncleared stage 1-3 must start at P0.")

	# MapStagesDialogView.select_stage also restores highest cleared prestige
	var nav_stages: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	nav_stages.set_account_state(unlocked_acct)
	nav_stages.init("map_whispering_woods", nav_prog, reg, local_dialogs, 3)
	host.add_child(nav_stages)
	await get_tree().process_frame
	assert_eq(nav_stages.get_selected_prestige(), 0)
	assert_true(nav_stages.select_stage(1))
	await get_tree().process_frame
	assert_eq(nav_stages.get_selected_prestige(), 9)
	assert_true(nav_stages.select_stage(2))
	await get_tree().process_frame
	assert_eq(nav_stages.get_selected_prestige(), 1)
	host.remove_child(nav_stages)
	nav_stages.queue_free()
	await get_tree().process_frame

	# Layer 2 in Replay viewer
	var enc_r: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(6, 10)
	var eng_r: CombatEngine = CombatEngine.new()
	var rng_r: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_r.seed = 55
	eng_r.setup(team.active_members, enc_r, rng_r, 0.0, 60.0, team)
	var rec_r: CombatReplayRecorder = CombatReplayRecorder.new()
	rec_r.attach(eng_r, CombatReplayRecord.MODE_PVE_STAGE, team)
	eng_r.run_to_completion()
	var replay_rec: CombatReplayRecord = rec_r.get_finalized_record()
	var replay_view: BattleReplayDialogView = BATTLE_REPLAY_SCENE.instantiate() as BattleReplayDialogView
	replay_view.init(replay_rec, reg, local_dialogs)
	local_dialogs.open(replay_view, false)
	await get_tree().process_frame
	assert_true((replay_view.get_node("%MatchTitleLabel") as Label).text.contains("1-6-10"))
	var r_meter_row0: PanelContainer = replay_view.get_damage_meter().get_node("%EnemiesRows").get_child(0) as PanelContainer
	assert_not_null(r_meter_row0.find_child("OverflowBadge", true, false))
	local_dialogs.close_all()
	await get_tree().process_frame


func test_balancing_simulator_prestige_sweep_and_markdown() -> void:
	var parsed: Array[int] = CombatBalancingSimulator.parse_prestiges({"prestige_spec": "0-10:2"})
	assert_eq(parsed, [0, 2, 4, 6, 8, 10])
	assert_eq(CombatBalancingSimulator.parse_prestiges({"prestiges": [5, 0, 5, 99]}), [5, 0, 10])

	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var report: Dictionary = CombatBalancingSimulator.run_matrix({
		"defaults": {"map_id": "map_whispering_woods", "runs": 2, "base_seed": 77, "max_turns": 15},
		"scenarios": [{"name": "p_sweep", "stages": [6], "prestige_spec": "0,10"}],
	}, reg)
	var scenarios: Array = report["scenarios"] as Array
	assert_eq(scenarios.size(), 2)
	var s0: Dictionary = scenarios[0] as Dictionary
	var s1: Dictionary = scenarios[1] as Dictionary
	assert_eq(int(s0["prestige_level"]), 0)
	assert_eq(int(s0["overflow_enemies"]), 0)
	assert_eq(int(s1["prestige_level"]), 10)
	assert_eq(int(s1["enemy_count"]), 6)
	assert_eq(int(s1["overflow_enemies"]), 8)
	assert_true(str(s1["scenario_key"]).ends_with("|P10"))

	var md: String = CombatBalancingAggregator.format_report_markdown(report)
	assert_true(md.contains("-P10"))
	assert_true(md.contains("ov+8"))
