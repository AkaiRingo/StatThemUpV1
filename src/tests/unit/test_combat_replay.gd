extends GutTest

## Unit & UI integration tests for CombatActionEvent extensions, CombatLogFormatter,
## CombatReplayRecord/Recorder/Player, SQLite v17 CombatReplayRepository, BattleArenaView,
## BattleUnitToken facing, Settings opt-out toggle, BattleOutcomeDialogView Replay button,
## CombatDamageMeterView History tab, and BattleReplayDialogView.

const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const BATTLE_REPLAY_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_replay_dialog_view.tscn")
const SETTINGS_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/settings_dialog_view.tscn")
const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const LOG_PANEL_SCENE: PackedScene = preload("res://scenes/ui/components/combat_log_panel_view.tscn")
const TEST_DB: String = "user://test_combat_replay.db"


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


func _make_test_team() -> Team:
	var knight: Character = Character.new(
		"rp_k1", "Mona", 2500, "", 0, "knight", null, null, {}, [], {}, null, {}, {},
		["knight_root_bash", "knight_root_bastion"],
		["knight_shield_bash", "knight_iron_bastion"],
		["passive_knight_unyielding"]
	)
	var cleric: Character = Character.new(
		"rp_c1", "Clara", 2500, "", 0, "cleric", null, null, {}, [], {}, null, {}, {},
		[],
		["cleric_holy_mend", "cleric_radiant_aegis"],
		["passive_cleric_miracle_rescue"]
	)
	var mage: Character = Character.new(
		"rp_m1", "Aria", 2500, "", 0, "mage", null, null, {}, [], {}, null, {}, {},
		[],
		["mage_fireball", "mage_frost_nova"],
		[]
	)
	return Team.new([
		Member.new(knight, true, 0),
		Member.new(cleric, true, 1),
		Member.new(mage, true, 2),
	])


func test_combat_engine_emits_passive_source_uid_shield_granted_and_battle_ended() -> void:
	var team: Team = _make_test_team()
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc, rng, 0.0, 60.0, team)

	var events: Array[CombatActionEvent] = []
	engine.action_resolved.connect(func(ev: CombatActionEvent) -> void:
		events.append(ev)
	)

	# Shield cast records shield_granted > 0 and source_uid/source_id
	var knight_u: CombatUnit = engine.heroes[0]
	var bastion_sk: SkillDefinition = SkillDefinition.get_by_id("knight_iron_bastion")
	var sh_evt: CombatActionEvent = engine.execute_debug_skill(knight_u, bastion_sk, true)
	assert_not_null(sh_evt)
	assert_eq(sh_evt.source_uid, knight_u.uid)
	assert_eq(sh_evt.source_id, "knight_iron_bastion")
	assert_gt(int(sh_evt.targets[0].get("shield_granted", 0)), 0)

	# DoT & HoT ticks carry source_uid and source_id
	var enemy_u: CombatUnit = engine.enemies[0]
	enemy_u.apply_status(StatusEffectDefinition.get_by_id("burn"), 2, 12, engine.heroes[2].uid, "mage_fireball")
	events.clear()
	engine.tick_debug_statuses(enemy_u)
	assert_eq(events.size(), 1)
	assert_eq(events[0].kind, CombatActionEvent.Kind.DOT_TICK)
	assert_eq(events[0].source_uid, engine.heroes[2].uid)
	assert_eq(events[0].source_id, "mage_fireball")

	knight_u.current_hp = maxi(1, knight_u.max_hp - 80)
	knight_u.apply_status(StatusEffectDefinition.get_by_id("regen"), 2, 20, engine.heroes[1].uid, "cleric_radiant_aegis")
	events.clear()
	engine.tick_debug_statuses(knight_u)
	assert_eq(events.size(), 1)
	assert_eq(events[0].kind, CombatActionEvent.Kind.HOT_TICK)
	assert_eq(events[0].source_uid, engine.heroes[1].uid)
	assert_eq(events[0].source_id, "cleric_radiant_aegis")

	# Low-HP damage triggers PASSIVE_TRIGGER events for Knight (self rescue) and Cleric (ally rescue)
	knight_u.status_effects.clear()
	knight_u.current_hp = int(float(knight_u.max_hp) * 0.36)
	events.clear()
	engine.execute_debug_basic_attack(enemy_u)
	var saw_passive: bool = false
	for ev: CombatActionEvent in events:
		if ev.kind == CombatActionEvent.Kind.PASSIVE_TRIGGER:
			saw_passive = true
			assert_false(ev.passive_id.is_empty())
			assert_false(ev.source_uid.is_empty())
			assert_eq(ev.source_id, ev.passive_id)
	assert_true(saw_passive, "Low-HP rescue passive must emit PASSIVE_TRIGGER event.")

	# Timeout emits BATTLE_ENDED with timed_out = true
	events.clear()
	assert_true(engine.advance_battle_time(120.0))
	assert_gt(events.size(), 0)
	var end_ev: CombatActionEvent = events[events.size() - 1]
	assert_eq(end_ev.kind, CombatActionEvent.Kind.BATTLE_ENDED)
	assert_eq(end_ev.outcome, int(CombatResult.Outcome.DEFEAT))
	assert_true(end_ev.timed_out)

	# Victory emits BATTLE_ENDED with VICTORY outcome
	var win_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	win_rng.seed = 77
	var win_engine: CombatEngine = CombatEngine.new()
	win_engine.setup(team.active_members, enc, win_rng, 0.0, 60.0, team)
	var win_events: Array[CombatActionEvent] = []
	win_engine.action_resolved.connect(func(ev: CombatActionEvent) -> void:
		win_events.append(ev)
	)
	var win_res: CombatResult = win_engine.run_to_completion()
	assert_eq(win_res.outcome, CombatResult.Outcome.VICTORY)
	var last_win_ev: CombatActionEvent = win_events[win_events.size() - 1]
	assert_eq(last_win_ev.kind, CombatActionEvent.Kind.BATTLE_ENDED)
	assert_eq(last_win_ev.outcome, int(CombatResult.Outcome.VICTORY))
	assert_false(last_win_ev.timed_out)


