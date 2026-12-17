extends GutTest

## Unit & UI tests for Meilenstein 4:
## AfkState UTC timing & remainder carryover, extendable cap, clock-skew guard,
## AfkService reward settlement & auto-claim target switching, SQLite v6->v7 migration,
## GameStateService persistence/reset, WorldMapView %SetAfkButton, AfkDialogView, and BattleStageView %AfkButton.

const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const WORLD_MAP_SCENE: PackedScene = preload("res://scenes/ui/dialogs/world_map_view.tscn")
const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const TEST_DB: String = "user://test_afk_v7.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func test_afk_utc_remainder_preservation_clock_skew_and_extendable_cap() -> void:
	var progress: WorldMapProgress = WorldMapProgress.new()
	var afk: AfkState = AfkState.new()
	var t0: int = 1_700_000_000

	# Uncleared stage must be rejected as an AFK target
	assert_false(afk.start_or_set_target("map_whispering_woods", 1, progress, t0))
	assert_false(afk.is_active)

	progress.mark_stage_cleared("map_whispering_woods", 2)
	assert_true(afk.start_or_set_target("map_whispering_woods", 1, progress, t0))
	assert_true(afk.is_active)
	assert_eq(afk.target_map_id, "map_whispering_woods")
	assert_eq(afk.target_stage, 1)
	assert_eq(afk.cap_hours, AfkState.DEFAULT_CAP_HOURS)

	# Negative clock skew safety (now_utc < last_claim_utc)
	var skew_info: Dictionary = afk.compute_progress(t0 - 600)
	assert_eq(int(skew_info["raw_elapsed_seconds"]), 0)
	assert_eq(int(skew_info["victories_ready"]), 0)
	assert_eq(afk.consume_claimed_victories(t0 - 600), 0)

	# 1.5h elapsed (5400s): 1 victory ready, 1800s remainder carried across claim
	var t1: int = t0 + 5400
	var info_1: Dictionary = afk.compute_progress(t1)
	assert_eq(int(info_1["victories_ready"]), 1)
	assert_eq(int(info_1["remainder_seconds"]), 1800)
	assert_eq(int(info_1["seconds_to_next_victory"]), 1800)
	assert_false(bool(info_1["is_capped"]))

	assert_eq(afk.consume_claimed_victories(t1), 1)
	assert_eq(afk.last_claim_utc, t1)
	assert_eq(afk.remainder_seconds, 1800)

	# +0.5h later (t1 + 1800): 1800s carried + 1800s elapsed = 3600s -> 1 victory ready, 0 remainder lost
	var t2: int = t1 + 1800
	var info_2: Dictionary = afk.compute_progress(t2)
	assert_eq(int(info_2["victories_ready"]), 1)
	assert_eq(int(info_2["remainder_seconds"]), 0)
	assert_eq(afk.consume_claimed_victories(t2), 1)
	assert_eq(afk.remainder_seconds, 0)

	# Re-selecting the same active target keeps current session timestamps intact
	afk.remainder_seconds = 900
	assert_true(afk.start_or_set_target("map_whispering_woods", 1, progress, t2 + 5000))
	assert_eq(afk.last_claim_utc, t2)
	assert_eq(afk.remainder_seconds, 900)
	afk.remainder_seconds = 0

	# Default 8h cap clamps 10h elapsed (36000s) down to 8 victories
	var t_10h: int = t2 + 36000
	var capped_info: Dictionary = afk.compute_progress(t_10h)
	assert_eq(int(capped_info["elapsed_seconds"]), 8 * AfkState.SECONDS_PER_VICTORY)
	assert_eq(int(capped_info["victories_ready"]), 8)
	assert_true(bool(capped_info["is_capped"]))
	assert_eq(int(capped_info["seconds_to_next_victory"]), 0)

	# Extending cap by +4h -> 12h cap allows all 10 victories at 10h
	afk.extend_cap_hours(4)
	assert_eq(afk.cap_hours, 12)
	var extended_info: Dictionary = afk.compute_progress(t_10h)
	assert_eq(int(extended_info["victories_ready"]), 10)
	assert_false(bool(extended_info["is_capped"]))

	# Clamping bounds [MIN_CAP_HOURS..MAX_CAP_HOURS]
	afk.extend_cap_hours(50)
	assert_eq(afk.cap_hours, AfkState.MAX_CAP_HOURS)
	afk.set_cap_hours(0)
	assert_eq(afk.cap_hours, AfkState.MIN_CAP_HOURS)


