extends GutTest

## Unit & integration tests for Milestone 3: LibraryView (Tab A Skill Reset / 80% Mastery Essence
## & Tab B deterministic 3-to-1 Rune Fusion), MasteryInvestDialogView, SkillDetailView essence
## investment button, GameConfiguration tuning overrides, and SQLite v13->v14 persistence.

const LIBRARY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_view.tscn")
const SKILL_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")
const CITY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/city_view.tscn")
const TEST_DB: String = "user://test_library_mastery_fusion_m3.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	SkillModifierResolver.clear_cache()
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	SkillModifierResolver.clear_cache()
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func _make_registry() -> ItemRegistry:
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _make_rune(reg: ItemRegistry, rune_id: String, rarity_type: ItemEnums.RarityType) -> RuneItem:
	return reg.create_item_from_record(GameConfig.generate_id(), rune_id, rarity_type, {}) as RuneItem


func test_game_configuration_library_tuning_overrides() -> void:
	assert_almost_eq(GameConfiguration.get_skill_reset_refund_ratio(), 0.80, 0.0001)
	assert_almost_eq(GameConfiguration.get_skill_reset_aurum_per_exp(), 0.25, 0.0001)
	assert_eq(GameConfiguration.get_skill_reset_min_aurum_cost(), 50)
	assert_eq(GameConfiguration.get_rune_fusion_required_count(), 3)
	assert_eq(GameConfiguration.get_rune_fusion_aurum_cost(ItemEnums.RarityType.COMMON), 100)
	assert_eq(GameConfiguration.get_rune_fusion_aurum_cost(ItemEnums.RarityType.UNCOMMON), 300)
	assert_eq(GameConfiguration.get_rune_fusion_aurum_cost(ItemEnums.RarityType.RARE), 900)
	assert_eq(GameConfiguration.get_rune_fusion_aurum_cost(ItemEnums.RarityType.EPIC), 2500)
	assert_eq(GameConfiguration.get_rune_fusion_aurum_cost(ItemEnums.RarityType.LEGENDARY), 7500)
	assert_eq(GameConfiguration.get_rune_fusion_aurum_cost(ItemEnums.RarityType.MYTHIC), -1)

	var cfg: GameConfiguration = GameConfiguration.new()
	cfg.skill_reset_refund_ratio = 0.50
	cfg.skill_reset_aurum_per_exp = 0.10
	cfg.skill_reset_min_aurum_cost = 120
	cfg.rune_fusion_required_count = 4
	cfg.rune_fusion_cost_common_to_uncommon = 250
	GameConfiguration.set_active(cfg)

	assert_eq(SkillMasteryService.compute_extracted_exp(1000), 500)
	assert_eq(SkillMasteryService.compute_reset_aurum_cost(500), 120)
	assert_eq(SkillMasteryService.compute_reset_aurum_cost(5000), 500)
	assert_eq(RuneFusionService.get_required_count(), 4)
	assert_eq(RuneFusionService.get_aurum_cost_per_fusion(ItemEnums.RarityType.COMMON), 250)


