extends GutTest

## Comprehensive unit & UI integration tests for materials-library-and-map-keys spec:
## - LibraryResearchTreeDefinition & Slime-Chapter research nodes
## - Timed research UTC offline math & 7-day duration formatting
## - Parallel slots via GameConfiguration.library_base_research_slots
## - Safe cancellation refunds (80%, custom, 0%, full-inventory block)
## - Claiming READY_TO_CLAIM nodes & recipe/feature unlocking
## - SQLite v19/v20 -> v21 migration (preserving legacy v18 nodes) & GameStateService roundtrip
## - CraftingService (research gate, tight-inventory slot freeing, one-time map-key guard)
## - UI: LibraryView, CityView & BottomNavigationView badges, SmithView EN/DE

const LIBRARY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_view.tscn")
const SMITH_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/smith_view.tscn")
const CITY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/city_view.tscn")
const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const MAP_STAGES_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const INVENTORY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/inventory_view.tscn")
const TEST_DB: String = "user://test_library_research.db"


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
	await get_tree().process_frame
	DatabaseService.remove_database_files(TEST_DB)


func _make_reg() -> ItemRegistry:
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _add_mat(inv: Inventory, reg: ItemRegistry, item_id: String, qty: int, rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON) -> void:
	var item_obj: Item = reg.create_item_from_record(GameConfig.generate_id(), item_id, rarity_type, {})
	assert_not_null(item_obj)
	assert_true(inv.try_add_item(ItemQuantityPair.new(item_obj, qty)).is_success)


func test_research_tree_definition_and_duration_formatting() -> void:
	var nodes: Array[LibraryResearchNodeDefinition] = LibraryResearchTreeDefinition.all_nodes()
	assert_eq(nodes.size(), 10)

	var exp_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_bonus_exp")
	assert_not_null(exp_node)
	assert_eq(exp_node.grid_row, 2)
	assert_eq(exp_node.grid_col, 0)
	assert_eq(exp_node.prerequisite_node_ids, ["lib_prestige_unlock"])
	assert_eq(exp_node.duration_seconds, 600)
	assert_eq(exp_node.aurum_cost, 250)
	assert_eq(exp_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS)
	assert_almost_eq(float(exp_node.bonus_effects.get("exp_bonus_pct", 0.0)), 0.05, 0.0001)
	assert_false(exp_node.bonus_effects.has("aurum_bonus_pct"))

	var aurum_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_bonus_aurum")
	assert_not_null(aurum_node)
	assert_eq(aurum_node.grid_row, 3)
	assert_eq(aurum_node.grid_col, 0)
	assert_eq(aurum_node.prerequisite_node_ids, ["lib_bonus_exp"])
	assert_eq(aurum_node.duration_seconds, 600)
	assert_eq(aurum_node.aurum_cost, 250)
	assert_eq(aurum_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS)
	assert_almost_eq(float(aurum_node.bonus_effects.get("aurum_bonus_pct", 0.0)), 0.05, 0.0001)
	assert_false(aurum_node.bonus_effects.has("exp_bonus_pct"))

	var inv_slots_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_bonus_inventory_slots")
	assert_not_null(inv_slots_node)
	assert_eq(inv_slots_node.grid_row, 2)
	assert_eq(inv_slots_node.grid_col, 2)
	assert_eq(inv_slots_node.prerequisite_node_ids, ["lib_prestige_unlock"])
	assert_eq(inv_slots_node.duration_seconds, 900)
	assert_eq(inv_slots_node.aurum_cost, 350)
	assert_eq(inv_slots_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS)
	assert_eq(int(inv_slots_node.bonus_effects.get("inventory_slots", 0)), 4)

	var drop_chance_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_bonus_drop_chance")
	assert_not_null(drop_chance_node)
	assert_eq(drop_chance_node.grid_row, 3)
	assert_eq(drop_chance_node.grid_col, 2)
	assert_eq(drop_chance_node.prerequisite_node_ids, ["lib_bonus_inventory_slots"])
	assert_eq(drop_chance_node.duration_seconds, 1200)
	assert_eq(drop_chance_node.aurum_cost, 400)
	assert_eq(drop_chance_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS)
	assert_almost_eq(float(drop_chance_node.bonus_effects.get("drop_chance_bonus_pct", 0.0)), 0.10, 0.0001)

	var prestige_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_prestige_unlock")
	assert_not_null(prestige_node)
	assert_eq(prestige_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.FEATURE)
	assert_eq(prestige_node.unlock_target_id, "stage_prestige")
	assert_eq(prestige_node.duration_seconds, 600)
	assert_eq(prestige_node.aurum_cost, 250)
	assert_eq(prestige_node.get_normalized_material_costs().size(), 2)

	var stage_buff_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_stage_cleared_buff")
	assert_not_null(stage_buff_node)
	assert_eq(stage_buff_node.grid_row, 2)
	assert_eq(stage_buff_node.grid_col, 1)
	assert_eq(stage_buff_node.prerequisite_node_ids, ["lib_prestige_unlock"])
	assert_eq(stage_buff_node.duration_seconds, 600)
	assert_eq(stage_buff_node.aurum_cost, 300)
	assert_eq(stage_buff_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS)
	assert_eq(stage_buff_node.unlock_target_id, "bonus_stage_cleared_buff_1")
	assert_almost_eq(float(stage_buff_node.bonus_effects.get("cleared_stage_buff_pct", 0.0)), 0.10, 0.0001)

	var map2_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_recipe_map2_key")
	assert_not_null(map2_node)
	assert_eq(map2_node.grid_row, 3)
	assert_eq(map2_node.grid_col, 1)
	assert_eq(map2_node.unlock_kind, LibraryResearchNodeDefinition.UnlockKind.CRAFTING_RECIPE)
	assert_eq(map2_node.unlock_target_id, "recipe_key_stone_mountains")
	assert_eq(map2_node.duration_seconds, 3600)
	assert_eq(map2_node.aurum_cost, 1000)
	assert_eq(map2_node.prerequisite_node_ids, ["lib_stage_cleared_buff"])
	assert_eq(LibraryResearchTreeDefinition.get_for_recipe("recipe_key_stone_mountains"), map2_node)

	assert_eq(LibraryResearchNodeDefinition.format_duration(0), "00:00:00")
	assert_eq(LibraryResearchNodeDefinition.format_duration(600), "00:10:00")
	assert_eq(LibraryResearchNodeDefinition.format_duration(3661), "01:01:01")
	assert_eq(LibraryResearchNodeDefinition.format_duration(604800), "7d 00:00")
	assert_eq(LibraryResearchNodeDefinition.format_duration(90060), "1d 01:01")