func test_afk_service_reward_settlement_and_auto_claim_on_target_switch() -> void:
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
	progress.mark_stage_cleared("map_whispering_woods", 3)

	var highest: Dictionary = AfkService.find_highest_cleared_stage(progress)
	assert_eq(str(highest["map_id"]), "map_whispering_woods")
	assert_eq(int(highest["stage_number"]), 3)

	var afk: AfkState = AfkState.new()
	var t0: int = 1_700_000_000
	assert_true(afk.start_or_set_target("map_whispering_woods", 2, progress, t0))

	var enc2: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(2)
	var t1: int = t0 + 9000 # 2.5h -> 2 victories + 1800s remainder
	var preview: Dictionary = AfkService.preview_rewards(afk, t1)
	assert_eq(int(preview["victories_ready"]), 2)
	assert_eq(int(preview["pending_exp"]), 2 * enc2.exp_reward)
	assert_eq(int(preview["pending_aurum"]), 2 * enc2.aurum_reward)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 98765
	var claim_res: AfkClaimResult = AfkService.claim_rewards(afk, team, inv, registry, t1, rng)
	assert_eq(claim_res.victories_claimed, 2)
	assert_eq(claim_res.map_id, "map_whispering_woods")
	assert_eq(claim_res.stage_number, 2)
	assert_eq(claim_res.remainder_seconds_preserved, 1800)
	assert_eq(claim_res.exp_awarded, 2 * enc2.exp_reward)
	assert_eq(claim_res.aurum_awarded, 2 * enc2.aurum_reward)
	assert_eq(inv.wallet.aurum, 2 * enc2.aurum_reward)
	assert_false(claim_res.granted_stacks.is_empty())
	assert_false(inv.stacks.is_empty())
	assert_true(hero_0.progression.level > 1 or hero_0.progression.experience > 0)
	assert_true(hero_1.progression.level > 1 or hero_1.progression.experience > 0)
	assert_eq(reserve_hero.progression.level, 1)
	assert_eq(reserve_hero.progression.experience, 0)

	# Switching target at t1 + 1800 (+0.5h + 1800s remainder = 1h = 1 victory on stage 2) auto-claims first
	var t2: int = t1 + 1800
	var switch_res: Dictionary = AfkService.switch_target_with_auto_claim(
		afk,
		"map_whispering_woods",
		3,
		progress,
		team,
		inv,
		registry,
		t2,
		rng
	)
	assert_true(bool(switch_res["ok"]))
	var auto_claim: AfkClaimResult = switch_res["auto_claim"] as AfkClaimResult
	assert_not_null(auto_claim)
	assert_eq(auto_claim.victories_claimed, 1)
	assert_eq(auto_claim.stage_number, 2)
	assert_eq(inv.wallet.aurum, 3 * enc2.aurum_reward)
	assert_eq(afk.target_map_id, "map_whispering_woods")
	assert_eq(afk.target_stage, 3)
	assert_eq(afk.last_claim_utc, t2)
	assert_eq(afk.remainder_seconds, 0)


func test_sqlite_v6_to_v7_migration_and_gamestate_persistence() -> void:
	# 1. Verify v6 -> v7 upgrade creates world_map_progress & afk_sessions
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(6), "Opening DB at v6 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 6)
	var pre_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('world_map_progress', 'afk_sessions');"
	)
	assert_eq(pre_tables.size(), 0)
	db.close()

	assert_true(db.open(), "Upgrading DB to v7 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 7)
	assert_eq(DatabaseMigrations.LATEST_SCHEMA_VERSION, 7)
	var v7_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('world_map_progress', 'afk_sessions') ORDER BY name ASC;"
	)
	assert_eq(v7_tables.size(), 2)
	db.close()

	# 2. Verify GameStateService auto-saves WorldMapProgress & AfkState and restores cleanly across sessions
	DatabaseService.remove_database_files(TEST_DB)
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())

	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB, audio_a, haptics_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, registry)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var prog_a: WorldMapProgress = gs_a.get_world_map_progress()
	var afk_a: AfkState = gs_a.get_afk_state()
	assert_not_null(prog_a)
	assert_not_null(afk_a)

	var t_saved: int = 1_700_010_000
	prog_a.mark_stage_cleared("map_whispering_woods", 5)
	assert_true(afk_a.start_or_set_target("map_whispering_woods", 5, prog_a, t_saved))
	afk_a.remainder_seconds = 1234
	afk_a.set_cap_hours(12)
	assert_false(gs_a.is_world_dirty())
	assert_false(gs_a.is_afk_dirty())

	remove_child(gs_a)
	remove_child(settings_a)

	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB, audio_b, haptics_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, registry)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)

	var prog_b: WorldMapProgress = gs_b.get_world_map_progress()
	var afk_b: AfkState = gs_b.get_afk_state()
	assert_eq(prog_b.get_highest_cleared_stage("map_whispering_woods"), 5)
	assert_true(afk_b.is_active)
	assert_eq(afk_b.target_map_id, "map_whispering_woods")
	assert_eq(afk_b.target_stage, 5)
	assert_eq(afk_b.last_claim_utc, t_saved)
	assert_eq(afk_b.remainder_seconds, 1234)
	assert_eq(afk_b.cap_hours, 12)

	# 3. Reset wipes world progress & AFK state in memory and in DB
	assert_true(settings_b.reset_all_settings())
	assert_eq(gs_b.get_world_map_progress().get_highest_cleared_stage("map_whispering_woods"), 0)
	assert_false(gs_b.get_afk_state().is_active)
	assert_eq(gs_b.get_afk_state().cap_hours, AfkState.DEFAULT_CAP_HOURS)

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
	assert_false(gs_c.get_afk_state().is_active)