func test_skill_mastery_reset_guards_rune_return_and_capped_investment() -> void:
	var reg: ItemRegistry = _make_registry()
	var might_def: RuneDefinition = reg.get_definition("rune_might") as RuneDefinition
	var precision_def: RuneDefinition = reg.get_definition("rune_precision") as RuneDefinition
	var mage: Character = Character.new("m3_mage", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 3000}) # Lv 5 -> 2 slots
	var knight: Character = Character.new("m3_knight", "Mona", 0, "", 0, "knight", null, null, {}, [], {}, null, {"knight_shield_bash": 16800}) # 200 below Lv 10 max
	var acct: AccountState = AccountState.new(0)
	var inv: Inventory = Inventory.new(1, Wallet.new(100), [], "inv_m3_reset")

	# 1. Lv 1 (0 EXP) cannot be reset
	var min_res: DomainResult = SkillMasteryService.try_reset_skill(mage, "mage_frost_nova", inv, acct, reg)
	assert_true(min_res.is_failure())
	assert_eq(min_res.error_code, SkillMasteryService.ERROR_NOTHING_TO_EXTRACT)

	# 2. Insufficient Aurum blocks reset (3000 * 0.8 = 2400 extracted, cost = 600)
	assert_eq(SkillMasteryService.compute_extracted_exp(3000), 2400)
	assert_eq(SkillMasteryService.compute_reset_aurum_cost(2400), 600)
	var poor_res: DomainResult = SkillMasteryService.try_reset_skill(mage, "mage_fireball", inv, acct, reg)
	assert_true(poor_res.is_failure())
	assert_eq(poor_res.error_code, SkillMasteryService.ERROR_INSUFFICIENT_AURUM)
	assert_eq(mage.get_skill_experience("mage_fireball"), 3000)

	# 3. Socket 2 distinct runes into a 1-slot full inventory -> blocked BEFORE touching Aurum or skill!
	inv.wallet.try_add_aurum(1000) # now 1100
	assert_true(mage.set_socketed_rune("mage_fireball", 0, might_def, ItemEnums.RarityType.COMMON).is_success)
	assert_true(mage.set_socketed_rune("mage_fireball", 1, precision_def, ItemEnums.RarityType.RARE).is_success)
	var apple: Item = reg.create_item_from_record("m3_app", "mat_apple", ItemEnums.RarityType.COMMON, {})
	inv.try_add_item(ItemQuantityPair.new(apple, 1))
	var full_res: DomainResult = SkillMasteryService.try_reset_skill(mage, "mage_fireball", inv, acct, reg)
	assert_true(full_res.is_failure())
	assert_eq(full_res.error_code, SkillMasteryService.ERROR_INVENTORY_FULL)
	assert_eq(mage.get_skill_experience("mage_fireball"), 3000)
	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 2)
	assert_eq(inv.wallet.aurum, 1100)
	assert_eq(acct.mastery_exp_pool, 0)

	# 4. Expand inventory so both runes stack/fit (even with 1/2 slots filled by matching rune stack) -> succeeds!
	inv.size = 2
	inv.stacks.clear()
	inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON), 1))
	inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_precision", ItemEnums.RarityType.RARE), 1))
	# Inventory is 2/2 FULL, but BOTH socketed runes stack onto existing stacks!
	var ok_res: DomainResult = SkillMasteryService.try_reset_skill(mage, "mage_fireball", inv, acct, reg)
	assert_true(ok_res.is_success)
	assert_eq(mage.get_skill_experience("mage_fireball"), 0)
	assert_eq(mage.get_skill_level("mage_fireball"), 1)
	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 0)
	assert_eq(inv.wallet.aurum, 500)
	assert_eq(acct.mastery_exp_pool, 2400)
	assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_might", ItemEnums.RarityType.COMMON), 2)
	assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_precision", ItemEnums.RarityType.RARE), 2)

	# 5. Invest into another hero's skill capped at Lv 10 (only 200 consumed, 2200 preserved!)
	var invest_res: DomainResult = SkillMasteryService.try_invest_mastery(knight, "knight_shield_bash", 9999, acct)
	assert_true(invest_res.is_success)
	var payload: Dictionary = invest_res.value as Dictionary
	assert_eq(int(payload["invested_exp"]), 200)
	assert_eq(knight.get_skill_experience("knight_shield_bash"), 17000)
	assert_eq(knight.get_skill_level("knight_shield_bash"), 10)
	assert_eq(acct.mastery_exp_pool, 2200)

	# Already max fails cleanly
	var max_fail: DomainResult = SkillMasteryService.try_invest_mastery(knight, "knight_shield_bash", 100, acct)
	assert_true(max_fail.is_failure())
	assert_eq(max_fail.error_code, SkillMasteryService.ERROR_SKILL_ALREADY_MAX)

	# Invest into mage's Lv 1 skill crossing Lv 2 unlocks slot 1
	var unlock_res: DomainResult = SkillMasteryService.try_invest_mastery(mage, "mage_frost_nova", 500, acct)
	assert_true(unlock_res.is_success)
	assert_eq(int((unlock_res.value as Dictionary)["level_after"]), 2)
	assert_eq(int((unlock_res.value as Dictionary)["newly_unlocked_slots"]), 1)
	assert_eq(acct.mastery_exp_pool, 1700)


