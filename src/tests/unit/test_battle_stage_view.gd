extends GutTest

## UI & integration tests for BattleStageView, BattleUnitToken, PartyBarView combat sync,
## in-arena stage header, RewardView loot opening, WorldMapView battle launch, and main.tscn integration.

const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const PARTY_BAR_SCENE: PackedScene = preload("res://scenes/ui/components/party_bar_view.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_DB: String = "user://test_battle_stage.db"


func before_each() -> void:
	_remove_test_db()
	GameConfiguration.reset_active()
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	await get_tree().process_frame
	_remove_test_db()


func _remove_test_db() -> void:
	for suffix: String in ["", "-wal", "-shm"]:
		var p: String = "%s%s" % [TEST_DB, suffix]
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func test_battle_stage_syncs_party_bar_skill_reserve_boss_bar_and_controls() -> void:
	var m0: Member = Member.new(Character.new(
		"b0", "Mona", 800, "", 0, "knight", null, null, {}, [], {}, null, {}, {},
		[], ["knight_shield_bash", "knight_iron_bastion", "knight_valiant_cleave"]
	), true, 0)
	var m1: Member = Member.new(Character.new("b1", "Aria", 800, "", 0, "mage"), true, 1)
	var m2: Member = Member.new(Character.new("b2", "Felix", 800, "", 0, "ranger"), true, 2)
	var team: Team = Team.new([m0, m1, m2])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: VBoxContainer = VBoxContainer.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(battle_stage)
	host.add_child(party_bar)
	await get_tree().process_frame

	party_bar.skill_slot_selected.connect(battle_stage.on_party_skill_slot_selected)
	battle_stage.bind_services(party_bar, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	assert_eq(battle_stage.get_hero_tokens().size(), 3)
	assert_eq(battle_stage.get_enemy_tokens().size(), MapDefinition.get_by_id("map_whispering_woods").build_encounter(1).enemies.size())
	assert_null(battle_stage.get_node_or_null("%BossHpContainer"))
	assert_null(battle_stage.get_node_or_null("%BossHpBar"))
	assert_false(battle_stage.is_running())

	# Auto-battle is always active without an AutoButton; clicking Skill 2 on PartyUnitCard 0 still sets a manual reservation override
	assert_null(battle_stage.get_node_or_null("%AutoButton"))
	assert_true(battle_stage.get_engine().auto_battle)
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	assert_eq(card0.get_action_gauge_bar().value, 0.0)
	card0.get_skill_button(2).pressed.emit()
	await get_tree().process_frame

	var mona_unit: CombatUnit = battle_stage.get_engine().get_hero_unit_for_character(m0.character)
	assert_not_null(mona_unit)
	assert_true(mona_unit.reserved_is_manual)
	assert_eq(mona_unit.reserved_skill_slot, 2)
	var skill2_slot: PanelContainer = card0.get_skill_slot_node(2)
	assert_true((skill2_slot.get_node("SlotContent/ReservedHighlight") as Panel).visible)
	assert_true((skill2_slot.get_node("SlotContent/ReservedBanner") as PanelContainer).visible)

	# Speed button cycles 1.0 -> 1.5 -> 2.0 -> 0.5 -> 1.0
	var speed_btn: Button = battle_stage.get_node("%SpeedButton") as Button
	assert_almost_eq(battle_stage.get_speed_multiplier(), 1.0, 0.01)
	assert_eq(speed_btn.text, "x1")
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 1.5, 0.01)
	assert_eq(speed_btn.text, "x1.5")
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 2.0, 0.01)
	assert_eq(speed_btn.text, "x2")
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 0.5, 0.01)
	assert_eq(speed_btn.text, "x0.5")
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 1.0, 0.01)
	assert_eq(speed_btn.text, "x1")

	# Boss stage keeps top Boss HP bar removed, tags stage header with BOSS, and shows boss token HP bar
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame
	assert_null(battle_stage.get_node_or_null("%BossHpContainer"))
	assert_true((battle_stage.get_node("%StageTitleLabel") as Label).text.contains(tr("WORLD_MAP_BOSS_BADGE")))
	var boss_token: BattleUnitToken = null
	for tok: BattleUnitToken in battle_stage.get_enemy_tokens():
		if tok.get_unit() != null and tok.get_unit().is_boss:
			boss_token = tok
			break
	assert_not_null(boss_token)
	assert_gt(boss_token.get_hp_bar().max_value, 100.0)
	assert_false(boss_token.get_hp_bar().visible)
	assert_eq((boss_token.get_node("%NameLabel") as Label).text, "#%d" % (boss_token.get_unit().slot_index + 1))
	for tok: BattleUnitToken in battle_stage.get_enemy_tokens():
		assert_true((tok.get_node("%NameLabel") as Label).visible)
		assert_eq((tok.get_node("%NameLabel") as Label).text, "#%d" % (tok.get_unit().slot_index + 1))
		assert_false(tok.get_hp_bar().visible)
	for h_tok: BattleUnitToken in battle_stage.get_hero_tokens():
		assert_false((h_tok.get_node("%NameLabel") as Label).visible)
		assert_false((h_tok.get_node("%GaugeBar") as ProgressBar).visible)
		assert_false(h_tok.get_hp_bar().visible)
	var boss_meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	var boss_meter_entries: Array[Dictionary] = boss_meter.get_enemy_entry_dicts()
	var expected_boss_log_name: String = "#%d %s" % [boss_token.get_unit().slot_index + 1, boss_token.get_unit().display_name]
	var found_boss_entry: bool = false
	for e_entry: Dictionary in boss_meter_entries:
		if str(e_entry.get("uid", "")) == boss_token.get_unit().uid:
			assert_eq(str(e_entry.get("name", "")), expected_boss_log_name)
			found_boss_entry = true
	assert_true(found_boss_entry)
	var enemies_rows_ctrl: VBoxContainer = boss_meter.get_node("%EnemiesRows") as VBoxContainer
	var found_boss_row_label: bool = false
	for row_node: Node in enemies_rows_ctrl.get_children():
		var row_name_lbl: Label = row_node.find_child("UnitNameLabel", true, false) as Label
		assert_not_null(row_name_lbl)
		assert_false(row_name_lbl.text.contains("[BOSS]"))
		if row_name_lbl.text == expected_boss_log_name:
			found_boss_row_label = true
	assert_true(found_boss_row_label)

	# Step deterministic turns -> updates Action Gauge, combat meter, and unit / PartyBar vitals
	for _i: int in range(6):
		battle_stage.step_battle_turn()
	await get_tree().process_frame
	assert_null(battle_stage.get_damage_meter().get_node_or_null("%LogsViewTabButton"))
	assert_null(battle_stage.get_damage_meter().get_node_or_null("%LogsContent"))
	assert_gt(battle_stage.get_damage_meter().get_hero_entry_dicts().size(), 0)
	assert_gt(battle_stage.get_engine().turn_number, 0)
	var any_nonzero_gauge: bool = false
	for h_unit: CombatUnit in battle_stage.get_engine().heroes:
		var h_card: PartyUnitCard = party_bar.get_card_for_character(h_unit.character)
		assert_not_null(h_card)
		var expected_gauge: float = clampf(h_unit.action_gauge, 0.0, CombatEngine.ACTION_GAUGE_THRESHOLD)
		assert_almost_eq(h_card.get_action_gauge_bar().value, expected_gauge, 0.01)
		if h_card.get_action_gauge_bar().value > 0.0:
			any_nonzero_gauge = true
	assert_true(any_nonzero_gauge)

	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_eq(card0.get_action_gauge_bar().value, 0.0)