func test_replay_record_roundtrip_encoding_and_formatter_i18n() -> void:
	var team: Team = _make_test_team()
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 123
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc, rng, 0.10, 60.0, team)

	var recorder: CombatReplayRecorder = CombatReplayRecorder.new()
	recorder.attach(engine, CombatReplayRecord.MODE_PVE_STAGE, team)
	var res: CombatResult = engine.run_to_completion()
	var record: CombatReplayRecord = recorder.get_finalized_record()
	assert_not_null(record)
	assert_eq(record.outcome, int(res.outcome))
	assert_gt(record.events.size(), 0)
	assert_eq(record.events[0].seq, 0)
	assert_eq(record.events[record.events.size() - 1].kind, CombatActionEvent.Kind.BATTLE_ENDED)

	# Full dict roundtrip
	var rebuilt: CombatReplayRecord = CombatReplayRecord.from_dict(record.to_dict())
	assert_not_null(rebuilt)
	assert_eq(rebuilt.replay_id, record.replay_id)
	assert_eq(rebuilt.events.size(), record.events.size())
	assert_true(rebuilt.is_schema_supported())

	# JSON and gzip_base64 payload encoding roundtrip
	var payload: Dictionary = record.to_payload_dict()
	var json_enc: String = CombatReplayRecord.encode_payload(payload, CombatReplayRecord.ENCODING_JSON)
	var json_dec: Dictionary = CombatReplayRecord.decode_payload(json_enc, CombatReplayRecord.ENCODING_JSON)
	assert_eq((json_dec.get("events", []) as Array).size(), record.events.size())

	var gz_enc: String = CombatReplayRecord.encode_payload(payload, CombatReplayRecord.ENCODING_GZIP_BASE64)
	var gz_dec: Dictionary = CombatReplayRecord.decode_payload(gz_enc, CombatReplayRecord.ENCODING_GZIP_BASE64)
	assert_eq((gz_dec.get("events", []) as Array).size(), record.events.size())
	assert_lt(gz_enc.length(), json_enc.length())

	# CombatLogFormatter localizes dynamically in EN and DE
	var end_ev: CombatActionEvent = record.events[record.events.size() - 1]
	TranslationServer.set_locale("en")
	assert_eq(CombatLogFormatter.format_event_summary(end_ev), "Victory!")
	TranslationServer.set_locale("de")
	assert_eq(CombatLogFormatter.format_event_summary(end_ev), "Sieg!")
	TranslationServer.set_locale("en")


