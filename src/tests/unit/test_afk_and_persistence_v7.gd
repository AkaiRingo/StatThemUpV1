extends GutTest

## Unit & UI tests for offline-only AFK farming:
## - AFK does not tick while player is in-game; accrues UTC elapsed time only while away
## - Remainder seconds carry over across partial claims without rounding loss
## - Clock-skew safety and extendable 8h default cap (1..24h)
## - Automatic current-stage targeting and auto-claim when leaving at a different stage
## - SQLite v6->v7 migration, quit/reopen & pause/resume lifecycle settlement, and reset
## - Removal of manual SetAfkButton / SetHighestButton, BattleStageView location sync, and AfkDialogView

const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const WORLD_MAP_SCENE: PackedScene = preload("res://scenes/ui/dialogs/world_map_view.tscn")
const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const TEST_DB: String = "user://test_afk_v7.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func test_afk_does_not_tick_in_game_and_accrues_only_while_away() -> void:
	var afk: AfkState = AfkState.new()
	var t0: int = 1_700_000_000

	# In-game (is_away == false): advancing wall-clock by 10 hours accumulates 0 seconds
	var in_game_start: Dictionary = afk.compute_progress(t0 + 36000)
	assert_false(afk.is_away)
	assert_false(bool(in_game_start["is_away"]))
	assert_eq(int(in_game_start["raw_elapsed_seconds"]), 0)
	assert_eq(int(in_game_start["elapsed_seconds"]), 0)
	assert_eq(int(in_game_start["victories_ready"]), 0)
	assert_eq(afk.consume_claimed_victories(t0 + 36000), 0)

	# Leaving at Stage 1-2 starts an offline session; negative clock skew adds 0 seconds
	assert_true(afk.begin_offline_session("map_whispering_woods", 2, t0))
	assert_true(afk.is_away)
	assert_eq(afk.target_map_id, "map_whispering_woods")
	assert_eq(afk.target_stage, 2)
	assert_eq(afk.away_since_utc, t0)
	assert_eq(afk.end_offline_session(t0 - 600), 0)
	assert_false(afk.is_away)
	assert_eq(afk.accumulated_seconds, 0)

	# Leave at t0, return 1.5h (5400s) later -> banks 5400s (1 victory + 1800s remainder)
	assert_true(afk.begin_offline_session("map_whispering_woods", 2, t0))
	var t1: int = t0 + 5400
	assert_eq(afk.end_offline_session(t1), 5400)
	assert_false(afk.is_away)
	assert_eq(afk.accumulated_seconds, 5400)

	# Staying in-game for 5 more hours keeps banked seconds frozen at 5400
	var t_in_game: int = t1 + 18000
	var frozen_info: Dictionary = afk.compute_progress(t_in_game)
	assert_false(bool(frozen_info["is_away"]))
	assert_eq(int(frozen_info["raw_elapsed_seconds"]), 0)
	assert_eq(int(frozen_info["elapsed_seconds"]), 5400)
	assert_eq(int(frozen_info["victories_ready"]), 1)
	assert_eq(int(frozen_info["remainder_seconds"]), 1800)

	# Claim 1 victory -> preserves exact 1800s remainder
	assert_eq(afk.consume_claimed_victories(t_in_game), 1)
	assert_eq(afk.accumulated_seconds, 1800)

	# Leave again for 0.5h (1800s) -> 1800 carried + 1800 offline = 3600s (1 victory, 0 remainder lost)
	var t2: int = t_in_game
	var t3: int = t2 + 1800
	assert_true(afk.begin_offline_session("map_whispering_woods", 2, t2))
	assert_eq(afk.end_offline_session(t3), 1800)
	var completed_info: Dictionary = afk.compute_progress(t3)
	assert_eq(int(completed_info["victories_ready"]), 1)
	assert_eq(int(completed_info["remainder_seconds"]), 0)
	assert_eq(afk.consume_claimed_victories(t3), 1)
	assert_eq(afk.accumulated_seconds, 0)

	# Default 8h cap clamps 10h away down to 8 victories
	assert_true(afk.begin_offline_session("map_whispering_woods", 2, t3))
	var t_after_10h: int = t3 + 36000
	assert_eq(afk.end_offline_session(t_after_10h), 8 * AfkState.SECONDS_PER_VICTORY)
	var capped_info: Dictionary = afk.compute_progress(t_after_10h)
	assert_eq(int(capped_info["victories_ready"]), 8)
	assert_true(bool(capped_info["is_capped"]))
	assert_eq(int(capped_info["seconds_to_next_victory"]), 0)

	# Extending cap by +4h -> 12h cap allows accumulating 2 more victories
	afk.extend_cap_hours(4)
	assert_eq(afk.cap_hours, 12)
	assert_true(afk.begin_offline_session("map_whispering_woods", 2, t_after_10h))
	var t_after_12h: int = t_after_10h + 7200
	assert_eq(afk.end_offline_session(t_after_12h), 7200)
	assert_eq(afk.get_victories_ready(t_after_12h), 10)
	assert_false(bool(afk.compute_progress(t_after_12h)["is_capped"]))

	# Clamping bounds [MIN_CAP_HOURS..MAX_CAP_HOURS]
	afk.extend_cap_hours(50)
	assert_eq(afk.cap_hours, AfkState.MAX_CAP_HOURS)
	afk.set_cap_hours(0)
	assert_eq(afk.cap_hours, AfkState.MIN_CAP_HOURS)
	assert_true(afk.accumulated_seconds <= AfkState.MIN_CAP_HOURS * AfkState.SECONDS_PER_VICTORY)


