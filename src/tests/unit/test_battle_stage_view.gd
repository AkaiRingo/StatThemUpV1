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
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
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


func test_battle_stage_victory_settles_loot_and_opens_reward_dialog() -> void:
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

	var loot_btn: Button = battle_stage.get_node("%ViewLootButton") as Button
	assert_true(loot_btn.visible)
	loot_btn.pressed.emit()
	await get_tree().process_frame

	var dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(dlg)
	assert_true(dlg.get_content_container().get_child(0) is RewardView)
	local_dialogs.close_all()
	await get_tree().process_frame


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
	assert_false(demo_container.visible)
	assert_false(battle_stage.is_running(), "main.tscn must stay in preview mode until user starts or launches from Map.")
	assert_eq(party_bar.get_index(), bottom_nav.get_index() - 1)
	assert_eq(battle_stage.get_hero_tokens().size(), GameState.get_team().active_member_count)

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