func test_sqlite_v17_fifo_pruning_per_battle_mode_and_settings_toggle() -> void:
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open())
	assert_eq(db.get_schema_version(), DatabaseMigrations.LATEST_SCHEMA_VERSION)
	assert_gte(db.get_schema_version(), 17)

	# Save 5 pve_stage replays -> pure FIFO keeps newest 3
	for i: int in range(5):
		var rec: CombatReplayRecord = CombatReplayRecord.new({
			"replay_id": "pve_%d" % i,
			"battle_mode": CombatReplayRecord.MODE_PVE_STAGE,
			"created_at_utc": 1000 + i,
			"map_id": "map_whispering_woods",
			"stage_number": i + 1,
			"outcome": int(CombatResult.Outcome.VICTORY),
			"turns_taken": 5 + i,
			"elapsed_seconds": 10.0 + float(i),
			"setup": {"side_a": [], "side_b": []},
			"events": [],
		})
		assert_true(CombatReplayRepository.save_replay(db, rec, 3))

	# Save 1 pvp_arena replay -> must NOT be pruned by pve_stage
	var pvp_rec: CombatReplayRecord = CombatReplayRecord.new({
		"replay_id": "pvp_0",
		"battle_mode": CombatReplayRecord.MODE_PVP_ARENA,
		"created_at_utc": 900,
		"outcome": int(CombatResult.Outcome.VICTORY),
		"turns_taken": 8,
		"side_a_label": "Alice",
		"side_b_label": "Bob",
		"setup": {"side_a": [], "side_b": []},
		"events": [],
	})
	assert_true(CombatReplayRepository.save_replay(db, pvp_rec, 3))

	var pve_metas: Array[Dictionary] = CombatReplayRepository.list_replay_metas(db, CombatReplayRecord.MODE_PVE_STAGE)
	assert_eq(pve_metas.size(), 3)
	assert_eq(str(pve_metas[0]["replay_id"]), "pve_4")
	assert_eq(str(pve_metas[1]["replay_id"]), "pve_3")
	assert_eq(str(pve_metas[2]["replay_id"]), "pve_2")

	var pvp_metas: Array[Dictionary] = CombatReplayRepository.list_replay_metas(db, CombatReplayRecord.MODE_PVP_ARENA)
	assert_eq(pvp_metas.size(), 1)
	assert_eq(str(pvp_metas[0]["replay_id"]), "pvp_0")

	var loaded: CombatReplayRecord = CombatReplayRepository.load_replay(db, "pve_4")
	assert_not_null(loaded)
	assert_eq(loaded.stage_number, 5)
	db.close()

	# AppSettingsService opt-out toggle persistence & GameStateService reset clears replays
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, null, "rpl_inv", null, "rpl_team")
	add_child_autofree(gs_a)
	assert_true(settings_a.is_replay_recording_enabled())
	assert_true(gs_a.is_replay_recording_enabled())

	assert_true(settings_a.set_replay_recording_enabled(false, true))
	assert_false(gs_a.is_replay_recording_enabled())
	assert_eq(gs_a.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE).size(), 3)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	assert_false(settings_b.is_replay_recording_enabled())

	assert_true(gs_a.reset_game_state())
	assert_eq(CombatReplayRepository.count_replays(settings_a.get_database()), 0)

	# SettingsDialogView toggle syncs to AppSettingsService
	var s_view: SettingsDialogView = SETTINGS_DIALOG_SCENE.instantiate() as SettingsDialogView
	s_view.set_services(null, null, settings_b, null, null)
	add_child_autofree(s_view)
	await get_tree().process_frame
	var rec_check: CheckButton = s_view.get_node("%ReplayRecordingCheckButton") as CheckButton
	assert_not_null(rec_check)
	assert_false(rec_check.button_pressed)
	rec_check.button_pressed = true
	await get_tree().process_frame
	assert_true(settings_b.is_replay_recording_enabled())


func test_replay_player_metrics_match_engine_seek_isolation_and_pvp_facing() -> void:
	var team: Team = _make_test_team()
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(2)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 31415
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc, rng, 0.0, 60.0, team)

	var recorder: CombatReplayRecorder = CombatReplayRecorder.new()
	recorder.attach(engine, CombatReplayRecord.MODE_PVE_STAGE, team)
	engine.run_to_completion()
	var rec: CombatReplayRecord = recorder.get_finalized_record()
	assert_not_null(rec)

	var player: CombatReplayPlayer = CombatReplayPlayer.new()
	assert_true(player.load_record(rec, reg))
	assert_eq(player.cursor, -1)
	assert_eq(player.heroes.size(), engine.heroes.size())
	assert_eq(player.enemies.size(), engine.enemies.size())

	# Step through entire replay -> metrics must match live engine exactly
	while not player.is_at_end():
		player.step_next_event(false)
	for i: int in range(engine.heroes.size()):
		assert_eq(player.heroes[i].damage_done, engine.heroes[i].damage_done)
		assert_eq(player.heroes[i].healing_done, engine.heroes[i].healing_done)
		assert_eq(player.heroes[i].damage_taken, engine.heroes[i].damage_taken)
		assert_eq(player.heroes[i].current_hp, engine.heroes[i].current_hp)
		assert_eq(player.heroes[i].get_damage_breakdown_entries(), engine.heroes[i].get_damage_breakdown_entries())

	# Step backward & seek to start resets cleanly
	var total_turns: int = player.get_total_turns()
	player.step_backward_turn()
	assert_lt(player.turn_number, total_turns)
	player.seek_to_event(-1)
	assert_eq(player.turn_number, 0)
	assert_eq(player.heroes[0].damage_done, 0)
	assert_eq(player.heroes[0].current_hp, player.heroes[0].max_hp)

	# Forward turn stepping advances turn_number
	player.step_forward_turn()
	assert_gte(player.turn_number, 1)

	# Incompatible schema fails safely
	var bad_rec: CombatReplayRecord = CombatReplayRecord.new({"replay_id": "bad", "schema_version": 999})
	assert_false(player.load_record(bad_rec, reg))

	# Missing EnemyDefinition falls back without crashing
	var fallback_rec: CombatReplayRecord = CombatReplayRecord.new({
		"replay_id": "fb_1",
		"schema_version": CombatReplayRecord.SCHEMA_VERSION,
		"setup": {
			"side_a": [],
			"side_b": [{
				"uid": "ghost_0",
				"side": "b",
				"unit_kind": "enemy",
				"slot_index": 0,
				"display_name": "Lost Shade",
				"level": 5,
				"enemy_def_id": "nonexistent_enemy_xyz",
				"archetype_class_id": "mage",
				"visual_tint": "#88aaffff",
				"max_hp": 120,
				"start_hp": 120,
				"max_mana": 40,
				"start_mana": 20,
			}],
		},
		"events": [],
	})
	assert_true(player.load_record(fallback_rec, reg))
	assert_eq(player.enemies.size(), 1)
	assert_null(player.enemies[0].enemy_def)
	assert_eq(player.enemies[0].fallback_archetype_class_id, "mage")

	# BattleUnitToken mirrors hero Character placed on RIGHT battle_side (PvP readiness)
	var pvp_hero_unit: CombatUnit = CombatUnit.from_member(team.active_members[0], 0)
	pvp_hero_unit.battle_side = CombatUnit.BattleSide.RIGHT
	var tok: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
	add_child_autofree(tok)
	tok.bind_unit(pvp_hero_unit)
	await get_tree().process_frame
	assert_lt((tok.get_node("%VisualPivot") as Control).scale.x, 0.0)