func test_afk_service_uses_current_stage_and_auto_claims_on_stage_change_leave() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var hero_0: Character = Character.new("h0", "Mona", 0, "", 0, "knight")
	var hero_1: Character = Character.new("h1", "Aria", 0, "", 0, "mage")
	var reserve_hero: Character = Character.new("h2", "Felix", 0, "", 0, "ranger")
	var team: Team = Team.new([
		Member.new(hero_0, true, 0),
		Member.new(hero_1, true, 1),
		Member.new(reserve_hero, false, -1),
	])
	var inv: Inventory = Inventory.new(40, Wallet.new(0))
	var progress: WorldMapProgress = WorldMapProgress.new()
	var afk: AfkState = AfkState.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 98765
	var t0: int = 1_700_000_000

	# With 0 cleared stages, offline AFK is locked and cannot start or claim
	var empty_preview: Dictionary = AfkService.preview_rewards(afk, progress, t0)
	assert_false(bool(empty_preview["has_cleared_stage"]))
	var blocked_res: Dictionary = AfkService.begin_offline_at_current_stage(afk, progress, team, inv, registry, t0, rng)
	assert_false(bool(blocked_res["ok"]))
	assert_null(blocked_res["auto_claim"])
	assert_false(afk.is_away)
	assert_eq(AfkService.claim_rewards(afk, team, inv, registry, t0 + 7200, rng, progress).victories_claimed, 0)

	# Selecting an uncleared Boss stage (1-10) falls back to highest cleared stage (1-9)
	var boss_prog: WorldMapProgress = WorldMapProgress.new()
	boss_prog.mark_stage_cleared("map_whispering_woods", 9)
	assert_true(boss_prog.select_stage("map_whispering_woods", 10))
	var boss_afk: AfkState = AfkState.new()
	var boss_res: Dictionary = AfkService.begin_offline_at_current_stage(boss_afk, boss_prog, team, inv, registry, t0, rng)
	assert_true(bool(boss_res["ok"]))
	assert_true(boss_afk.is_away)
	assert_eq(boss_afk.target_map_id, "map_whispering_woods")
	assert_eq(boss_afk.target_stage, 9)

	progress.mark_stage_cleared("map_whispering_woods", 2)
	assert_true(progress.select_stage("map_whispering_woods", 2))

	# Leaving uses player's current cleared stage (Stage 1-2) automatically
	var start_res: Dictionary = AfkService.begin_offline_at_current_stage(
		afk,
		progress,
		team,
		inv,
		registry,
		t0,
		rng
	)
	assert_true(bool(start_res["ok"]))
	assert_null(start_res["auto_claim"])
	assert_true(afk.is_away)
	assert_eq(afk.target_map_id, "map_whispering_woods")
	assert_eq(afk.target_stage, 2)

	# Return 2.5h later -> bank 9000s -> Claim rewards settles 25% offline EXP, 100% Aurum, drops, and preserves 1800s
	var t1: int = t0 + 9000
	assert_eq(afk.end_offline_session(t1), 9000)
	var enc2: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(2)
	var expected_offline_exp: int = AfkService.compute_offline_exp_per_victory(enc2.exp_reward)
	assert_eq(expected_offline_exp, maxi(1, int(round(float(enc2.exp_reward) * 0.25))))
	var preview: Dictionary = AfkService.preview_rewards(afk, progress, t1)
	assert_eq(int(preview["victories_ready"]), 2)
	assert_almost_eq(float(preview["exp_multiplier"]), 0.25, 0.001)
	assert_eq(int(preview["base_exp_per_hour"]), enc2.exp_reward)
	assert_eq(int(preview["exp_per_hour"]), expected_offline_exp)
	assert_eq(int(preview["pending_exp"]), 2 * expected_offline_exp)
	assert_eq(int(preview["pending_aurum"]), 2 * enc2.aurum_reward)

	# Buffable offline EXP multiplier via extra_buff_bonus and GameConfiguration strategy swap
	var buffed_preview: Dictionary = AfkService.preview_rewards(afk, progress, t1, -1.0, 0.25)
	assert_almost_eq(float(buffed_preview["exp_multiplier"]), 0.50, 0.001)
	assert_eq(int(buffed_preview["exp_per_hour"]), maxi(1, int(round(float(enc2.exp_reward) * 0.50))))
	var boosted_cfg: GameConfiguration = GameConfiguration.new()
	boosted_cfg.enemy_catalog = ResourceLoader.load(EnemyDefinition.DEFAULT_CATALOG_PATH) as EnemyCatalog
	boosted_cfg.map_catalog = ResourceLoader.load(MapDefinition.DEFAULT_CATALOG_PATH) as MapCatalog
	boosted_cfg.offline_exp_multiplier = 0.50
	GameConfiguration.set_active(boosted_cfg)
	var cfg_preview: Dictionary = AfkService.preview_rewards(afk, progress, t1)
	assert_almost_eq(float(cfg_preview["exp_multiplier"]), 0.50, 0.001)
	assert_eq(int(cfg_preview["pending_exp"]), 2 * maxi(1, int(round(float(enc2.exp_reward) * 0.50))))
	GameConfiguration.reset_active()

	var claim_res: AfkClaimResult = AfkService.claim_rewards(afk, team, inv, registry, t1, rng, progress)
	assert_eq(claim_res.victories_claimed, 2)
	assert_eq(claim_res.map_id, "map_whispering_woods")
	assert_eq(claim_res.stage_number, 2)
	assert_eq(claim_res.remainder_seconds_preserved, 1800)
	assert_eq(claim_res.exp_awarded, 2 * expected_offline_exp)
	assert_eq(claim_res.aurum_awarded, 2 * enc2.aurum_reward)
	assert_eq(inv.wallet.aurum, 2 * enc2.aurum_reward)
	assert_false(claim_res.granted_stacks.is_empty())
	assert_false(inv.stacks.is_empty())
	assert_true(hero_0.progression.level > 1 or hero_0.progression.experience > 0)
	assert_true(hero_1.progression.level > 1 or hero_1.progression.experience > 0)
	assert_eq(reserve_hero.progression.level, 1)
	assert_eq(reserve_hero.progression.experience, 0)

	# Leave again on Stage 1-2 for 1h (total banked = 5400s: 1 victory + 1800s), return without claiming,
	# advance to Stage 1-3, then leave -> auto-claims Stage 1-2's victory first and starts at 1-3
	assert_true(bool(AfkService.begin_offline_at_current_stage(afk, progress, team, inv, registry, t1, rng)["ok"]))
	var t2: int = t1 + 3600
	assert_eq(afk.end_offline_session(t2), 3600)
	assert_eq(afk.accumulated_seconds, 5400)

	progress.mark_stage_cleared("map_whispering_woods", 3)
	assert_true(progress.select_stage("map_whispering_woods", 3))
	var leave_new_stage: Dictionary = AfkService.begin_offline_at_current_stage(
		afk,
		progress,
		team,
		inv,
		registry,
		t2,
		rng
	)
	assert_true(bool(leave_new_stage["ok"]))
	var auto_claim: AfkClaimResult = leave_new_stage["auto_claim"] as AfkClaimResult
	assert_not_null(auto_claim)
	assert_eq(auto_claim.victories_claimed, 1)
	assert_eq(auto_claim.stage_number, 2)
	assert_eq(inv.wallet.aurum, 3 * enc2.aurum_reward)
	assert_true(afk.is_away)
	assert_eq(afk.target_map_id, "map_whispering_woods")
	assert_eq(afk.target_stage, 3)
	assert_eq(afk.accumulated_seconds, 1800)