func test_battle_stage_victory_shows_loot_directly_in_outcome_dialog() -> void:
	var team: Team = Team.new([
		Member.new(Character.new("w0", "Mona", 2500, "", -1, "knight"), true, 0),
		Member.new(Character.new("w1", "Aria", 2500, "", -1, "mage"), true, 1),
		Member.new(Character.new("w2", "Felix", 2500, "", -1, "ranger"), true, 2),
		Member.new(Character.new("w3", "Clara", 2500, "", -1, "cleric"), true, 3),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)

	var finished_results: Array[CombatResult] = []
	battle_stage.battle_completed.connect(func(res: CombatResult) -> void:
		finished_results.append(res)
	)

	var safety: int = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame

	assert_eq(finished_results.size(), 1)
	assert_eq(finished_results[0].outcome, CombatResult.Outcome.VICTORY)
	assert_true(prog.is_stage_cleared("map_whispering_woods", 1))
	assert_gt(inv.wallet.aurum, 0)
	assert_null(battle_stage.get_node_or_null("%OutcomeOverlay"))
	assert_null(battle_stage.get_node_or_null("%ViewLootButton"))

	# Outcome opens as a standard DialogService dialog with participating hero EXP rows, loot grid, and Confirm only
	assert_eq(local_dialogs.get_stack_count(), 1)
	var outcome_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(outcome_dlg)
	var outcome_view: BattleOutcomeDialogView = outcome_dlg.get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(outcome_view)
	assert_eq(outcome_view, battle_stage.get_last_outcome_dialog())
	assert_null(outcome_view.find_child("RetryButton", true, false))
	assert_null(outcome_view.find_child("NextStageButton", true, false))

	assert_eq(outcome_view.get_hero_row_count(), 4)
	assert_null(outcome_view.find_child("ContentScroll", true, false))
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	var hero_row0: PanelContainer = outcome_view.get_hero_rows()[0]
	assert_eq((hero_row0.find_child("HeroNameLabel", true, false) as Label).text, "Mona")
	var exp_gain_lbl: Label = hero_row0.find_child("ExpGainedLabel", true, false) as Label
	assert_not_null(exp_gain_lbl)
	assert_eq(exp_gain_lbl.text, "+%d EXP" % finished_results[0].exp_awarded)
	var exp_col: Color = exp_gain_lbl.get_theme_color("font_color")
	assert_gt(exp_col.g, exp_col.r)
	assert_gt(exp_col.g, exp_col.b)
	var exp_progress0: ExpProgressView = hero_row0.find_child("HeroExpProgress", true, false) as ExpProgressView
	assert_not_null(exp_progress0)
	assert_eq(
		(exp_progress0.get_node("%CurrentLevelLabel") as Label).text,
		"Lv. %d" % team.active_members[0].character.progression.level
	)
	var exp_delta0: DeltaProgressBar = exp_progress0.get_exp_progress_bar()
	assert_not_null(exp_delta0)
	assert_true(exp_delta0.is_delta_visible())
	assert_eq(exp_delta0.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_lt(exp_delta0.get_delta_from(), exp_delta0.get_delta_to())

	var loot_grid: ItemGridView = outcome_view.get_loot_grid()
	assert_not_null(loot_grid)
	assert_true(loot_grid.visible)
	assert_null(outcome_view.get_node_or_null("%FirstClearSection"))
	assert_false((outcome_view.get_node("%OutcomeDetailsLabel") as Label).visible)
	var slots: Array[SlotButtonView] = loot_grid.get_slots()
	assert_gt(slots.size(), 2)
	assert_eq(slots.size(), 2 + finished_results[0].granted_stacks.size() + finished_results[0].first_clear_granted_stacks.size())
	assert_not_null(slots[0].get_currency_reward())
	assert_eq(slots[0].get_currency_reward().kind, CurrencyRewardEntry.Kind.EXP)
	assert_eq(slots[0].get_currency_reward().amount, finished_results[0].exp_awarded)
	assert_not_null(slots[1].get_currency_reward())
	assert_eq(slots[1].get_currency_reward().kind, CurrencyRewardEntry.Kind.AURUM)
	assert_eq(slots[1].get_currency_reward().amount, finished_results[0].aurum_awarded)
	assert_eq(slots[2].get_data(), finished_results[0].granted_stacks[0])
	if not finished_results[0].first_clear_granted_stacks.is_empty():
		assert_eq(slots[2 + finished_results[0].granted_stacks.size()].get_data(), finished_results[0].first_clear_granted_stacks[0])

	slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var cur_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(cur_dlg)
	assert_true(cur_dlg.get_content_container().get_child(0) is DropChancesDialogView)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	slots[2].pressed.emit()
	await get_tree().process_frame

	assert_eq(local_dialogs.get_stack_count(), 2)
	var item_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(item_dlg)
	assert_true(item_dlg.get_content_container().get_child(0) is ItemStackDetailView)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((outcome_view.get_node("%OutcomeTitleLabel") as Label).text, "Sieg!")
	assert_eq((outcome_view.get_node("%HeroesHeaderLabel") as Label).text, "Team-Erfahrung")
	var loot_header_lbl: Label = outcome_view.get_node("%LootHeaderLabel") as Label
	assert_eq(loot_header_lbl.text, "Beute")
	assert_eq(
		loot_header_lbl.get_theme_color("font_color"),
		(outcome_view.get_node("%HeroesHeaderLabel") as Label).get_theme_color("font_color")
	)
	assert_false((loot_grid.get_node("%HeadingLabel") as Label).visible)
	assert_false(outcome_view.get_confirm_button().visible)
	assert_false(outcome_view.get_stop_loop_button().visible)
	assert_false((outcome_view.get_node("%ActionRow") as Control).visible)
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	(local_dialogs.get_current_dialog().get_node("%CloseButton") as Button).pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 0)

	# Bottom HudRow shows symmetric icon flank buttons (Prev disabled, Next enabled) & Battle after victory
	var prev_btn: Button = battle_stage.get_node("%PrevStageButton") as Button
	var flee_btn: Button = battle_stage.get_node("%FleeButton") as Button
	var action_btn: Button = battle_stage.get_node("%ActionButton") as Button
	var next_btn: Button = battle_stage.get_node("%NextStageButton") as Button
	var retry_btn: Button = battle_stage.get_node("%RetryButton") as Button
	assert_true(prev_btn.visible)
	assert_true(prev_btn.disabled)
	assert_eq(prev_btn.text, "")
	assert_eq(prev_btn.tooltip_text, "Previous")
	assert_eq(prev_btn.icon.resource_path, "res://assets/sprites/ui_arrow_left.png")
	assert_false(flee_btn.visible)
	assert_false(retry_btn.visible)
	assert_true(action_btn.visible)
	assert_eq(action_btn.text, "Battle")
	assert_true(next_btn.visible)
	assert_false(next_btn.disabled)
	assert_eq(next_btn.text, "")
	assert_eq(next_btn.tooltip_text, "Next")
	assert_eq(next_btn.icon.resource_path, "res://assets/sprites/ui_arrow_right.png")

	next_btn.pressed.emit()
	await get_tree().process_frame
	assert_false(battle_stage.is_running())
	assert_eq(prog.selected_stage, 2)
	assert_true(prev_btn.visible)
	assert_false(prev_btn.disabled)
	assert_true(action_btn.visible)
	assert_eq(action_btn.text, "Battle")
	assert_false(flee_btn.visible)
	assert_false(retry_btn.visible)
	assert_true(next_btn.visible)
	assert_true(next_btn.disabled)

	prev_btn.pressed.emit()
	await get_tree().process_frame
	assert_false(battle_stage.is_running())
	assert_eq(prog.selected_stage, 1)
	assert_true(prev_btn.visible)
	assert_true(prev_btn.disabled)
	assert_true(next_btn.visible)
	assert_false(next_btn.disabled)
	assert_eq(action_btn.text, "Battle")

	next_btn.pressed.emit()
	await get_tree().process_frame
	action_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(battle_stage.is_running())
	assert_eq(prog.selected_stage, 2)
	assert_true(action_btn.visible)
	assert_eq(action_btn.text, "Pause")
	assert_false(prev_btn.visible)
	assert_false(next_btn.visible)
	assert_true(flee_btn.visible)
	assert_false(flee_btn.disabled)
	assert_true(retry_btn.visible)
	assert_true(retry_btn.disabled)

	# Pausing mid-battle switches ActionButton to Resume and enables Retry while stage nav stays hidden
	battle_stage.step_battle_turn()
	battle_stage.pause_battle()
	await get_tree().process_frame
	assert_false(battle_stage.is_running())
	assert_true(action_btn.visible)
	assert_eq(action_btn.text, "Resume")
	assert_false(prev_btn.visible)
	assert_false(next_btn.visible)
	assert_true(flee_btn.visible)
	assert_false(flee_btn.disabled)
	assert_true(retry_btn.visible)
	assert_false(retry_btn.disabled)
	var hud_row_paused: Control = battle_stage.get_node("%HudRow") as Control
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_lte(hud_row_paused.get_combined_minimum_size().x, 1040.0)
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func test_battle_stage_damage_meter_tracks_dmg_heal_taken_and_tab_switching() -> void:
	var team: Team = Team.new([
		Member.new(Character.new("dm0", "Mona", 600, "", 0, "knight"), true, 0),
		Member.new(Character.new("dm1", "Aria", 600, "", 0, "mage"), true, 1),
		Member.new(Character.new("dm2", "Felix", 600, "", 0, "ranger"), true, 2),
		Member.new(Character.new("dm3", "Clara", 600, "", 0, "cleric"), true, 3),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 1000.0)
	host.size = Vector2(1000.0, 1000.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame

	var arena_panel: Control = battle_stage.get_node("%ArenaPanel") as Control
	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_not_null(meter)
	assert_gt(meter.get_index(), arena_panel.get_index())
	assert_eq(meter.get_hero_row_count(), 4)
	assert_eq(meter.get_enemy_row_count(), battle_stage.get_engine().enemies.size())

	for h_entry: Dictionary in meter.get_hero_entry_dicts():
		assert_eq(int(h_entry["value"]), 0)

	for _t: int in range(20):
		if battle_stage.get_engine().outcome != CombatResult.Outcome.ONGOING:
			break
		battle_stage.step_battle_turn()
	await get_tree().process_frame

	var dmg_heroes: Array[Dictionary] = meter.get_hero_entry_dicts()
	var dmg_enemies: Array[Dictionary] = meter.get_enemy_entry_dicts()
	assert_eq(dmg_heroes.size(), 4)
	assert_eq(dmg_enemies.size(), battle_stage.get_engine().enemies.size())
	var hero_dmg_sum: int = 0
	for i: int in range(dmg_heroes.size()):
		hero_dmg_sum += int(dmg_heroes[i]["value"])
		if i + 1 < dmg_heroes.size():
			assert_true(int(dmg_heroes[i]["value"]) >= int(dmg_heroes[i + 1]["value"]))
	assert_gt(hero_dmg_sum, 0)

	(meter.get_node("%HealTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(meter.get_metric(), CombatDamageMeterView.Metric.HEALING_DONE)

	(meter.get_node("%TakenTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(meter.get_metric(), CombatDamageMeterView.Metric.DAMAGE_TAKEN)
	var taken_enemies: Array[Dictionary] = meter.get_enemy_entry_dicts()
	var enemy_taken_sum: int = 0
	for i: int in range(taken_enemies.size()):
		enemy_taken_sum += int(taken_enemies[i]["value"])
		if i + 1 < taken_enemies.size():
			assert_true(int(taken_enemies[i]["value"]) >= int(taken_enemies[i + 1]["value"]))
	assert_eq(enemy_taken_sum, hero_dmg_sum)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((meter.get_node("%DmgTabButton") as Button).text, "Schaden")
	assert_eq((meter.get_node("%HealTabButton") as Button).text, "Heilung")
	assert_eq((meter.get_node("%TakenTabButton") as Button).text, "Erlitten")
	assert_true((meter.get_node("%HeroesHeaderLabel") as Label).text.begins_with("Team · "))
	assert_true((meter.get_node("%EnemiesHeaderLabel") as Label).text.begins_with("Gegner · "))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	for reset_entry: Dictionary in meter.get_hero_entry_dicts():
		assert_eq(int(reset_entry["value"]), 0)


func test_main_scene_battle_stage_world_map_launch_and_cleanup() -> void:
	var main_inst: Control = MAIN_SCENE.instantiate() as Control
	add_child_autofree(main_inst)
	await get_tree().process_frame

	var battle_stage: BattleStageView = main_inst.get_node_or_null("%BattleStage") as BattleStageView
	var party_bar: PartyBarView = main_inst.get_node_or_null("%PartyBar") as PartyBarView
	var bottom_nav: BottomNavigationView = main_inst.get_node("SafeArea/LayoutVBox/BottomNavigation") as BottomNavigationView
	var demo_container: CenterContainer = main_inst.get_node("SafeArea/LayoutVBox/CenterContainer") as CenterContainer

	assert_not_null(battle_stage)
	assert_not_null(party_bar)
	assert_not_null(bottom_nav)
	assert_null(main_inst.get_node_or_null("SafeArea/LayoutVBox/TopBar"))
	assert_null(main_inst.get_node_or_null("%SettingsButton"))
	assert_false(demo_container.visible)
	assert_false(battle_stage.is_running(), "main.tscn must stay in preview mode until user starts or launches from Map.")
	assert_eq(battle_stage.get_index(), bottom_nav.get_index() - 1)
	var party_bar_slot: MarginContainer = battle_stage.get_party_bar_slot()
	assert_not_null(party_bar_slot)
	assert_true(party_bar_slot.visible)
	assert_eq(party_bar.get_parent(), party_bar_slot)
	assert_eq(battle_stage.get_hero_tokens().size(), GameState.get_team().active_member_count)

	var stage_header: Control = battle_stage.get_node("%StageHeaderContainer") as Control
	var stage_title: Control = battle_stage.get_node("%StageTitleLabel") as Control
	var battle_timer: Control = battle_stage.get_node("%BattleTimerLabel") as Control
	var arena_panel: Control = battle_stage.get_node("%ArenaPanel") as Control
	var meter_area: Control = battle_stage.get_meter_area()
	var meter_spacer: Control = battle_stage.get_meter_spacer()
	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	var hud_row: Control = battle_stage.get_node("%HudRow") as Control
	assert_not_null(meter_area)
	assert_not_null(meter_spacer)
	assert_not_null(meter)
	assert_not_null(hud_row)
	assert_true(meter.visible)
	assert_null(battle_stage.get_node_or_null("%BossHpContainer"))
	assert_true(battle_stage.get_theme_stylebox(&"panel") is StyleBoxEmpty)
	assert_eq(arena_panel.get_index(), 0)
	assert_almost_eq(arena_panel.global_position.x, battle_stage.global_position.x, 0.5)
	assert_almost_eq(arena_panel.global_position.y, battle_stage.global_position.y, 0.5)
	assert_almost_eq(arena_panel.size.x, battle_stage.size.x, 0.5)
	assert_true(arena_panel.is_ancestor_of(stage_header))
	assert_true(arena_panel.is_ancestor_of(stage_title))
	assert_true(arena_panel.is_ancestor_of(battle_timer))
	assert_gte(stage_header.global_position.y, arena_panel.global_position.y)
	assert_lt(stage_header.global_position.y + stage_header.size.y, arena_panel.global_position.y + battle_stage.get_arena_sky_height())
	assert_lt(arena_panel.size.y, battle_stage.size.y)
	assert_gt(party_bar.global_position.y, arena_panel.global_position.y)
	assert_gt(meter.global_position.y, party_bar.global_position.y)
	assert_gt(hud_row.global_position.y, meter.global_position.y)
	assert_lt(hud_row.global_position.y, bottom_nav.global_position.y)
	assert_almost_eq(party_bar.global_position.x, arena_panel.global_position.x + 16.0, 0.5)
	assert_almost_eq(party_bar.size.x, arena_panel.size.x - 32.0, 0.5)
	assert_almost_eq(party_bar.global_position.y - (arena_panel.global_position.y + arena_panel.size.y), 20.0, 1.0)
	assert_almost_eq(meter_area.global_position.y - (party_bar.global_position.y + party_bar.size.y), 20.0, 1.0)
	assert_gt(meter_spacer.size.y, 0.0)
	assert_almost_eq(meter.global_position.y - (meter_spacer.global_position.y + meter_spacer.size.y), 0.0, 1.0)
	assert_almost_eq(meter.global_position.y - (party_bar.global_position.y + party_bar.size.y), 20.0 + meter_spacer.size.y, 1.0)
	assert_almost_eq(meter.size.y, meter.get_preferred_height(), 1.0)
	assert_almost_eq(meter.get_heroes_scroll().size.y, meter.get_target_unit_scroll_height(), 1.5)
	assert_almost_eq(hud_row.global_position.y - (meter.global_position.y + meter.size.y), 28.0, 1.0)
	assert_almost_eq(bottom_nav.global_position.y - (hud_row.global_position.y + hud_row.size.y), 28.0, 1.0)

	var meter_h_initial: float = meter.size.y
	var meter_y_initial: float = meter.global_position.y
	var spacer_h_initial: float = meter_spacer.size.y
	(meter.get_node("%HistoryViewTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_almost_eq(meter.size.y, meter_h_initial, 0.5)
	assert_almost_eq(meter.global_position.y, meter_y_initial, 0.5)
	assert_almost_eq(meter_spacer.size.y, spacer_h_initial, 0.5)
	(meter.get_node("%MeterViewTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_almost_eq(meter.size.y, meter_h_initial, 0.5)
	assert_almost_eq(meter.global_position.y, meter_y_initial, 0.5)
	assert_almost_eq(meter_spacer.size.y, spacer_h_initial, 0.5)
	assert_gte((battle_stage.get_node("%ActionButton") as Button).size.y, 80.0)
	assert_gte((battle_stage.get_node("%AfkButton") as Button).size.y, 80.0)
	assert_lte(hud_row.get_combined_minimum_size().x, battle_stage.size.x + 0.5)

	# Opening WorldMap -> selecting Map -> clicking "Go to" closes dialogs and loads stage preview WITHOUT auto-starting
	var map_dlg: DialogView = bottom_nav.open_map()
	await get_tree().process_frame
	assert_not_null(map_dlg)
	var map_view: WorldMapView = map_dlg.get_content_container().get_child(0) as WorldMapView
	assert_not_null(map_view)
	var map_btns: Array[Button] = map_view.get_map_buttons()
	map_btns[map_btns.size() - 1].pressed.emit()
	await get_tree().process_frame
	var stages_view: MapStagesDialogView = map_view.get_active_stages_view()
	assert_not_null(stages_view)
	stages_view.get_go_to_button().pressed.emit()
	await get_tree().process_frame

	assert_eq(Dialogs.get_stack_count(), 0)
	assert_false(battle_stage.is_running(), "Go to must load preview without auto-starting battle.")
	(battle_stage.get_node("%ActionButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_true(battle_stage.is_running())
	battle_stage.pause_battle()
	assert_false(battle_stage.is_running())

	# Skill press on PartyBar delegates directly to BattleStageView even with auto-battle always on
	assert_null(battle_stage.get_node_or_null("%AutoButton"))
	assert_true(battle_stage.get_engine().auto_battle)
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	var unit0: CombatUnit = battle_stage.get_engine().get_hero_unit_for_character(card0.get_character())
	if unit0.skills.is_empty():
		var test_sk: SkillDefinition = SkillDefinition.get_by_id("knight_guard_strike")
		unit0.skills = [test_sk]
		unit0.skill_cooldowns = [0]
		card0.set_skill_slot(0, test_sk.to_card_slot_dict())
	card0.get_skill_button(0).pressed.emit()
	assert_true(unit0.reserved_is_manual)
	assert_eq(unit0.reserved_skill_slot, 0)


func test_main_hud_damage_meter_and_party_card_font_sizes_match_button_scale() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1920.0)
	host.size = Vector2(1080.0, 1920.0)
	add_child_autofree(host)

	var main_inst: Control = MAIN_SCENE.instantiate() as Control
	host.add_child(main_inst)
	await get_tree().process_frame

	var battle_stage: BattleStageView = main_inst.get_node("%BattleStage") as BattleStageView
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	var action_btn: Button = battle_stage.get_node("%ActionButton") as Button
	var stage_title: Label = battle_stage.get_node("%StageTitleLabel") as Label
	var battle_timer: Label = battle_stage.get_node("%BattleTimerLabel") as Label
	var btn_font_sz: int = action_btn.get_theme_font_size(&"font_size")
	assert_gte(btn_font_sz, 48)
	assert_gte(stage_title.get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte(battle_timer.get_theme_font_size(&"font_size"), btn_font_sz)
	assert_null(battle_stage.get_node_or_null("%CombatLogLabel"))

	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_gte((meter.get_node("%MeterViewTabButton") as Button).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((meter.get_node("%HistoryViewTabButton") as Button).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((meter.get_node("%PerSecondToggleButton") as Button).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((meter.get_node("%HeroesHeaderLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((meter.get_node("%EnemiesHeaderLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((meter.get_node("%DmgTabButton") as Button).get_theme_font_size(&"font_size"), btn_font_sz)

	var hero_rows: VBoxContainer = meter.get_node("%HeroesRows") as VBoxContainer
	assert_gt(hero_rows.get_child_count(), 0)
	var first_row: Node = hero_rows.get_child(0)
	var row_labels: Array[Node] = first_row.find_children("*", "Label", true, false)
	assert_gt(row_labels.size(), 0)
	for lbl_node: Node in row_labels:
		var lbl: Label = lbl_node as Label
		assert_gte(lbl.get_theme_font_size(&"font_size"), btn_font_sz)

	var hero_tokens: Array[BattleUnitToken] = battle_stage.get_hero_tokens()
	assert_gt(hero_tokens.size(), 0)
	assert_false((hero_tokens[0].get_node("%NameLabel") as Label).visible)

	var party_bar: PartyBarView = main_inst.get_node("%PartyBar") as PartyBarView
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	assert_not_null(card0)
	assert_gte((card0.get_node("%NameLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_null(card0.get_node_or_null("%LevelLabel"))
	assert_gte((card0.get_node("%ManaLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((card0.get_node("%HpLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)


func test_delta_progress_bar_boss_and_token_damage_trail_and_level_up_exp_highlight() -> void:
	var hero: Character = Character.new("dt0", "Mona", 400, "", 0, "knight")
	var team: Team = Team.new([Member.new(hero, true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 9)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame

	assert_null(battle_stage.get_node_or_null("%BossHpBar"))

	var boss_tokens: Array[BattleUnitToken] = battle_stage.get_enemy_tokens()
	assert_gt(boss_tokens.size(), 0)
	var boss_token: BattleUnitToken = boss_tokens[0]
	for t: BattleUnitToken in boss_tokens:
		if t.get_unit() != null and t.get_unit().is_boss:
			boss_token = t
			break
	var token_bar: DeltaProgressBar = boss_token.get_hp_bar()
	assert_not_null(token_bar)
	assert_false(token_bar.visible)
	assert_false(token_bar.is_delta_visible())
	token_bar.trail_hold_sec = 0.02
	token_bar.trail_decay_sec = 0.04

	var boss_unit: CombatUnit = boss_token.get_unit()
	assert_not_null(boss_unit)
	var orig_hp: int = boss_unit.current_hp
	boss_unit.current_hp = maxi(1, orig_hp - 45)
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame

	assert_true(token_bar.visible)
	assert_true(token_bar.is_delta_visible())
	assert_eq(token_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.DAMAGE_TRAIL)
	assert_almost_eq(token_bar.get_delta_to(), float(orig_hp), 0.1)

	await get_tree().create_timer(0.14).timeout
	assert_false(token_bar.is_delta_visible())

	# Level-up EXP highlight clamps highlight start to current_level_min_xp
	var exp_view: ExpProgressView = preload("res://scenes/ui/components/exp_progress_view.tscn").instantiate() as ExpProgressView
	host.add_child(exp_view)
	await get_tree().process_frame

	var ch: Character = Character.new("exp0", "Aria", 100, "", 1, "mage")
	var lvl_before: int = ch.progression.level
	var exp_before: int = ch.progression.experience
	var req_to_level: int = ch.progression.next_level_max_xp - ch.progression.experience
	ch.progression.add_experience(req_to_level + 25)
	assert_gt(ch.progression.level, lvl_before)

	exp_view.init(ch)
	var exp_bar: DeltaProgressBar = exp_view.get_exp_progress_bar()
	exp_view.set_exp_gain_highlight(exp_before, lvl_before)
	assert_almost_eq(exp_bar.value, float(ch.progression.experience), 0.01)
	assert_true(exp_bar.is_delta_visible())
	assert_eq(exp_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_almost_eq(exp_bar.get_delta_from(), float(ch.progression.current_level_min_xp), 0.01)
	assert_almost_eq(exp_bar.get_delta_to(), float(ch.progression.experience), 0.01)

	await get_tree().create_timer(0.16).timeout
	assert_almost_eq(exp_bar.value, float(ch.progression.experience), 0.01)
	assert_true(exp_bar.is_delta_visible())
	assert_eq(exp_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_almost_eq(exp_bar.get_delta_from(), float(ch.progression.current_level_min_xp), 0.01)
	assert_almost_eq(exp_bar.get_delta_to(), float(ch.progression.experience), 0.01)

	# Same-level EXP gain highlight stays statically visible on real BattleOutcomeDialogView
	var ch2: Character = Character.new("exp1", "Mona", 100, "", 1, "knight")
	var ch2_lvl_before: int = ch2.progression.level
	var ch2_exp_before: int = ch2.progression.experience
	ch2.progression.add_experience(35)
	assert_eq(ch2.progression.level, ch2_lvl_before)
	var ch2_exp_after: int = ch2.progression.experience
	var vic_result: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 1,
		"turns_taken": 3,
		"exp_awarded": 35,
	})
	var outcome_view: BattleOutcomeDialogView = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn").instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(vic_result, [{
		"character": ch2,
		"level_before": ch2_lvl_before,
		"level_after": ch2.progression.level,
		"exp_before": ch2_exp_before,
		"exp_after": ch2_exp_after,
		"exp_gained": 35,
	}])
	await get_tree().process_frame
	var dlg_exp_view: ExpProgressView = outcome_view.get_hero_rows()[0].find_child("HeroExpProgress", true, false) as ExpProgressView
	var dlg_exp_bar: DeltaProgressBar = dlg_exp_view.get_exp_progress_bar()
	assert_almost_eq(dlg_exp_bar.value, float(ch2_exp_after), 0.01)
	assert_true(dlg_exp_bar.is_delta_visible())
	assert_eq(dlg_exp_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_almost_eq(dlg_exp_bar.get_delta_from(), float(ch2_exp_before), 0.01)
	assert_almost_eq(dlg_exp_bar.get_delta_to(), float(ch2_exp_after), 0.01)

	await get_tree().create_timer(0.25).timeout
	assert_almost_eq(dlg_exp_bar.value, float(ch2_exp_after), 0.01)
	assert_true(dlg_exp_bar.is_delta_visible())
	assert_eq(dlg_exp_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_almost_eq(dlg_exp_bar.get_delta_from(), float(ch2_exp_before), 0.01)
	assert_almost_eq(dlg_exp_bar.get_delta_to(), float(ch2_exp_after), 0.01)


func test_battle_outcome_dialog_hides_exp_section_on_defeat() -> void:
	var hero: Character = Character.new("df0", "Mona", 100, "", 1, "knight")
	var defeat_result: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.DEFEAT,
		"map_id": "map_whispering_woods",
		"stage_number": 1,
		"turns_taken": 4,
	})
	var defeat_view: BattleOutcomeDialogView = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn").instantiate() as BattleOutcomeDialogView
	add_child_autofree(defeat_view)
	defeat_view.init(defeat_result, [{
		"character": hero,
		"level_before": 1,
		"level_after": 1,
		"exp_before": 0,
		"exp_after": 0,
		"exp_gained": 0,
	}])
	await get_tree().process_frame

	assert_eq((defeat_view.get_node("%OutcomeTitleLabel") as Label).text, tr("BATTLE_DEFEAT"))
	assert_eq(defeat_view.get_hero_row_count(), 0)
	assert_false((defeat_view.get_node("%HeroesSection") as Control).visible)
	assert_false((defeat_view.get_node("%LootSection") as Control).visible)
	assert_false((defeat_view.get_node("%ContentVBox") as Control).visible)
	assert_false(defeat_view.get_confirm_button().visible)
	assert_false((defeat_view.get_node("%ActionRow") as Control).visible)


func test_floating_number_icons_pooling_and_battle_stage_spawn() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	# 1. Direct FloatingNumber component lifecycle: normal tinted sword vs crit gold starburst, rise & fade, pool reset
	var fn: FloatingNumber = FloatingNumber.new()
	host.add_child(fn)
	var fire_col: Color = Color(1.0, 0.45, 0.20, 1.0)
	fn.launch(Vector2(200.0, 160.0), "-42", fire_col, false, 0.85, BattleStageView.ICON_COMBAT_DAMAGE, fire_col)
	assert_true(fn.visible)
	assert_true(fn.is_icon_visible())
	assert_eq(fn.get_icon_texture(), BattleStageView.ICON_COMBAT_DAMAGE)
	assert_eq(fn.get_icon_modulate(), fire_col)
	assert_eq(fn.get_icon_min_size(), Vector2(float(FloatingNumber.NORMAL_ICON_SIZE), float(FloatingNumber.NORMAL_ICON_SIZE)))
	assert_eq(fn.get_font_size(), FloatingNumber.NORMAL_FONT_SIZE)
	assert_eq(fn.get_text_color(), fire_col)

	var y0: float = fn.position.y
	assert_false(fn.tick(0.30))
	assert_lt(fn.position.y, y0)
	assert_almost_eq(fn.modulate.a, 1.0, 0.01)
	assert_true(fn.tick(0.60))
	assert_lt(fn.modulate.a, 0.1)

	fn.launch(Vector2(220.0, 160.0), "-99!", Color(1.0, 0.86, 0.22, 1.0), true, 0.85, BattleStageView.ICON_COMBAT_CRIT, Color.WHITE)
	assert_true(fn.is_icon_visible())
	assert_eq(fn.get_icon_texture(), BattleStageView.ICON_COMBAT_CRIT)
	assert_eq(fn.get_icon_modulate(), Color.WHITE)
	assert_eq(fn.get_icon_min_size(), Vector2(float(FloatingNumber.CRIT_ICON_SIZE), float(FloatingNumber.CRIT_ICON_SIZE)))
	assert_eq(fn.get_font_size(), FloatingNumber.CRIT_FONT_SIZE)

	fn.reset_for_pool()
	assert_false(fn.visible)
	assert_false(fn.is_icon_visible())
	assert_eq(fn.text, "")

	# 2. BattleStageView spawns pooled icon+number popups on %FloatingNumbersLayer and recycles cleanly
	var team: Team = Team.new([Member.new(Character.new("fn0", "Mona", 400, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	var hero_uid: String = battle_stage.get_hero_tokens()[0].get_unit().uid
	var enemy_uid: String = battle_stage.get_enemy_tokens()[0].get_unit().uid
	var layer: Control = battle_stage.get_node("%FloatingNumbersLayer") as Control
	assert_not_null(layer)
	assert_eq(layer.get_child_count(), BattleStageView.FLOATING_NUMBER_POOL_PREWARM)
	assert_true(battle_stage.get_active_floating_numbers().is_empty())

	var evt: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"turn_number": 1,
		"actor_uid": hero_uid,
		"targets": [
			{"uid": enemy_uid, "damage": 42, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.FIRE), "is_crit": false, "is_dodged": false, "is_blocked": false},
			{"uid": enemy_uid, "damage": 99, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.PHYSICAL), "is_crit": true, "is_dodged": false, "is_blocked": false},
			{"uid": hero_uid, "damage": 0, "shield_absorbed": 25, "heal": 0, "damage_type": int(CombatEnums.DamageType.PHYSICAL), "is_crit": false, "is_dodged": false, "is_blocked": true},
			{"uid": hero_uid, "damage": 0, "shield_absorbed": 0, "heal": 35, "damage_type": int(CombatEnums.DamageType.TRUE), "is_crit": false, "is_dodged": false, "is_blocked": false},
			{"uid": enemy_uid, "damage": 0, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.PHYSICAL), "is_crit": false, "is_dodged": true, "is_blocked": false},
			{"uid": enemy_uid, "damage": 33, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.PHYSICAL), "is_crit": false, "is_dodged": false, "is_blocked": false},
			{"uid": hero_uid, "damage": 14, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.PHYSICAL), "is_crit": false, "is_dodged": false, "is_blocked": false},
		],
	})
	battle_stage.get_engine().action_resolved.emit(evt)

	var dot_evt: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.DOT_TICK,
		"turn_number": 2,
		"actor_uid": enemy_uid,
		"targets": [
			{"uid": enemy_uid, "damage": 18, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.FIRE), "is_crit": false, "is_dodged": false, "is_blocked": false},
		],
	})
	battle_stage.get_engine().action_resolved.emit(dot_evt)

	var poison_dot_evt: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.DOT_TICK,
		"turn_number": 3,
		"actor_uid": enemy_uid,
		"targets": [
			{"uid": enemy_uid, "damage": 12, "shield_absorbed": 0, "heal": 0, "damage_type": int(CombatEnums.DamageType.POISON), "is_crit": false, "is_dodged": false, "is_blocked": false},
		],
	})
	battle_stage.get_engine().action_resolved.emit(poison_dot_evt)

	var active: Array[FloatingNumber] = battle_stage.get_active_floating_numbers()
	assert_eq(active.size(), 9)
	assert_eq(active[0].text, "-42")
	assert_false(active[0].is_icon_visible())
	assert_eq(active[0].get_text_color(), Color(SkillDescriptionFormatter.VALUE_MAGIC_DAMAGE_HEX))
	assert_eq(active[1].text, "-99!")
	assert_eq(active[1].get_text_color(), Color("#ffdb38"))
	assert_eq(active[1].get_icon_texture(), BattleStageView.ICON_COMBAT_CRIT)
	assert_eq(active[1].get_icon_min_size(), Vector2(float(FloatingNumber.CRIT_ICON_SIZE), float(FloatingNumber.CRIT_ICON_SIZE)))
	assert_eq(active[2].text, "-25")
	assert_eq(active[2].get_text_color(), Color("#78c6ff"))
	assert_eq(active[2].get_icon_texture(), BattleStageView.ICON_COMBAT_BLOCK)
	assert_eq(active[3].text, "+35")
	assert_eq(active[3].get_text_color(), Color(0.32, 0.98, 0.50, 1.0))
	assert_eq(active[3].get_icon_texture(), BattleStageView.ICON_COMBAT_HEAL)
	assert_eq(active[4].text, tr("BATTLE_DODGE"))
	assert_eq(active[4].get_text_color(), Color("#d8dee9"))
	assert_false(active[4].is_icon_visible())
	assert_eq(active[5].text, "-33")
	assert_false(active[5].is_icon_visible())
	assert_eq(active[5].get_text_color(), Color(1.0, 0.94, 0.86, 1.0))
	assert_eq(active[6].text, "-14")
	assert_false(active[6].is_icon_visible())
	assert_eq(active[6].get_text_color(), Color("#ff5a5a"))
	assert_eq(active[7].text, "-18")
	assert_eq(active[7].get_text_color(), Color("#ff8a3d"))
	assert_eq(active[7].get_icon_texture(), BattleStageView.ICON_STATUS_BURN)
	assert_eq(active[8].text, "-12")
	assert_eq(active[8].get_text_color(), Color("#b4d94c"))
	assert_eq(active[8].get_icon_texture(), BattleStageView.ICON_STATUS_POISON)

	# Ticking completes and recycles even when _running is false
	battle_stage._process(0.50)
	battle_stage._process(0.50)
	assert_true(battle_stage.get_active_floating_numbers().is_empty())

	# load_stage_preview clears any in-flight floating numbers cleanly
	battle_stage.get_engine().action_resolved.emit(dot_evt)
	assert_eq(battle_stage.get_active_floating_numbers().size(), 1)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	assert_true(battle_stage.get_active_floating_numbers().is_empty())


func test_combat_meter_enemy_click_opens_enemy_detail_dialog() -> void:
	var team: Team = Team.new([Member.new(Character.new("em0", "Mona", 400, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 9)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1200.0)
	host.size = Vector2(1080.0, 1200.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	battle_stage.bind_services(null, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame

	var prev_btn: Button = battle_stage.get_node("%PrevStageButton") as Button
	var action_btn: Button = battle_stage.get_node("%ActionButton") as Button
	assert_true(prev_btn.visible)
	assert_false(prev_btn.disabled)
	assert_eq(prev_btn.text, "")
	assert_eq(prev_btn.tooltip_text, "Previous")
	assert_eq(action_btn.text, "Battle")

	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_gt(meter.get_enemy_row_count(), 0)
	var row0_btn: Button = meter.get_enemy_row_button(0)
	assert_not_null(row0_btn)
	row0_btn.pressed.emit()
	await get_tree().process_frame

	assert_eq(local_dialogs.get_stack_count(), 1)
	var dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(dlg)
	var enemy_view: EnemyDetailView = dlg.get_content_container().get_child(0) as EnemyDetailView
	assert_not_null(enemy_view)
	assert_null(enemy_view.find_child("ScrollContainer", true, false))
	assert_lte(enemy_view.get_combined_minimum_size().y, 1550.0)

	var unit: CombatUnit = enemy_view.get_unit()
	assert_not_null(unit)
	assert_eq((enemy_view.get_node("%EnemyNameLabel") as Label).text, unit.display_name)
	assert_true((enemy_view.get_node("%BossBadgeLabel") as Label).visible == unit.is_boss)

	var stats_grid: GridContainer = enemy_view.get_node("%StatsGrid") as GridContainer
	assert_eq(stats_grid.get_child_count(), 8)
	var hp_cell: Control = stats_grid.get_child(0)
	assert_eq((hp_cell.get_child(1) as Label).text, "%d / %d" % [unit.current_hp, unit.max_hp])
	var pdmg_cell: Control = stats_grid.get_child(2)
	assert_eq((pdmg_cell.get_child(1) as Label).text, str(unit.get_effective_stat(StatEnums.Type.P_DAMAGE)))

	assert_eq(enemy_view.get_skill_card_count(), unit.skills.size())
	var skill_rts: Array[RichTextLabel] = enemy_view.get_skill_rich_texts()
	assert_gt(skill_rts.size(), 0)
	var first_rt_plain: String = skill_rts[0].get_parsed_text()
	assert_false(first_rt_plain.contains("{"))
	assert_null(enemy_view.find_child("EffectInfoPanel", true, false))

	var status_ids: Array[String] = SkillDescriptionFormatter.extract_status_ids(unit.skills[0])
	if not status_ids.is_empty():
		skill_rts[0].meta_clicked.emit("status:%s" % status_ids[0])
		await get_tree().process_frame
		assert_eq(local_dialogs.get_stack_count(), 2)
		assert_true(dlg.visible)
		var effect_dlg: DialogView = local_dialogs.get_current_dialog()
		assert_not_null(effect_dlg)
		assert_gt(effect_dlg.layer, dlg.layer)
		assert_true(effect_dlg.is_back_button_visible())
		var effect_view: SkillEffectDetailView = effect_dlg.get_content_container().get_child(0) as SkillEffectDetailView
		assert_not_null(effect_view)
		assert_eq(effect_view.get_status_id(), status_ids[0])
		assert_eq(effect_view.get_skill(), unit.skills[0])
		local_dialogs.close_current()
		await get_tree().process_frame
		assert_eq(local_dialogs.get_stack_count(), 1)
		assert_true(dlg.visible)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(prev_btn.text, "")
	assert_eq(prev_btn.tooltip_text, "Zurück")
	assert_eq(action_btn.text, "Kampf")
	assert_eq((enemy_view.get_node("%StatsHeaderLabel") as Label).text, "Kampfwerte")
	assert_eq((enemy_view.get_node("%SkillsHeaderLabel") as Label).text, "Fähigkeiten")
	TranslationServer.set_locale(prev_locale)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_combat_visual_profile_attack_styles_and_skill_overrides() -> void:
	var knight_unit: CombatUnit = CombatUnit.from_member(Member.new(Character.new("cv0", "Mona", 0, "", 0, "knight"), true, 0), 0)
	var ranger_unit: CombatUnit = CombatUnit.from_member(Member.new(Character.new("cv1", "Felix", 0, "", 0, "ranger"), true, 1), 1)
	var mage_unit: CombatUnit = CombatUnit.from_member(Member.new(Character.new("cv2", "Aria", 0, "", 0, "mage"), true, 2), 2)
	var cleric_unit: CombatUnit = CombatUnit.from_member(Member.new(Character.new("cv3", "Clara", 0, "", 0, "cleric"), true, 3), 3)

	assert_eq(CombatVisualProfile.get_unit_attack_style(knight_unit), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(CombatVisualProfile.get_unit_attack_style(ranger_unit), CombatVisualProfile.AttackStyle.RANGED)
	assert_eq(CombatVisualProfile.get_unit_attack_style(mage_unit), CombatVisualProfile.AttackStyle.RANGED)
	assert_eq(CombatVisualProfile.get_unit_attack_style(cleric_unit), CombatVisualProfile.AttackStyle.RANGED)

	var goblin: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("goblin_raider"), 1, 1, 0)
	var assassin: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("crypt_assassin"), 1, 1, 1)
	var stalker: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("frost_stalker"), 1, 1, 2)
	var archer: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("forest_archer"), 1, 1, 3)
	var pyromancer: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("ash_pyromancer"), 1, 1, 4)

	assert_eq(CombatVisualProfile.get_unit_attack_style(goblin), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(CombatVisualProfile.get_unit_attack_style(assassin), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(CombatVisualProfile.get_unit_attack_style(stalker), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(CombatVisualProfile.get_unit_attack_style(archer), CombatVisualProfile.AttackStyle.RANGED)
	assert_eq(CombatVisualProfile.get_unit_attack_style(pyromancer), CombatVisualProfile.AttackStyle.RANGED)

	var green_slime: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("green_slime"), 1, 1, 0)
	var purple_slime: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("purple_slime"), 1, 1, 1)
	assert_eq(CombatVisualProfile.get_unit_attack_style(green_slime), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(int(CombatVisualProfile.get_basic_attack_spec(green_slime)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	assert_eq(CombatVisualProfile.get_unit_attack_style(purple_slime), CombatVisualProfile.AttackStyle.RANGED)
	var purple_basic: Dictionary = CombatVisualProfile.get_basic_attack_spec(purple_slime)
	assert_eq(str(purple_basic["projectile_vfx"]), "vfx_proj_slime_purple")
	assert_eq(str(purple_basic["impact_vfx"]), "vfx_slime_purple_splash")
	var purple_skill: Dictionary = CombatVisualProfile.get_skill_spec("enemy_poison_spit", purple_slime)
	assert_eq(str(purple_skill["projectile_vfx"]), "vfx_proj_slime_purple")
	assert_eq(str(purple_skill["impact_vfx"]), "vfx_slime_purple_splash")
	var assassin_skill: Dictionary = CombatVisualProfile.get_skill_spec("enemy_poison_spit", assassin)
	assert_eq(str(assassin_skill["projectile_vfx"]), "vfx_proj_poison")
	assert_eq(str(assassin_skill["impact_vfx"]), "vfx_poison_splash")

	assert_eq(int(CombatVisualProfile.get_skill_spec("enemy_poison_spit", assassin)["delivery"]), CombatVisualProfile.DeliveryMode.PROJECTILE)
	assert_eq(int(CombatVisualProfile.get_skill_spec("knight_valiant_cleave", knight_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE)
	assert_eq(int(CombatVisualProfile.get_skill_spec("ranger_venom_volley", ranger_unit)["delivery"]), CombatVisualProfile.DeliveryMode.PROJECTILE_VOLLEY)
	assert_eq(int(CombatVisualProfile.get_skill_spec("mage_fireball", mage_unit)["delivery"]), CombatVisualProfile.DeliveryMode.PROJECTILE)
	assert_eq(int(CombatVisualProfile.get_skill_spec("cleric_holy_mend", cleric_unit)["delivery"]), CombatVisualProfile.DeliveryMode.TARGET_VFX)

	# Distinct pixel-art skill VFX mappings & rescaled status shield
	assert_eq(str(CombatVisualProfile.get_skill_spec("knight_shield_bash", knight_unit)["cast_vfx"]), "vfx_shield_bash")
	assert_eq(str(CombatVisualProfile.get_skill_spec("knight_guard_strike", knight_unit)["cast_vfx"]), "vfx_guard_strike")
	assert_eq(str(CombatVisualProfile.get_skill_spec("knight_iron_bastion", knight_unit)["impact_vfx"]), "vfx_iron_bastion")
	assert_eq(str(CombatVisualProfile.get_skill_spec("ranger_piercing_shot", ranger_unit)["projectile_vfx"]), "vfx_proj_pierce")
	assert_eq(str(CombatVisualProfile.get_skill_spec("ranger_venom_volley", ranger_unit)["projectile_vfx"]), "vfx_proj_venom_arrow")
	assert_eq(str(CombatVisualProfile.get_skill_spec("ranger_wind_stride", ranger_unit)["impact_vfx"]), "vfx_wind_stride")
	assert_eq(str(CombatVisualProfile.get_skill_spec("cleric_radiant_aegis", cleric_unit)["aoe_vfx"]), "vfx_radiant_aegis")
	assert_eq(str(CombatVisualProfile.get_skill_spec("cleric_sanctuary_light", cleric_unit)["aoe_vfx"]), "vfx_heal_aoe")
	assert_eq(str(CombatVisualProfile.get_skill_spec("enemy_boss_cataclysm", goblin)["aoe_vfx"]), "vfx_boss_cataclysm")
	var boss_slime: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("boss_slime_king"), 1, 10, 0)
	assert_true(boss_slime.enemy_def.skill_ids.has("enemy_boss_slime_slam"))
	assert_false(boss_slime.enemy_def.skill_ids.has("enemy_boss_cataclysm"))
	var slime_slam_spec: Dictionary = CombatVisualProfile.get_skill_spec("enemy_boss_slime_slam", boss_slime)
	assert_eq(int(slime_slam_spec["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE)
	assert_eq(str(slime_slam_spec["cast_vfx"]), "vfx_boss_slime_slam")
	assert_eq(str(slime_slam_spec["impact_vfx"]), "vfx_poison_splash")
	var slime_slam_def: SkillDefinition = SkillDefinition.get_by_id("enemy_boss_slime_slam")
	assert_not_null(slime_slam_def)
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_eq(slime_slam_def.get_localized_name(), "Slime Quake")
	assert_false(slime_slam_def.get_localized_description().contains("{"))
	TranslationServer.set_locale("de")
	assert_eq(slime_slam_def.get_localized_name(), "Schleimbeben")
	assert_false(slime_slam_def.get_localized_description().contains("{"))
	TranslationServer.set_locale(prev_locale)
	var wolf_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("wolf"), 1, 11, 0)
	var alpha_wolf_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("boss_alpha_wolf"), 1, 20, 0)
	assert_eq(CombatVisualProfile.get_unit_attack_style(wolf_unit), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(int(CombatVisualProfile.get_basic_attack_spec(wolf_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	assert_eq(CombatVisualProfile.get_unit_attack_style(alpha_wolf_unit), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(int(CombatVisualProfile.get_basic_attack_spec(alpha_wolf_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	var feral_bite_spec: Dictionary = CombatVisualProfile.get_skill_spec("enemy_feral_bite", wolf_unit)
	assert_eq(int(feral_bite_spec["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	assert_eq(str(feral_bite_spec["cast_vfx"]), "vfx_melee_slash")
	var alpha_howl_spec: Dictionary = CombatVisualProfile.get_skill_spec("enemy_alpha_howl", alpha_wolf_unit)
	assert_eq(int(alpha_howl_spec["delivery"]), CombatVisualProfile.DeliveryMode.TARGET_VFX)
	assert_eq(str(alpha_howl_spec["impact_vfx"]), "vfx_wind_stride")
	var feral_bite_def: SkillDefinition = SkillDefinition.get_by_id("enemy_feral_bite")
	var alpha_howl_def: SkillDefinition = SkillDefinition.get_by_id("enemy_alpha_howl")
	assert_not_null(feral_bite_def)
	assert_not_null(alpha_howl_def)
	TranslationServer.set_locale("en")
	assert_eq(feral_bite_def.get_localized_name(), "Feral Bite")
	assert_false(feral_bite_def.get_localized_description().contains("{"))
	assert_eq(alpha_howl_def.get_localized_name(), "Alpha Howl")
	assert_false(alpha_howl_def.get_localized_description().contains("{"))
	TranslationServer.set_locale("de")
	assert_eq(feral_bite_def.get_localized_name(), "Wilder Biss")
	assert_false(feral_bite_def.get_localized_description().contains("{"))
	assert_eq(alpha_howl_def.get_localized_name(), "Alpha-Geheul")
	assert_false(alpha_howl_def.get_localized_description().contains("{"))
	var mushroom_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("mushroom"), 1, 21, 0)
	var elite_mushroom_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("boss_elite_mushroom"), 1, 30, 0)
	assert_eq(CombatVisualProfile.get_unit_attack_style(mushroom_unit), CombatVisualProfile.AttackStyle.RANGED)
	assert_eq(str(CombatVisualProfile.get_basic_attack_spec(mushroom_unit)["projectile_vfx"]), "vfx_proj_slime_purple")
	assert_eq(CombatVisualProfile.get_unit_attack_style(elite_mushroom_unit), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(int(CombatVisualProfile.get_basic_attack_spec(elite_mushroom_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	var spore_toxin_spec: Dictionary = CombatVisualProfile.get_skill_spec("enemy_spore_toxin", mushroom_unit)
	assert_eq(int(spore_toxin_spec["delivery"]), CombatVisualProfile.DeliveryMode.PROJECTILE)
	assert_eq(str(spore_toxin_spec["projectile_vfx"]), "vfx_proj_slime_purple")
	var blight_spec: Dictionary = CombatVisualProfile.get_skill_spec("enemy_mycelium_blight", elite_mushroom_unit)
	assert_eq(int(blight_spec["delivery"]), CombatVisualProfile.DeliveryMode.AOE_CENTER_VFX)
	assert_eq(str(blight_spec["aoe_vfx"]), "vfx_poison_splash")
	var spore_toxin_def: SkillDefinition = SkillDefinition.get_by_id("enemy_spore_toxin")
	var blight_def: SkillDefinition = SkillDefinition.get_by_id("enemy_mycelium_blight")
	assert_not_null(spore_toxin_def)
	assert_not_null(blight_def)
	TranslationServer.set_locale("en")
	assert_eq(spore_toxin_def.get_localized_name(), "Spore Toxin")
	assert_false(spore_toxin_def.get_localized_description().contains("{"))
	assert_eq(blight_def.get_localized_name(), "Mycelium Blight")
	assert_false(blight_def.get_localized_description().contains("{"))
	TranslationServer.set_locale("de")
	assert_eq(spore_toxin_def.get_localized_name(), "Sporentoxin")
	assert_false(spore_toxin_def.get_localized_description().contains("{"))
	assert_eq(blight_def.get_localized_name(), "Myzelfäule")
	assert_false(blight_def.get_localized_description().contains("{"))
	var spore_loop_spec: Dictionary = CombatVisualProfile.get_status_loop_spec(CombatEnums.StatusKind.SPORE_POISON)
	assert_eq(str(spore_loop_spec["vfx_name"]), "vfx_status_poison")
	assert_eq(int(spore_loop_spec["priority"]), 78)
	assert_almost_eq(float(spore_loop_spec["scale"]), 2.65, 0.001)
	var razor_weed_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("razor_weed"), 1, 31, 0)
	var dandelion_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("dandelion_healer"), 1, 32, 0)
	var elite_weed_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("boss_elite_razor_weed"), 1, 40, 0)
	assert_eq(CombatVisualProfile.get_unit_attack_style(razor_weed_unit), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(int(CombatVisualProfile.get_basic_attack_spec(razor_weed_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	assert_eq(CombatVisualProfile.get_unit_attack_style(dandelion_unit), CombatVisualProfile.AttackStyle.RANGED)
	assert_eq(str(CombatVisualProfile.get_basic_attack_spec(dandelion_unit)["projectile_vfx"]), "vfx_proj_holy")
	assert_eq(CombatVisualProfile.get_unit_attack_style(elite_weed_unit), CombatVisualProfile.AttackStyle.MELEE)
	assert_eq(int(CombatVisualProfile.get_basic_attack_spec(elite_weed_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	assert_eq(int(CombatVisualProfile.get_skill_spec("enemy_paper_cut", razor_weed_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_LEAP)
	assert_eq(int(CombatVisualProfile.get_skill_spec("enemy_grass_blade_sever", elite_weed_unit)["delivery"]), CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE)
	assert_eq(int(CombatVisualProfile.get_skill_spec("enemy_pollen_patch", dandelion_unit)["delivery"]), CombatVisualProfile.DeliveryMode.TARGET_VFX)
	assert_eq(int(CombatVisualProfile.get_skill_spec("enemy_soothing_breeze", dandelion_unit)["delivery"]), CombatVisualProfile.DeliveryMode.AOE_CENTER_VFX)
	var paper_cut_def: SkillDefinition = SkillDefinition.get_by_id("enemy_paper_cut")
	var sever_def: SkillDefinition = SkillDefinition.get_by_id("enemy_grass_blade_sever")
	var pollen_def: SkillDefinition = SkillDefinition.get_by_id("enemy_pollen_patch")
	var breeze_def: SkillDefinition = SkillDefinition.get_by_id("enemy_soothing_breeze")
	assert_not_null(paper_cut_def)
	assert_not_null(sever_def)
	assert_not_null(pollen_def)
	assert_not_null(breeze_def)
	TranslationServer.set_locale("en")
	assert_eq(paper_cut_def.get_localized_name(), "Paper Cut")
	assert_false(paper_cut_def.get_localized_description().contains("{"))
	assert_eq(sever_def.get_localized_name(), "Grass-Blade Sever")
	assert_false(sever_def.get_localized_description().contains("{"))
	assert_eq(pollen_def.get_localized_name(), "Pollen Patch")
	assert_false(pollen_def.get_localized_description().contains("{"))
	assert_eq(breeze_def.get_localized_name(), "Soothing Breeze")
	assert_false(breeze_def.get_localized_description().contains("{"))
	TranslationServer.set_locale("de")
	assert_eq(paper_cut_def.get_localized_name(), "Papierschnitt")
	assert_false(paper_cut_def.get_localized_description().contains("{"))
	assert_eq(sever_def.get_localized_name(), "Rasenschnitt")
	assert_false(sever_def.get_localized_description().contains("{"))
	assert_eq(pollen_def.get_localized_name(), "Blütenpflaster")
	assert_false(pollen_def.get_localized_description().contains("{"))
	assert_eq(breeze_def.get_localized_name(), "Pusteblumen-Brise")
	assert_false(breeze_def.get_localized_description().contains("{"))
	TranslationServer.set_locale(prev_locale)
	assert_almost_eq(float(CombatVisualProfile.get_status_loop_spec(CombatEnums.StatusKind.SHIELD)["scale"]), 2.5, 0.001)
	assert_true(CombatVisualProfile.uses_impact_center_anchor("vfx_impact_hit"))
	assert_true(CombatVisualProfile.uses_impact_center_anchor("vfx_fire_burst"))
	assert_false(CombatVisualProfile.uses_impact_center_anchor("vfx_holy_heal"))


func test_melee_leap_moves_only_visual_pivot_and_defers_impact_while_running() -> void:
	var team: Team = Team.new([Member.new(Character.new("ml0", "Mona", 2500, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	battle_stage.get_engine().set_auto_battle(false)
	await get_tree().process_frame

	var hero_token: BattleUnitToken = battle_stage.get_hero_tokens()[0]
	var initial_token_pos: Vector2 = hero_token.position
	battle_stage.get_engine().heroes[0].action_gauge = CombatEngine.ACTION_GAUGE_THRESHOLD

	battle_stage.start_battle()
	for _i: int in range(6):
		battle_stage._process(0.05)
		if battle_stage.is_action_in_progress():
			break

	assert_true(battle_stage.is_action_in_progress())
	assert_true(hero_token.is_leaping())

	# Windup phase: pullback crouch, cast ring, anchored HUD, and no impact yet
	battle_stage._process(0.05)
	var pivot: Control = hero_token.get_node("%VisualPivot") as Control
	assert_eq(hero_token.position, initial_token_pos, "Token HUD/bounds must stay anchored at formation spot.")
	assert_true(hero_token.is_leaping())
	assert_true(hero_token.is_cast_ring_visible())
	assert_lt(hero_token.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Melee windup should pull back.")
	assert_eq(pivot.z_index, 10)
	assert_true(battle_stage.get_active_floating_numbers().is_empty(), "Impact damage numbers must wait until landing.")

	# Complete windup -> takeoff burst spawns and hero launches into parabolic leap
	battle_stage._process(0.06)
	battle_stage._process(0.06)
	assert_gte(battle_stage.get_active_oneshot_vfx_count(), 1, "Takeoff burst VFX should spawn after melee windup.")
	assert_gt(hero_token.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x)
	assert_lt(hero_token.get_visual_pivot_position().y, BattleUnitToken.BASE_VISUAL_PIVOT_POS.y)
	assert_true(battle_stage.get_active_floating_numbers().is_empty(), "Impact damage numbers must wait until landing.")

	# Tick through landing -> impact fires
	for _i: int in range(6):
		battle_stage._process(0.04)
		if not battle_stage.get_active_floating_numbers().is_empty():
			break
	assert_false(battle_stage.get_active_floating_numbers().is_empty(), "Landing should trigger floating number impact.")

	# Tick through strike + leap back -> full reset
	for _i: int in range(15):
		battle_stage._process(0.04)
		if not battle_stage.is_action_in_progress():
			break
	assert_false(battle_stage.is_action_in_progress())
	assert_false(hero_token.is_leaping())
	assert_false(hero_token.is_cast_ring_visible())
	assert_eq(hero_token.get_visual_pivot_position(), BattleUnitToken.BASE_VISUAL_PIVOT_POS)
	assert_eq(pivot.scale, Vector2.ONE)
	assert_almost_eq(pivot.rotation, 0.0, 0.001)
	assert_eq(pivot.z_index, 0)

	# Enemy melee windup preserves negative X scale, pulls back right, fires release once, leaps left, restores base scale
	var enemy_tok: BattleUnitToken = battle_stage.get_enemy_tokens()[0]
	var enemy_pivot: Control = enemy_tok.get_node("%VisualPivot") as Control
	var enemy_base_scale: Vector2 = enemy_pivot.scale
	assert_lt(enemy_base_scale.x, 0.0)
	var enemy_releases: Array[int] = [0]
	enemy_tok.start_melee_leap(
		hero_token.get_melee_landing_center(false),
		1,
		1.0,
		Callable(),
		Callable(),
		Callable(),
		Color(1.0, 0.45, 0.38, 1.0),
		func() -> void: enemy_releases[0] += 1
	)
	enemy_tok.tick_motion(0.05)
	assert_true(enemy_tok.is_cast_ring_visible())
	assert_gt(enemy_tok.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Enemy windup should pull back right.")
	assert_lt(enemy_pivot.scale.x, 0.0, "Enemy horizontal flip must be preserved during windup.")
	assert_eq(enemy_releases[0], 0)
	enemy_tok.tick_motion(0.06)
	assert_eq(enemy_releases[0], 1, "Enemy melee on_windup_release must fire once.")
	enemy_tok.tick_motion(0.06)
	assert_lt(enemy_tok.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Enemy leap should travel left.")
	assert_lt(enemy_pivot.scale.x, 0.0, "Enemy horizontal flip must be preserved during leap.")
	for _i: int in range(18):
		enemy_tok.tick_motion(0.04)
		if not enemy_tok.is_leaping():
			break
	assert_false(enemy_tok.is_leaping())
	assert_false(enemy_tok.is_cast_ring_visible())
	assert_eq(enemy_pivot.scale, enemy_base_scale)
	assert_almost_eq(enemy_pivot.rotation, 0.0, 0.001)
	assert_eq(enemy_pivot.z_index, 0)
	battle_stage.load_stage_preview("map_whispering_woods", 1)


func test_ranged_projectile_flight_defers_impact_and_cleans_up() -> void:
	var team: Team = Team.new([Member.new(Character.new("rp0", "Felix", 2500, "", 0, "ranger"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	battle_stage.get_engine().set_auto_battle(false)
	await get_tree().process_frame

	battle_stage.get_engine().heroes[0].action_gauge = CombatEngine.ACTION_GAUGE_THRESHOLD
	battle_stage.start_battle()
	for _i: int in range(6):
		battle_stage._process(0.05)
		if battle_stage.is_action_in_progress():
			break

	assert_true(battle_stage.is_action_in_progress())
	assert_gte(battle_stage.get_active_projectiles().size(), 1)

	# Mid-flight: projectile still active and no floating damage yet
	battle_stage._process(0.06)
	assert_gte(battle_stage.get_active_projectiles().size(), 1)
	assert_true(battle_stage.get_active_floating_numbers().is_empty())

	# Tick until projectile arrives and clears
	for _i: int in range(24):
		battle_stage._process(0.04)
		if battle_stage.get_active_projectiles().is_empty():
			break
	assert_true(battle_stage.get_active_projectiles().is_empty())
	assert_false(battle_stage.get_active_floating_numbers().is_empty())
	assert_false(battle_stage.is_action_in_progress())

	# Launch another projectile mid-flight and verify load_stage_preview cleans up without leaks
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	battle_stage.get_engine().heroes[0].action_gauge = CombatEngine.ACTION_GAUGE_THRESHOLD
	battle_stage.start_battle()
	for _i: int in range(6):
		battle_stage._process(0.05)
		if not battle_stage.get_active_projectiles().is_empty():
			break
	assert_gte(battle_stage.get_active_projectiles().size(), 1)

	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_true(battle_stage.get_active_projectiles().is_empty())
	assert_eq(battle_stage.get_active_oneshot_vfx_count(), 0)
	assert_false(battle_stage.is_action_in_progress())


func test_status_loop_vfx_overlays_spawn_prioritize_and_cleanup() -> void:
	var team: Team = Team.new([Member.new(Character.new("sv0", "Mona", 400, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 900.0)
	host.size = Vector2(1000.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	var hero_token: BattleUnitToken = battle_stage.get_hero_tokens()[0]
	var hero_unit: CombatUnit = hero_token.get_unit()
	assert_true(hero_token.get_active_status_vfx_names().is_empty())

	hero_unit.apply_status(StatusEffectDefinition.get_by_id("stun"), 2, 0)
	hero_unit.apply_status(StatusEffectDefinition.get_by_id("shield"), 2, 40)
	hero_unit.apply_status(StatusEffectDefinition.get_by_id("burn"), 2, 10)
	hero_unit.apply_status(StatusEffectDefinition.get_by_id("poison"), 2, 10)
	hero_unit.apply_status(StatusEffectDefinition.get_by_id("haste"), 2, 0)
	hero_token.sync_from_unit(false)

	var top_three: Array[String] = hero_token.get_active_status_vfx_names()
	assert_eq(top_three, ["vfx_status_burn", "vfx_status_shield", "vfx_status_stunned"])

	# Removing stun promotes poison into the 3rd overlay slot
	hero_unit.cleanse_debuffs(1)
	hero_token.sync_from_unit(false)
	var next_three: Array[String] = hero_token.get_active_status_vfx_names()
	assert_eq(next_three, ["vfx_status_burn", "vfx_status_poison", "vfx_status_shield"])

	# Unit death clears all looping status overlays cleanly
	hero_unit.current_hp = 0
	hero_token.sync_from_unit(false)
	await get_tree().process_frame
	assert_true(hero_token.get_active_status_vfx_names().is_empty())


func test_arena_formation_mapping_walkable_ground_fixed_boss_bar_and_6_hero_outcome() -> void:
	var positions: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(0.5, 0.5),
		Vector2(0.0, 1.0),
		Vector2(1.0, 1.0),
		Vector2(0.84, 0.20),
	]
	var classes: Array[String] = ["knight", "mage", "ranger", "cleric", "knight", "mage"]
	var members: Array[Member] = []
	for i: int in range(6):
		var ch: Character = Character.new("af_%d" % i, "Hero%d" % i, 400, "", 0, classes[i])
		var m: Member = Member.new(ch, true, i)
		m.formation_position = positions[i]
		members.append(m)
	var team: Team = Team.new(members)
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 9)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1200.0)
	host.size = Vector2(1040.0, 1200.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	var arena_panel: Control = battle_stage.get_node("%ArenaPanel") as Control
	var arena_canvas: Control = battle_stage.get_node("%ArenaCanvas") as Control
	var sky_tint: ColorRect = battle_stage.get_node("%SkyTint") as ColorRect
	var stage_header: Control = battle_stage.get_node("%StageHeaderContainer") as Control
	var stage_title: Label = battle_stage.get_node("%StageTitleLabel") as Label
	var battle_timer: Label = battle_stage.get_node("%BattleTimerLabel") as Label
	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_almost_eq(arena_panel.custom_minimum_size.y, 560.0, 0.1)
	assert_null(battle_stage.get_node_or_null("%BossHpContainer"))
	assert_true(arena_panel.is_ancestor_of(stage_header))
	assert_true(arena_panel.is_ancestor_of(stage_title))
	assert_true(arena_panel.is_ancestor_of(battle_timer))

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	await get_tree().process_frame

	var woods_name: String = MapDefinition.get_by_id("map_whispering_woods").get_localized_name()
	assert_true(stage_header.visible)
	assert_true(stage_title.text.contains(woods_name))
	assert_true(stage_title.text.contains(tr("WORLD_MAP_STAGE_FMT") % ["1", 1]))
	assert_gte(stage_header.global_position.y, arena_panel.global_position.y)
	assert_lt(stage_header.global_position.y + stage_header.size.y, arena_panel.global_position.y + sky_tint.size.y)
	var normal_arena_y: float = arena_panel.global_position.y
	var normal_arena_h: float = arena_panel.size.y
	var normal_meter_y: float = meter.global_position.y

	var hero_walkable: Rect2 = battle_stage.get_walkable_ground_rect(true)
	var enemy_walkable: Rect2 = battle_stage.get_walkable_ground_rect(false)
	var hero_tokens: Array[BattleUnitToken] = battle_stage.get_hero_tokens()
	var enemy_tokens: Array[BattleUnitToken] = battle_stage.get_enemy_tokens()
	assert_eq(hero_tokens.size(), 6)

	for h_tok: BattleUnitToken in hero_tokens:
		var foot: Vector2 = h_tok.get_feet_anchor()
		assert_gt(foot.y, sky_tint.size.y, "Hero feet must stay below the non-walkable sky area.")
		assert_gte(foot.x, hero_walkable.position.x - 2.0)
		assert_lte(foot.x, hero_walkable.end.x + 2.0)
		assert_gte(foot.y, hero_walkable.position.y - 2.0)
		assert_lte(foot.y, hero_walkable.end.y + 2.0)

	for e_tok: BattleUnitToken in enemy_tokens:
		var foot: Vector2 = e_tok.get_feet_anchor()
		assert_gt(foot.y, sky_tint.size.y, "Enemy feet must stay below the non-walkable sky area.")
		assert_gte(foot.x, enemy_walkable.position.x - 2.0)
		assert_lte(foot.x, enemy_walkable.end.x + 2.0)
		assert_gte(foot.y, enemy_walkable.position.y - 2.0)
		assert_lte(foot.y, enemy_walkable.end.y + 2.0)

	var top_left_tok: BattleUnitToken = hero_tokens[0]
	var bottom_right_tok: BattleUnitToken = hero_tokens[4]
	assert_lt(top_left_tok.get_feet_anchor().x, bottom_right_tok.get_feet_anchor().x)
	assert_lt(top_left_tok.get_feet_anchor().y, bottom_right_tok.get_feet_anchor().y)
	assert_true(arena_canvas.is_ancestor_of(top_left_tok))
	assert_lt(top_left_tok.get_index(), bottom_right_tok.get_index(), "Tokens must be Y-sorted by foot position.")

	# Switching to boss stage keeps StageHeaderContainer inside ArenaPanel with zero layout shift
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_null(battle_stage.get_node_or_null("%BossHpContainer"))
	assert_true(stage_header.visible)
	assert_true(arena_panel.is_ancestor_of(stage_header))
	assert_true(stage_title.text.contains(woods_name))
	assert_true(stage_title.text.contains(tr("WORLD_MAP_STAGE_FMT") % ["1", 10]))
	assert_true(stage_title.text.contains("[%s]" % tr("WORLD_MAP_BOSS_BADGE")))
	assert_gte(stage_header.global_position.y, arena_panel.global_position.y)
	assert_lt(stage_header.global_position.y + stage_header.size.y, arena_panel.global_position.y + sky_tint.size.y)
	assert_almost_eq(arena_panel.global_position.y, normal_arena_y, 0.5)
	assert_almost_eq(arena_panel.size.y, normal_arena_h, 0.5)
	assert_almost_eq(meter.global_position.y, normal_meter_y, 0.5)

	# 6-hero BattleOutcomeDialogView with 8 loot stacks fits compactly without ContentScroll
	var outcome_stacks: Array[ItemStack] = []
	for s_idx: int in range(8):
		var item_obj: Item = reg.create_item_from_record("test_helm_%d" % s_idx, "eq_iron_helm", ItemEnums.RarityType.COMMON)
		if item_obj is Equipment:
			outcome_stacks.append(EquipmentStack.new(item_obj as Equipment))
		elif item_obj != null:
			outcome_stacks.append(ItemStack.new(item_obj, 1))
	var participants: Array[Dictionary] = []
	for p_idx: int in range(6):
		var ch: Character = members[p_idx].character
		participants.append({
			"character": ch,
			"level_before": 1,
			"level_after": 2,
			"exp_before": 0,
			"exp_after": 120,
			"exp_gained": 120,
		})
	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"turns_taken": 8,
		"exp_awarded": 120,
		"aurum_awarded": 250,
		"granted_stacks": outcome_stacks,
	})
	var outcome_view: BattleOutcomeDialogView = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn").instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, participants)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(outcome_view.get_hero_row_count(), 6)
	assert_null(outcome_view.find_child("ContentScroll", true, false))
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)

	var hero_rows: Array[PanelContainer] = outcome_view.get_hero_rows()
	for i: int in range(hero_rows.size() - 1):
		assert_lt(hero_rows[i].global_position.y, hero_rows[i + 1].global_position.y)
		assert_almost_eq(hero_rows[i].global_position.x, hero_rows[0].global_position.x, 1.0)
	var portrait_clip: Control = hero_rows[0].find_child("HeroPortraitClip", true, false) as Control
	var hero_visuals: CharacterVisuals = hero_rows[0].find_child("HeroVisuals", true, false) as CharacterVisuals
	assert_not_null(portrait_clip)
	assert_true(portrait_clip.clip_contents)
	assert_not_null(hero_visuals)
	assert_true(portrait_clip.is_ancestor_of(hero_visuals))
	assert_gte(portrait_clip.size.x, 96.0)
	assert_gte(portrait_clip.size.y, 90.0)
	assert_gte(hero_visuals.size.x, 104.0)
	assert_gte(hero_visuals.size.y, 104.0)
	assert_false(hero_visuals.auto_play)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	var loot_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_gt(loot_slots.size(), 0)
	for slot_btn: SlotButtonView in loot_slots:
		assert_eq(slot_btn.size, BattleOutcomeDialogView.LOOT_SLOT_SIZE)
		assert_eq(slot_btn.size, BattleOutcomeDialogView.HERO_PORTRAIT_CLIP_SIZE)

	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func test_battle_timer_flee_auto_loop_and_cleared_stage_buff_ui() -> void:
	var team: Team = Team.new([
		Member.new(Character.new("ap4_0", "Mona", 2500, "", -1, "knight"), true, 0),
		Member.new(Character.new("ap4_1", "Aria", 2500, "", -1, "mage"), true, 1),
		Member.new(Character.new("ap4_2", "Felix", 2500, "", -1, "ranger"), true, 2),
		Member.new(Character.new("ap4_3", "Clara", 2500, "", -1, "cleric"), true, 3),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	var acct: AccountState = AccountState.new(0, "ap4_acct")
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: VBoxContainer = VBoxContainer.new()
	host.custom_minimum_size = Vector2(1040.0, 1400.0)
	host.size = Vector2(1040.0, 1400.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(battle_stage)
	host.add_child(party_bar)
	await get_tree().process_frame

	battle_stage.set_account_state(acct)
	battle_stage.bind_services(party_bar, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	assert_null(battle_stage.get_node_or_null("%FarmBuffLabel"))
	var timer_lbl: Label = battle_stage.get_node("%BattleTimerLabel") as Label
	var flee_btn: Button = battle_stage.get_node("%FleeButton") as Button
	var loop_btn: Button = battle_stage.get_node("%LoopButton") as Button
	var speed_btn: Button = battle_stage.get_node("%SpeedButton") as Button
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	assert_not_null(card0)

	# Uncleared stage: no stage_buff status on hero cards, Flee hidden, timer shows 01:00
	assert_false(battle_stage.get_engine().has_cleared_stage_buff())
	assert_eq(card0.get_visible_status_slot_count(), 0)
	assert_false(flee_btn.visible)
	assert_eq(timer_lbl.text, "01:00")
	assert_false(battle_stage.is_auto_loop_enabled())

	# Cleared stage WITHOUT lib_stage_cleared_buff: still no stage_buff
	prog.mark_stage_cleared("map_whispering_woods", 1)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_false(battle_stage.get_engine().has_cleared_stage_buff())
	assert_eq(card0.get_visible_status_slot_count(), 0)

	# Cleared stage WITH lib_stage_cleared_buff: stage_buff appears as active permanent status effect on every hero card
	acct.unlock_library_node("lib_stage_cleared_buff")
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_true(battle_stage.get_engine().has_cleared_stage_buff())
	for idx: int in range(team.active_member_count):
		var hero_card: PartyUnitCard = party_bar.get_card_at(idx)
		assert_eq(hero_card.get_visible_status_slot_count(), 1)
		assert_true(battle_stage.get_engine().heroes[idx].has_status("stage_buff"))

	card0.get_status_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var status_view: StatusEffectsDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatusEffectsDetailView
	assert_not_null(status_view)
	assert_eq(status_view.get_effect_row_count(), 1)
	var buff_row: PanelContainer = status_view.get_row_panels()[0]
	assert_eq((buff_row.find_child("EffectNameLabel", true, false) as Label).text, "Stage Bonus")
	assert_eq((buff_row.find_child("EffectDurationLabel", true, false) as Label).text, "Permanent")
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	buff_row = status_view.get_row_panels()[0]
	assert_eq((buff_row.find_child("EffectNameLabel", true, false) as Label).text, "Stage-Bonus")
	assert_eq((buff_row.find_child("EffectDurationLabel", true, false) as Label).text, "Permanent")
	TranslationServer.set_locale("en")
	local_dialogs.close_all()
	await get_tree().process_frame

	battle_stage.step_battle_turn()
	await get_tree().process_frame
	assert_true(battle_stage.get_engine().heroes[0].has_status("stage_buff"))
	assert_gte(card0.get_visible_status_slot_count(), 1)

	# Flee button visible while running & paused; clicking resets to preview, disables Auto-Loop, no Defeat dialog
	var fled_events: Array = []
	battle_stage.battle_fled.connect(func(mid: String, st: int) -> void:
		fled_events.append([mid, st])
	)
	loop_btn.button_pressed = true
	await get_tree().process_frame
	assert_true(battle_stage.is_auto_loop_enabled())

	battle_stage.start_battle()
	await get_tree().process_frame
	assert_true(flee_btn.visible)
	battle_stage.pause_battle()
	await get_tree().process_frame
	assert_true(flee_btn.visible)
	flee_btn.pressed.emit()
	await get_tree().process_frame
	assert_false(battle_stage.is_running())
	assert_false(battle_stage.is_auto_loop_enabled())
	assert_eq(fled_events.size(), 1)
	assert_eq(local_dialogs.get_stack_count(), 0)
	assert_false(flee_btn.visible)

	# Speed-scaled Battle Timer -> pauses cleanly -> timeout causes Defeat with BATTLE_TIME_UP & stops Auto-Loop
	speed_btn.pressed.emit() # 1.5x
	speed_btn.pressed.emit() # 2.0x
	assert_almost_eq(battle_stage.get_speed_multiplier(), 2.0, 0.01)
	loop_btn.button_pressed = true
	battle_stage.start_battle()
	battle_stage._process(1.0)
	assert_almost_eq(battle_stage.get_remaining_battle_time(), 58.0, 0.05)

	battle_stage.pause_battle()
	battle_stage._process(5.0)
	assert_almost_eq(battle_stage.get_remaining_battle_time(), 58.0, 0.05)

	battle_stage.resume_battle()
	battle_stage._process(30.0) # 30.0 * 2.0 = 60.0s -> timeout defeat!
	await get_tree().process_frame
	assert_false(battle_stage.is_running())
	assert_false(battle_stage.is_auto_loop_enabled())
	assert_eq(timer_lbl.text, "00:00")
	assert_eq(local_dialogs.get_stack_count(), 1)
	var timeout_view: BattleOutcomeDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(timeout_view)
	assert_true(timeout_view.get_result().timed_out)
	assert_false(timeout_view.is_auto_close_active())
	assert_eq((timeout_view.get_node("%OutcomeDetailsLabel") as Label).text, tr("BATTLE_TIME_UP"))
	local_dialogs.close_all()
	await get_tree().process_frame

	# Auto-Loop on Victory: 5s auto-close countdown pauses while inspecting loot, then closes BEFORE starting next run
	var starts: Array[int] = [0]
	battle_stage.battle_started.connect(func(_mid: String, _st: int) -> void:
		starts[0] += 1
	)
	loop_btn.button_pressed = true
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	var safety: int = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame

	assert_eq(local_dialogs.get_stack_count(), 1)
	var loop_outcome: BattleOutcomeDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(loop_outcome)
	assert_true(loop_outcome.is_auto_close_active())
	var stop_loop_btn: Button = loop_outcome.get_stop_loop_button()
	var confirm_loop_btn: Button = loop_outcome.get_confirm_button()
	assert_true((loop_outcome.get_node("%ActionRow") as Control).visible)
	assert_true(stop_loop_btn.visible)
	assert_true(confirm_loop_btn.visible)
	assert_true(confirm_loop_btn.text.contains("(5s)"))
	await get_tree().process_frame
	assert_almost_eq(stop_loop_btn.size.x, confirm_loop_btn.size.x, 1.0)
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_almost_eq(stop_loop_btn.size.x, confirm_loop_btn.size.x, 1.0)
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Inspecting loot pauses auto-close countdown
	var loot_slots: Array[SlotButtonView] = loop_outcome.get_loot_grid().get_slots()
	if not loot_slots.is_empty():
		loot_slots[0].pressed.emit()
		await get_tree().process_frame
		assert_eq(local_dialogs.get_stack_count(), 2)
		loop_outcome._process(10.0)
		assert_true(loop_outcome.is_auto_close_active())
		local_dialogs.close_current()
		await get_tree().process_frame
		assert_eq(local_dialogs.get_stack_count(), 1)

	# Partial tick keeps dialog open and battle stopped
	loop_outcome._process(2.0)
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_false(battle_stage.is_running())
	assert_eq(starts[0], 0)

	# Completing 5s closes dialog and starts next run
	loop_outcome._process(3.1)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)
	assert_true(battle_stage.is_running())
	assert_eq(starts[0], 1)

	# StopLoopButton cancels countdown and turns off Auto-Loop while keeping dialog open
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	safety = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame
	var loop_outcome_2: BattleOutcomeDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_true(loop_outcome_2.is_auto_close_active())
	var action_row_2: HBoxContainer = loop_outcome_2.get_confirm_button().get_parent() as HBoxContainer
	loop_outcome_2.get_stop_loop_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(battle_stage.is_auto_loop_enabled())
	assert_false(loop_outcome_2.is_auto_close_active())
	assert_false(loop_outcome_2.get_stop_loop_button().visible)
	assert_false(loop_outcome_2.get_confirm_button().visible)
	assert_false(action_row_2.visible)
	assert_eq(local_dialogs.get_stack_count(), 1)

	# EN/DE localization sanity checks
	assert_eq(TranslationServer.translate("BATTLE_FLEE"), "Flee")
	assert_eq(TranslationServer.translate("BATTLE_STOP_LOOP"), "Stop Loop")
	assert_eq(TranslationServer.translate("BATTLE_TIME_UP"), "Time expired!")
	assert_eq(TranslationServer.translate("BATTLE_FLED_HINT"), "Fled from battle.")
	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("BATTLE_FLEE"), "Fliehen")
	assert_eq(TranslationServer.translate("BATTLE_STOP_LOOP"), "Loop stoppen")
	assert_eq(TranslationServer.translate("BATTLE_TIME_UP"), "Zeit abgelaufen!")
	assert_eq(TranslationServer.translate("BATTLE_FLED_HINT"), "Aus dem Kampf geflohen.")
	TranslationServer.set_locale("en")
	local_dialogs.close_all()
	await get_tree().process_frame


func test_shield_bar_heal_preview_logs_tab_dps_toggle_and_hero_breakdown() -> void:
	var team: Team = Team.new([
		Member.new(Character.new("ap5_0", "Mona", 1200, "", -1, "knight"), true, 0),
		Member.new(Character.new("ap5_1", "Aria", 1200, "", -1, "mage"), true, 1),
		Member.new(Character.new("ap5_2", "Felix", 1200, "", -1, "ranger"), true, 2),
		Member.new(Character.new("ap5_3", "Clara", 1200, "", -1, "cleric"), true, 3),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 9)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: VBoxContainer = VBoxContainer.new()
	host.custom_minimum_size = Vector2(1040.0, 1920.0)
	host.size = Vector2(1040.0, 1920.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(battle_stage)
	host.add_child(party_bar)
	await get_tree().process_frame

	battle_stage.bind_services(party_bar, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame

	# 1. Shield display on PartyUnitCard, hero & enemy/boss tokens
	var hero_token: BattleUnitToken = battle_stage.get_hero_tokens()[0]
	var hero_unit: CombatUnit = hero_token.get_unit()
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	var card_bar: DeltaProgressBar = card0.get_hp_delta_bar()
	var boss_token: BattleUnitToken = battle_stage.get_enemy_tokens()[0]
	for t: BattleUnitToken in battle_stage.get_enemy_tokens():
		if t.get_unit() != null and t.get_unit().is_boss:
			boss_token = t
			break
	var boss_unit: CombatUnit = boss_token.get_unit()
	var enemy_bar: DeltaProgressBar = boss_token.get_hp_bar()
	var hero_bar: DeltaProgressBar = hero_token.get_hp_bar()

	card_bar.heal_hold_sec = 0.02
	card_bar.heal_fill_sec = 0.05
	enemy_bar.heal_hold_sec = 0.02
	enemy_bar.heal_fill_sec = 0.05
	hero_bar.heal_hold_sec = 0.02
	hero_bar.heal_fill_sec = 0.05

	var shield_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("shield")
	hero_unit.apply_status(shield_def, 2, 75, hero_unit.uid, "knight_iron_bastion")
	boss_unit.apply_status(shield_def, 2, 120, boss_unit.uid)
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame

	assert_true(card_bar.is_shield_visible())
	assert_almost_eq(card_bar.get_shield_value(), 75.0, 0.1)
	assert_eq(card_bar.get_delta_panel().get_index(), 0)
	assert_true((card0.get_node("%HpLabel") as Label).text.contains("(+75)"))
	assert_true(hero_bar.is_shield_visible())
	assert_true(enemy_bar.is_shield_visible())

	# 2. Heal preview (green segment before HP fills up) on both hero and enemy/boss bars
	hero_unit.current_hp = maxi(1, int(hero_unit.max_hp * 0.4))
	boss_unit.current_hp = maxi(1, int(boss_unit.max_hp * 0.4))
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame

	var damaged_hero_hp: float = hero_bar.value
	var damaged_enemy_hp: float = enemy_bar.value
	hero_unit.current_hp = mini(hero_unit.max_hp, hero_unit.current_hp + 80)
	boss_unit.current_hp = mini(boss_unit.max_hp, boss_unit.current_hp + 90)
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame

	assert_eq(hero_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.HEAL_PREVIEW)
	assert_true(hero_bar.is_delta_visible())
	assert_almost_eq(hero_bar.value, damaged_hero_hp, 0.5)
	assert_gt(hero_bar.get_delta_to(), hero_bar.get_delta_from())
	assert_eq(enemy_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.HEAL_PREVIEW)
	assert_true(enemy_bar.is_delta_visible())
	assert_almost_eq(enemy_bar.value, damaged_enemy_hp, 0.5)

	await get_tree().create_timer(0.14).timeout
	assert_false(hero_bar.is_delta_visible())
	assert_false(enemy_bar.is_delta_visible())
	assert_almost_eq(hero_bar.value, float(hero_unit.current_hp), 0.5)
	assert_almost_eq(enemy_bar.value, float(boss_unit.current_hp), 0.5)

	# 3. Combat Meter | History tabs at bottom of box (Logs tab removed) + constant 4.5-row height
	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_eq(meter.get_view_tab(), CombatDamageMeterView.ViewTab.METER)
	assert_true((meter.get_node("%MeterContent") as Control).visible)
	assert_null(meter.get_node_or_null("%LogsViewTabButton"))
	assert_null(meter.get_node_or_null("%LogsContent"))
	assert_false((meter.get_node("%HistoryContent") as Control).visible)
	var columns_row: Control = meter.get_node("MarginContainer/RootVBox/MeterContent/ColumnsRow") as Control
	var header_row: Control = meter.get_node("MarginContainer/RootVBox/MeterContent/HeaderRow") as Control
	var view_tabs_row: Control = meter.get_node("MarginContainer/RootVBox/ViewTabsRow") as Control
	assert_lt(columns_row.global_position.y, header_row.global_position.y)
	assert_lt(header_row.global_position.y, view_tabs_row.global_position.y)
	var meter_h_before_tabs: float = meter.size.y
	var meter_y_before_tabs: float = meter.global_position.y
	var hero_row0: Control = (meter.get_node("%HeroesRows") as VBoxContainer).get_child(0) as Control
	assert_almost_eq(meter.get_heroes_scroll().size.y, 4.5 * hero_row0.size.y + 4.0 * 4.0, 1.5)

	for _t: int in range(12):
		if battle_stage.get_engine().outcome != CombatResult.Outcome.ONGOING:
			break
		battle_stage.step_battle_turn()
	await get_tree().process_frame

	(meter.get_node("%HistoryViewTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(meter.get_view_tab(), CombatDamageMeterView.ViewTab.HISTORY)
	assert_false((meter.get_node("%MeterContent") as Control).visible)
	assert_true((meter.get_node("%HistoryContent") as Control).visible)
	assert_lt((meter.get_node("%HistoryContent") as Control).global_position.y, view_tabs_row.global_position.y)
	assert_almost_eq(meter.size.y, meter_h_before_tabs, 0.5)
	assert_almost_eq(meter.global_position.y, meter_y_before_tabs, 0.5)

	(meter.get_node("%MeterViewTabButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(meter.get_view_tab(), CombatDamageMeterView.ViewTab.METER)
	assert_almost_eq(meter.size.y, meter_h_before_tabs, 0.5)
	assert_almost_eq(meter.global_position.y, meter_y_before_tabs, 0.5)

	# 4. Per-second (DPS/HPS) toggle
	meter.set_elapsed_seconds(10.0)
	var per_sec_btn: Button = meter.get_node("%PerSecondToggleButton") as Button
	per_sec_btn.button_pressed = true
	await get_tree().process_frame
	assert_true(meter.is_per_second_enabled())
	assert_true((meter.get_node("%HeroesHeaderLabel") as Label).text.contains("/s"))
	assert_true((meter.get_node("%EnemiesHeaderLabel") as Label).text.contains("/s"))
	var hero_entries_rate: Array[Dictionary] = meter.get_hero_entry_dicts()
	assert_gt(hero_entries_rate.size(), 0)
	assert_almost_eq(float(hero_entries_rate[0]["rate"]), float(int(hero_entries_rate[0]["value"])) / 10.0, 0.05)

	per_sec_btn.button_pressed = false
	await get_tree().process_frame
	assert_false(meter.is_per_second_enabled())
	assert_false((meter.get_node("%HeroesHeaderLabel") as Label).text.contains("/s"))

	# 5. Hero drilldown dialog
	var hero_row0_btn: Button = meter.get_hero_row_button(0)
	assert_not_null(hero_row0_btn)
	hero_row0_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var bd_view: HeroCombatBreakdownDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as HeroCombatBreakdownDialogView
	assert_not_null(bd_view)
	assert_not_null(bd_view.get_unit())
	assert_gt(bd_view.get_damage_row_count(), 0)
	assert_lte(bd_view.get_combined_minimum_size().y, 1550.0)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((bd_view.get_node("%DamageHeaderLabel") as Label).text, "Schaden nach Fähigkeit")
	assert_eq((bd_view.get_node("%HealingHeaderLabel") as Label).text, "Heilung nach Fähigkeit")
	assert_eq((meter.get_node("%HistoryViewTabButton") as Button).text, "Verlauf")
	TranslationServer.set_locale("en")
	local_dialogs.close_all()
	await get_tree().process_frame


func test_enemy_detail_view_neutral_stats_target_badge_and_active_effects() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(10)
	var boss_def: EnemyDefinition = enc.enemies[enc.enemies.size() - 1]
	var unit: CombatUnit = CombatUnit.from_enemy(boss_def, 1, 10, 0)
	unit.apply_status(StatusEffectDefinition.get_by_id("atk_up"), 3, 0, "src", "")
	unit.apply_status(StatusEffectDefinition.get_by_id("burn"), 2, 20, "src", "")
	unit.apply_status(StatusEffectDefinition.get_by_id("shield"), 2, 75, "src", "")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var view: EnemyDetailView = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn").instantiate() as EnemyDetailView
	view.set_dialog_service(local_dialogs)
	view.init(unit, 1, 10)
	var enemy_dlg: DialogView = local_dialogs.open(view, false)
	await get_tree().process_frame

	assert_null(view.find_child("ScrollContainer", true, false))
	assert_null(view.find_child("EffectInfoPanel", true, false))
	assert_lte(view.get_combined_minimum_size().y, 1550.0)

	# All 8 stat values share the uniform neutral color
	var stats_grid: GridContainer = view.get_node("%StatsGrid") as GridContainer
	assert_eq(stats_grid.get_child_count(), 8)
	for i: int in range(stats_grid.get_child_count()):
		var val_lbl: Label = stats_grid.get_child(i).get_child(1) as Label
		assert_eq(val_lbl.get_theme_color(&"font_color"), EnemyDetailView.STAT_VALUE_COLOR)

	# Target preference badge is visible & localized
	var target_badge: PanelContainer = view.get_node("%TargetPrefBadge") as PanelContainer
	var target_lbl: Label = view.get_node("%TargetPrefLabel") as Label
	assert_true(target_badge.visible)
	assert_eq(target_lbl.text, CombatEnums.get_target_preference_name(boss_def.target_preference))

	# Active effects chips render for buff, debuff, and shield & open stacked SkillEffectDetailView dialogs on click
	assert_true((view.get_node("%ActiveEffectsSection") as Control).visible)
	assert_eq(view.get_active_effect_chip_count(), 3)
	assert_false((view.get_node("%NoActiveEffectsLabel") as Label).visible)
	var chips: Array[PanelContainer] = view.get_active_effect_chips()
	var shield_chip_text: String = (chips[2].find_child("EffectChipLabel", true, false) as Label).text
	assert_true(shield_chip_text.contains("75"))
	var shield_btn: Button = chips[2].find_child("EffectChipButton", true, false) as Button
	shield_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(enemy_dlg.visible)
	var shield_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_gt(shield_dlg.layer, enemy_dlg.layer)
	assert_true(shield_dlg.is_back_button_visible())
	var shield_view: SkillEffectDetailView = shield_dlg.get_content_container().get_child(0) as SkillEffectDetailView
	assert_not_null(shield_view)
	assert_eq(shield_view.get_status_id(), "shield")
	assert_not_null(shield_view.get_active_effect())
	assert_eq(shield_view.get_title_label().text, "Shield")
	assert_eq(shield_view.get_meta_label().text, "75 - 2 turns")

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(shield_view.get_title_label().text, "Schild")
	assert_eq(shield_view.get_meta_label().text, "75 - 2 Runden")
	assert_eq((view.get_node("%ActiveEffectsHeaderLabel") as Label).text, "Aktive Effekte")
	assert_eq(target_lbl.text, CombatEnums.get_target_preference_name(boss_def.target_preference))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(local_dialogs.get_current_dialog(), enemy_dlg)

	chips = view.get_active_effect_chips()
	var burn_btn: Button = chips[1].find_child("EffectChipButton", true, false) as Button
	burn_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var burn_view: SkillEffectDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillEffectDetailView
	assert_not_null(burn_view)
	assert_eq(burn_view.get_status_id(), "burn")
	assert_false(burn_view.get_description_label().text.is_empty())

	local_dialogs.close_current()
	await get_tree().process_frame
	unit.status_effects.clear()
	view.refresh()
	assert_eq(view.get_active_effect_chip_count(), 0)
	assert_false((view.get_node("%ActiveEffectsSection") as Control).visible)

	local_dialogs.close_all()
	await get_tree().process_frame
	TranslationServer.set_locale(prev_locale)


func test_arena_backdrop_uses_map_battle_background_with_fallback() -> void:
	var woods: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var mountains: MapDefinition = MapDefinition.get_by_id("map_stone_mountains")
	assert_not_null(woods)
	assert_not_null(mountains)
	assert_not_null(woods.battle_background)
	assert_eq(woods.battle_background.get_size(), Vector2(498.0, 214.0))
	assert_not_null(mountains.battle_background)
	assert_eq(mountains.battle_background.get_size(), Vector2(479.0, 205.0))

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 900.0)
	host.size = Vector2(1040.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	var arena_backdrop: Control = battle_stage.get_node("MarginContainer/RootVBox/ArenaPanel/ArenaBackdrop") as Control
	var backdrop_tex: TextureRect = battle_stage.get_node("%BackdropTexture") as TextureRect
	assert_not_null(arena_backdrop)
	assert_not_null(backdrop_tex)
	assert_true(arena_backdrop.clip_contents)
	assert_eq(backdrop_tex.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(backdrop_tex.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)

	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_true(backdrop_tex.visible)
	assert_eq(backdrop_tex.texture, woods.battle_background)

	battle_stage.load_stage_preview("map_stone_mountains", 1)
	await get_tree().process_frame
	assert_true(backdrop_tex.visible)
	assert_eq(backdrop_tex.texture, mountains.battle_background)

	var arena: BattleArenaView = battle_stage.get_node("MarginContainer/RootVBox/ArenaPanel") as BattleArenaView
	arena.sync_backdrop(MapDefinition.new({"id": "fallback_no_bg"}))
	await get_tree().process_frame
	assert_false(backdrop_tex.visible)
	assert_null(backdrop_tex.texture)


func test_arena_ground_shadow_lighting_and_atmosphere_layers() -> void:
	var woods: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var mountains: MapDefinition = MapDefinition.get_by_id("map_stone_mountains")
	assert_not_null(woods)
	assert_not_null(mountains)
	assert_true(woods.arena_lighting_enabled)
	assert_true(mountains.arena_lighting_enabled)

	var team: Team = Team.new([Member.new(Character.new("al0", "Mona", 400, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 9)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 900.0)
	host.size = Vector2(1040.0, 900.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame

	var backdrop_atmo: ColorRect = battle_stage.get_node("%BackdropLightOverlay") as ColorRect
	var fg_atmo: ColorRect = battle_stage.get_node("%ForegroundAtmosphere") as ColorRect
	assert_not_null(backdrop_atmo)
	assert_not_null(fg_atmo)
	assert_true(backdrop_atmo.visible)
	assert_true(fg_atmo.visible)
	assert_eq(fg_atmo.z_index, 11)

	var hero_tokens: Array[BattleUnitToken] = battle_stage.get_hero_tokens()
	var enemy_tokens: Array[BattleUnitToken] = battle_stage.get_enemy_tokens()
	assert_gt(hero_tokens.size(), 0)
	assert_gt(enemy_tokens.size(), 0)

	var hero_tok: BattleUnitToken = hero_tokens[0]
	assert_eq((hero_tok.get_node("%VisualPivot") as Control).size, Vector2(160.0, 160.0))
	assert_eq((hero_tok.get_node("%CharacterVisuals") as CharacterVisuals).size, Vector2(160.0, 160.0))
	assert_eq(BattleUnitToken.FOOT_OFFSET, Vector2(80.0, 157.0))
	var hero_shadow: ColorRect = hero_tok.get_ground_shadow()
	assert_not_null(hero_shadow)
	assert_true(hero_shadow.visible)
	assert_true(hero_shadow.material is ShaderMaterial)
	assert_true((hero_tok.get_node("%CharacterVisuals") as CharacterVisuals).is_arena_lighting_enabled())

	var boss_tok: BattleUnitToken = null
	for tok: BattleUnitToken in enemy_tokens:
		assert_true(tok.get_ground_shadow().visible)
		assert_true(tok.get_ground_shadow().material is ShaderMaterial)
		assert_true((tok.get_node("%CharacterVisuals") as CharacterVisuals).is_arena_lighting_enabled())
		if tok.get_unit() != null and tok.get_unit().is_boss:
			boss_tok = tok
	assert_not_null(boss_tok)
	assert_gt(boss_tok.get_ground_shadow().scale.x, 1.1)
	assert_gt(boss_tok.get_ground_shadow().position.y, BattleUnitToken.BASE_SHADOW_POS.y)

	# Melee windup tracks pullback on ground plane with cast ring; leap tracks forward X and shrinks with altitude
	var target_landing: Vector2 = hero_tok.get_impact_center() + Vector2(180.0, 0.0)
	hero_tok.start_melee_leap(target_landing, 1, 1.0)
	hero_tok.tick_motion(0.05)
	assert_lt(hero_shadow.position.x, BattleUnitToken.BASE_SHADOW_POS.x)
	assert_almost_eq(hero_shadow.position.y, BattleUnitToken.BASE_SHADOW_POS.y, 0.01)
	assert_true(hero_tok.is_cast_ring_visible())
	hero_tok.tick_motion(0.06)
	hero_tok.tick_motion(0.09)
	assert_gt(hero_shadow.position.x, BattleUnitToken.BASE_SHADOW_POS.x)
	assert_almost_eq(hero_shadow.position.y, BattleUnitToken.BASE_SHADOW_POS.y, 0.01)
	assert_lt(hero_shadow.scale.x, 1.0)
	hero_tok.reset_motion_immediate()
	assert_eq(hero_shadow.position, BattleUnitToken.BASE_SHADOW_POS)
	assert_eq(hero_shadow.scale, Vector2.ONE)
	assert_false(hero_tok.is_cast_ring_visible())

	# Stone Mountains enables atmosphere & unit arena lighting with ground shadow visible
	battle_stage.load_stage_preview("map_stone_mountains", 1)
	await get_tree().process_frame
	assert_true(backdrop_atmo.visible)
	assert_true(fg_atmo.visible)
	assert_true(battle_stage.get_hero_tokens()[0].get_ground_shadow().visible)
	assert_true((battle_stage.get_hero_tokens()[0].get_node("%CharacterVisuals") as CharacterVisuals).is_arena_lighting_enabled())

	# Fallback map disables atmosphere & unit arena lighting while keeping ground shadow visible
	var arena: BattleArenaView = battle_stage.get_node("MarginContainer/RootVBox/ArenaPanel") as BattleArenaView
	arena.sync_backdrop(MapDefinition.new({"id": "fallback_no_lighting", "arena_lighting_enabled": false}))
	await get_tree().process_frame
	assert_false(backdrop_atmo.visible)
	assert_false(fg_atmo.visible)
	assert_true(battle_stage.get_hero_tokens()[0].get_ground_shadow().visible)
	assert_false((battle_stage.get_hero_tokens()[0].get_node("%CharacterVisuals") as CharacterVisuals).is_arena_lighting_enabled())


func test_ranged_attack_windup_step_in_cast_ring_muzzle_and_projectile_trail() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 900.0)
	host.size = Vector2(1040.0, 900.0)
	add_child_autofree(host)

	var team: Team = Team.new([
		Member.new(Character.new("ra0", "Felix", 2500, "", 0, "ranger"), true, 0),
		Member.new(Character.new("ra1", "Aria", 2500, "", 0, "mage"), true, 1),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	battle_stage.get_engine().set_auto_battle(false)
	await get_tree().process_frame

	# 1. Hero & enemy BattleUnitToken 3-phase ranged cast choreography + cast ring + preserved scale
	var hero_tok: BattleUnitToken = battle_stage.get_hero_tokens()[0]
	var hero_pivot: Control = hero_tok.get_node("%VisualPivot") as Control
	var hero_shadow: ColorRect = hero_tok.get_ground_shadow()
	var hero_releases: Array[int] = [0]
	hero_tok.start_ranged_cast(1.0, Color(1.0, 0.9, 0.4, 1.0), func() -> void: hero_releases[0] += 1)
	assert_true(hero_tok.is_ranged_casting())
	assert_eq(hero_pivot.z_index, 10)
	assert_true(hero_tok.is_cast_ring_visible())

	hero_tok.tick_motion(0.05)
	assert_lt(hero_tok.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Hero windup should pull back.")
	assert_eq(hero_releases[0], 0)

	hero_tok.tick_motion(0.06)
	assert_eq(hero_releases[0], 1, "on_release must fire once when windup completes.")
	hero_tok.tick_motion(0.06)
	assert_gt(hero_tok.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Hero release should step forward.")
	assert_lt(hero_tok.get_visual_pivot_position().y, BattleUnitToken.BASE_VISUAL_PIVOT_POS.y, "Hero release should hop.")
	assert_gt(hero_shadow.position.x, BattleUnitToken.BASE_SHADOW_POS.x)
	assert_lt(hero_shadow.scale.x, 1.0)

	for _i: int in range(10):
		hero_tok.tick_motion(0.05)
		if not hero_tok.is_ranged_casting():
			break
	assert_false(hero_tok.is_ranged_casting())
	assert_false(hero_tok.is_cast_ring_visible())
	assert_eq(hero_tok.get_visual_pivot_position(), BattleUnitToken.BASE_VISUAL_PIVOT_POS)
	assert_eq(hero_pivot.scale, Vector2.ONE)
	assert_almost_eq(hero_pivot.rotation, 0.0, 0.001)
	assert_eq(hero_pivot.z_index, 0)

	var enemy_tok: BattleUnitToken = battle_stage.get_enemy_tokens()[0]
	var enemy_pivot: Control = enemy_tok.get_node("%VisualPivot") as Control
	var enemy_base_scale: Vector2 = enemy_pivot.scale
	assert_lt(enemy_base_scale.x, 0.0)
	var enemy_releases: Array[int] = [0]
	enemy_tok.start_ranged_cast(1.0, Color(0.4, 0.96, 0.5, 1.0), func() -> void: enemy_releases[0] += 1)
	enemy_tok.tick_motion(0.05)
	assert_gt(enemy_tok.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Enemy windup should pull back right.")
	assert_lt(enemy_pivot.scale.x, 0.0, "Enemy horizontal flip must be preserved during windup.")
	enemy_tok.tick_motion(0.06)
	assert_eq(enemy_releases[0], 1)
	enemy_tok.tick_motion(0.06)
	assert_lt(enemy_tok.get_visual_pivot_position().x, BattleUnitToken.BASE_VISUAL_PIVOT_POS.x, "Enemy release should step forward left.")
	assert_lt(enemy_pivot.scale.x, 0.0)
	for _i: int in range(10):
		enemy_tok.tick_motion(0.05)
		if not enemy_tok.is_ranged_casting():
			break
	assert_false(enemy_tok.is_ranged_casting())
	assert_false(enemy_tok.is_cast_ring_visible())
	assert_eq(enemy_pivot.scale, enemy_base_scale)
	assert_almost_eq(enemy_pivot.rotation, 0.0, 0.001)
	assert_eq(enemy_pivot.z_index, 0)

	# Constant-speed projectiles & unified 0.90 pace + distance-scaled melee leaps
	assert_almost_eq(CombatVisualProfile.PROJECTILE_PACE_SCALE, 0.90, 0.001)
	assert_almost_eq(CombatVisualProfile.ABILITY_PACE_SCALE, 0.90, 0.001)
	var near_dur: float = BattleProjectile.compute_travel_duration(Vector2.ZERO, Vector2(220.0, 0.0), 0.34, 1.0)
	var far_dur: float = BattleProjectile.compute_travel_duration(Vector2.ZERO, Vector2(660.0, 0.0), 0.34, 1.0)
	assert_almost_eq(far_dur / near_dur, 3.0, 0.02, "Projectile duration must scale linearly with distance for constant speed.")
	var slow_ref_dur: float = BattleProjectile.compute_travel_duration(Vector2.ZERO, Vector2(440.0, 0.0), 0.34, CombatVisualProfile.PROJECTILE_PACE_SCALE)
	var base_ref_dur: float = BattleProjectile.compute_travel_duration(Vector2.ZERO, Vector2(440.0, 0.0), 0.34, 1.0)
	assert_almost_eq(slow_ref_dur / base_ref_dur, 1.0 / 0.90, 0.01, "0.90 pace scale must take ~1.111x longer.")

	assert_lt(BattleUnitToken.compute_melee_leap_duration(200.0, false), BattleUnitToken.compute_melee_leap_duration(400.0, false))
	assert_lt(BattleUnitToken.compute_melee_leap_duration(360.0, true), BattleUnitToken.compute_melee_leap_duration(360.0, false))

	var slow_releases: Array[int] = [0]
	hero_tok.start_ranged_cast(1.0, Color.WHITE, func() -> void: slow_releases[0] += 1, CombatVisualProfile.ABILITY_PACE_SCALE)
	hero_tok.tick_motion(0.102)
	assert_eq(slow_releases[0], 0, "Slowed ability windup should not release at normal 0.10s timing.")
	hero_tok.tick_motion(0.015)
	assert_eq(slow_releases[0], 1, "Slowed ability windup releases at ~0.111s (0.10 / 0.90).")
	hero_tok.reset_motion_immediate()

	# 2. BattleProjectile windup delay stays invisible, fires on_launch once, populates trails, and cleans up
	var test_proj: BattleProjectile = BattleProjectile.new()
	host.add_child(test_proj)
	var launches: Array[int] = [0]
	var impacts: Array[int] = [0]
	test_proj.launch(
		Vector2(100.0, 200.0),
		Vector2(500.0, 200.0),
		0.34,
		24.0,
		"vfx_proj_arrow",
		2.15,
		Color.WHITE,
		false,
		BattleUnitToken.RANGED_WINDUP_DURATION,
		1.0,
		"dummy_uid",
		func() -> void: impacts[0] += 1,
		1.25,
		Color(1.0, 0.9, 0.4, 1.0),
		14.0,
		func() -> void: launches[0] += 1
	)
	assert_false(test_proj.visible)
	assert_eq(launches[0], 0)
	assert_false(test_proj.tick(0.06))
	assert_false(test_proj.visible, "Windup delay must not be accelerated by projectile_speed_mult.")
	assert_eq(launches[0], 0)
	assert_false(test_proj.tick(0.06))
	assert_true(test_proj.visible)
	assert_eq(launches[0], 1)
	assert_true(test_proj.has_trail())
	assert_false(test_proj.tick(0.10))
	assert_gt(test_proj.get_trail_point_count(), 2)
	assert_eq(impacts[0], 0)
	test_proj.cancel_and_free()
	assert_false(test_proj.has_trail())
	await get_tree().process_frame

	# 3. End-to-end BattleStageView ranger & mage basic attacks: enlarged projectiles, muzzle VFX, deferred impact, clean reset
	var captured_durations: Array[float] = []
	for hero_idx: int in range(2):
		battle_stage.load_stage_preview("map_whispering_woods", 1)
		battle_stage.get_engine().set_auto_battle(false)
		await get_tree().process_frame
		for h_unit: CombatUnit in battle_stage.get_engine().heroes:
			h_unit.action_gauge = 0.0
		for e_unit: CombatUnit in battle_stage.get_engine().enemies:
			e_unit.action_gauge = 0.0
		battle_stage.get_engine().heroes[hero_idx].action_gauge = CombatEngine.ACTION_GAUGE_THRESHOLD
		battle_stage.start_battle()
		for _s: int in range(6):
			battle_stage._process(0.05)
			if battle_stage.is_action_in_progress():
				break
		var projs: Array[BattleProjectile] = battle_stage.get_active_projectiles()
		assert_gte(projs.size(), 1)
		assert_gte(projs[0].get_scale_magnitude(), 1.8)
		assert_gte(projs[0].get_duration(), BattleProjectile.MIN_FLIGHT_DURATION_SEC)
		captured_durations.append(projs[0].get_duration())
		assert_eq(battle_stage.get_active_oneshot_vfx_count(), 0, "Muzzle flash waits for windup release.")

		# Step past windup -> muzzle VFX spawned while projectile is mid-flight with trail & no floating damage yet
		battle_stage._process(0.14)
		assert_gte(battle_stage.get_active_oneshot_vfx_count(), 1, "Muzzle VFX should spawn on release.")
		assert_gte(battle_stage.get_active_projectiles().size(), 1)
		assert_gt(battle_stage.get_active_projectiles()[0].get_trail_point_count(), 2)
		assert_true(battle_stage.get_active_floating_numbers().is_empty())

		# Stage reload cleans up projectiles, muzzle VFX, and token motions
		battle_stage.load_stage_preview("map_whispering_woods", 1)
		await get_tree().process_frame
		assert_true(battle_stage.get_active_projectiles().is_empty())
		assert_eq(battle_stage.get_active_oneshot_vfx_count(), 0)
		assert_false(battle_stage.is_action_in_progress())
	assert_eq(captured_durations.size(), 2)
	assert_gt(captured_durations[1], captured_durations[0], "Farther mage projectile must take longer than closer ranger projectile for constant speed.")


func test_stage_detail_question_button_in_arena_bottom_right_opens_current_stage_details() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var m0: Member = Member.new(Character.new("sd0", "Mona", 800, "", 0, "knight"), true, 0)
	var team: Team = Team.new([m0])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	for s: int in range(1, 10):
		prog.mark_stage_cleared("map_whispering_woods", s)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1920.0)
	host.size = Vector2(1080.0, 1920.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame
	await get_tree().process_frame

	var arena_panel: Control = battle_stage.get_node("%ArenaPanel") as Control
	var detail_btn: Button = battle_stage.get_node("%StageDetailButton") as Button
	assert_not_null(detail_btn)
	assert_true(arena_panel.is_ancestor_of(detail_btn))
	assert_true(detail_btn.visible)
	assert_eq(detail_btn.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_not_null(detail_btn.icon)
	assert_eq(detail_btn.icon.resource_path, "res://assets/icons/icon_stage_info.png")
	assert_eq(detail_btn.icon.get_size(), Vector2(24.0, 24.0))

	var arena_rect: Rect2 = arena_panel.get_global_rect()
	var btn_rect: Rect2 = detail_btn.get_global_rect()
	assert_lte(btn_rect.end.x, arena_rect.end.x)
	assert_gt(btn_rect.position.x, arena_rect.position.x + arena_rect.size.x * 0.8)
	assert_gt(btn_rect.position.y, arena_rect.position.y + arena_rect.size.y * 0.7)
	assert_lte(btn_rect.end.y, arena_rect.end.y)

	assert_eq(detail_btn.tooltip_text, "Stage Details")
	TranslationServer.set_locale("de")
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame
	assert_eq(detail_btn.tooltip_text, "Stage-Details")
	TranslationServer.set_locale("en")
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame

	# Clicking ? opens MapStagesDialogView in detail-only mode for Boss Stage 1-10
	detail_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var detail_view: MapStagesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as MapStagesDialogView
	assert_not_null(detail_view)
	assert_true(detail_view.is_detail_only())
	assert_eq(detail_view.get_selected_stage(), 10)
	assert_true((detail_view.get_node("%MapTitleLabel") as Label).text.contains(tr("WORLD_MAP_BOSS_BADGE")))
	assert_false((detail_view.get_node("%MapProgressLabel") as Label).visible)
	assert_false((detail_view.get_node("%StageGridScroll") as Control).visible)
	assert_false((detail_view.get_node("%GoToButton") as Control).visible)
	assert_true(detail_view.get_stage_buttons().is_empty())

	var enemy_btns: Array[Button] = detail_view.get_enemy_buttons()
	assert_gt(enemy_btns.size(), 0)
	enemy_btns[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var boss_enemy_view: EnemyDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as EnemyDetailView
	assert_not_null(boss_enemy_view)
	assert_true(boss_enemy_view.get_unit().is_boss)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	var drop_slots: Array[SlotButtonView] = detail_view.get_drop_slots()
	assert_gt(drop_slots.size(), 0)
	drop_slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is DropChancesDialogView)

	local_dialogs.close_all()
	await get_tree().process_frame

	# Switching to Stage 1-2 updates the target opened by ?
	battle_stage.load_stage_preview("map_whispering_woods", 2)
	await get_tree().process_frame
	detail_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var detail_view_2: MapStagesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as MapStagesDialogView
	assert_not_null(detail_view_2)
	assert_true(detail_view_2.is_detail_only())
	assert_eq(detail_view_2.get_selected_stage(), 2)

	local_dialogs.close_all()
	host.remove_child(battle_stage)
	assert_false(detail_btn.pressed.is_connected(Callable(battle_stage, "_on_stage_detail_button_pressed")))
	battle_stage.queue_free()
	TranslationServer.set_locale(prev_locale)
	await get_tree().process_frame


func test_hud_row_auto_removed_icons_and_zero_content_shift() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var m0: Member = Member.new(Character.new("zs0", "Mona", 800, "", 0, "knight"), true, 0)
	var team: Team = Team.new([m0])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 1)
	var afk: AfkState = AfkState.new({"cap_hours": AfkState.MAX_CAP_HOURS})

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1920.0)
	host.size = Vector2(1040.0, 1920.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(battle_stage)
	await get_tree().process_frame

	battle_stage.bind_services(null, null, null, team, inv, reg, prog, afk)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	assert_null(battle_stage.get_node_or_null("%AutoButton"))
	assert_true(battle_stage.get_engine().auto_battle)

	var hud_row: Control = battle_stage.get_node("%HudRow") as Control
	var speed_btn: Button = battle_stage.get_node("%SpeedButton") as Button
	var loop_btn: Button = battle_stage.get_node("%LoopButton") as Button
	var afk_btn: Button = battle_stage.get_node("%AfkButton") as Button
	var left_slot: Control = battle_stage.get_node("%LeftActionSlot") as Control
	var action_btn: Button = battle_stage.get_node("%ActionButton") as Button
	var right_slot: Control = battle_stage.get_node("%RightActionSlot") as Control
	var prev_btn: Button = battle_stage.get_node("%PrevStageButton") as Button
	var flee_btn: Button = battle_stage.get_node("%FleeButton") as Button
	var next_btn: Button = battle_stage.get_node("%NextStageButton") as Button
	var retry_btn: Button = battle_stage.get_node("%RetryButton") as Button

	assert_eq(prev_btn.icon.resource_path, "res://assets/sprites/ui_arrow_left.png")
	assert_eq(next_btn.icon.resource_path, "res://assets/sprites/ui_arrow_right.png")
	assert_eq(flee_btn.icon.resource_path, "res://assets/icons/icon_battle_flee.png")
	assert_eq(retry_btn.icon.resource_path, "res://assets/icons/icon_battle_retry.png")

	var tracked: Array[Control] = [afk_btn, left_slot, action_btn, right_slot, speed_btn, loop_btn]
	var baseline_x: Array[float] = []
	var baseline_w: Array[float] = []
	for ctrl: Control in tracked:
		baseline_x.append(ctrl.global_position.x)
		baseline_w.append(ctrl.size.x)
		assert_gte(ctrl.size.y, 80.0)
	assert_lte(hud_row.get_combined_minimum_size().x, 1040.0)
	assert_lt(afk_btn.global_position.x, left_slot.global_position.x)
	assert_lt(left_slot.global_position.x, action_btn.global_position.x)
	assert_lt(action_btn.global_position.x, right_slot.global_position.x)
	assert_lt(right_slot.global_position.x, speed_btn.global_position.x)
	assert_lt(speed_btn.global_position.x, loop_btn.global_position.x)
	var row_center_x: float = hud_row.global_position.x + hud_row.size.x * 0.5
	var action_center_x: float = action_btn.global_position.x + action_btn.size.x * 0.5
	assert_almost_eq(action_center_x, row_center_x, 2.0, "ActionButton must be centered in HudRow")

	var assert_no_shift: Callable = func(state_name: String) -> void:
		assert_lte(hud_row.get_combined_minimum_size().x, 1040.0, state_name)
		for i: int in range(tracked.size()):
			var ctrl: Control = tracked[i]
			assert_almost_eq(ctrl.global_position.x, baseline_x[i], 0.5, "%s pos.x for %s" % [state_name, ctrl.name])
			assert_almost_eq(ctrl.size.x, baseline_w[i], 0.5, "%s size.x for %s" % [state_name, ctrl.name])

	# Idle Stage 1-1
	assert_true(prev_btn.visible and prev_btn.disabled)
	assert_true(next_btn.visible and not next_btn.disabled)
	assert_eq(prev_btn.text, "")
	assert_eq(next_btn.text, "")
	assert_eq(prev_btn.tooltip_text, tr("BATTLE_PREV_SHORT"))
	assert_eq(next_btn.tooltip_text, tr("BATTLE_NEXT_SHORT"))
	assert_no_shift.call("idle_en_1_1")

	# Idle Stage 1-2
	battle_stage.load_stage_preview("map_whispering_woods", 2)
	await get_tree().process_frame
	assert_true(battle_stage.get_engine().auto_battle)
	assert_true(prev_btn.visible and not prev_btn.disabled)
	assert_true(next_btn.visible and next_btn.disabled)
	assert_no_shift.call("idle_en_1_2")

	# AFK ready badge "(24)", Speed x1.5 / x2 / x0.5, Loop toggle ON
	var t0: int = 1700000000
	assert_true(afk.begin_offline_session("map_whispering_woods", 1, t0))
	assert_eq(afk.end_offline_session(t0 + 24 * 3600), 24 * 3600)
	loop_btn.button_pressed = true
	await get_tree().process_frame
	assert_eq(afk_btn.text, tr("AFK_BTN_READY_FMT") % 24)
	assert_no_shift.call("afk_ready_loop_on")
	for _s: int in range(3):
		speed_btn.pressed.emit()
		await get_tree().process_frame
		assert_no_shift.call("speed_" + speed_btn.text)

	# Running
	battle_stage.start_battle()
	await get_tree().process_frame
	assert_false(prev_btn.visible)
	assert_false(next_btn.visible)
	assert_true(flee_btn.visible and not flee_btn.disabled)
	assert_true(retry_btn.visible and retry_btn.disabled)
	assert_eq(flee_btn.text, "")
	assert_eq(retry_btn.text, "")
	assert_eq(flee_btn.tooltip_text, tr("BATTLE_FLEE"))
	assert_eq(retry_btn.tooltip_text, tr("BATTLE_RETRY"))
	assert_no_shift.call("running_en")

	# Paused mid-battle
	battle_stage.step_battle_turn()
	battle_stage.pause_battle()
	await get_tree().process_frame
	assert_true(flee_btn.visible and not flee_btn.disabled)
	assert_true(retry_btn.visible and not retry_btn.disabled)
	assert_no_shift.call("paused_en")

	# German locale across Paused, Running, Idle
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(flee_btn.tooltip_text, tr("BATTLE_FLEE"))
	assert_eq(retry_btn.tooltip_text, tr("BATTLE_RETRY"))
	assert_no_shift.call("paused_de")

	battle_stage.resume_battle()
	await get_tree().process_frame
	assert_no_shift.call("running_de")

	battle_stage.flee_battle()
	await get_tree().process_frame
	assert_eq(prev_btn.tooltip_text, tr("BATTLE_PREV_SHORT"))
	assert_eq(next_btn.tooltip_text, tr("BATTLE_NEXT_SHORT"))
	assert_no_shift.call("idle_de")

	TranslationServer.set_locale(prev_locale)
	await get_tree().process_frame


func test_battle_loop_skips_outcome_dialog_when_another_dialog_is_open_and_marks_loot_new() -> void:
	const INV_SCENE: PackedScene = preload("res://scenes/ui/dialogs/inventory_view.tscn")

	var team: Team = Team.new([
		Member.new(Character.new("bl_new_0", "Mona", 2000, "", -1, "knight"), true, 0),
		Member.new(Character.new("bl_new_1", "Aria", 2000, "", -1, "mage"), true, 1),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0), [], "inv_bl_new")
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var local_toasts: ToastService = ToastService.new()
	local_toasts.set_animation_duration(0.0)
	add_child_autofree(local_toasts)
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_svc)

	var host: VBoxContainer = VBoxContainer.new()
	host.custom_minimum_size = Vector2(1040.0, 1920.0)
	host.size = Vector2(1040.0, 1920.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(battle_stage)
	host.add_child(party_bar)
	await get_tree().process_frame

	battle_stage.set_toast_service(local_toasts)
	battle_stage.bind_services(party_bar, null, local_dialogs, team, inv, reg, prog)
	var starts: Array[int] = [0]
	battle_stage.battle_started.connect(func(_mid: String, _st: int) -> void:
		starts[0] += 1
	)

	# 1. Auto-Loop ON + InventoryView open -> victory skips BattleOutcomeDialogView, settles loot as is_new, updates InventoryView live, silently restarts
	var inv_view: InventoryView = INV_SCENE.instantiate() as InventoryView
	inv_view.set_services(local_dialogs, settings_svc)
	inv_view.init(inv)
	local_dialogs.open(inv_view, false)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	battle_stage.set_auto_loop(true)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	var exp_before: int = team.active_members[0].character.progression.experience
	var aurum_before: int = inv.wallet.aurum
	var safety: int = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame

	assert_eq(local_dialogs.get_stack_count(), 1, "Outcome dialog must NOT open while InventoryView is open.")
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is InventoryView)
	assert_null(battle_stage.get_last_outcome_dialog())
	var first_res: CombatResult = battle_stage.get_last_result()
	assert_true(local_toasts.is_showing(), "Silent victory must show a compact toast.")
	var first_loot_cnt: int = (
		first_res.granted_stacks.size()
		+ first_res.recruited_characters.size()
		+ first_res.first_clear_granted_stacks.size()
		+ first_res.first_clear_recruited_characters.size()
	)
	var expected_vic_toast: String = (
		tr("BATTLE_SILENT_VICTORY_LOOT_TOAST_FMT") % [first_res.exp_awarded, first_res.aurum_awarded, first_loot_cnt]
		if first_loot_cnt > 0
		else tr("BATTLE_SILENT_VICTORY_TOAST_FMT") % [first_res.exp_awarded, first_res.aurum_awarded]
	)
	assert_eq(local_toasts.get_active_message(), expected_vic_toast)
	local_toasts.clear()
	assert_gt(team.active_members[0].character.progression.experience, exp_before)
	assert_gt(inv.wallet.aurum, aurum_before)
	assert_gt(inv.stacks.size(), 0)
	for st: ItemStack in inv.stacks:
		assert_true(st.is_new, "Loot dropped by combat must be marked is_new.")
	assert_eq(inv.get_unseen_stack_count(), inv.stacks.size())

	var inv_grid: ItemStackGridView = inv_view.get_node("%ItemStackGridView") as ItemStackGridView
	var seen_new_badge_count: int = 0
	for slot: SlotButtonView in inv_grid.get_slots():
		if slot.get_data() != null and slot.is_new_badge_visible():
			seen_new_badge_count += 1
	assert_eq(seen_new_badge_count, inv.stacks.size(), "Open InventoryView must live-update NEW badges for combat loot.")

	# Silent restart delay ticks cleanly and restarts next battle without disturbing open dialog
	assert_true(battle_stage.is_silent_loop_restart_pending())
	assert_almost_eq(battle_stage.get_silent_loop_restart_remaining(), BattleStageView.AUTO_LOOP_CLOSE_DELAY_SEC, 0.05)
	battle_stage._process(2.0)
	assert_true(battle_stage.is_silent_loop_restart_pending())
	assert_false(battle_stage.is_running())
	assert_eq(starts[0], 0)

	battle_stage._process(3.1)
	await get_tree().process_frame
	assert_false(battle_stage.is_silent_loop_restart_pending())
	assert_true(battle_stage.is_running())
	assert_eq(starts[0], 1)
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is InventoryView)

	# Disabling Auto-Loop during silent restart delay cancels restart cleanly
	battle_stage.pause_battle()
	safety = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame
	assert_true(battle_stage.is_silent_loop_restart_pending())
	battle_stage.set_auto_loop(false)
	assert_false(battle_stage.is_silent_loop_restart_pending())
	local_toasts.clear()
	battle_stage._process(6.0)
	assert_false(battle_stage.is_running())
	assert_eq(starts[0], 1)

	# 2. Auto-Loop OFF + dialog open -> victory skips outcome dialog and does NOT schedule silent restart
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	safety = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_null(battle_stage.get_last_outcome_dialog())
	assert_false(battle_stage.is_silent_loop_restart_pending())
	local_toasts.clear()

	# 3. Auto-Loop ON + dialog open on timeout/defeat -> disables auto-loop, skips outcome dialog, no silent restart
	battle_stage.set_auto_loop(true)
	battle_stage.start_battle("map_whispering_woods", 1)
	battle_stage._process(120.0)
	await get_tree().process_frame
	assert_false(battle_stage.is_auto_loop_enabled())
	assert_false(battle_stage.is_running())
	assert_false(battle_stage.is_silent_loop_restart_pending())
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_null(battle_stage.get_last_outcome_dialog())
	assert_true(local_toasts.is_showing(), "Silent timeout must show a warning toast.")
	assert_eq(local_toasts.get_active_message(), tr("BATTLE_SILENT_TIMEOUT_TOAST"))
	local_toasts.clear()

	# Verify German localization strings for silent outcome toasts
	TranslationServer.set_locale("de")
	assert_eq(tr("BATTLE_SILENT_VICTORY_TOAST_FMT"), "Sieg! +%d EP, +%d Aurum")
	assert_eq(tr("BATTLE_SILENT_VICTORY_LOOT_TOAST_FMT"), "Sieg! +%d EP, +%d Aurum · +%d Beute")
	assert_eq(tr("BATTLE_SILENT_DEFEAT_TOAST"), "Kampf beendet: Niederlage")
	assert_eq(tr("BATTLE_SILENT_TIMEOUT_TOAST"), "Kampf beendet: Zeit abgelaufen!")
	TranslationServer.set_locale("en")

	# Close InventoryView; now with NO dialog open, Auto-Loop victory opens BattleOutcomeDialogView normally
	# and its display loot tiles do NOT show NEW badges while inventory stacks DO have is_new == true.
	local_dialogs.close_all()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)
	var pre_open_inv_count: int = inv.stacks.size()

	battle_stage.set_auto_loop(true)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	safety = 0
	while battle_stage.get_engine().outcome == CombatResult.Outcome.ONGOING and safety < 180:
		battle_stage.step_battle_turn()
		safety += 1
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_false(local_toasts.is_showing(), "No redundant toast should show when BattleOutcomeDialogView opens normally.")
	var outcome_view: BattleOutcomeDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as BattleOutcomeDialogView
	assert_not_null(outcome_view)
	assert_true(outcome_view.is_auto_close_active())
	var outcome_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_gt(outcome_slots.size(), 0)
	for o_slot: SlotButtonView in outcome_slots:
		assert_false(o_slot.is_new_badge_visible(), "BattleOutcomeDialogView loot tiles must not show redundant NEW badges.")
	assert_gte(inv.stacks.size(), pre_open_inv_count)
	assert_gt(inv.get_unseen_stack_count(), 0, "Combat drops after closing InventoryView must be marked is_new.")
	for g_stack: ItemStack in outcome_view.get_result().granted_stacks:
		if g_stack == null or g_stack.item == null or g_stack.item.definition == null:
			continue
		var g_rarity: int = int(g_stack.item.rarity.rarity_type) if g_stack.item.rarity != null else 0
		var found_new: bool = false
		for inv_st: ItemStack in inv.stacks:
			if inv_st == null or inv_st.item == null or inv_st.item.definition == null:
				continue
			var inv_rarity: int = int(inv_st.item.rarity.rarity_type) if inv_st.item.rarity != null else 0
			if inv_st.item.definition.id == g_stack.item.definition.id and inv_rarity == g_rarity and inv_st.is_new:
				found_new = true
				break
		assert_true(found_new, "Matching inventory stack for granted loot '%s' must be marked is_new." % g_stack.item.definition.id)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_battlefield_mini_hud_auto_hide_anti_overlap_and_active_turn_highlight() -> void:
	var m0: Member = Member.new(Character.new("mh0", "Mona", 400, "", 0, "knight"), true, 0, Vector2(0.5, 0.45))
	var m1: Member = Member.new(Character.new("mh1", "Anna", 400, "", 1, "mage"), true, 1, Vector2(0.5, 0.48))
	var team: Team = Team.new([m0, m1])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var prog: WorldMapProgress = WorldMapProgress.new()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1200.0)
	host.size = Vector2(1040.0, 1200.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.auto_bind_game_state = false
	host.add_child(battle_stage)
	host.add_child(party_bar)
	await get_tree().process_frame

	battle_stage.bind_services(party_bar, null, null, team, inv, reg, prog)
	party_bar.set_team(team)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	var h_toks: Array[BattleUnitToken] = battle_stage.get_hero_tokens()
	var e_toks: Array[BattleUnitToken] = battle_stage.get_enemy_tokens()
	assert_eq(h_toks.size(), 2)
	assert_gt(e_toks.size(), 0)

	# 1. At 100% HP (no shield): hero HUD completely hidden; enemy shows only #badge at z_index 12
	for h_tok: BattleUnitToken in h_toks:
		assert_false(h_tok.has_visible_hud())
		assert_false(h_tok.get_hp_bar().visible)
		assert_false((h_tok.get_node("%NameLabel") as Label).visible)
		assert_false((h_tok.get_node("%GaugeBar") as ProgressBar).visible)
		assert_eq((h_tok.get_node("%TopHudContainer") as Control).z_index, 12)
	for e_tok: BattleUnitToken in e_toks:
		assert_true(e_tok.has_visible_hud())
		assert_true((e_tok.get_node("%NameLabel") as Label).visible)
		assert_gte((e_tok.get_node("%NameLabel") as Label).get_theme_font_size(&"font_size"), 36)
		assert_eq((e_tok.get_node("%NameLabel") as Label).text, "#%d" % (e_tok.get_unit().slot_index + 1))
		assert_false(e_tok.get_hp_bar().visible)
		assert_false((e_tok.get_node("%GaugeBar") as ProgressBar).visible)
		assert_eq((e_tok.get_node("%TopHudContainer") as Control).z_index, 12)

	# 2. Damage & shields reveal HP bars; anti-overlap separates stacked damaged heroes
	var h0_bar: DeltaProgressBar = h_toks[0].get_hp_bar()
	var h1_bar: DeltaProgressBar = h_toks[1].get_hp_bar()
	h0_bar.heal_hold_sec = 0.02
	h0_bar.heal_fill_sec = 0.04
	h_toks[0].get_unit().current_hp = maxi(1, h_toks[0].get_unit().max_hp - 30)
	h_toks[1].get_unit().current_hp = maxi(1, h_toks[1].get_unit().max_hp - 25)
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame

	assert_true(h_toks[0].has_visible_hud())
	assert_true(h_toks[1].has_visible_hud())
	assert_true(h0_bar.visible)
	assert_true(h1_bar.visible)
	var rect_a: Rect2 = h_toks[0].get_hud_arena_rect()
	var rect_b: Rect2 = h_toks[1].get_hud_arena_rect()
	assert_false(rect_a.intersects(rect_b), "Stacked hero HP bars must be separated by anti-overlap.")

	# Healing h0 back to 100% hides its HP bar once heal preview finishes
	h_toks[0].get_unit().current_hp = h_toks[0].get_unit().max_hp
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame
	assert_true(h0_bar.visible, "HP bar should remain visible during heal preview.")
	await get_tree().create_timer(0.14).timeout
	assert_false(h0_bar.visible, "HP bar should auto-hide once healed to 100% and delta completes.")

	# Shield on full-HP unit reveals HP bar
	var shield_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("shield")
	h_toks[0].get_unit().apply_status(shield_def, 2, 50, h_toks[0].get_unit().uid)
	battle_stage.get_engine().state_changed.emit()
	await get_tree().process_frame
	assert_true(h0_bar.visible, "Full-HP hero with shield must show HP bar.")

	# 3. Stepping turns activates turn ring on actor and highlights matching PartyUnitCard for heroes
	var saw_hero_highlight: bool = false
	var saw_any_actor_highlight: bool = false
	for _s: int in range(8):
		var ev: CombatActionEvent = battle_stage.step_battle_turn()
		await get_tree().process_frame
		if ev == null:
			break
		if ev.kind == CombatActionEvent.Kind.PASSIVE_TRIGGER or ev.kind == CombatActionEvent.Kind.BATTLE_ENDED:
			continue
		saw_any_actor_highlight = true
		var arena_node: BattleArenaView = battle_stage.get_node("%ArenaPanel") as BattleArenaView
		assert_eq(arena_node.get_active_actor_uid(), ev.actor_uid)
		var actor_unit: CombatUnit = battle_stage.get_engine().get_unit_by_uid(ev.actor_uid)
		if actor_unit != null and actor_unit.is_hero:
			var active_card: PartyUnitCard = party_bar.get_card_for_character(actor_unit.character)
			assert_not_null(active_card)
			assert_true(active_card.is_active_turn_highlighted())
			saw_hero_highlight = true
			break
	assert_true(saw_any_actor_highlight)
	assert_true(saw_hero_highlight)

	var saw_hero_gauge: bool = false
	for h_tok: BattleUnitToken in battle_stage.get_hero_tokens():
		if h_tok.get_unit() != null and h_tok.get_unit().is_alive() and h_tok.get_unit().action_gauge > 0.0:
			assert_true((h_tok.get_node("%GaugeBar") as ProgressBar).visible, "Hero with action_gauge > 0 must show battlefield GaugeBar.")
			assert_true(h_tok.has_visible_hud())
			saw_hero_gauge = true
	assert_true(saw_hero_gauge, "Expected at least one hero with positive action gauge during battle.")

	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_eq((battle_stage.get_node("%ArenaPanel") as BattleArenaView).get_active_actor_uid(), "")
	assert_null(party_bar.get_active_character())
	for c: PartyUnitCard in party_bar.get_cards():
		if c != null:
			assert_false(c.is_active_turn_highlighted())

	# 4. Boss Stage 1-10: scaled boss sprite places #1 cleanly above crown and clamped inside arena
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame
	var boss_tok: BattleUnitToken = null
	var minion_tok: BattleUnitToken = null
	for tok: BattleUnitToken in battle_stage.get_enemy_tokens():
		if tok.get_unit() != null and tok.get_unit().is_boss:
			boss_tok = tok
		elif tok.get_unit() != null and minion_tok == null:
			minion_tok = tok
	assert_not_null(boss_tok)
	assert_not_null(minion_tok)
	var boss_hud: Control = boss_tok.get_node("%TopHudContainer") as Control
	var minion_hud: Control = minion_tok.get_node("%TopHudContainer") as Control
	assert_lt(boss_hud.position.y, 0.0, "Boss #1 badge must sit above scaled sprite crown.")
	assert_lt(boss_hud.position.y, minion_hud.position.y, "Boss HUD must sit higher than shorter slime HUD.")
	assert_gte(boss_tok.get_hud_arena_rect().position.y, 4.0, "Boss HUD must remain clamped inside arena top bound.")


func test_entry_animation_modes_zap_debounce_and_flee() -> void:
	var team: Team = Team.new([
		Member.new(Character.new("ent_h0", "Ari", 200, "", 0, "knight"), true, 0, Vector2(0.8, 0.5)),
	])
	var inv: Inventory = Inventory.new()
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var progress: WorldMapProgress = WorldMapProgress.new()
	progress.mark_stage_cleared("map_whispering_woods", 3)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	battle_stage.size = Vector2(1080.0, 960.0)
	add_child_autofree(battle_stage)
	battle_stage.bind_services(null, null, null, team, inv, reg, progress)
	await get_tree().process_frame

	# 1. BOTH_SIDES immediate entry: heroes and enemies enter with HUD hidden until landing
	battle_stage.load_stage_preview("map_whispering_woods", 1, BattleArenaView.EntryMode.BOTH_SIDES, false)
	await get_tree().process_frame
	assert_true(battle_stage.is_entry_in_progress())
	assert_false(battle_stage.is_entry_debounce_pending())
	assert_true(battle_stage.get_hero_tokens()[0].is_entering())
	assert_true(battle_stage.get_enemy_tokens()[0].is_entering())
	assert_false(battle_stage.get_enemy_tokens()[0].has_visible_hud())

	for _i: int in range(15):
		battle_stage._process(0.06)
	assert_false(battle_stage.is_entry_in_progress())
	assert_false(battle_stage.get_hero_tokens()[0].is_entering())
	assert_false(battle_stage.get_enemy_tokens()[0].is_entering())
	assert_true(battle_stage.get_enemy_tokens()[0].has_visible_hud())

	# 2. Prev/Next zap debounce: rapid taps defer spawn until delay expires, then spawn final stage
	var next_btn: Button = battle_stage.get_node("%NextStageButton") as Button
	next_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(battle_stage.is_entry_debounce_pending())
	assert_eq(battle_stage.get_hero_tokens().size(), 0)
	battle_stage._process(0.15)
	assert_true(battle_stage.is_entry_debounce_pending())
	next_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(battle_stage.get_engine().encounter.stage_number, 3)
	battle_stage._process(0.20)
	assert_true(battle_stage.is_entry_debounce_pending())
	battle_stage._process(0.15)
	assert_false(battle_stage.is_entry_debounce_pending())
	assert_true(battle_stage.is_entry_in_progress())
	assert_eq(battle_stage.get_enemy_tokens().size(), battle_stage.get_engine().enemies.size())
	battle_stage.finish_entry_immediate()
	assert_false(battle_stage.is_entry_in_progress())

	# 3. Retry (Option A): ENEMIES_ONLY - heroes stay ready, enemies leap in, timer/turns wait until landing
	battle_stage.start_battle("map_whispering_woods", 1, BattleArenaView.EntryMode.ENEMIES_ONLY)
	await get_tree().process_frame
	assert_true(battle_stage.is_running())
	assert_true(battle_stage.is_entry_in_progress())
	assert_false(battle_stage.get_hero_tokens()[0].is_entering())
	assert_true(battle_stage.get_enemy_tokens()[0].is_entering())
	battle_stage._process(0.10)
	assert_eq(battle_stage.get_elapsed_battle_time(), 0.0, "Battle timer must wait during enemy entry.")
	assert_eq(battle_stage.get_engine().turn_number, 0, "Turns must wait during enemy entry.")
	for _i: int in range(15):
		battle_stage._process(0.06)
	assert_false(battle_stage.is_entry_in_progress())
	assert_gt(battle_stage.get_elapsed_battle_time(), 0.0)

	# 4. Flee resets with EntryMode.NONE (no entry animation)
	battle_stage.flee_battle()
	await get_tree().process_frame
	assert_false(battle_stage.is_entry_in_progress())
	assert_false(battle_stage.is_entry_debounce_pending())
	assert_false(battle_stage.get_hero_tokens()[0].is_entering())
	assert_false(battle_stage.get_enemy_tokens()[0].is_entering())


func test_battle_speed_persists_across_stage_view_instances() -> void:
	var speed_db: String = "user://test_battle_speed_persist.db"
	DatabaseService.remove_database_files(speed_db)
	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(speed_db, audio_a, haptics_a)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)

	var stage_a: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	stage_a.set_app_settings(settings_a)
	add_child_autofree(stage_a)
	await get_tree().process_frame
	assert_almost_eq(stage_a.get_speed_multiplier(), 1.0, 0.01)

	var speed_btn_a: Button = stage_a.get_node("%SpeedButton") as Button
	speed_btn_a.pressed.emit()
	speed_btn_a.pressed.emit()
	assert_almost_eq(stage_a.get_speed_multiplier(), 2.0, 0.01)
	assert_almost_eq(settings_a.get_battle_speed_multiplier(), 2.0, 0.01)

	# Simulate app restart with fresh AppSettingsService + BattleStageView
	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(speed_db, audio_b, haptics_b)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)

	var stage_b: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	stage_b.set_app_settings(settings_b)
	add_child_autofree(stage_b)
	await get_tree().process_frame
	assert_almost_eq(stage_b.get_speed_multiplier(), 2.0, 0.01)
	assert_eq((stage_b.get_node("%SpeedButton") as Button).text, "x2")

	DatabaseService.remove_database_files(speed_db)


func test_battle_outcome_hero_rows_render_rarity_sigil_backdrop_within_bounds() -> void:
	var rarity_types: Array[ItemEnums.RarityType] = ItemEnums.all_rarity_types()
	assert_eq(rarity_types.size(), 6)
	var participants: Array[Dictionary] = []
	for i: int in range(rarity_types.size()):
		var r_type: ItemEnums.RarityType = rarity_types[i]
		var ch: Character = Character.new("sigil_bo_%d" % i, "Hero%d" % i, ExpTable.get_xp_for_level(10) + 120, "", 0, "knight", null, null, {}, [], {}, Rarity.get_default(r_type))
		participants.append({
			"character": ch,
			"exp_gained": 120,
			"exp_before": ExpTable.get_xp_for_level(10),
			"level_before": 10,
			"level_after": 10,
			"skill_exp_gained": 25,
			"skill_deltas": [],
		})
	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 5,
		"exp_awarded": 120,
		"aurum_awarded": 100,
		"granted_stacks": [],
	})
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1050.0, 1550.0)
	host.size = Vector2(1050.0, 1550.0)
	add_child_autofree(host)
	var outcome_view: BattleOutcomeDialogView = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn").instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, participants)
	await get_tree().process_frame
	await get_tree().process_frame

	var rows: Array[PanelContainer] = outcome_view.get_hero_rows()
	assert_eq(rows.size(), 6)
	var seen_mats: Array[Material] = []
	for i: int in range(rows.size()):
		var r_type: ItemEnums.RarityType = rarity_types[i]
		var expected_pal: MemberCardPalette = MemberCardPalette.for_rarity_type(r_type, true)
		var portrait_clip: PanelContainer = rows[i].find_child("HeroPortraitClip", true, false) as PanelContainer
		assert_not_null(portrait_clip)
		assert_eq(portrait_clip.size, BattleOutcomeDialogView.HERO_PORTRAIT_CLIP_SIZE)
		assert_true(portrait_clip.clip_contents)
		assert_eq(portrait_clip.clip_children, CanvasItem.CLIP_CHILDREN_AND_DRAW)
		var style: StyleBoxFlat = portrait_clip.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_not_null(style)
		assert_eq(style.border_color, RarityColorMapper.map_type(r_type, 1.0))
		assert_eq(style.bg_color.a, 1.0)
		assert_eq(style.content_margin_left, float(BattleOutcomeDialogView.HERO_PORTRAIT_BORDER_WIDTH))

		var backdrop: ColorRect = portrait_clip.get_node_or_null("MagicCircleBackdrop") as ColorRect
		var visuals_layer: Control = portrait_clip.get_node_or_null("HeroVisualsLayer") as Control
		assert_not_null(backdrop)
		assert_not_null(visuals_layer)
		assert_lt(backdrop.get_index(), visuals_layer.get_index())
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE)

		var mat: ShaderMaterial = backdrop.material as ShaderMaterial
		assert_not_null(mat)
		assert_not_null(mat.shader)
		assert_eq(mat.shader.resource_path, "res://assets/shaders/member_card_backdrop.gdshader")
		assert_false(seen_mats.has(mat))
		seen_mats.append(mat)
		assert_almost_eq(float(mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
		assert_almost_eq(float(mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
		assert_eq(int(mat.get_shader_parameter(&"sigil_points")), expected_pal.sigil_points)
		assert_eq(mat.get_shader_parameter(&"sigil_color") as Color, expected_pal.sigil_color)

	var loot_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_gt(loot_slots.size(), 0)
	for slot_btn: SlotButtonView in loot_slots:
		assert_eq(slot_btn.size, BattleOutcomeDialogView.LOOT_SLOT_SIZE)
		assert_eq(slot_btn.size, BattleOutcomeDialogView.HERO_PORTRAIT_CLIP_SIZE)

	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)