func test_timed_research_offline_parallel_slots_cancel_refund_and_claim() -> void:
	var reg: ItemRegistry = _make_reg()
	var acct: AccountState = AccountState.new(0, "lr_acct")
	var inv: Inventory = Inventory.new(10, Wallet.new(5000), [], "lr_inv")
	var now_t: int = 1_700_000_000

	_add_mat(inv, reg, "mat_green_slime", 40, ItemEnums.RarityType.COMMON)
	_add_mat(inv, reg, "mat_slime_core", 10, ItemEnums.RarityType.RARE)
	_add_mat(inv, reg, "mat_slime_king_essence", 2, ItemEnums.RarityType.EPIC)

	# Instant root node: lib_unlock_runes
	var r_runes: DomainResult = LibraryResearchService.try_start_research(acct, inv, reg, "lib_unlock_runes", now_t)
	assert_true(r_runes.is_success)
	assert_true(bool((r_runes.value as Dictionary)["instant"]))
	assert_true(LibraryResearchService.is_feature_unlocked(acct, "runes"))
	assert_eq(inv.wallet.aurum, 4900)

	# Start timed node lib_prestige_unlock (600s, 250 Aurum, 10 green slime, 2 slime core)
	var r_prestige: DomainResult = LibraryResearchService.try_start_research(acct, inv, reg, "lib_prestige_unlock", now_t)
	assert_true(r_prestige.is_success)
	assert_false(bool((r_prestige.value as Dictionary)["instant"]))
	assert_eq(int((r_prestige.value as Dictionary)["slot_index"]), 0)
	assert_false(LibraryResearchService.is_feature_unlocked(acct, "stage_prestige"))
	assert_eq(inv.wallet.aurum, 4650)
	assert_eq(LibraryResearchService.get_owned_material_quantity(inv, "mat_green_slime", ItemEnums.RarityType.COMMON), 30)
	assert_eq(LibraryResearchService.get_owned_material_quantity(inv, "mat_slime_core", ItemEnums.RarityType.RARE), 8)

	# Slot 0 occupied -> 2nd timed node blocked when base_slots == 1
	var custom_cfg: GameConfiguration = GameConfiguration.load_default().duplicate(false) as GameConfiguration
	var extra_node: LibraryResearchNodeDefinition = LibraryResearchNodeDefinition.new()
	extra_node.id = "lib_test_parallel"
	extra_node.name_key = "LIBRARY_NODE_PRESTIGE_NAME"
	extra_node.duration_seconds = 300
	extra_node.aurum_cost = 100
	extra_node.unlock_kind = LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS
	extra_node.unlock_target_id = "bonus_test"
	var custom_tree: LibraryResearchTreeDefinition = LibraryResearchTreeDefinition.new()
	custom_tree.nodes = LibraryResearchTreeDefinition.all_nodes()
	custom_tree.nodes.append(extra_node)
	custom_cfg.library_research_tree = custom_tree
	custom_cfg.library_base_research_slots = 1
	GameConfiguration.set_active(custom_cfg)

	var r_blocked: DomainResult = LibraryResearchService.try_start_research(acct, inv, reg, "lib_test_parallel", now_t)
	assert_true(r_blocked.is_failure())
	assert_eq(r_blocked.error_code, LibraryResearchService.ERROR_NO_FREE_SLOT)

	# Increase parallel slots to 2 -> succeeds in slot 1
	custom_cfg.library_base_research_slots = 2
	GameConfiguration.set_active(custom_cfg)
	var r_parallel: DomainResult = LibraryResearchService.try_start_research(acct, inv, reg, "lib_test_parallel", now_t)
	assert_true(r_parallel.is_success)
	assert_eq(int((r_parallel.value as Dictionary)["slot_index"]), 1)
	assert_eq(acct.research_state.get_active_slot_count(), 2)

	# Offline remaining & progress math
	var slot0: Dictionary = acct.research_state.get_active_slot(0)
	assert_eq(LibraryResearchService.get_remaining_seconds(slot0, now_t + 200), 400)
	assert_almost_eq(LibraryResearchService.get_progress_ratio(slot0, now_t + 300), 0.5, 0.001)
	assert_false(LibraryResearchService.is_slot_ready_to_claim(slot0, now_t + 599))
	assert_true(LibraryResearchService.is_slot_ready_to_claim(slot0, now_t + 600))
	assert_true(LibraryResearchService.try_claim_research(acct, 0, now_t + 599).is_failure())

	# Cancel safety: fill inventory so refund of mat_green_slime (no matching stack) fails without losing slot
	var full_inv: Inventory = Inventory.new(1, Wallet.new(0), [], "lr_full_inv")
	_add_mat(full_inv, reg, "mat_apple", 1, ItemEnums.RarityType.COMMON)
	var cancel_full: DomainResult = LibraryResearchService.try_cancel_research(acct, full_inv, reg, 0)
	assert_true(cancel_full.is_failure())
	assert_eq(cancel_full.error_code, LibraryResearchService.ERROR_INVENTORY_FULL)
	assert_true(acct.research_state.is_node_in_progress("lib_prestige_unlock"))

	# Cancel with 80% refund ratio refunds exact stored paid_costs (floored)
	var before_cancel_aurum: int = inv.wallet.aurum
	var cancel_ok: DomainResult = LibraryResearchService.try_cancel_research(acct, inv, reg, 0)
	assert_true(cancel_ok.is_success)
	assert_false(acct.research_state.is_node_in_progress("lib_prestige_unlock"))
	assert_eq(inv.wallet.aurum, before_cancel_aurum + 200)
	assert_eq(LibraryResearchService.get_owned_material_quantity(inv, "mat_green_slime", ItemEnums.RarityType.COMMON), 38)
	assert_eq(LibraryResearchService.get_owned_material_quantity(inv, "mat_slime_core", ItemEnums.RarityType.RARE), 9)

	# Custom refund ratio 0.0 refunds nothing
	custom_cfg.library_research_cancel_refund_ratio = 0.0
	GameConfiguration.set_active(custom_cfg)
	var before_zero: int = inv.wallet.aurum
	var cancel_zero: DomainResult = LibraryResearchService.try_cancel_research(acct, inv, reg, 1)
	assert_true(cancel_zero.is_success)
	assert_eq(inv.wallet.aurum, before_zero)

	# Restart and claim after 600s -> unlocks stage_prestige and allows lib_recipe_map2_key
	custom_cfg.library_research_cancel_refund_ratio = 0.80
	GameConfiguration.set_active(custom_cfg)
	assert_true(LibraryResearchService.try_start_research(acct, inv, reg, "lib_prestige_unlock", now_t).is_success)
	var claim_res: DomainResult = LibraryResearchService.try_claim_research(acct, 0, now_t + 600)
	assert_true(claim_res.is_success)
	assert_eq(acct.research_state.get_active_slot_count(), 0)
	assert_true(LibraryResearchService.is_feature_unlocked(acct, "stage_prestige"))