func test_rune_fusion_all_tiers_guards_socket_protection_full_inv_and_discovery() -> void:
	var reg: ItemRegistry = _make_registry()
	var prog: WorldMapProgress = WorldMapProgress.new()
	var expected_costs: Array[int] = [100, 300, 900, 2500, 7500]
	var inv: Inventory = Inventory.new(10, Wallet.new(20000), [], "inv_m3_fusion")

	# 1. Fuse all 5 tiers: Common -> Uncommon -> Rare -> Epic -> Legendary -> Mythic
	var cur_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
	for i: int in range(5):
		inv.stacks.clear()
		inv.wallet.try_remove_aurum(inv.wallet.aurum)
		inv.wallet.try_add_aurum(expected_costs[i])
		inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_ember", cur_rarity), 3))
		var res: DomainResult = RuneFusionService.try_fuse_runes(inv, "rune_ember", cur_rarity, 1, reg, prog)
		assert_true(res.is_success, "Fusion tier %d failed: %s" % [i, res.error_message])
		var next_r: ItemEnums.RarityType = (int(cur_rarity) + 1) as ItemEnums.RarityType
		assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_ember", cur_rarity), 0)
		assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_ember", next_r), 1)
		assert_eq(inv.wallet.aurum, 0)
		assert_true(prog.is_rune_discovered("rune_ember"))
		cur_rarity = next_r

	# Mythic cannot be upgraded further
	inv.wallet.try_add_aurum(10000)
	inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_ember", ItemEnums.RarityType.MYTHIC), 3))
	var mythic_res: DomainResult = RuneFusionService.try_fuse_runes(inv, "rune_ember", ItemEnums.RarityType.MYTHIC, 1, reg)
	assert_true(mythic_res.is_failure())
	assert_eq(mythic_res.error_code, RuneFusionService.ERROR_MAX_RARITY)

	# 2. Socketed runes are NEVER consumed by fusion
	inv.stacks.clear()
	var mage: Character = Character.new("m3_prot", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 600})
	mage.set_socketed_rune("mage_fireball", 0, reg.get_definition("rune_might") as RuneDefinition, ItemEnums.RarityType.COMMON)
	inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON), 2))
	var sock_fail: DomainResult = RuneFusionService.try_fuse_runes(inv, "rune_might", ItemEnums.RarityType.COMMON, 1, reg)
	assert_true(sock_fail.is_failure())
	assert_eq(sock_fail.error_code, RuneFusionService.ERROR_INSUFFICIENT_RUNES)
	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 1)

	# 3. Batch fusion (9 Common -> 3 Uncommon in one step)
	inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON), 7)) # total 9
	var before_aurum: int = inv.wallet.aurum
	var batch_res: DomainResult = RuneFusionService.try_fuse_runes(inv, "rune_might", ItemEnums.RarityType.COMMON, 3, reg)
	assert_true(batch_res.is_success)
	assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_might", ItemEnums.RarityType.COMMON), 0)
	assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_might", ItemEnums.RarityType.UNCOMMON), 3)
	assert_eq(inv.wallet.aurum, before_aurum - 300)

	# 4. Full-inventory edge cases
	var tight_inv: Inventory = Inventory.new(1, Wallet.new(500), [], "inv_tight_1")
	tight_inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_focus", ItemEnums.RarityType.COMMON), 3))
	assert_true(RuneFusionService.try_fuse_runes(tight_inv, "rune_focus", ItemEnums.RarityType.COMMON, 1, reg).is_success, "3->1 at 1/1 frees source slot")

	var tight_inv_2: Inventory = Inventory.new(1, Wallet.new(500), [], "inv_tight_2")
	tight_inv_2.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_focus", ItemEnums.RarityType.COMMON), 4))
	var overflow_res: DomainResult = RuneFusionService.try_fuse_runes(tight_inv_2, "rune_focus", ItemEnums.RarityType.COMMON, 1, reg)
	assert_true(overflow_res.is_failure())
	assert_eq(overflow_res.error_code, RuneFusionService.ERROR_INVENTORY_FULL)
	assert_eq(tight_inv_2.wallet.aurum, 500)

	var tight_inv_3: Inventory = Inventory.new(2, Wallet.new(500), [], "inv_tight_3")
	tight_inv_3.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_focus", ItemEnums.RarityType.COMMON), 4))
	tight_inv_3.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_focus", ItemEnums.RarityType.UNCOMMON), 1))
	assert_true(RuneFusionService.try_fuse_runes(tight_inv_3, "rune_focus", ItemEnums.RarityType.COMMON, 1, reg).is_success, "4+1 at 2/2 stacks onto existing target stack")
	assert_eq(RuneFusionService.get_inventory_rune_count(tight_inv_3, "rune_focus", ItemEnums.RarityType.COMMON), 1)
	assert_eq(RuneFusionService.get_inventory_rune_count(tight_inv_3, "rune_focus", ItemEnums.RarityType.UNCOMMON), 2)