func test_sqlite_v6_to_v7_migration_offline_quit_reopen_and_pause_resume() -> void:
	# 1. Verify v6 -> v7 upgrade creates world_map_progress & afk_sessions
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(6), "Opening DB at v6 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 6)
	var pre_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('world_map_progress', 'afk_sessions');"
	)
	assert_eq(pre_tables.size(), 0)
	db.close()

	assert_true(db.open(7), "Upgrading DB to v7 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 7)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 7)
	var v7_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('world_map_progress', 'afk_sessions') ORDER BY name ASC;"
	)
	assert_eq(v7_tables.size(), 2)
	db.close()

	# 2. Simulate leaving the game at Stage 1-5 and returning 2.5h later via fresh GameStateService
	DatabaseService.remove_database_files(TEST_DB)
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var clock_box: Array[int] = [1_700_010_000]
	var clock_fn: Callable = func() -> int: return clock_box[0]

	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB, audio_a, haptics_a)
	var gs_a: GameStateService = GameStateService.new(
		settings_a,
		registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		null,
		TeamRepository.PLAYER_TEAM_ID,
		null,
		WorldAfkRepository.PLAYER_WORLD_ID,
		WorldAfkRepository.PLAYER_AFK_ID,
		clock_fn
	)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var prog_a: WorldMapProgress = gs_a.get_world_map_progress()
	prog_a.mark_stage_cleared("map_whispering_woods", 5)
	assert_true(prog_a.select_stage("map_whispering_woods", 5))
	assert_true(gs_a.handle_app_quit())
	assert_true(gs_a.get_afk_state().is_away)
	assert_eq(gs_a.get_afk_state().target_stage, 5)
	assert_eq(gs_a.get_afk_state().away_since_utc, 1_700_010_000)

	remove_child(gs_a)
	remove_child(settings_a)

	# Player reopens the game 2.5h (9000s) later
	clock_box[0] += 9000
	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB, audio_b, haptics_b)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		null,
		TeamRepository.PLAYER_TEAM_ID,
		null,
		WorldAfkRepository.PLAYER_WORLD_ID,
		WorldAfkRepository.PLAYER_AFK_ID,
		clock_fn
	)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)

	var prog_b: WorldMapProgress = gs_b.get_world_map_progress()
	var afk_b: AfkState = gs_b.get_afk_state()
	assert_eq(prog_b.selected_stage, 5)
	assert_false(afk_b.is_away)
	assert_eq(afk_b.target_map_id, "map_whispering_woods")
	assert_eq(afk_b.target_stage, 5)
	assert_eq(afk_b.accumulated_seconds, 9000)
	assert_eq(afk_b.get_victories_ready(clock_box[0]), 2)
	assert_true(gs_b.consume_pending_offline_popup())
	assert_false(gs_b.consume_pending_offline_popup())

	# Advancing clock by 10h while remaining in-game does NOT add AFK time
	clock_box[0] += 36000
	assert_eq(afk_b.accumulated_seconds, 9000)
	assert_eq(afk_b.get_victories_ready(clock_box[0]), 2)

	# Pause -> +0.5h (1800s) -> Resume banks the 1800s remainder -> 3 victories ready and emits signal
	var ended_events: Array = []
	gs_b.afk_offline_session_ended.connect(func(added: int, ready: int) -> void:
		ended_events.append([added, ready])
	)
	assert_true(gs_b.handle_app_paused())
	assert_true(afk_b.is_away)
	clock_box[0] += 1800
	assert_eq(gs_b.handle_app_resumed(), 1800)
	assert_false(afk_b.is_away)
	assert_eq(afk_b.accumulated_seconds, 10800)
	assert_eq(afk_b.get_victories_ready(clock_box[0]), 3)
	assert_eq(ended_events.size(), 1)
	assert_eq(ended_events[0][0], 1800)
	assert_eq(ended_events[0][1], 3)

	# 3. Reset wipes world progress & AFK state cleanly
	assert_true(settings_b.reset_all_settings())
	assert_eq(gs_b.get_world_map_progress().get_highest_cleared_stage("map_whispering_woods"), 0)
	assert_false(gs_b.get_afk_state().is_away)
	assert_eq(gs_b.get_afk_state().accumulated_seconds, 0)
	assert_eq(gs_b.get_afk_state().cap_hours, AfkState.DEFAULT_CAP_HOURS)
	assert_false(gs_b.consume_pending_offline_popup())

	remove_child(gs_b)
	remove_child(settings_b)

	var audio_c: AudioManager = AudioManager.new(2)
	var haptics_c: HapticsService = HapticsService.new()
	var settings_c: AppSettingsService = AppSettingsService.new(TEST_DB, audio_c, haptics_c)
	var gs_c: GameStateService = GameStateService.new(settings_c, registry)
	add_child_autofree(audio_c)
	add_child_autofree(haptics_c)
	add_child_autofree(settings_c)
	add_child_autofree(gs_c)

	assert_eq(gs_c.get_world_map_progress().get_highest_cleared_stage("map_whispering_woods"), 0)
	assert_false(gs_c.get_afk_state().is_away)
	assert_eq(gs_c.get_afk_state().accumulated_seconds, 0)