func test_sqlite_migration_to_v21_legacy_merge_and_gamestate_roundtrip() -> void:
	var reg: ItemRegistry = _make_reg()
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(19))
	assert_eq(db.get_schema_version(), 19)
	assert_true(db.execute(
		"INSERT INTO account_state (id, mastery_exp_pool, unlocked_library_nodes_json, updated_at_utc) VALUES (?, ?, ?, ?);",
		[AccountStateRepository.PLAYER_ACCOUNT_ID, 350, '["lib_unlock_runes"]', 1000]
	))
	db.close()

	assert_true(db.open(DatabaseMigrations.LATEST_SCHEMA_VERSION))
	assert_eq(db.get_schema_version(), 21)
	assert_eq(db.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'library_completed_research';").size(), 1)
	assert_eq(db.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'library_active_research';").size(), 1)
	var wm_cols: Array[Dictionary] = db.fetch_all("PRAGMA table_info(world_map_progress);")
	var has_unlocked_col: bool = false
	for col_row: Dictionary in wm_cols:
		if str(col_row.get("name", "")) == "unlocked_maps_json":
			has_unlocked_col = true
	assert_true(has_unlocked_col, "world_map_progress must include unlocked_maps_json after v21 migration.")
	var merged_acct: AccountState = AccountStateRepository.load_account_state(db)
	assert_not_null(merged_acct)
	assert_eq(merged_acct.mastery_exp_pool, 350)
	assert_true(merged_acct.is_library_node_unlocked("lib_unlock_runes"), "Legacy v18 unlocked node must survive v21 migration.")
	db.close()
	DatabaseService.remove_database_files(TEST_DB)

	# Verify a DB already at user_version=20 (without the new tables/column) migrates cleanly to v21
	var db_v20: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v20.open(20))
	assert_eq(db_v20.get_schema_version(), 20)
	assert_eq(db_v20.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'library_completed_research';").size(), 0)
	db_v20.close()
	assert_true(db_v20.open(21))
	assert_eq(db_v20.get_schema_version(), 21)
	assert_eq(db_v20.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'library_completed_research';").size(), 1)
	assert_eq(db_v20.fetch_all("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'library_active_research';").size(), 1)
	var wm_cols_v20: Array[Dictionary] = db_v20.fetch_all("PRAGMA table_info(world_map_progress);")
	var has_unlocked_col_v20: bool = false
	for col_row: Dictionary in wm_cols_v20:
		if str(col_row.get("name", "")) == "unlocked_maps_json":
			has_unlocked_col_v20 = true
	assert_true(has_unlocked_col_v20, "v20 -> v21 migration must add unlocked_maps_json.")
	db_v20.close()
	DatabaseService.remove_database_files(TEST_DB)

	# Full GameStateService roundtrip with active slot, completed node, and unlocked map
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, reg, "lr_p_inv", null, "lr_p_team")
	add_child_autofree(gs_a)
	gs_a.get_inventory().wallet.try_add_aurum(5000)
	_add_mat(gs_a.get_inventory(), reg, "mat_green_slime", 20, ItemEnums.RarityType.COMMON)
	_add_mat(gs_a.get_inventory(), reg, "mat_slime_core", 5, ItemEnums.RarityType.RARE)
	assert_true(LibraryResearchService.try_start_research(gs_a.get_account_state(), gs_a.get_inventory(), reg, "lib_unlock_runes", 2000).is_success)
	assert_true(LibraryResearchService.try_start_research(gs_a.get_account_state(), gs_a.get_inventory(), reg, "lib_prestige_unlock", 2000).is_success)
	assert_true(gs_a.get_world_map_progress().unlock_map("map_stone_mountains", 2050))
	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, reg, "lr_p_inv", null, "lr_p_team")
	add_child_autofree(gs_b)
	assert_true(gs_b.get_account_state().is_library_node_unlocked("lib_unlock_runes"))
	assert_true(gs_b.get_account_state().research_state.is_node_in_progress("lib_prestige_unlock"))
	var saved_slot: Dictionary = gs_b.get_account_state().research_state.get_active_slot(0)
	assert_eq(int(saved_slot["started_at_utc"]), 2000)
	assert_eq(int(saved_slot["duration_seconds"]), 600)
	assert_eq(int((saved_slot["paid_costs"] as Dictionary)["aurum"]), 250)
	assert_true(gs_b.get_world_map_progress().is_map_unlocked("map_stone_mountains"))

	assert_true(gs_b.reset_game_state())
	assert_false(gs_b.get_account_state().is_library_node_unlocked("lib_unlock_runes"))
	assert_eq(gs_b.get_account_state().research_state.get_active_slot_count(), 0)
	assert_false(gs_b.get_world_map_progress().is_map_unlocked("map_stone_mountains"))


func test_crafting_service_research_gate_tight_inventory_and_one_time_guard() -> void:
	var reg: ItemRegistry = _make_reg()
	var acct: AccountState = AccountState.new(0, "craft_acct")
	var prog: WorldMapProgress = WorldMapProgress.new()
	# Tight 3-slot inventory: exactly holds the 3 ingredient stacks, frees slots when crafting!
	var inv: Inventory = Inventory.new(3, Wallet.new(500), [], "craft_inv")
	_add_mat(inv, reg, "mat_slime_king_essence", 1, ItemEnums.RarityType.EPIC)
	_add_mat(inv, reg, "mat_slime_core", 3, ItemEnums.RarityType.RARE)
	_add_mat(inv, reg, "mat_green_slime", 20, ItemEnums.RarityType.COMMON)

	# Locked before lib_recipe_map2_key research completes
	var locked_res: DomainResult = CraftingService.try_craft("recipe_key_stone_mountains", acct, inv, reg, prog)
	assert_true(locked_res.is_failure())
	assert_eq(locked_res.error_code, CraftingService.ERROR_RECIPE_LOCKED)

	# Unlock research -> crafts cleanly even at 3/3 full inventory because ingredients are consumed
	acct.unlock_library_node("lib_recipe_map2_key")
	var craft_res: DomainResult = CraftingService.try_craft("recipe_key_stone_mountains", acct, inv, reg, prog)
	assert_true(craft_res.is_success)
	assert_eq(inv.wallet.aurum, 0)
	assert_eq(inv.stacks.size(), 1)
	assert_eq(inv.stacks[0].item.definition.id, "key_stone_mountains")
	assert_eq(inv.stacks[0].item.rarity.rarity_type, ItemEnums.RarityType.EPIC)

	# Duplicate craft blocked while owning key
	inv.size = 4
	inv.wallet.try_add_aurum(500)
	_add_mat(inv, reg, "mat_slime_king_essence", 1, ItemEnums.RarityType.EPIC)
	_add_mat(inv, reg, "mat_slime_core", 3, ItemEnums.RarityType.RARE)
	_add_mat(inv, reg, "mat_green_slime", 20, ItemEnums.RarityType.COMMON)
	var dup_key_res: DomainResult = CraftingService.try_craft("recipe_key_stone_mountains", acct, inv, reg, prog)
	assert_true(dup_key_res.is_failure())
	assert_eq(dup_key_res.error_code, CraftingService.ERROR_ALREADY_OWNED_OR_UNLOCKED)

	# Use key to unlock map -> crafting still blocked because map is already unlocked
	assert_true(inv.try_use_map_key_consumable(inv.stacks[0], prog).is_success)
	assert_true(prog.is_map_unlocked("map_stone_mountains"))
	var map_open_res: DomainResult = CraftingService.try_craft("recipe_key_stone_mountains", acct, inv, reg, prog)
	assert_true(map_open_res.is_failure())
	assert_eq(map_open_res.error_code, CraftingService.ERROR_ALREADY_OWNED_OR_UNLOCKED)


func test_ui_library_research_badges_and_smith_crafting_en_de() -> void:
	var reg: ItemRegistry = _make_reg()
	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	local_toasts.set_animation_duration(0.0)
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)

	var clock_state: Dictionary = {"now": 10000}
	var clock_fn: Callable = func() -> int: return int(clock_state["now"])

	var acct: AccountState = AccountState.new(0, "ui_lr_acct")
	acct.unlock_library_node("lib_unlock_runes")
	var inv: Inventory = Inventory.new(12, Wallet.new(5000), [], "ui_lr_inv")
	_add_mat(inv, reg, "mat_green_slime", 60, ItemEnums.RarityType.COMMON)
	_add_mat(inv, reg, "mat_slime_core", 15, ItemEnums.RarityType.RARE)
	_add_mat(inv, reg, "mat_slime_king_essence", 2, ItemEnums.RarityType.EPIC)
	var prog: WorldMapProgress = WorldMapProgress.new()
	var team: Team = Team.new([], "ui_lr_team")

	# CityView + BottomNavigationView ready-to-claim badges
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	nav.set_account_state(acct)
	nav.set_clock_provider(clock_fn)
	add_child_autofree(nav)

	var city_view: CityView = CITY_VIEW_SCENE.instantiate() as CityView
	city_view.set_dialog_service(local_dialogs)
	city_view.set_account_state(acct)
	city_view.set_clock_provider(clock_fn)
	add_child_autofree(city_view)
	await get_tree().process_frame

	assert_false(nav.get_city_button().is_badge_visible())
	assert_false(city_view.is_library_badge_visible())

	# Open LibraryView -> start timed research lib_prestige_unlock via detail dialog
	var lib_view: LibraryView = LIBRARY_VIEW_SCENE.instantiate() as LibraryView
	lib_view.set_services(local_dialogs, team, inv, acct, reg, prog, local_toasts)
	lib_view.set_clock_provider(clock_fn)
	var lib_dlg: DialogView = local_dialogs.open(lib_view, false)
	await get_tree().process_frame
	assert_eq(lib_view.get_research_slots_title_label().text, "Active Research (0/1)")

	lib_view.get_research_node_button("lib_prestige_unlock").pressed.emit()
	await get_tree().process_frame
	var detail_dlg: LibraryNodeDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryNodeDetailDialogView
	assert_not_null(detail_dlg)
	assert_eq(detail_dlg.get_unlock_button().get_action_label().text, "Start Research")
	detail_dlg.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(lib_view.get_research_slot_cards().size(), 1)
	assert_eq(lib_view.get_research_slots_title_label().text, "Active Research (1/1)")
	var tree_scroll: Control = lib_view.get_node("%ResearchTreeScroll") as Control
	assert_gte(tree_scroll.size.y, 780.0)
	var lib_safe: SafeAreaContainer = lib_dlg.get_node("SafeArea") as SafeAreaContainer
	var lib_rect: Rect2 = lib_view.get_global_rect()
	var vp_rect: Rect2 = lib_safe.get_viewport_rect()
	assert_gte(lib_rect.position.y, 0.0)
	assert_lte(lib_rect.end.y, vp_rect.end.y)
	assert_false(nav.get_city_button().is_badge_visible())
	assert_false(city_view.is_library_badge_visible())

	# Advance clock to completion -> Claim button appears, City & Library badges turn ON
	clock_state["now"] = 10600
	lib_view.set_clock_provider(clock_fn)
	nav.set_clock_provider(clock_fn)
	city_view.set_clock_provider(clock_fn)
	await get_tree().process_frame
	assert_true(nav.get_city_button().is_badge_visible())
	assert_true(city_view.is_library_badge_visible())

	var claim_btn: Button = lib_view.get_research_slot_cards()[0].find_child("ClaimButton", true, false) as Button
	assert_not_null(claim_btn)
	claim_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(LibraryResearchService.is_feature_unlocked(acct, "stage_prestige"))
	assert_false(nav.get_city_button().is_badge_visible())
	assert_false(city_view.is_library_badge_visible())
	local_dialogs.close_all()
	await get_tree().process_frame

	# SmithView: hidden until unlocked in Library -> unlock recipe -> craft key (EN & DE)
	var smith_view: SmithView = SMITH_VIEW_SCENE.instantiate() as SmithView
	smith_view.set_services(local_dialogs, inv, acct, reg, prog, local_toasts)
	add_child_autofree(smith_view)
	await get_tree().process_frame
	var smith_aurum_icon: TextureRect = smith_view.get_node("%AurumIcon") as TextureRect
	assert_true(smith_aurum_icon.visible)
	assert_eq(smith_aurum_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	assert_true(smith_view.get_recipe_card_nodes().is_empty())
	assert_true((smith_view.get_node("%EmptyLabel") as Control).visible)
	assert_false((smith_view.get_node("%RecipesScroll") as Control).visible)
	assert_false((smith_view.get_node("%CraftingHintLabel") as Label).text.to_lower().contains("library"))

	acct.unlock_library_node("lib_recipe_map2_key")
	await get_tree().process_frame
	assert_eq(smith_view.get_recipe_card_nodes().size(), 1)
	assert_false((smith_view.get_node("%EmptyLabel") as Control).visible)
	assert_true((smith_view.get_node("%RecipesScroll") as Control).visible)
	assert_null(smith_view.get_recipe_card_nodes()[0].find_child("LockedHintLabel", true, false))
	var craft_btn: AurumButton = smith_view.get_recipe_card_nodes()[0].find_child("CraftButton", true, false) as AurumButton
	assert_not_null(craft_btn)
	assert_false(craft_btn.disabled)
	assert_eq(craft_btn.get_aurum_cost(), 500)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	craft_btn = smith_view.get_recipe_card_nodes()[0].find_child("CraftButton", true, false) as AurumButton
	assert_eq(craft_btn.get_action_label().text, "Herstellen")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	local_toasts.clear()
	craft_btn = smith_view.get_recipe_card_nodes()[0].find_child("CraftButton", true, false) as AurumButton
	craft_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(CraftingService.get_owned_item_count(inv, "key_stone_mountains"), 1)
	assert_true(local_toasts.get_active_message().contains("Key to Stone Mountains"))


func test_stat_bonus_nodes_exp_aurum_and_inventory_slots_persistence_and_ui() -> void:
	var reg: ItemRegistry = _make_reg()
	var now_t: int = 1_700_050_000

	# --- 1. +5% EXP & +5% Aurum across Combat, AFK preview/claim, and MapStagesDialogView ---
	var base_acct: AccountState = AccountState.new(0, "bonus_base_acct")
	base_acct.unlock_library_node("lib_unlock_runes")
	base_acct.unlock_library_node("lib_prestige_unlock")
	var bonus_acct: AccountState = AccountState.new(0, "bonus_boosted_acct")
	bonus_acct.unlock_library_node("lib_unlock_runes")
	bonus_acct.unlock_library_node("lib_prestige_unlock")

	assert_almost_eq(LibraryResearchService.get_exp_bonus_pct(bonus_acct), 0.0, 0.0001)
	assert_almost_eq(LibraryResearchService.get_aurum_bonus_pct(bonus_acct), 0.0, 0.0001)

	var research_inv: Inventory = Inventory.new(10, Wallet.new(5000), [], "bonus_research_inv")
	_add_mat(research_inv, reg, "mat_green_slime", 40, ItemEnums.RarityType.COMMON)
	_add_mat(research_inv, reg, "mat_purple_slime", 20, ItemEnums.RarityType.COMMON)
	_add_mat(research_inv, reg, "mat_slime_core", 5, ItemEnums.RarityType.RARE)

	# lib_bonus_aurum is locked until lib_bonus_exp is completed
	var blocked_aurum: DomainResult = LibraryResearchService.try_start_research(bonus_acct, research_inv, reg, "lib_bonus_aurum", now_t)
	assert_true(blocked_aurum.is_failure())
	assert_eq(blocked_aurum.error_code, LibraryResearchService.ERROR_PREREQUISITES_NOT_MET)

	# Research EXP node only -> EXP +5%, Aurum still 0%
	var start_exp: DomainResult = LibraryResearchService.try_start_research(bonus_acct, research_inv, reg, "lib_bonus_exp", now_t)
	assert_true(start_exp.is_success)
	assert_almost_eq(LibraryResearchService.get_exp_bonus_pct(bonus_acct), 0.0, 0.0001)
	var claim_exp: DomainResult = LibraryResearchService.try_claim_research(bonus_acct, 0, now_t + 600)
	assert_true(claim_exp.is_success)
	assert_almost_eq(LibraryResearchService.get_exp_bonus_pct(bonus_acct), 0.05, 0.0001)
	assert_almost_eq(LibraryResearchService.get_aurum_bonus_pct(bonus_acct), 0.0, 0.0001)

	# Research Aurum node -> EXP +5% and Aurum +5%
	var start_aurum: DomainResult = LibraryResearchService.try_start_research(bonus_acct, research_inv, reg, "lib_bonus_aurum", now_t + 600)
	assert_true(start_aurum.is_success)
	assert_almost_eq(LibraryResearchService.get_aurum_bonus_pct(bonus_acct), 0.0, 0.0001)
	var claim_aurum: DomainResult = LibraryResearchService.try_claim_research(bonus_acct, 0, now_t + 1200)
	assert_true(claim_aurum.is_success)
	assert_almost_eq(LibraryResearchService.get_exp_bonus_pct(bonus_acct), 0.05, 0.0001)
	assert_almost_eq(LibraryResearchService.get_aurum_bonus_pct(bonus_acct), 0.05, 0.0001)

	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	# Simulation-pure default call has zero research bonuses baked in
	var enc5_base: StageEncounter = map_def.build_encounter(5, 0)
	assert_almost_eq(enc5_base.exp_bonus_pct, 0.0, 0.0001)
	assert_almost_eq(enc5_base.aurum_bonus_pct, 0.0, 0.0001)

	var mods_ea: GlobalModifiers = GlobalModifiers.new()
	mods_ea.exp_bonus_pct = 0.05
	mods_ea.aurum_bonus_pct = 0.05
	var enc5_boosted: StageEncounter = map_def.build_encounter(5, 0, mods_ea)
	var sum_enemy_exp: int = 0
	var sum_enemy_aurum: int = 0
	for enemy_def: EnemyDefinition in enc5_boosted.enemies:
		sum_enemy_exp += enemy_def.calculate_exp_reward(1, 5, 1.05)
		sum_enemy_aurum += enemy_def.calculate_aurum_reward(1, 5, 1.05)
	assert_eq(enc5_boosted.exp_reward, sum_enemy_exp)
	assert_eq(enc5_boosted.aurum_reward, sum_enemy_aurum)
	assert_gt(enc5_boosted.exp_reward, enc5_base.exp_reward)
	assert_gt(enc5_boosted.aurum_reward, enc5_base.aurum_reward)
	var expected_exp: int = enc5_boosted.exp_reward
	var expected_aurum: int = enc5_boosted.aurum_reward

	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 42
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 42
	var rng_c: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_c.seed = 42
	var team_base: Team = Team.new([Member.new(Character.new("tb_k", "Mona", 0, "", 0, "knight"), true, 0)], "tb_team")
	var team_bonus: Team = Team.new([Member.new(Character.new("tu_k", "Mona", 0, "", 0, "knight"), true, 0)], "tu_team")
	var team_preboost: Team = Team.new([Member.new(Character.new("tp_k", "Mona", 0, "", 0, "knight"), true, 0)], "tp_team")
	var inv_base: Inventory = Inventory.new(20, Wallet.new(0), [], "inv_base")
	var inv_bonus: Inventory = Inventory.new(20, Wallet.new(0), [], "inv_bonus")
	var inv_preboost: Inventory = Inventory.new(20, Wallet.new(0), [], "inv_preboost")
	var prog_base: WorldMapProgress = WorldMapProgress.new()
	var prog_bonus: WorldMapProgress = WorldMapProgress.new()
	var prog_preboost: WorldMapProgress = WorldMapProgress.new()

	var res_base: CombatResult = CombatRewardService.settle_victory(enc5_base, team_base, inv_base, reg, prog_base, rng_a, 3, base_acct)
	var res_bonus: CombatResult = CombatRewardService.settle_victory(enc5_base, team_bonus, inv_bonus, reg, prog_bonus, rng_b, 3, bonus_acct)
	var res_preboost: CombatResult = CombatRewardService.settle_victory(enc5_boosted, team_preboost, inv_preboost, reg, prog_preboost, rng_c, 3, bonus_acct)
	assert_eq(res_base.exp_awarded, enc5_base.exp_reward)
	assert_eq(res_bonus.exp_awarded, expected_exp)
	assert_eq(res_preboost.exp_awarded, expected_exp, "Pre-boosted encounter must not double-count research bonus.")
	assert_eq(res_bonus.first_clear_aurum_awarded, res_base.first_clear_aurum_awarded)
	assert_eq(res_bonus.aurum_awarded, expected_aurum + res_bonus.first_clear_aurum_awarded)
	assert_eq(res_preboost.aurum_awarded, expected_aurum + res_preboost.first_clear_aurum_awarded, "Pre-boosted encounter must not double-count aurum bonus.")
	assert_eq(inv_bonus.wallet.aurum, expected_aurum + res_bonus.first_clear_aurum_awarded)
	assert_eq(team_bonus.active_members[0].character.progression.experience, expected_exp)

	# AFK preview & claim consistency
	var afk_base: AfkState = AfkState.new({"is_away": false, "target_map_id": "map_whispering_woods", "target_stage": 5, "accumulated_seconds": AfkState.SECONDS_PER_VICTORY * 2})
	var afk_bonus: AfkState = AfkState.new({"is_away": false, "target_map_id": "map_whispering_woods", "target_stage": 5, "accumulated_seconds": AfkState.SECONDS_PER_VICTORY * 2})
	var prev_base: Dictionary = AfkService.preview_rewards(afk_base, prog_base, now_t, -1.0, 0.0, base_acct)
	var prev_bonus: Dictionary = AfkService.preview_rewards(afk_bonus, prog_bonus, now_t, -1.0, 0.0, bonus_acct)
	var expected_afk_exp_hr: int = AfkService.compute_offline_exp_per_victory(expected_exp)
	assert_eq(int(prev_bonus["exp_per_hour"]), expected_afk_exp_hr)
	assert_eq(int(prev_bonus["aurum_per_hour"]), expected_aurum)
	assert_gt(int(prev_bonus["pending_exp"]), int(prev_base["pending_exp"]))
	assert_gt(int(prev_bonus["pending_aurum"]), int(prev_base["pending_aurum"]))

	var claim_afk: AfkClaimResult = AfkService.claim_rewards(afk_bonus, team_bonus, inv_bonus, reg, now_t, null, prog_bonus, -1.0, 0.0, bonus_acct)
	assert_eq(claim_afk.exp_awarded, int(prev_bonus["pending_exp"]))
	assert_eq(claim_afk.aurum_awarded, int(prev_bonus["pending_aurum"]))

	# MapStagesDialogView & EnemyDetailView show boosted per-enemy EXP & Aurum summing to Stage total
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var stages_view: MapStagesDialogView = MAP_STAGES_VIEW_SCENE.instantiate() as MapStagesDialogView
	stages_view.set_account_state(bonus_acct)
	stages_view.init("map_whispering_woods", prog_bonus, reg, local_dialogs, 5)
	add_child_autofree(stages_view)
	await get_tree().process_frame
	var cur_slots: Array[SlotButtonView] = stages_view.get_currency_drop_slots()
	assert_eq(cur_slots.size(), 2)
	assert_eq(cur_slots[0].get_currency_reward().amount, expected_exp)
	assert_eq(cur_slots[1].get_currency_reward().amount, expected_aurum)
	var ui_enemy_exp_sum: int = 0
	var ui_enemy_aurum_sum: int = 0
	for e_idx: int in range(enc5_boosted.enemies.size()):
		var e_def: EnemyDefinition = enc5_boosted.enemies[e_idx]
		var exp_e: int = e_def.calculate_exp_reward(1, 5, 1.05)
		var aurum_e: int = e_def.calculate_aurum_reward(1, 5, 1.05)
		stages_view.get_enemy_buttons()[e_idx].pressed.emit()
		await get_tree().process_frame
		var enemy_dlg: EnemyDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as EnemyDetailView
		assert_not_null(enemy_dlg)
		assert_eq(enemy_dlg.get_rewards_text(), tr("ENEMY_INFO_REWARDS_FMT") % [exp_e, aurum_e])
		var enemy_exp_icon: TextureRect = enemy_dlg.get_node("%RewardsExpIcon") as TextureRect
		var enemy_aurum_icon: TextureRect = enemy_dlg.get_node("%RewardsAurumIcon") as TextureRect
		assert_true(enemy_exp_icon.visible)
		assert_true(enemy_aurum_icon.visible)
		assert_eq(enemy_exp_icon.texture.resource_path, "res://assets/icons/icon_reward_exp.png")
		assert_eq(enemy_aurum_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
		ui_enemy_exp_sum += exp_e
		ui_enemy_aurum_sum += aurum_e
		local_dialogs.close_all()
		await get_tree().process_frame
	assert_eq(ui_enemy_exp_sum, expected_exp)
	assert_eq(ui_enemy_aurum_sum, expected_aurum)

	# --- 2. +4 Inventory Slots: zero double-counting across reload, UI, and reset ---
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, reg, "inv_bonus_p", null, "team_bonus_p")
	add_child_autofree(gs_a)
	assert_eq(gs_a.get_inventory().size, GameConfig.INVENTORY_DEFAULT_SIZE)
	assert_eq(gs_a.get_inventory().base_size, GameConfig.INVENTORY_DEFAULT_SIZE)
	assert_eq(gs_a.get_inventory().bonus_size, 0)

	gs_a.get_account_state().unlock_library_node("lib_unlock_runes")
	gs_a.get_account_state().unlock_library_node("lib_prestige_unlock")
	gs_a.get_inventory().wallet.try_add_aurum(5000)
	_add_mat(gs_a.get_inventory(), reg, "mat_green_slime", 20, ItemEnums.RarityType.COMMON)
	_add_mat(gs_a.get_inventory(), reg, "mat_purple_slime", 10, ItemEnums.RarityType.COMMON)
	_add_mat(gs_a.get_inventory(), reg, "mat_slime_core", 2, ItemEnums.RarityType.RARE)

	assert_true(LibraryResearchService.try_start_research(gs_a.get_account_state(), gs_a.get_inventory(), reg, "lib_bonus_inventory_slots", now_t).is_success)
	assert_eq(gs_a.get_inventory().size, 48)
	assert_true(LibraryResearchService.try_claim_research(gs_a.get_account_state(), 0, now_t + 900).is_success)
	assert_eq(gs_a.get_inventory().base_size, 48)
	assert_eq(gs_a.get_inventory().bonus_size, 4)
	assert_eq(gs_a.get_inventory().size, 52)

	# Clear starter items and add 50 non-stackable equipment items (> 48 base cap)
	gs_a.get_inventory().stacks.clear()
	for idx: int in range(50):
		var helm: Item = reg.create_item_from_record("inv_bonus_eq_%d" % idx, "eq_iron_helm", ItemEnums.RarityType.COMMON, {})
		assert_true(gs_a.get_inventory().try_add_item(ItemQuantityPair.new(helm, 1)).is_success)
	assert_eq(gs_a.get_inventory().stacks.size(), 50)
	assert_true(gs_a.save_inventory())

	# Confirm raw SQLite inventories.size stayed at base_size (48)
	var db_row: Dictionary = settings_a.get_database().fetch_one("SELECT size FROM inventories WHERE id = ? LIMIT 1;", ["inv_bonus_p"])
	assert_eq(int(db_row.get("size", 0)), 48)
	remove_child(gs_a)
	remove_child(settings_a)

	# Reload from disk: capacity must be 52 (not 56!), all 50 stacks intact
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, reg, "inv_bonus_p", null, "team_bonus_p")
	add_child_autofree(gs_b)
	assert_eq(gs_b.get_inventory().base_size, 48)
	assert_eq(gs_b.get_inventory().bonus_size, 4)
	assert_eq(gs_b.get_inventory().size, 52)
	assert_eq(gs_b.get_inventory().stacks.size(), 50)

	# InventoryView reflects 50/52
	var inv_view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	inv_view.set_services(local_dialogs, null, null, gs_b.get_team(), gs_b.get_world_map_progress())
	inv_view.init(gs_b.get_inventory())
	add_child_autofree(inv_view)
	await get_tree().process_frame
	assert_eq((inv_view.get_node("%SpaceLabel") as Label).text, "50/52")

	# Reset restores 48 base / 0 bonus
	assert_true(gs_b.reset_game_state())
	assert_eq(gs_b.get_inventory().base_size, 48)
	assert_eq(gs_b.get_inventory().bonus_size, 0)
	assert_eq(gs_b.get_inventory().size, 48)