func test_world_map_set_afk_afk_dialog_view_and_battle_stage_button() -> void:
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

	# 1. WorldMapView %SetAfkButton enabled only on cleared stages
	var map_view: WorldMapView = WORLD_MAP_SCENE.instantiate() as WorldMapView
	map_view.init(progress, registry)
	map_view.set_afk_state(afk)
	host.add_child(map_view)
	await get_tree().process_frame

	var set_afk_btn: Button = map_view.get_node("%SetAfkButton") as Button
	assert_true(set_afk_btn.disabled, "Uncleared stage 1 cannot be set as AFK target.")

	progress.mark_stage_cleared("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_false(set_afk_btn.disabled)
	assert_eq(set_afk_btn.text, tr("WORLD_MAP_SET_AFK"))

	var selected_targets: Array = []
	map_view.afk_target_selected.connect(func(m_id: String, st: int) -> void:
		selected_targets.append([m_id, st])
	)
	set_afk_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(selected_targets.size(), 1)
	assert_eq(selected_targets[0][0], "map_whispering_woods")
	assert_eq(selected_targets[0][1], 1)
	assert_true(afk.is_active)
	assert_eq(afk.target_stage, 1)
	assert_true(set_afk_btn.disabled)
	assert_eq(set_afk_btn.text, tr("WORLD_MAP_AFK_ACTIVE"))

	host.remove_child(map_view)
	map_view.queue_free()
	await get_tree().process_frame
	assert_false(afk.changed.is_connected(Callable(map_view, "_on_afk_state_changed")))
	assert_false(progress.changed.is_connected(Callable(map_view, "_on_progress_changed")))

	# 2. AfkDialogView displays target, rate, 8h cap badge, DE localization, and claims to RewardView
	var dlg_view: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	host.add_child(dlg_view)
	dlg_view.init(afk, progress, team, inv, registry, local_dialogs)
	var t_start: int = afk.last_claim_utc
	dlg_view.set_clock_override(t_start + 7200)
	await get_tree().process_frame

	assert_eq((dlg_view.get_node("%CapBadgeLabel") as Label).text, tr("AFK_CAP_FMT") % 8)
	assert_eq((dlg_view.get_node("%VictoriesReadyLabel") as Label).text, tr("AFK_VICTORIES_READY_FMT") % 2)
	var claim_btn: Button = dlg_view.get_node("%ClaimButton") as Button
	assert_false(claim_btn.disabled)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((dlg_view.get_node("%TitleLabel") as Label).text, "AFK_TITLE")
	assert_eq((dlg_view.get_node("%CapBadgeLabel") as Label).text, "Limit: 8h")
	assert_true((dlg_view.get_node("%VictoriesReadyLabel") as Label).text.contains("Bereit: 2"))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	var claimed_events: Array[AfkClaimResult] = []
	dlg_view.rewards_claimed.connect(func(res: AfkClaimResult) -> void:
		claimed_events.append(res)
	)
	claim_btn.pressed.emit()
	await get_tree().process_frame

	assert_eq(claimed_events.size(), 1)
	assert_eq(claimed_events[0].victories_claimed, 2)
	assert_not_null(dlg_view.get_last_claim_result())
	var reward_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(reward_dlg)
	assert_true(reward_dlg.get_content_container().get_child(0) is RewardView)
	local_dialogs.close_all()
	await get_tree().process_frame

	host.remove_child(dlg_view)
	dlg_view.queue_free()
	await get_tree().process_frame
	assert_false(afk.changed.is_connected(Callable(dlg_view, "_on_state_changed")))
	assert_false(progress.changed.is_connected(Callable(dlg_view, "_on_state_changed")))

	# 3. BattleStageView %AfkButton opens AfkDialogView in DialogService
	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, local_dialogs, team, inv, registry, progress, afk)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	var afk_hud_btn: Button = battle_stage.get_node("%AfkButton") as Button
	assert_false(afk_hud_btn.disabled)
	afk_hud_btn.pressed.emit()
	await get_tree().process_frame

	var opened_afk_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(opened_afk_dlg)
	assert_true(opened_afk_dlg.get_content_container().get_child(0) is AfkDialogView)

	local_dialogs.close_all()
	await get_tree().process_frame