func test_battle_stage_outcome_replay_button_history_tab_flee_and_viewer() -> void:
	var settings: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings)
	var team: Team = _make_test_team()
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	var gs: GameStateService = GameStateService.new(settings, reg, "ui_inv", null, "ui_team")
	add_child_autofree(gs)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: VBoxContainer = VBoxContainer.new()
	host.custom_minimum_size = Vector2(1040.0, 1920.0)
	host.size = Vector2(1040.0, 1920.0)
	add_child_autofree(host)

	var stage_view: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	stage_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.add_child(stage_view)
	await get_tree().process_frame

	stage_view.bind_services(null, gs, local_dialogs, team, inv, reg, prog)
	stage_view.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	# Fleeing must NOT save a replay
	stage_view.start_battle()
	stage_view.step_battle_turn()
	stage_view.flee_battle()
	await get_tree().process_frame
	assert_eq(gs.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE).size(), 0)

	# Complete a victory with auto-loop on -> saves replay, shows %ReplayButton, keeps meter height constant on History tab
	stage_view.set_auto_loop(true)
	var safety: int = 0
	while stage_view.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 200:
		stage_view.step_battle_turn()
		safety += 1
	await get_tree().process_frame

	var saved_metas: Array[Dictionary] = gs.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE)
	assert_eq(saved_metas.size(), 1)
	var outcome_view: BattleOutcomeDialogView = stage_view.get_last_outcome_dialog()
	assert_not_null(outcome_view)
	assert_true(outcome_view.is_auto_close_active())
	var replay_btn: Button = outcome_view.get_replay_button()
	assert_true(replay_btn.visible)
	var close_btn: Button = local_dialogs.get_current_dialog().get_node("%CloseButton") as Button
	assert_not_null(close_btn)
	assert_eq(replay_btn.custom_minimum_size.y, close_btn.custom_minimum_size.y)
	assert_eq(replay_btn.custom_minimum_size.y, 90.0)
	assert_true(replay_btn.offset_transform_enabled)

	# Clicking Replay stops auto-loop and opens BattleReplayDialogView
	replay_btn.pressed.emit()
	await get_tree().process_frame
	assert_false(stage_view.is_auto_loop_enabled())
	var replay_view: BattleReplayDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as BattleReplayDialogView
	assert_not_null(replay_view)
	var r_meter: CombatDamageMeterView = replay_view.get_damage_meter()
	assert_false((r_meter.get_node("MarginContainer/RootVBox/ViewTabsRow") as Control).visible)
	assert_false((r_meter.get_node("%MeterViewTabButton") as Control).visible)
	assert_false((r_meter.get_node("%HistoryViewTabButton") as Control).visible)
	assert_null(r_meter.get_node_or_null("%LogsViewTabButton"))
	assert_eq(r_meter.get_view_tab(), CombatDamageMeterView.ViewTab.METER)

	var r_log_panel: CombatLogPanelView = replay_view.get_log_panel()
	assert_not_null(r_log_panel)
	assert_true(r_log_panel.visible)
	assert_gt(r_log_panel.get_log_entry_count(), 0)
	assert_gte(r_log_panel.get_logs_scroll().size.y, 130.0)

	# Standard PartyBarView replaces custom strip/Opponents toggle; controls & logs sit below party cards
	assert_null(replay_view.get_node_or_null("%SideToggleButton"))
	assert_null(replay_view.get_node_or_null("%UnitStripLabel"))
	assert_null(replay_view.get_node_or_null("%UnitStatusStrip"))
	assert_lte(replay_view.get_combined_minimum_size().y, 1722.0)

	var r_party_bar: PartyBarView = replay_view.get_party_bar()
	assert_not_null(r_party_bar)
	assert_null(r_party_bar.get_game_state())
	assert_eq(r_party_bar.get_visible_card_count(), 3)
	var r_card0: PartyUnitCard = r_party_bar.get_card_at(0)
	assert_not_null(r_card0)
	assert_eq((r_card0.get_node("%NameLabel") as Label).text, "Mona")
	assert_eq(int(round(r_card0.get_hp_bar().max_value)), replay_view.get_player().heroes[0].max_hp)
	assert_eq(int(round(r_card0.get_mana_bar().max_value)), replay_view.get_player().heroes[0].max_mana)
	assert_not_null(r_card0.resolve_skill_definition(0))

	var body_vbox: VBoxContainer = replay_view.get_node("%BodyVBox") as VBoxContainer
	var arena_ctrl: Control = replay_view.get_node("%ReplayArena") as Control
	var party_slot: Control = body_vbox.get_node("ReplayPartyBarSlot") as Control
	var slider_ctrl: Control = replay_view.get_node("%TimelineSlider") as Control
	var transport_row: Control = body_vbox.get_node("TransportRow") as Control
	var meter_ctrl: Control = replay_view.get_node("%ReplayDamageMeter") as Control
	var replay_enemies_rows: VBoxContainer = meter_ctrl.get_node("%EnemiesRows") as VBoxContainer
	assert_gt(replay_enemies_rows.get_child_count(), 0)
	for r_row: Node in replay_enemies_rows.get_children():
		var r_name_lbl: Label = r_row.find_child("UnitNameLabel", true, false) as Label
		assert_not_null(r_name_lbl)
		assert_true(r_name_lbl.text.begins_with("#"))
		assert_false(r_name_lbl.text.contains("[BOSS]"))
	assert_lt(arena_ctrl.get_index(), party_slot.get_index())
	assert_lt(party_slot.get_index(), r_log_panel.get_index())
	assert_lt(r_log_panel.get_index(), meter_ctrl.get_index())
	assert_lt(meter_ctrl.get_index(), slider_ctrl.get_index())
	assert_lt(slider_ctrl.get_index(), transport_row.get_index())
	assert_gt(r_log_panel.global_position.y, party_slot.global_position.y)
	assert_gt(slider_ctrl.global_position.y, meter_ctrl.global_position.y)
	assert_gt(transport_row.global_position.y, slider_ctrl.global_position.y)

	# Clicking log row 0 jumps cursor to event 0
	var log_btn0: Button = r_log_panel.get_row_button(0)
	assert_not_null(log_btn0)
	log_btn0.pressed.emit()
	await get_tree().process_frame
	assert_eq(replay_view.get_player().cursor, 0)
	(replay_view.get_node("%RestartButton") as Button).pressed.emit()
	await get_tree().process_frame

	# Tapping a party card opens CharacterDetailView (while meter/log click opens HeroCombatBreakdownDialogView)
	r_card0.get_portrait_button().pressed.emit()
	await get_tree().process_frame
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is CharacterDetailView)
	local_dialogs.close_current()
	await get_tree().process_frame

	# Tapping the status area opens StatusEffectsDetailView
	r_card0.get_status_button().pressed.emit()
	await get_tree().process_frame
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is StatusEffectsDetailView)
	local_dialogs.close_current()
	await get_tree().process_frame

	# Long-pressing a skill slot opens SkillDetailView in read-only mode (no mastery/rune sections)
	assert_true(r_card0.trigger_skill_long_press(0))
	await get_tree().process_frame
	var sk_view: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(sk_view)
	assert_false((sk_view.get_node("%SkillProgressSection") as Control).visible)
	assert_false((sk_view.get_node("%RuneSlotsSection") as Control).visible)
	local_dialogs.close_current()
	await get_tree().process_frame

	# Step forward, seek, speed cycle, and log click jump inside viewer
	(replay_view.get_node("%NextTurnButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_gte(replay_view.get_player().turn_number, 1)
	(replay_view.get_node("%SpeedButton") as Button).pressed.emit()
	assert_almost_eq(replay_view.get_speed_multiplier(), 1.5, 0.01)
	(replay_view.get_node("%RestartButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(replay_view.get_player().cursor, -1)

	# Meter drilldown opens HeroCombatBreakdownDialogView
	var hero_btn: Button = replay_view.get_damage_meter().get_hero_row_button(0)
	if hero_btn != null:
		hero_btn.pressed.emit()
		await get_tree().process_frame
		assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is HeroCombatBreakdownDialogView)
		local_dialogs.close_current()
		await get_tree().process_frame

	local_dialogs.close_all()
	await get_tree().process_frame

	# History tab (Entry B) keeps CombatDamageMeterView height constant and launches viewer
	var meter: CombatDamageMeterView = stage_view.get_damage_meter()
	var meter_h: float = meter.size.y
	(meter.get_node("%HistoryViewTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(meter.get_view_tab(), CombatDamageMeterView.ViewTab.HISTORY)
	assert_almost_eq(meter.size.y, meter_h, 0.5)
	assert_eq(meter.get_history_row_count(), 1)
	var hist_btn: Button = meter.get_history_row_button(0)
	assert_not_null(hist_btn)
	hist_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is BattleReplayDialogView)
	local_dialogs.close_all()
	await get_tree().process_frame

	# Disabling replay recording in settings prevents new battle from being recorded
	assert_true(settings.set_replay_recording_enabled(false, true))
	stage_view.load_stage_preview("map_whispering_woods", 1)
	assert_null(stage_view.get_last_replay_record())
	safety = 0
	while stage_view.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 200:
		stage_view.step_battle_turn()
		safety += 1
	await get_tree().process_frame
	assert_eq(gs.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE).size(), 1)
	assert_false(stage_view.get_last_outcome_dialog().get_replay_button().visible)
	local_dialogs.close_all()

	# Opening a replay pauses an active live battle
	stage_view.start_battle("map_whispering_woods", 1)
	assert_true(stage_view.is_running())
	var rec_to_open: CombatReplayRecord = gs.load_combat_replay(str(saved_metas[0]["replay_id"]))
	stage_view.open_replay_viewer(rec_to_open)
	await get_tree().process_frame
	assert_false(stage_view.is_running())
	local_dialogs.close_all()
	await get_tree().process_frame


func test_replay_viewer_single_turn_step_animates_projectiles_and_keeps_relative_z_index() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	# 1. Ranged single-turn step ('>') spawns projectile, keeps relative z_index=10, and stops after turn 1
	var ranger: Character = Character.new(
		"rp_step_r1", "Felix", 2500, "", 0, "ranger", null, null, {}, [], {}, null, {}, {},
		[], ["ranger_quick_shot"], []
	)
	var ranger_team: Team = Team.new([Member.new(ranger, true, 0)])
	var r_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	r_rng.seed = 42
	var r_engine: CombatEngine = CombatEngine.new()
	r_engine.setup(ranger_team.active_members, enc, r_rng, 0.0, 60.0, ranger_team)
	r_engine.heroes[0].action_gauge = CombatEngine.ACTION_GAUGE_THRESHOLD
	var r_recorder: CombatReplayRecorder = CombatReplayRecorder.new()
	r_recorder.attach(r_engine, CombatReplayRecord.MODE_PVE_STAGE, ranger_team)
	r_engine.run_to_completion()
	var r_rec: CombatReplayRecord = r_recorder.get_finalized_record()
	assert_not_null(r_rec)
	assert_eq(r_rec.events[0].actor_uid, ranger.id)

	var r_view: BattleReplayDialogView = BATTLE_REPLAY_DIALOG_SCENE.instantiate() as BattleReplayDialogView
	r_view.init(r_rec, reg, local_dialogs)
	local_dialogs.open(r_view, false)
	await get_tree().process_frame

	assert_false(r_view.is_playing())
	(r_view.get_node("%NextTurnButton") as Button).pressed.emit()
	await get_tree().process_frame

	assert_false(r_view.is_playing())
	assert_true(r_view.get_arena().is_action_in_progress())
	assert_gte(r_view.get_arena().get_active_projectiles().size(), 1)
	var r_pivot: Control = r_view.get_arena().get_hero_tokens()[0].get_node("%VisualPivot") as Control
	assert_true(r_pivot.z_as_relative)
	assert_eq(r_pivot.z_index, 10)

	for _i: int in range(40):
		r_view._process(0.05)
		if not r_view.get_arena().is_action_in_progress():
			break
	assert_false(r_view.get_arena().is_action_in_progress())
	assert_true(r_view.get_arena().get_active_projectiles().is_empty())
	assert_gte(r_view.get_arena().get_active_floating_numbers().size(), 1)
	assert_eq(r_view.get_player().turn_number, 1)

	for _i: int in range(20):
		r_view._process(0.05)
	assert_eq(r_view.get_player().turn_number, 1)

	local_dialogs.close_all()
	await get_tree().process_frame

	# 2. Melee single-turn step ('>') keeps relative z_index=10 and rapid second click cleanly advances to turn 2
	var knight: Character = Character.new(
		"rp_step_k1", "Mona", 2500, "", 0, "knight", null, null, {}, [], {}, null, {}, {},
		[], ["knight_shield_bash"], []
	)
	var knight_team: Team = Team.new([Member.new(knight, true, 0)])
	var k_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	k_rng.seed = 42
	var k_engine: CombatEngine = CombatEngine.new()
	k_engine.setup(knight_team.active_members, enc, k_rng, 0.0, 60.0, knight_team)
	k_engine.heroes[0].action_gauge = CombatEngine.ACTION_GAUGE_THRESHOLD
	var k_recorder: CombatReplayRecorder = CombatReplayRecorder.new()
	k_recorder.attach(k_engine, CombatReplayRecord.MODE_PVE_STAGE, knight_team)
	k_engine.run_to_completion()
	var k_rec: CombatReplayRecord = k_recorder.get_finalized_record()
	assert_not_null(k_rec)
	assert_eq(k_rec.events[0].actor_uid, knight.id)

	var k_view: BattleReplayDialogView = BATTLE_REPLAY_DIALOG_SCENE.instantiate() as BattleReplayDialogView
	k_view.init(k_rec, reg, local_dialogs)
	local_dialogs.open(k_view, false)
	await get_tree().process_frame

	var k_next_btn: Button = k_view.get_node("%NextTurnButton") as Button
	k_next_btn.pressed.emit()
	await get_tree().process_frame

	assert_true(k_view.get_arena().is_action_in_progress())
	var k_pivot: Control = k_view.get_arena().get_hero_tokens()[0].get_node("%VisualPivot") as Control
	assert_true(k_pivot.z_as_relative)
	assert_eq(k_pivot.z_index, 10)

	k_next_btn.pressed.emit()
	await get_tree().process_frame
	assert_gte(k_view.get_player().turn_number, 2)

	for _i: int in range(40):
		k_view._process(0.05)
		if not k_view.get_arena().is_action_in_progress():
			break
	assert_false(k_view.get_arena().is_action_in_progress())
	assert_true(k_pivot.z_as_relative)
	assert_eq(k_pivot.z_index, 0)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_combat_log_panel_icons_and_formatting() -> void:
	var log_panel_scene: PackedScene = preload("res://scenes/ui/components/combat_log_panel_view.tscn")
	var log_panel: CombatLogPanelView = log_panel_scene.instantiate() as CombatLogPanelView
	log_panel.custom_minimum_size = Vector2(900.0, 164.0)
	log_panel.size = Vector2(900.0, 164.0)
	add_child_autofree(log_panel)
	await get_tree().process_frame

	var ev_basic: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"turn_number": 1,
		"actor_uid": "h0",
		"summary": "Mona -> Goblin -20",
	})
	var ev_skill: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"turn_number": 2,
		"actor_uid": "h0",
		"skill_id": "mage_fireball",
		"summary": "Aria: Fireball",
	})
	var ev_dot: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.DOT_TICK,
		"turn_number": 3,
		"actor_uid": "e0",
		"status_id": "poison",
		"status_stacks": 2,
		"targets": [{"uid": "e0", "damage": 29, "damage_type": int(CombatEnums.DamageType.POISON)}],
		"summary": "Briar Archer: Poison x2 Tick",
	})
	var ev_hot: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.HOT_TICK,
		"turn_number": 4,
		"actor_uid": "h0",
		"status_id": "regen",
		"targets": [{"uid": "h0", "heal": 18}],
		"summary": "Kristina: Regeneration +18 HP",
	})

	log_panel.append_log_entry(ev_basic.summary, CombatLogFormatter.get_event_color(ev_basic), ev_basic.turn_number, CombatLogFormatter.get_event_icon(ev_basic), 0)
	log_panel.append_log_entry(ev_skill.summary, CombatLogFormatter.get_event_color(ev_skill), ev_skill.turn_number, CombatLogFormatter.get_event_icon(ev_skill), 1)
	log_panel.append_log_entry(ev_dot.summary, CombatLogFormatter.get_event_color(ev_dot), ev_dot.turn_number, CombatLogFormatter.get_event_icon(ev_dot), 2)
	log_panel.append_log_entry(ev_hot.summary, CombatLogFormatter.get_event_color(ev_hot), ev_hot.turn_number, CombatLogFormatter.get_event_icon(ev_hot), 3)
	log_panel.append_log_entry(tr("BATTLE_VICTORY"), Color(0.98, 0.84, 0.38, 1.0))
	await get_tree().process_frame

	assert_eq(log_panel.get_row_count(), 5)
	assert_gte(log_panel.get_logs_scroll().size.y, 130.0)
	var basic_icon: TextureRect = log_panel.get_row_control(0).find_child("LogIcon", true, false) as TextureRect
	var skill_icon: TextureRect = log_panel.get_row_control(1).find_child("LogIcon", true, false) as TextureRect
	var poison_icon: TextureRect = log_panel.get_row_control(2).find_child("LogIcon", true, false) as TextureRect
	var regen_icon: TextureRect = log_panel.get_row_control(3).find_child("LogIcon", true, false) as TextureRect
	var sys_icon: TextureRect = log_panel.get_row_control(4).find_child("LogIcon", true, false) as TextureRect
	assert_true(basic_icon.visible)
	assert_eq(basic_icon.texture, BattleStageView.ICON_COMBAT_DAMAGE)
	assert_true(skill_icon.visible)
	assert_eq(skill_icon.texture, SkillDefinition.get_by_id("mage_fireball").get_icon_texture())
	assert_true(poison_icon.visible)
	assert_eq(poison_icon.texture, StatusEffectDefinition.get_by_id("poison").get_icon_texture())
	assert_true(regen_icon.visible)
	assert_eq(regen_icon.texture, StatusEffectDefinition.get_by_id("regen").get_icon_texture())
	assert_false(sys_icon.visible)
	assert_eq((log_panel.get_row_control(2).find_child("LogLabel", true, false) as Label).text, "[T3] Briar Archer: Poison x2 Tick")

	# Legacy unnumbered replay events resolve enemy actor/target names via unit_names_by_uid
	var legacy_names: Dictionary = {"h0": "Mona", "e0": "#1 Briar Archer"}
	var legacy_dot_ev: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.DOT_TICK,
		"turn_number": 3,
		"actor_uid": "e0",
		"actor_name": "Briar Archer",
		"status_id": "poison",
		"status_stacks": 2,
		"targets": [{"uid": "e0", "name": "Briar Archer", "damage": 29, "damage_type": int(CombatEnums.DamageType.POISON)}],
		"summary": "Briar Archer: Poison x2 Tick",
	})
	var legacy_basic_ev: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"turn_number": 1,
		"actor_uid": "h0",
		"actor_name": "Mona",
		"hit_count": 1,
		"targets": [{"uid": "e0", "name": "Briar Archer", "damage": 15, "shield_absorbed": 0, "is_crit": false, "is_dodged": false}],
		"summary": "Mona -> Briar Archer -15",
	})
	assert_eq(CombatLogFormatter.format_event_summary(legacy_dot_ev, legacy_names), "#1 Briar Archer: Poison x2 Tick")
	assert_eq(CombatLogFormatter.format_event_summary(legacy_basic_ev, legacy_names), "Mona: Auto Attack")