func test_sqlite_v13_to_v14_migration_autosave_roundtrip_and_reset() -> void:
	var reg: ItemRegistry = _make_registry()
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(13), "Opening DB at v13 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 13)
	assert_eq(db.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'account_state';").size(), 0)
	db.close()

	assert_true(db.open(14), "Upgrading DB to v14 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 14)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 14)
	assert_eq(db.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'account_state';").size(), 1)
	db.close()

	DatabaseService.remove_database_files(TEST_DB)
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, reg, "m3_inv", null, "m3_team")
	add_child_autofree(gs_a)
	assert_eq(gs_a.get_account_state().mastery_exp_pool, 0)
	assert_true(gs_a.get_account_state().add_mastery_exp(2400).is_success)
	assert_false(gs_a.is_account_dirty())

	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, reg, "m3_inv", null, "m3_team")
	add_child_autofree(gs_b)
	assert_eq(gs_b.get_account_state().mastery_exp_pool, 2400)

	assert_true(gs_b.reset_game_state())
	assert_eq(gs_b.get_account_state().mastery_exp_pool, 0)


func test_ui_library_tabs_reset_invest_fusion_and_skill_detail_invest_en_de() -> void:
	var reg: ItemRegistry = _make_registry()
	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1800.0)
	host.size = Vector2(1040.0, 1800.0)
	add_child_autofree(host)

	var prev_sim: bool = SafeAreaContainer.is_desktop_simulation_enabled()
	var prev_insets: Vector4i = SafeAreaContainer.get_desktop_simulation_insets()
	SafeAreaContainer.set_desktop_simulation(true, Vector4i(0, 140, 0, 84), get_tree())

	var mage: Character = Character.new(
		"ui_m3_mage", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null,
		{"mage_fireball": 3000}, {}, [], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	) # Lv 5
	var knight: Character = Character.new("ui_m3_knight", "Bram", 0, "", 2, "knight")
	var ranger: Character = Character.new(
		"ui_m3_ranger", "Felix", 0, "", 2, "ranger", null, null, {}, [], {}, null,
		{}, {}, [], ["ranger_quick_shot"]
	)
	var team: Team = Team.new([Member.new(knight, false, -1), Member.new(ranger, false, -1), Member.new(mage, true, 0)], "ui_m3_team")
	var inv: Inventory = Inventory.new(12, Wallet.new(5000), [], "ui_m3_inv")
	var acct: AccountState = AccountState.new(0, "ui_m3_acct")
	var prog: WorldMapProgress = WorldMapProgress.new()
	inv.try_add_item(ItemQuantityPair.new(_make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON), 9))

	var lib_view: LibraryView = LIBRARY_VIEW_SCENE.instantiate() as LibraryView
	lib_view.set_services(local_dialogs, team, inv, acct, reg, prog, local_toasts)
	var lib_dlg: DialogView = local_dialogs.open(lib_view, false)
	await get_tree().process_frame
	await get_tree().process_frame

	# 0. Verify bottom 4-tab bar ordering, safe-area fit, and feature-unlock gating
	var tab_row: HBoxContainer = lib_view.get_tab_row()
	var tab_buttons: Array[String] = []
	for child: Node in tab_row.get_children():
		tab_buttons.append(child.name)
	assert_eq(tab_buttons, ["ResearchTabButton", "SkillResetTabButton", "RuneFusionTabButton", "SkillTreeResetTabButton"])
	assert_gt(tab_row.global_position.y, (lib_view.get_node("%ResearchTab") as Control).global_position.y)
	assert_eq((lib_view.get_node("%SkillResetMembersContainer") as GridContainer).columns, 4)
	assert_eq((lib_view.get_node("%TreeResetMembersContainer") as GridContainer).columns, 4)
	assert_eq(lib_view.get_active_tab(), LibraryView.TAB_RESEARCH)
	assert_true(lib_view.get_research_tab_button().visible)
	assert_false(lib_view.get_skill_reset_tab_button().visible)
	assert_false(lib_view.get_rune_fusion_tab_button().visible)
	assert_false(lib_view.get_skill_tree_reset_tab_button().visible)
	assert_true(lib_view.get_skill_reset_tab_button().disabled)
	assert_true(lib_view.get_rune_fusion_tab_button().disabled)
	assert_true(lib_view.get_skill_tree_reset_tab_button().disabled)
	lib_view.select_tab(LibraryView.TAB_SKILL_RESET)
	assert_eq(lib_view.get_active_tab(), LibraryView.TAB_RESEARCH)

	# Research tab uses SkillTreeDialogView-style icon-only nodes (no inline detail panel, no node name labels)
	assert_null(lib_view.get_node_or_null("%ResearchNodeDetailPanel"))
	for rn_id: String in ["lib_unlock_runes", "lib_unlock_skill_reset", "lib_unlock_tree_reset"]:
		var rn_btn: Button = lib_view.get_research_node_button(rn_id)
		assert_not_null(rn_btn)
		assert_eq(rn_btn.text, "")
		for child: Node in rn_btn.get_children():
			assert_false(child is Label)
	for child: Node in (lib_view.get_node("%ResearchNodesLayer") as Node).get_children():
		assert_false(child is Label)

	# Unlock Runes -> Skill Reset -> Tree Reset via stacked LibraryNodeDetailDialogView + AurumButton
	var runes_btn: Button = lib_view.get_research_node_button("lib_unlock_runes")
	runes_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(lib_dlg.visible)
	var runes_detail: LibraryNodeDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryNodeDetailDialogView
	assert_not_null(runes_detail)
	assert_eq(runes_detail.get_unlock_button().get_aurum_cost(), 100)
	assert_true(runes_detail.get_unlock_button().get_aurum_icon().visible)
	assert_false(runes_detail.get_unlock_button().disabled)
	runes_detail.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_RUNES))
	assert_true(lib_view.get_rune_fusion_tab_button().visible)
	assert_false(lib_view.get_rune_fusion_tab_button().disabled)
	assert_false(lib_view.get_skill_reset_tab_button().visible)
	assert_true(lib_view.get_skill_reset_tab_button().disabled)
	assert_false(lib_view.get_skill_tree_reset_tab_button().visible)
	assert_true(lib_view.get_skill_tree_reset_tab_button().disabled)
	assert_eq(inv.wallet.aurum, 4900)

	lib_view.get_research_node_button("lib_unlock_skill_reset").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var skill_detail: LibraryNodeDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryNodeDetailDialogView
	assert_not_null(skill_detail)
	assert_eq(skill_detail.get_unlock_button().get_aurum_cost(), 250)
	skill_detail.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_SKILL_RESET))
	assert_true(lib_view.get_skill_reset_tab_button().visible)
	assert_false(lib_view.get_skill_reset_tab_button().disabled)
	assert_false(lib_view.get_skill_tree_reset_tab_button().visible)
	assert_true(lib_view.get_skill_tree_reset_tab_button().disabled)

	lib_view.get_research_node_button("lib_unlock_tree_reset").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var tree_detail: LibraryNodeDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryNodeDetailDialogView
	assert_not_null(tree_detail)
	assert_eq(tree_detail.get_unlock_button().get_aurum_cost(), 500)
	tree_detail.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_TREE_RESET))
	assert_true(lib_view.get_skill_tree_reset_tab_button().visible)
	assert_false(lib_view.get_skill_tree_reset_tab_button().disabled)
	assert_eq(inv.wallet.aurum, 4150)
	inv.wallet.try_add_aurum(850) # restore 5000 for downstream assertions

	var lib_safe: SafeAreaContainer = lib_dlg.get_node("SafeArea") as SafeAreaContainer
	var lib_rect: Rect2 = lib_view.get_global_rect()
	var vp_rect: Rect2 = lib_safe.get_viewport_rect()
	assert_gte(lib_rect.position.y, 0.0)
	assert_lte(lib_rect.end.y, vp_rect.end.y)

	lib_view.get_skill_reset_tab_button().pressed.emit()
	await get_tree().process_frame
	var skill_mvs: Array[MemberView] = lib_view.get_skill_reset_member_views()
	assert_eq(skill_mvs.size(), 1)
	assert_eq(skill_mvs[0].display_name, "Aria")
	assert_false(skill_mvs[0].are_hints_enabled())
	assert_false(skill_mvs[0].has_any_hint())
	assert_eq(lib_view.get_skill_reset_hint_label().text, "Choose a hero to reset skills or invest Essence.")
	assert_eq(lib_view.get_rune_fusion_hint_label().text, "Fuse 3 identical runes into the next rarity.")
	assert_lt(lib_view.get_skill_reset_hint_label().global_position.y, (lib_view.get_node("%SkillResetMembersScroll") as Control).global_position.y)

	# 1. Tab 1: Clicking Aria opens LibrarySkillResetDialogView (hide_previous = false / keep parent)
	assert_eq(lib_view.get_active_tab(), LibraryView.TAB_SKILL_RESET)
	(skill_mvs[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(lib_dlg.visible)
	var skill_reset_dlg: LibrarySkillResetDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibrarySkillResetDialogView
	assert_not_null(skill_reset_dlg)
	assert_eq(skill_reset_dlg.get_character(), mage)
	assert_eq(skill_reset_dlg.get_hero_name_label().text, "Aria")
	var lib_aurum_icon: TextureRect = lib_view.get_node("%AurumIcon") as TextureRect
	assert_true(lib_aurum_icon.visible)
	assert_eq(lib_aurum_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	var sr_aurum_icon: TextureRect = skill_reset_dlg.get_node("%AurumIcon") as TextureRect
	assert_true(sr_aurum_icon.visible)
	assert_eq(sr_aurum_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	assert_eq(skill_reset_dlg.get_skill_card_nodes().size(), 3)
	var fb_card: PanelContainer = skill_reset_dlg.get_skill_card_nodes()[0]
	var reset_preview_lbl: RichTextLabel = fb_card.find_child("ResetPreviewLabel", true, false) as RichTextLabel
	assert_not_null(reset_preview_lbl)
	assert_true(reset_preview_lbl.text.contains(AurumTextFormatter.AURUM_ICON_PATH))
	var reset_btn: AurumButton = fb_card.find_child("ResetButton", true, false) as AurumButton
	assert_not_null(reset_btn)
	assert_eq(reset_btn.get_aurum_cost(), 600)
	assert_true(reset_btn.get_aurum_icon().visible)
	assert_false(reset_btn.disabled)

	# Cancel preserves skill EXP
	reset_btn.pressed.emit()
	await get_tree().process_frame
	var confirm_cancel: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(confirm_cancel)
	assert_true(confirm_cancel.get_body_label().text.contains(AurumTextFormatter.AURUM_ICON_PATH))
	(confirm_cancel.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(mage.get_skill_experience("mage_fireball"), 3000)

	# Confirm resets skill and credits 2,400 Essence (cost 600 Aurum)
	reset_btn.pressed.emit()
	await get_tree().process_frame
	var confirm_ok: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	(confirm_ok.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(mage.get_skill_experience("mage_fireball"), 0)
	assert_eq(acct.mastery_exp_pool, 2400)
	assert_eq(inv.wallet.aurum, 4400)

	# 2. Locale switch DE updates Library and Skill Reset dialog labels cleanly
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(lib_view.get_skill_reset_tab_button().text, "Skill-Reset")
	assert_eq(lib_view.get_rune_fusion_tab_button().text, "Runen-Fusion")
	assert_eq(lib_view.get_skill_tree_reset_tab_button().text, "Tree-Reset")
	assert_eq(lib_view.get_skill_reset_hint_label().text, "Wähle einen Helden für Skill-Reset oder Essenz.")
	assert_eq(lib_view.get_rune_fusion_hint_label().text, "Verschmilz 3 identische Runen zur nächsten Stufe.")
	assert_true(skill_reset_dlg.get_mastery_pool_label().text.contains("Meisterschafts-Essenz"))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# 3. Invest into skill via MasteryInvestDialogView (Next Lv. = 500 -> Lv 2 + slot unlock)
	var fb_card_after: PanelContainer = skill_reset_dlg.get_skill_card_nodes()[0]
	var invest_btn: Button = fb_card_after.find_child("InvestButton", true, false) as Button
	assert_false(invest_btn.disabled)
	invest_btn.pressed.emit()
	await get_tree().process_frame
	var invest_dlg: MasteryInvestDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as MasteryInvestDialogView
	assert_not_null(invest_dlg)
	assert_eq(invest_dlg.get_amount(), 500)
	assert_true(invest_dlg.get_slot_unlock_label().visible)
	invest_dlg.get_confirm_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(mage.get_skill_level("mage_fireball"), 2)
	assert_eq(acct.mastery_exp_pool, 1900)

	# Close Skill Reset dialog -> return to LibraryView (Felix now eligible with Essence pool > 0; Bram still hidden)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(lib_dlg.visible)
	skill_mvs = lib_view.get_skill_reset_member_views()
	assert_eq(skill_mvs.size(), 2)
	assert_eq(skill_mvs[0].display_name, "Aria")
	assert_eq(skill_mvs[1].display_name, "Felix")
	assert_false(skill_mvs[1].are_hints_enabled())
	assert_false(skill_mvs[1].has_any_hint())

	# 4. Tab 2: Rune Fusion Max (9 Common -> 3 Uncommon)
	lib_view.get_rune_fusion_tab_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(lib_view.get_active_tab(), LibraryView.TAB_RUNE_FUSION)
	assert_lt(lib_view.get_rune_fusion_hint_label().global_position.y, (lib_view.get_node("%FusionScroll") as Control).global_position.y)
	assert_eq(lib_view.get_fusion_card_nodes().size(), 1)
	var f_card: PanelContainer = lib_view.get_fusion_card_nodes()[0]
	var max_btn: Button = f_card.find_child("MaxButton", true, false) as Button
	max_btn.pressed.emit()
	await get_tree().process_frame
	f_card = lib_view.get_fusion_card_nodes()[0]
	var fuse_btn: AurumButton = f_card.find_child("FuseButton", true, false) as AurumButton
	assert_not_null(fuse_btn)
	assert_eq(fuse_btn.get_aurum_cost(), 300)
	assert_true(fuse_btn.get_aurum_icon().visible)
	fuse_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_might", ItemEnums.RarityType.COMMON), 0)
	assert_eq(RuneFusionService.get_inventory_rune_count(inv, "rune_might", ItemEnums.RarityType.UNCOMMON), 3)
	assert_eq(inv.wallet.aurum, 4100)
	assert_true(prog.is_rune_discovered("rune_might"))
	local_dialogs.close_all()
	await get_tree().process_frame
	SafeAreaContainer.set_desktop_simulation(prev_sim, prev_insets, get_tree())

	# 4b. Filtered empty state when team has only ineligible heroes (EN & DE)
	var empty_team: Team = Team.new([Member.new(knight, false, -1)], "ui_m3_empty_team")
	var empty_acct: AccountState = AccountState.new(0, "ui_m3_empty_acct")
	empty_acct.unlock_all_library_nodes()
	var empty_lib_view: LibraryView = LIBRARY_VIEW_SCENE.instantiate() as LibraryView
	empty_lib_view.set_services(local_dialogs, empty_team, inv, empty_acct, reg, prog, local_toasts)
	host.add_child(empty_lib_view)
	await get_tree().process_frame
	assert_true(empty_lib_view.get_skill_reset_member_views().is_empty())
	assert_false((empty_lib_view.get_node("%SkillResetMembersScroll") as Control).visible)
	var sk_empty_lbl: Label = empty_lib_view.get_node("%SkillEmptyLabel") as Label
	assert_true(sk_empty_lbl.visible)
	assert_eq(sk_empty_lbl.text, "No heroes with skills to reset or upgrade.")
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(sk_empty_lbl.text, "Keine Helden mit Skills zum Zurücksetzen oder Aufwerten.")
	TranslationServer.set_locale("en")
	host.remove_child(empty_lib_view)
	empty_lib_view.queue_free()

	# 5. SkillDetailView direct Invest Essence button opens MasteryInvestDialogView and updates live
	var sk_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
	sk_view.set_services(local_dialogs, inv, local_toasts, reg, acct)
	sk_view.init(SkillDefinition.get_by_id("mage_fireball"), mage)
	host.add_child(sk_view)
	await get_tree().process_frame

	assert_true(sk_view.get_invest_mastery_button().visible)
	assert_true(sk_view.get_invest_mastery_button().text.contains("1,900"))
	sk_view.get_invest_mastery_button().pressed.emit()
	await get_tree().process_frame
	var sk_invest_dlg: MasteryInvestDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as MasteryInvestDialogView
	assert_not_null(sk_invest_dlg)
	sk_invest_dlg.get_next_level_button().pressed.emit()
	sk_invest_dlg.get_confirm_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(mage.get_skill_level("mage_fireball"), 3)
	assert_eq(sk_view.get_skill_level_label().text, "Lv.3")
	assert_eq(acct.mastery_exp_pool, 1400)
	host.remove_child(sk_view)
	sk_view.queue_free()


func test_misc_todos_v18_persistence_afk_rune_banner_arcane_bolt_shields_and_char_detail() -> void:
	# 1. SQLite v17 -> v18 migration preserves unlocked library nodes
	DatabaseService.remove_database_files(TEST_DB)
	var reg: ItemRegistry = _make_registry()
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(17))
	db.close()
	assert_true(db.open(18))
	assert_eq(db.get_schema_version(), 18)
	db.close()
	DatabaseService.remove_database_files(TEST_DB)

	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, reg, "v18_inv", null, "v18_team")
	add_child_autofree(gs_a)
	gs_a.get_account_state().unlock_library_node("lib_unlock_runes")
	gs_a.get_account_state().unlock_library_node("lib_unlock_skill_reset")
	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, reg, "v18_inv", null, "v18_team")
	add_child_autofree(gs_b)
	assert_true(LibraryFeatureService.is_feature_unlocked(gs_b.get_account_state(), LibraryFeatureService.FEATURE_RUNES))
	assert_true(LibraryFeatureService.is_feature_unlocked(gs_b.get_account_state(), LibraryFeatureService.FEATURE_SKILL_RESET))
	assert_false(LibraryFeatureService.is_feature_unlocked(gs_b.get_account_state(), LibraryFeatureService.FEATURE_TREE_RESET))

	# 2. AFK reward dialog never displays "New Rune!"
	var outcome_scene: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
	var outcome_view: BattleOutcomeDialogView = outcome_scene.instantiate() as BattleOutcomeDialogView
	add_child_autofree(outcome_view)
	var afk_res: AfkClaimResult = AfkClaimResult.new({
		"map_id": "map_whispering_woods",
		"stage_number": 2,
		"victories_claimed": 1,
		"exp_awarded": 50,
		"aurum_awarded": 50,
		"granted_stacks": [ItemStack.new(_make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON), 1)],
		"newly_discovered_rune_ids": ["rune_might"],
	})
	outcome_view.init_afk_claim(afk_res, [], Dialogs)
	await get_tree().process_frame
	assert_false((outcome_view.get_node("%LootHeaderLabel") as Label).text.contains("New Rune!"))
	assert_eq((outcome_view.get_node("%LootHeaderLabel") as Label).text, tr("BATTLE_VIEW_LOOT"))

	# 3. CharacterDetailView no longer has "(Order 1-3)" hint label
	var char_scene: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
	var char_view: CharacterDetailView = char_scene.instantiate() as CharacterDetailView
	add_child_autofree(char_view)
	assert_null(char_view.get_node_or_null("%SkillsPriorityHintLabel"))

	# 4. Mage Arcane Bolt uses larger projectile & suppresses impact VFX
	var bolt_spec: Dictionary = CombatVisualProfile.get_skill_spec("mage_arcane_bolt", null)
	assert_gt(float(bolt_spec["projectile_scale"]), 3.0)
	assert_eq(str(bolt_spec["impact_vfx"]), "")
	assert_true(bool(bolt_spec.get("suppress_impact_vfx", false)))

	# 5. All shield abilities have distinct visual tints
	var shield_ids: Array[String] = [
		"passive_knight_fortress",
		"knight_aegis_wall",
		"cleric_radiant_aegis",
		"cleric_guardian_ward",
		"passive_cleric_aegis_oath",
		"knight_iron_bastion",
		"mage_arcane_barrier",
		"passive_mage_ice_barrier",
	]
	var seen_colors: Dictionary = {}
	for sid: String in shield_ids:
		var vis: Dictionary = CombatVisualProfile.get_shield_source_visual(sid)
		var col: Color = vis["tint"] as Color
		var key: String = "%.2f,%.2f,%.2f" % [col.r, col.g, col.b]
		assert_false(seen_colors.has(key), "Duplicate shield tint %s for %s" % [key, sid])
		seen_colors[key] = sid