func test_world_map_no_afk_button_afk_dialog_view_and_battle_stage_sync() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var progress: WorldMapProgress = WorldMapProgress.new()
	var afk: AfkState = AfkState.new()
	var team: Team = Team.new([Member.new(Character.new("a0", "Mona", 800, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(30, Wallet.new(0))

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 1000.0)
	host.size = Vector2(1000.0, 1000.0)
	add_child_autofree(host)

	# 1. WorldMapView has no manual SetAfkButton
	var map_view: WorldMapView = WORLD_MAP_SCENE.instantiate() as WorldMapView
	map_view.init(progress, registry)
	host.add_child(map_view)
	await get_tree().process_frame
	assert_null(map_view.get_node_or_null("%SetAfkButton"))

	host.remove_child(map_view)
	map_view.queue_free()
	await get_tree().process_frame

	# 2. AfkDialogView has no manual SetHighestButton or ClaimButton, explains offline-only behavior while empty,
	#    displays banked offline rewards after returning, supports EN/DE live localization, and claims on dismiss
	var dlg_view: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	host.add_child(dlg_view)
	dlg_view.init(afk, progress, team, inv, registry, local_dialogs)
	await get_tree().process_frame

	assert_null(dlg_view.get_node_or_null("%SetHighestButton"))
	assert_null(dlg_view.get_node_or_null("%ClaimButton"))
	assert_eq((dlg_view.get_node("%TargetStageLabel") as Label).text, tr("AFK_LOCKED_STAGE_LABEL"))
	assert_eq((dlg_view.get_node("%TimerLabel") as Label).text, tr("AFK_LOCKED_HINT"))
	assert_eq((dlg_view.get_node("%CapBadgeLabel") as Label).text, "Cap: 8h")

	# 2a. With 0 victories ready (locked), CloseButton closes cleanly without claiming or opening reward dialog
	var empty_claimed_events: Array[AfkClaimResult] = []
	var empty_last_results: Array[AfkClaimResult] = []
	var empty_afk_view: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	empty_afk_view.init(afk, progress, team, inv, registry, local_dialogs)
	empty_afk_view.rewards_claimed.connect(func(res: AfkClaimResult) -> void:
		empty_claimed_events.append(res)
		empty_last_results.append(empty_afk_view.get_last_claim_result())
	)
	var empty_dlg: DialogView = local_dialogs.open(empty_afk_view, false)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_null(empty_afk_view.get_last_claim_result())
	(empty_dlg.get_node("%CloseButton") as Button).pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 0)
	assert_eq(empty_claimed_events.size(), 0)
	assert_eq(empty_last_results.size(), 0)

	# Clearing Stage 1-1 unlocks offline AFK hint and lets rewards accrue on 1-1
	progress.mark_stage_cleared("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_eq((dlg_view.get_node("%TimerLabel") as Label).text, tr("AFK_OFFLINE_ONLY_HINT"))
	assert_true((dlg_view.get_node("%RateExpLabel") as Label).text.contains("(25%)"))
	assert_true((dlg_view.get_node("%RateExpIcon") as TextureRect).visible)
	assert_true((dlg_view.get_node("%RateAurumIcon") as TextureRect).visible)
	assert_eq((dlg_view.get_node("%RateExpIcon") as TextureRect).texture.resource_path, "res://assets/icons/icon_reward_exp.png")
	assert_eq((dlg_view.get_node("%RateAurumIcon") as TextureRect).texture.resource_path, "res://assets/icons/icon_reward_aurum.png")

	# Bank 2h offline
	var t0: int = 1_700_000_000
	assert_true(afk.begin_offline_session("map_whispering_woods", 1, t0))
	assert_eq(afk.end_offline_session(t0 + 7200), 7200)
	await get_tree().process_frame

	assert_eq((dlg_view.get_node("%VictoriesReadyLabel") as Label).text, "Ready: 2 Victories")

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((dlg_view.get_node("%CapBadgeLabel") as Label).text, "Limit: 8h")
	assert_true((dlg_view.get_node("%VictoriesReadyLabel") as Label).text.contains("Bereit: 2"))
	assert_true((dlg_view.get_node("%TargetStageLabel") as Label).text.begins_with("Ziel:"))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	host.remove_child(dlg_view)
	dlg_view.queue_free()
	await get_tree().process_frame
	assert_false(afk.changed.is_connected(Callable(dlg_view, "_on_state_changed")))
	assert_false(progress.changed.is_connected(Callable(dlg_view, "_on_state_changed")))

	# 2b. Pressing CloseButton with 2 victories ready claims and replaces AfkDialogView with BattleOutcomeDialogView
	var claimed_events: Array[AfkClaimResult] = []
	var last_results: Array[AfkClaimResult] = []
	var close_afk: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	close_afk.init(afk, progress, team, inv, registry, local_dialogs)
	close_afk.rewards_claimed.connect(func(res: AfkClaimResult) -> void:
		claimed_events.append(res)
		last_results.append(close_afk.get_last_claim_result())
	)
	var close_afk_dlg: DialogView = local_dialogs.open(close_afk, false)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	(close_afk_dlg.get_node("%CloseButton") as Button).pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))

	assert_eq(claimed_events.size(), 1)
	assert_eq(claimed_events[0].victories_claimed, 2)
	assert_eq(last_results.size(), 1)
	assert_not_null(last_results[0])
	assert_eq(last_results[0], claimed_events[0])
	assert_eq(local_dialogs.get_stack_count(), 1)
	var reward_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(reward_dlg)
	var afk_outcome_view: BattleOutcomeDialogView = reward_dlg.get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(afk_outcome_view)
	assert_eq(afk_outcome_view.get_afk_result(), claimed_events[0])
	assert_null(afk_outcome_view.find_child("ContentScroll", true, false))
	assert_lte(afk_outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_eq(afk_outcome_view.get_hero_row_count(), team.active_members.size())
	var afk_row0: PanelContainer = afk_outcome_view.get_hero_rows()[0]
	var afk_exp0: ExpProgressView = afk_row0.find_child("HeroExpProgress", true, false) as ExpProgressView
	assert_not_null(afk_exp0)
	var afk_delta0: DeltaProgressBar = afk_exp0.get_exp_progress_bar()
	assert_true(afk_delta0.is_delta_visible())
	assert_eq(afk_delta0.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_lt(afk_delta0.get_delta_from(), afk_delta0.get_delta_to())
	assert_false(afk_outcome_view.get_confirm_button().visible)
	assert_false((afk_outcome_view.get_node("%ActionRow") as Control).visible)
	assert_eq((afk_outcome_view.get_node("%OutcomeTitleLabel") as Label).text, "AFK Rewards!")
	assert_true((afk_outcome_view.get_node("%StageSubtitleLabel") as Label).text.contains("AFK: 2h"))
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((afk_outcome_view.get_node("%OutcomeTitleLabel") as Label).text, "AFK-Belohnungen!")
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	(reward_dlg.get_node("%CloseButton") as Button).pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 0)

	# 2c. Clicking Overlay with 1 victory ready claims and opens BattleOutcomeDialogView; Close closes everything
	assert_true(afk.begin_offline_session("map_whispering_woods", 1, t0 + 7200))
	assert_eq(afk.end_offline_session(t0 + 10800), 3600)
	var overlay_afk: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	overlay_afk.init(afk, progress, team, inv, registry, local_dialogs)
	var overlay_afk_dlg: DialogView = local_dialogs.open(overlay_afk, false)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var overlay: PanelContainer = overlay_afk_dlg.get_node("%Overlay") as PanelContainer
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	overlay.gui_input.emit(click)
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 1)
	var overlay_outcome: BattleOutcomeDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(overlay_outcome)
	assert_eq(overlay_outcome.get_afk_result().victories_claimed, 1)
	assert_false(overlay_outcome.get_confirm_button().visible)
	assert_false((overlay_outcome.get_node("%ActionRow") as Control).visible)
	(local_dialogs.get_current_dialog().get_node("%CloseButton") as Button).pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 0)

	# 3. BattleStageView syncs current stage to WorldMapProgress and shows AFK (N) badge when victories are banked
	progress.mark_stage_cleared("map_whispering_woods", 2)
	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, local_dialogs, team, inv, registry, progress, afk)
	battle_stage.load_stage_preview("map_whispering_woods", 2)
	await get_tree().process_frame
	assert_eq(progress.selected_map_id, "map_whispering_woods")
	assert_eq(progress.selected_stage, 2)

	var afk_hud_btn: Button = battle_stage.get_node("%AfkButton") as Button
	assert_eq(afk_hud_btn.text, tr("AFK_BTN_SHORT"))

	assert_true(afk.begin_offline_session("map_whispering_woods", 2, t0 + 10800))
	assert_eq(afk.end_offline_session(t0 + 18000), 7200)
	await get_tree().process_frame
	assert_eq(afk_hud_btn.text, tr("AFK_BTN_READY_FMT") % 2)

	afk_hud_btn.pressed.emit()
	await get_tree().process_frame

	# With 2 victories ready, pressing AFK directly claims and opens BattleOutcomeDialogView (1-step claim)
	var opened_afk_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(opened_afk_dlg)
	var direct_outcome: BattleOutcomeDialogView = opened_afk_dlg.get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(direct_outcome)
	assert_eq(direct_outcome.get_afk_result().victories_claimed, 2)
	assert_true((direct_outcome.get_node("%StageSubtitleLabel") as Label).text.contains("AFK: 2h"))
	assert_eq(afk_hud_btn.text, tr("AFK_BTN_SHORT"))
	assert_eq(afk.get_victories_ready(t0 + 18000), 0)

	local_dialogs.close_all()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)

	# With 0 victories ready, pressing AFK opens AfkDialogView to inspect rate/progress
	afk_hud_btn.pressed.emit()
	await get_tree().process_frame
	var info_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(info_dlg)
	assert_true(info_dlg.get_content_container().get_child(0) is AfkDialogView)
	local_dialogs.close_all()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)