func test_isolated_battle_stage_does_not_leak_to_global_gamestate_and_history_refreshes() -> void:
	var before_ids: Array[String] = []
	for meta: Dictionary in GameState.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE):
		before_ids.append(str(meta.get("replay_id", "")))

	var iso_team: Team = _make_test_team()
	var iso_inv: Inventory = Inventory.new(20, Wallet.new(0))
	var iso_reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var iso_prog: WorldMapProgress = WorldMapProgress.new()
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var iso_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	add_child_autofree(iso_stage)
	await get_tree().process_frame
	iso_stage.bind_services(null, null, local_dialogs, iso_team, iso_inv, iso_reg, iso_prog)
	iso_stage.load_stage_preview("map_whispering_woods", 1)
	var safety: int = 0
	while iso_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 200:
		iso_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame

	assert_not_null(iso_stage.get_last_replay_record())
	var after_ids: Array[String] = []
	for meta: Dictionary in GameState.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE):
		after_ids.append(str(meta.get("replay_id", "")))
	assert_eq(after_ids, before_ids, "Isolated BattleStageView with game_state=null must never persist replays into global GameState.")
	local_dialogs.close_all()
	await get_tree().process_frame

	# History tab refreshes from DB on tab switch and clears stale entries if load_replay returns null
	var settings: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings)
	var gs: GameStateService = GameStateService.new(settings, iso_reg, "hr_inv", null, "hr_team")
	add_child_autofree(gs)
	var stage_b: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	add_child_autofree(stage_b)
	await get_tree().process_frame
	stage_b.bind_services(null, gs, local_dialogs, iso_team, iso_inv, iso_reg, iso_prog)
	var meter: CombatDamageMeterView = stage_b.get_damage_meter()
	assert_eq(meter.get_history_row_count(), 0)

	var ext_id: String = "ext_sync_01"
	var ext_rec: CombatReplayRecord = CombatReplayRecord.new({
		"replay_id": ext_id,
		"battle_mode": CombatReplayRecord.MODE_PVE_STAGE,
		"created_at_utc": 2000,
		"map_id": "map_whispering_woods",
		"stage_number": 1,
		"outcome": int(CombatResult.Outcome.VICTORY),
		"turns_taken": 4,
		"elapsed_seconds": 8.0,
		"setup": {"side_a": [], "side_b": []},
		"events": [],
	})
	assert_true(CombatReplayRepository.save_replay(settings.get_database(), ext_rec, 3))
	(meter.get_node("%HistoryViewTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(meter.get_history_row_count(), 1, "Opening History tab must reload replays from DB.")

	assert_true(CombatReplayRepository.delete_replay(settings.get_database(), ext_id))
	meter.replay_selected.emit(ext_id)
	await get_tree().process_frame
	assert_false(local_dialogs.is_open())
	assert_eq(meter.get_history_row_count(), 0, "Clicking a stale/deleted replay row must refresh the History list.")


func test_combat_replay_persists_prestige_level_and_overflow_metadata() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open())
	assert_gte(db.get_schema_version(), 19)

	var team: Team = _make_test_team()
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(6, 10)
	assert_true(enc.has_overflow_enemies())
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 909
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc, rng, 0.0, 60.0, team)
	var recorder: CombatReplayRecorder = CombatReplayRecorder.new()
	recorder.attach(engine, CombatReplayRecord.MODE_PVE_STAGE, team)
	engine.run_to_completion()
	var rec: CombatReplayRecord = recorder.get_finalized_record()
	assert_not_null(rec)
	assert_eq(rec.prestige_level, 10)
	assert_true(rec.side_b_label.contains("1-6-10"))
	assert_true(CombatReplayRepository.save_replay(db, rec, 5))

	var metas: Array[Dictionary] = CombatReplayRepository.list_replay_metas(db, CombatReplayRecord.MODE_PVE_STAGE)
	assert_eq(metas.size(), 1)
	assert_eq(int(metas[0].get("prestige_level", 0)), 10)

	var loaded: CombatReplayRecord = CombatReplayRepository.load_replay(db, rec.replay_id)
	assert_not_null(loaded)
	assert_eq(loaded.prestige_level, 10)
	var player: CombatReplayPlayer = CombatReplayPlayer.new()
	assert_true(player.load_record(loaded, reg))
	assert_eq(player.enemies.size(), 6)
	assert_true(player.enemies[0].has_overflow_boost())
	assert_eq(player.enemies[0].overflow_enemies, 8)
	assert_almost_eq(player.enemies[0].overflow_stat_multiplier, enc.overflow_stat_multiplier, 0.001)
	db.close()


func test_combat_log_panel_centers_highlighted_entry() -> void:
	var host: Control = Control.new()
	host.size = Vector2(960, 200)
	add_child_autofree(host)
	var log_panel: CombatLogPanelView = LOG_PANEL_SCENE.instantiate() as CombatLogPanelView
	log_panel.set_logs_clickable(true)
	log_panel.custom_minimum_size = Vector2(960, 164)
	log_panel.size = Vector2(960, 164)
	host.add_child(log_panel)
	await get_tree().process_frame

	for i: int in range(12):
		log_panel.append_log_entry("Event %d" % i, Color.WHITE, i + 1, null, i)
	await get_tree().process_frame
	await get_tree().process_frame

	var scroll: ScrollContainer = log_panel.get_logs_scroll()
	var vp_center_y: float = scroll.get_global_rect().get_center().y
	for idx: int in [0, 5, 11]:
		log_panel.highlight_log_event(idx)
		await get_tree().process_frame
		await get_tree().process_frame
		var row_center_y: float = log_panel.get_row_control(idx).get_global_rect().get_center().y
		assert_almost_eq(row_center_y, vp_center_y, 6.0, "Highlighted log entry %d should stay vertically centered." % idx)