func test_drop_chance_research_node_rolls_previews_and_ui() -> void:
	var reg: ItemRegistry = _make_reg()
	var now_t: int = 1_700_060_000
	var base_acct: AccountState = AccountState.new(0, "dc_base_acct")
	base_acct.unlock_library_node("lib_unlock_runes")
	base_acct.unlock_library_node("lib_prestige_unlock")
	var bonus_acct: AccountState = AccountState.new(0, "dc_bonus_acct")
	bonus_acct.unlock_library_node("lib_unlock_runes")
	bonus_acct.unlock_library_node("lib_prestige_unlock")

	var inv_res: Inventory = Inventory.new(10, Wallet.new(5000), [], "dc_res_inv")
	_add_mat(inv_res, reg, "mat_green_slime", 40, ItemEnums.RarityType.COMMON)
	_add_mat(inv_res, reg, "mat_purple_slime", 20, ItemEnums.RarityType.COMMON)
	_add_mat(inv_res, reg, "mat_slime_core", 5, ItemEnums.RarityType.RARE)

	# Blocked until lib_bonus_inventory_slots is completed
	var blocked: DomainResult = LibraryResearchService.try_start_research(bonus_acct, inv_res, reg, "lib_bonus_drop_chance", now_t)
	assert_true(blocked.is_failure())
	assert_eq(blocked.error_code, LibraryResearchService.ERROR_PREREQUISITES_NOT_MET)

	bonus_acct.unlock_library_node("lib_bonus_inventory_slots")
	assert_almost_eq(LibraryResearchService.get_drop_chance_bonus_pct(bonus_acct), 0.0, 0.0001)
	assert_true(LibraryResearchService.try_start_research(bonus_acct, inv_res, reg, "lib_bonus_drop_chance", now_t).is_success)
	assert_almost_eq(LibraryResearchService.get_drop_chance_bonus_pct(bonus_acct), 0.0, 0.0001)
	assert_true(LibraryResearchService.try_claim_research(bonus_acct, 0, now_t + 1200).is_success)
	assert_almost_eq(LibraryResearchService.get_drop_chance_bonus_pct(bonus_acct), 0.10, 0.0001)

	# Simulation-pure StageDropTable & StageEncounter previews + multiplicative Prestige stacking
	var woods: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var mods_drop: GlobalModifiers = GlobalModifiers.new()
	mods_drop.drop_chance_bonus_pct = 0.10
	var enc10_pure: StageEncounter = woods.build_encounter(10, 0)
	var enc10_boost: StageEncounter = woods.build_encounter(10, 0, mods_drop)
	assert_almost_eq(enc10_pure.drop_chance_bonus_pct, 0.0, 0.0001)
	assert_almost_eq(enc10_boost.drop_chance_bonus_pct, 0.10, 0.0001)
	assert_almost_eq(enc10_boost.drop_chance_multiplier, enc10_pure.drop_chance_multiplier * 1.10, 0.0001)

	var mat_p0_base: Array[Dictionary] = enc10_pure.drop_table.get_material_chance_drop_previews(reg, 10, true, 0)
	var mat_p0_boost: Array[Dictionary] = enc10_pure.drop_table.get_material_chance_drop_previews(reg, 10, true, 0, mods_drop)
	assert_eq(mat_p0_base.size(), mat_p0_boost.size())
	var checked_core: bool = false
	var checked_essence: bool = false
	for i: int in range(mat_p0_boost.size()):
		var item_id: String = str(mat_p0_boost[i]["item_definition_id"])
		if item_id == "mat_slime_core":
			assert_almost_eq(float(mat_p0_base[i]["overall_chance_pct"]), 25.0, 0.01)
			assert_almost_eq(float(mat_p0_boost[i]["overall_chance_pct"]), 27.5, 0.01)
			checked_core = true
		elif item_id == "mat_slime_king_essence":
			assert_almost_eq(float(mat_p0_base[i]["overall_chance_pct"]), 20.0, 0.01)
			assert_almost_eq(float(mat_p0_boost[i]["overall_chance_pct"]), 22.0, 0.01)
			checked_essence = true
	assert_true(checked_core and checked_essence)

	var mat_p10_base: Array[Dictionary] = enc10_pure.drop_table.get_material_chance_drop_previews(reg, 10, true, 10)
	var mat_p10_boost: Array[Dictionary] = enc10_pure.drop_table.get_material_chance_drop_previews(reg, 10, true, 10, mods_drop)
	assert_almost_eq(float(mat_p10_boost[0]["drop_chance_multiplier"]), float(mat_p10_base[0]["drop_chance_multiplier"]) * 1.10, 0.001)

	var char_base: Array[Dictionary] = enc10_pure.drop_table.get_character_drop_previews(10, true, 1, 30, 0)
	var char_boost: Array[Dictionary] = enc10_pure.drop_table.get_character_drop_previews(10, true, 1, 30, 0, mods_drop)
	if not char_base.is_empty():
		assert_almost_eq(float(char_boost[0]["drop_chance_pct"]), minf(100.0, float(char_base[0]["drop_chance_pct"]) * 1.10), 0.01)

	var enc2_pure: StageEncounter = woods.build_encounter(2, 0)
	var rune_base: Array[Dictionary] = enc2_pure.drop_table.get_rune_drop_previews(reg, 2, false, {}, 0)
	var rune_boost: Array[Dictionary] = enc2_pure.drop_table.get_rune_drop_previews(reg, 2, false, {}, 0, mods_drop)
	assert_false(rune_base.is_empty())
	assert_almost_eq(float(rune_base[0]["overall_chance_pct"]), 25.0, 0.01)
	assert_almost_eq(float(rune_boost[0]["overall_chance_pct"]), 27.5, 0.01)

	# Actual deterministic roll check: 0.92 * 1.10 = 1.012 (clamped 1.0) -> 20/20 drops via CombatRewardService
	var synth_entry: MaterialChanceDropEntry = MaterialChanceDropEntry.new({
		"item_id": "mat_green_slime",
		"drop_chance": 0.92,
		"min_quantity": 1,
		"max_quantity": 1,
		"rarity": "common",
	})
	var synth_table: StageDropTable = StageDropTable.new([], 1, 0, [], [], {}, 30, [synth_entry])
	var synth_enc: StageEncounter = StageEncounter.new({
		"map_id": "map_whispering_woods",
		"map_tier": 1,
		"stage_number": 1,
		"is_boss_stage": false,
		"drop_table": synth_table,
	})
	var base_hits: int = 0
	var bonus_hits: int = 0
	var rng_base: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_base.seed = 12345
	var rng_boost: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_boost.seed = 12345
	for _i: int in range(100):
		var res_base: CombatResult = CombatRewardService.settle_victory(synth_enc, null, Inventory.new(5, Wallet.new(0)), reg, null, rng_base, 1, base_acct)
		var res_boost: CombatResult = CombatRewardService.settle_victory(synth_enc, null, Inventory.new(5, Wallet.new(0)), reg, null, rng_boost, 1, bonus_acct)
		base_hits += res_base.dropped_pairs.size()
		bonus_hits += res_boost.dropped_pairs.size()
	assert_eq(bonus_hits, 100)
	assert_gt(base_hits, 0)
	assert_lt(base_hits, 100)

	# UI: MapStagesDialogView -> DropChancesDialogView shows 27.5% / 22.0% and Library Bonus label at P0
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var prog: WorldMapProgress = WorldMapProgress.new()
	var stages_view: MapStagesDialogView = MAP_STAGES_VIEW_SCENE.instantiate() as MapStagesDialogView
	stages_view.set_account_state(bonus_acct)
	stages_view.init("map_whispering_woods", prog, reg, local_dialogs, 10, false, 0)
	add_child_autofree(stages_view)
	await get_tree().process_frame
	var mat_slots: Array[SlotButtonView] = stages_view.get_material_chance_drop_slots()
	assert_gte(mat_slots.size(), 2)
	var saw_27_5: bool = false
	var saw_22_0: bool = false
	for slot: SlotButtonView in mat_slots:
		slot.pressed.emit()
		await get_tree().process_frame
		var dc_view: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
		assert_not_null(dc_view)
		var overall_txt: String = (dc_view.get_node("%OverallChanceLabel") as Label).text
		var bonus_lbl: Label = dc_view.get_node("%PrestigeBonusLabel") as Label
		assert_true(bonus_lbl.visible)
		assert_true(bonus_lbl.text.contains("+10%"))
		if overall_txt.contains("27.5%"):
			saw_27_5 = true
		elif overall_txt.contains("22.0%"):
			saw_22_0 = true
		local_dialogs.close_all()
		await get_tree().process_frame
	assert_true(saw_27_5 and saw_22_0)