func test_afk_target_prestige_persistence_and_scaling() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open())
	assert_gte(db.get_schema_version(), 19)

	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_prestige_cleared("map_whispering_woods", 1, 5)
	assert_true(prog.select_stage("map_whispering_woods", 1, 5))
	assert_true(WorldAfkRepository.save_world_progress(db, prog, WorldAfkRepository.PLAYER_WORLD_ID))

	var t0: int = 1_700_020_000
	var afk: AfkState = AfkState.new()
	assert_true(afk.begin_offline_session("map_whispering_woods", 1, t0, 5))
	assert_eq(afk.target_prestige, 5)
	assert_true(WorldAfkRepository.save_afk_state(db, afk, WorldAfkRepository.PLAYER_AFK_ID))

	var loaded_prog: WorldMapProgress = WorldAfkRepository.load_world_progress(db, WorldAfkRepository.PLAYER_WORLD_ID)
	var loaded_afk: AfkState = WorldAfkRepository.load_afk_state(db, WorldAfkRepository.PLAYER_AFK_ID)
	assert_eq(loaded_prog.get_highest_cleared_prestige("map_whispering_woods", 1), 5)
	assert_eq(loaded_prog.selected_prestige, 5)
	assert_eq(loaded_afk.target_prestige, 5)

	var t1: int = t0 + 3600
	assert_eq(loaded_afk.end_offline_session(t1), 3600)
	var enc_p0: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1, 0)
	var enc_p5: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1, 5)
	var preview: Dictionary = AfkService.preview_rewards(loaded_afk, loaded_prog, t1)
	assert_eq(int(preview["prestige_level"]), 5)
	assert_gt(int(preview["pending_aurum"]), enc_p0.aurum_reward)
	assert_eq(int(preview["pending_aurum"]), enc_p5.aurum_reward)
	db.close()
