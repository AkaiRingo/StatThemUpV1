extends GutTest

## UI & integration tests for BattleStageView, BattleUnitToken, PartyBarView combat sync,
## Boss HP bar, RewardView loot opening, WorldMapView battle launch, and main.tscn integration.

const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const PARTY_BAR_SCENE: PackedScene = preload("res://scenes/ui/components/party_bar_view.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_DB: String = "user://test_battle_stage.db"


func before_each() -> void:
	_remove_test_db()
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	_remove_test_db()


func _remove_test_db() -> void:
	for suffix: String in ["", "-wal", "-shm"]:
		var p: String = "%s%s" % [TEST_DB, suffix]
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func test_battle_stage_syncs_party_bar_skill_reserve_boss_bar_and_controls() -> void:
	var m0: Member = Member.new(Character.new("b0", "Mona", 800, "", 0, "knight"), true, 0)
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
	assert_eq(battle_stage.get_enemy_tokens().size(), 3)
	assert_false((battle_stage.get_node("%BossHpContainer") as Control).visible)
	assert_false(battle_stage.is_running())

	# Toggle AUTO off and click Skill 2 on PartyUnitCard 0 -> shows Reserved highlight & banner
	var auto_btn: Button = battle_stage.get_node("%AutoButton") as Button
	auto_btn.button_pressed = false
	await get_tree().process_frame
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	card0.get_skill_button(2).pressed.emit()
	await get_tree().process_frame

	var mona_unit: CombatUnit = battle_stage.get_engine().get_hero_unit_for_character(m0.character)
	assert_not_null(mona_unit)
	assert_true(mona_unit.reserved_is_manual)
	assert_eq(mona_unit.reserved_skill_slot, 2)
	var skill2_slot: PanelContainer = card0.get_skill_slot_node(2)
	assert_true((skill2_slot.get_node("SlotContent/ReservedHighlight") as Panel).visible)
	assert_true((skill2_slot.get_node("SlotContent/ReservedBanner") as PanelContainer).visible)

	# Speed button cycles 1.0 -> 1.5 -> 2.0 -> 1.0
	var speed_btn: Button = battle_stage.get_node("%SpeedButton") as Button
	assert_almost_eq(battle_stage.get_speed_multiplier(), 1.0, 0.01)
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 1.5, 0.01)
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 2.0, 0.01)
	speed_btn.pressed.emit()
	assert_almost_eq(battle_stage.get_speed_multiplier(), 1.0, 0.01)

	# Boss stage shows Boss HP bar and boss token
	battle_stage.load_stage_preview("map_whispering_woods", 10)
	await get_tree().process_frame
	assert_true((battle_stage.get_node("%BossHpContainer") as Control).visible)
	var boss_bar: ProgressBar = battle_stage.get_node("%BossHpBar") as ProgressBar
	assert_gt(boss_bar.max_value, 100.0)
	assert_eq((battle_stage.get_node("%BossNameLabel") as Label).text, EnemyDefinition.get_by_id("boss_briar_warlord").get_localized_name())

	# Step deterministic turns -> updates Action Gauge, combat log, and Boss HP / PartyBar vitals
	for _i: int in range(6):
		battle_stage.step_battle_turn()
	await get_tree().process_frame
	assert_false((battle_stage.get_node("%CombatLogLabel") as Label).text.is_empty())
	assert_gt(battle_stage.get_engine().turn_number, 0)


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
	assert_true((battle_stage.get_node("%OutcomeOverlay") as Control).visible)
	assert_null(battle_stage.get_node_or_null("%ViewLootButton"))

	var loot_grid: ItemGridView = battle_stage.get_node("%OutcomeLootGrid") as ItemGridView
	assert_not_null(loot_grid)
	assert_true(loot_grid.visible)
	var slots: Array[SlotButtonView] = loot_grid.get_slots()
	assert_gt(slots.size(), 0)
	assert_eq(slots.size(), finished_results[0].granted_stacks.size())
	assert_eq(slots[0].get_data(), finished_results[0].granted_stacks[0])

	slots[0].pressed.emit()
	await get_tree().process_frame

	var dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(dlg)
	assert_true(dlg.get_content_container().get_child(0) is ItemStackDetailView)
	local_dialogs.close_all()
	await get_tree().process_frame

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((battle_stage.get_node("%OutcomeTitleLabel") as Label).text, "Sieg!")
	assert_eq((loot_grid.get_node("%HeadingLabel") as Label).text, "Beute")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	battle_stage.start_battle()
	await get_tree().process_frame
	assert_false((battle_stage.get_node("%OutcomeOverlay") as Control).visible)
	assert_false(loot_grid.visible)
	battle_stage.pause_battle()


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
	assert_eq(party_bar.get_index(), bottom_nav.get_index() - 1)
	assert_eq(battle_stage.get_hero_tokens().size(), GameState.get_team().active_member_count)

	var arena_panel: Control = battle_stage.get_node("%ArenaPanel") as Control
	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_not_null(meter)
	assert_true(meter.visible)
	assert_lt(arena_panel.size.y, battle_stage.size.y)
	assert_gt(meter.global_position.y, arena_panel.global_position.y)
	assert_lt(meter.global_position.y, party_bar.global_position.y)

	# Opening WorldMap and pressing Battle starts Combat cleanly and closes dialog
	var map_dlg: DialogView = bottom_nav.open_map()
	await get_tree().process_frame
	assert_not_null(map_dlg)
	var map_view: WorldMapView = map_dlg.get_content_container().get_child(0) as WorldMapView
	assert_not_null(map_view)
	(map_view.get_node("%BattleButton") as Button).pressed.emit()
	await get_tree().process_frame

	assert_eq(Dialogs.get_stack_count(), 0)
	assert_true(battle_stage.is_running())
	battle_stage.pause_battle()
	assert_false(battle_stage.is_running())

	# Skill press on PartyBar delegates directly to BattleStageView
	var auto_btn: Button = battle_stage.get_node("%AutoButton") as Button
	auto_btn.button_pressed = false
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	card0.get_skill_button(1).pressed.emit()
	var unit0: CombatUnit = battle_stage.get_engine().get_hero_unit_for_character(card0.get_character())
	assert_true(unit0.reserved_is_manual)
	assert_eq(unit0.reserved_skill_slot, 1)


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

	var auto_btn: Button = battle_stage.get_node("%AutoButton") as Button
	var stage_title: Label = battle_stage.get_node("%StageTitleLabel") as Label
	var combat_log: Label = battle_stage.get_node("%CombatLogLabel") as Label
	var btn_font_sz: int = auto_btn.get_theme_font_size(&"font_size")
	assert_gte(btn_font_sz, 48)
	assert_gte(stage_title.get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte(combat_log.get_theme_font_size(&"font_size"), btn_font_sz)

	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	assert_gte((meter.get_node("%TitleLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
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
	assert_gte((hero_tokens[0].get_node("%NameLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)

	var party_bar: PartyBarView = main_inst.get_node("%PartyBar") as PartyBarView
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	assert_not_null(card0)
	assert_gte((card0.get_node("%NameLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((card0.get_node("%LevelLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((card0.get_node("%ManaLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
	assert_gte((card0.get_node("%HpLabel") as Label).get_theme_font_size(&"font_size"), btn_font_sz)