func test_global_modifier_resolver_sources_and_hero_stat_parity() -> void:
	var reg: ItemRegistry = _make_reg()
	var custom_cfg: GameConfiguration = GameConfiguration.load_default().duplicate(false) as GameConfiguration
	var hero_node: LibraryResearchNodeDefinition = LibraryResearchNodeDefinition.new()
	hero_node.id = "lib_test_hero_stats"
	hero_node.name_key = "MOD_LIBRARY_RESEARCH"
	hero_node.duration_seconds = 0
	hero_node.unlock_kind = LibraryResearchNodeDefinition.UnlockKind.STAT_BONUS
	hero_node.unlock_target_id = "bonus_hero_test"
	hero_node.bonus_effects = {
		LibraryResearchNodeDefinition.BONUS_HERO_STAT_FLAT: {
			StatEnums.Type.P_DAMAGE: 7,
			StatEnums.Type.MAX_HEALTH: 25,
		},
		LibraryResearchNodeDefinition.BONUS_HERO_STAT_PCT: {
			StatEnums.Type.P_DAMAGE: 0.15,
			StatEnums.Type.MAX_HEALTH: 0.10,
		},
		LibraryResearchNodeDefinition.BONUS_RESEARCH_SLOTS: 1,
		LibraryResearchNodeDefinition.BONUS_OFFLINE_EXP_PCT: 0.05,
	}
	var custom_tree: LibraryResearchTreeDefinition = LibraryResearchTreeDefinition.new()
	custom_tree.nodes = LibraryResearchTreeDefinition.all_nodes()
	custom_tree.nodes.append(hero_node)
	custom_cfg.library_research_tree = custom_tree
	GameConfiguration.set_active(custom_cfg)
	LibraryResearchTreeDefinition.clear_catalog_cache()

	var settings: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings)
	var gs: GameStateService = GameStateService.new(settings, reg, "gm_inv", null, "gm_team")
	add_child_autofree(gs)
	var acct: AccountState = gs.get_account_state()
	var prog: WorldMapProgress = gs.get_world_map_progress()
	acct.unlock_library_node("lib_bonus_exp")
	acct.unlock_library_node("lib_stage_cleared_buff")
	acct.unlock_library_node("lib_test_hero_stats")
	prog.mark_stage_cleared("map_whispering_woods", 1)

	var mods: GlobalModifiers = gs.get_global_modifiers()
	assert_almost_eq(mods.exp_bonus_pct, 0.05, 0.0001)
	assert_almost_eq(mods.cleared_stage_buff_pct, 0.10, 0.0001)
	assert_almost_eq(mods.active_stage_buff_pct, 0.10, 0.0001)
	assert_almost_eq(mods.offline_exp_bonus_pct, 0.05, 0.0001)
	assert_eq(mods.research_slots_bonus, 1)
	assert_eq(LibraryResearchService.get_max_concurrent_slots(acct), GameConfiguration.get_library_base_research_slots() + 1)
	assert_gte(mods.sources.size(), 6)

	var mona: Character = Character.new("gm_k", "Mona", 0, "", 0, "knight")
	var team: Team = Team.new([Member.new(mona, true, 0)], "gm_t")
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1, 0, mods)
	var eng: CombatEngine = CombatEngine.new()
	eng.setup(team.active_members, enc, null, 0.0, 60.0, team, mods)
	var h0: CombatUnit = eng.heroes[0]
	assert_true(eng.has_cleared_stage_buff())
	assert_true(h0.has_status("stage_buff"))

	var base_pdmg: int = mona.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value()
	var base_hp: int = mona.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var delta_pdmg: int = mods.compute_hero_stat_bonus_delta(StatEnums.Type.P_DAMAGE, base_pdmg, true)
	var delta_hp: int = mods.compute_hero_stat_bonus_delta(StatEnums.Type.MAX_HEALTH, base_hp, true)
	assert_eq(base_pdmg + delta_pdmg, h0.get_effective_stat(StatEnums.Type.P_DAMAGE))
	assert_eq(base_hp + delta_hp, h0.max_hp)
	assert_eq(base_hp + delta_hp, h0.get_effective_stat(StatEnums.Type.MAX_HEALTH))

	var breakdown: Array[Dictionary] = mods.get_stat_breakdown_entries(StatEnums.Type.P_DAMAGE, base_pdmg, true)
	assert_eq(breakdown.size(), 2)
	assert_eq(str(breakdown[0]["node_name"]), "LibraryStatBonusContributionRow")
	assert_eq(str(breakdown[1]["node_name"]), "StageBuffContributionRow")
	assert_eq(int(breakdown[0]["delta"]) + int(breakdown[1]["delta"]), delta_pdmg)

	# StatView & StatContributionsView parity
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var contrib_view: StatContributionsView = preload("res://scenes/ui/dialogs/stat_contributions_view.tscn").instantiate() as StatContributionsView
	contrib_view.init(mona.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE), mona, null, prog, true, acct)
	add_child_autofree(contrib_view)
	await get_tree().process_frame
	assert_not_null(contrib_view.get_node("%Contributions").get_node_or_null("LibraryStatBonusContributionRow"))
	assert_not_null(contrib_view.get_node("%Contributions").get_node_or_null("StageBuffContributionRow"))
	assert_eq(
		((contrib_view.get_node("%Total") as KeyValuePairView).get_node("%ValueLabel") as Label).text,
		GameConfig.format_number(h0.get_effective_stat(StatEnums.Type.P_DAMAGE))
	)

	GameConfiguration.reset_active()
	LibraryResearchTreeDefinition.clear_catalog_cache()


func test_library_node_detail_inline_aurum_icons() -> void:
	var reg: ItemRegistry = _make_reg()
	var acct: AccountState = AccountState.new(0, "aurum_icon_acct")
	var inv: Inventory = Inventory.new(10, Wallet.new(0), [], "aurum_icon_inv")
	var runes_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_unlock_runes")
	var aurum_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id("lib_bonus_aurum")
	assert_not_null(runes_node)
	assert_not_null(aurum_node)

	var detail_scene: PackedScene = preload("res://scenes/ui/dialogs/library_node_detail_dialog_view.tscn")
	var detail_err: LibraryNodeDetailDialogView = detail_scene.instantiate() as LibraryNodeDetailDialogView
	detail_err.init(runes_node, LibraryResearchService.get_node_status(acct, inv, runes_node, 1000, reg))
	add_child_autofree(detail_err)
	await get_tree().process_frame
	var err_rtl: RichTextLabel = detail_err.get_node("%ErrorLabel") as RichTextLabel
	assert_true(err_rtl.visible)
	assert_true(err_rtl.text.contains(AurumTextFormatter.AURUM_ICON_PATH))

	var detail_desc: LibraryNodeDetailDialogView = detail_scene.instantiate() as LibraryNodeDetailDialogView
	detail_desc.init(aurum_node, LibraryResearchService.get_node_status(acct, inv, aurum_node, 1000, reg))
	add_child_autofree(detail_desc)
	await get_tree().process_frame
	var desc_rtl: RichTextLabel = detail_desc.get_node("%DescriptionLabel") as RichTextLabel
	assert_true(desc_rtl.text.contains(AurumTextFormatter.AURUM_ICON_PATH))
