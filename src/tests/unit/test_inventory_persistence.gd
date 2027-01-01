extends GutTest

## Unit/integration tests for SQLite schema v2, ItemRegistry, InventoryRepository,
## GameStateService autoload persistence/reset, and BottomNavigationView wiring.

const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const TEST_DB: String = "user://test_inventory_persistence.db"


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


func _build_registry_and_defs() -> Dictionary:
	var registry: ItemRegistry = ItemRegistry.create_default()
	var profile: RarityProfile = registry.get_all_rarities_profile()
	var common: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var epic: Rarity = registry.get_rarity(ItemEnums.RarityType.EPIC)

	var apple_def: MaterialDefinition = MaterialDefinition.new(
		"mat_apple",
		"Apple",
		"Fresh apple",
		99,
		5,
		10,
		"res://icon.svg",
		profile
	)
	var iron_def: MaterialDefinition = MaterialDefinition.new(
		"mat_iron",
		"Iron Scrap",
		"Scrap metal",
		99,
		4,
		8,
		"res://icon.svg",
		profile
	)
	var scrap_profile: ScrapProfile = ScrapProfile.new([ItemStack.new(MaterialItem.new(iron_def, common), 2)])
	var helm_stats: StatGroup = StatGroup.new(
		StatEnums.ModifierCategory.BASE,
		{StatEnums.Type.P_DEFENSE: 10}
	)
	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm",
		"Iron Helm",
		"Helm",
		1,
		50,
		120,
		"res://icon.svg",
		helm_stats,
		ItemEnums.EquipmentSlot.HEAD,
		"",
		profile,
		scrap_profile
	)

	registry.register_definition(apple_def)
	registry.register_definition(iron_def)
	registry.register_definition(helm_def)

	return {
		"registry": registry,
		"apple_def": apple_def,
		"iron_def": iron_def,
		"helm_def": helm_def,
		"common": common,
		"epic": epic,
	}


func test_game_state_autoload_registered_and_v2_schema_created() -> void:
	var gs_node: Node = get_node_or_null("/root/GameState")
	assert_not_null(gs_node, "GameState autoload should be registered at /root/GameState.")
	assert_true(gs_node is GameStateService)
	assert_eq(GameStateService.instance, gs_node)
	assert_not_null((gs_node as GameStateService).get_inventory())

	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(), "Database should migrate to latest schema: %s" % db.last_error)
	assert_eq(db.get_schema_version(), DatabaseMigrations.LATEST_SCHEMA_VERSION)

	var tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('inventories', 'inventory_stacks') ORDER BY name ASC;"
	)
	assert_eq(tables.size(), 2)
	assert_eq(str(tables[0].get("name", "")), "inventories")
	assert_eq(str(tables[1].get("name", "")), "inventory_stacks")
	db.close()


func test_inventory_repository_save_load_round_trip_with_equipment_upgrades() -> void:
	var data: Dictionary = _build_registry_and_defs()
	var registry: ItemRegistry = data["registry"] as ItemRegistry
	var apple_def: MaterialDefinition = data["apple_def"] as MaterialDefinition
	var helm_def: ArmorDefinition = data["helm_def"] as ArmorDefinition
	var common: Rarity = data["common"] as Rarity
	var epic: Rarity = data["epic"] as Rarity

	var db_a: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_a.open())

	var inv: Inventory = Inventory.new(16, Wallet.new(2500), [], "custom_inv")
	inv.try_add_item(ItemQuantityPair.new(MaterialItem.new(apple_def, common), 7))

	var helm: Armor = Armor.new(helm_def, epic, null, "helm_upgrade_1")
	helm.upgrade(StatGroup.new(
		StatEnums.ModifierCategory.UPGRADE,
		{StatEnums.Type.P_DEFENSE: 5, StatEnums.Type.STRENGTH: 4}
	))
	inv.try_add_item(ItemQuantityPair.new(helm, 1))

	assert_true(InventoryRepository.save_inventory(db_a, inv))
	assert_true(InventoryRepository.has_inventory(db_a, "custom_inv"))
	db_a.close()

	var db_b: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_b.open())
	var loaded: Inventory = InventoryRepository.load_inventory(db_b, registry, "custom_inv")
	assert_not_null(loaded)
	assert_eq(loaded.id, "custom_inv")
	assert_eq(loaded.size, 16)
	assert_eq(loaded.wallet.aurum, 2500)
	assert_eq(loaded.stacks.size(), 2)

	assert_eq(loaded.stacks[0].item.definition.id, "mat_apple")
	assert_eq(loaded.stacks[0].quantity, 7)

	assert_true(loaded.stacks[1] is EquipmentStack)
	assert_true(loaded.stacks[1].item is Armor)
	var loaded_armor: Armor = loaded.stacks[1].item as Armor
	assert_eq(loaded_armor.id, "helm_upgrade_1")
	assert_eq(loaded_armor.rarity.rarity_type, ItemEnums.RarityType.EPIC)

	var total_stats: StatGroup = loaded_armor.get_total_stats()
	# Epic default modifier is 1.45 -> P_DEFENSE (10+5)*1.45=22, STRENGTH 4*1.45=6
	assert_eq(total_stats.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 22)
	assert_eq(total_stats.get_by_type(StatEnums.Type.STRENGTH).get_value(), 6)

	var potion_def: ConsumableDefinition = ConsumableDefinition.new(
		"con_potion",
		"Health Potion",
		"Restores HP",
		20,
		10,
		25,
		"",
		registry.get_all_rarities_profile()
	)
	registry.register_definition(potion_def)
	var created_consumable: Item = registry.create_item_from_record("con_1", "con_potion", ItemEnums.RarityType.COMMON)
	assert_true(created_consumable is Consumable)
	var cloned_consumable: Item = created_consumable.clone_item("con_2")
	assert_true(cloned_consumable is Consumable)

	var con_inv: Inventory = Inventory.new(8, Wallet.new(0), [], "con_inv")
	con_inv.try_add_item(ItemQuantityPair.new(created_consumable, 4))
	assert_true(InventoryRepository.save_inventory(db_b, con_inv))
	var loaded_con_inv: Inventory = InventoryRepository.load_inventory(db_b, registry, "con_inv")
	assert_not_null(loaded_con_inv)
	assert_eq(loaded_con_inv.stacks.size(), 1)
	assert_true(loaded_con_inv.stacks[0].item is Consumable)
	assert_eq(loaded_con_inv.stacks[0].quantity, 4)

	db_b.close()


func test_game_state_service_auto_saves_reloads_and_resets_on_data_reset() -> void:
	var data: Dictionary = _build_registry_and_defs()
	var registry: ItemRegistry = data["registry"] as ItemRegistry
	var apple_def: MaterialDefinition = data["apple_def"] as MaterialDefinition
	var iron_def: MaterialDefinition = data["iron_def"] as MaterialDefinition
	var common: Rarity = data["common"] as Rarity
	var epic: Rarity = data["epic"] as Rarity

	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB, audio_a, haptics_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, registry)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var inv_a: Inventory = gs_a.get_inventory()
	assert_not_null(inv_a)
	inv_a.try_add_item(ItemQuantityPair.new(MaterialItem.new(apple_def, common), 5))
	inv_a.wallet.try_add_aurum(1200)
	inv_a.try_add_item(ItemQuantityPair.new(MaterialItem.new(iron_def, epic), 3))
	inv_a.sort_stacks(ItemEnums.SortProperty.RARITY, ItemEnums.SortProperty.NAME, ItemEnums.SortDirection.DESCENDING)
	assert_false(gs_a.is_dirty(), "Inventory mutations should auto-save cleanly.")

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

	var inv_b: Inventory = gs_b.get_inventory()
	assert_eq(inv_b.wallet.aurum, 1200)
	assert_eq(inv_b.stacks.size(), 2)
	assert_eq(inv_b.stacks[0].item.definition.id, "mat_iron")
	assert_eq(inv_b.stacks[0].quantity, 3)

	assert_true(settings_b.reset_all_settings())
	assert_eq(gs_b.get_inventory().wallet.aurum, 0)
	assert_eq(gs_b.get_inventory().stacks.size(), 0)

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

	assert_eq(gs_c.get_inventory().wallet.aurum, 0)
	assert_eq(gs_c.get_inventory().stacks.size(), 0)


func test_bottom_navigation_uses_game_state_inventory_and_persists_scrap() -> void:
	var data: Dictionary = _build_registry_and_defs()
	var registry: ItemRegistry = data["registry"] as ItemRegistry
	var helm_def: ArmorDefinition = data["helm_def"] as ArmorDefinition
	var epic: Rarity = data["epic"] as Rarity

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	var gs: GameStateService = GameStateService.new(settings_svc, registry)
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)
	add_child_autofree(gs)

	gs.get_inventory().wallet.try_add_aurum(300)
	gs.get_inventory().try_add_item(ItemQuantityPair.new(Armor.new(helm_def, epic, null, "helm_scrap_db"), 1))

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(dialogs_svc)
	nav.set_game_state(gs)
	add_child_autofree(nav)

	(nav.get_node("%InventoryButton") as BaseButton).pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 1)
	var inv_dialog: DialogView = dialogs_svc.get_current_dialog()
	var inv_view: InventoryView = inv_dialog.get_content_container().get_child(0) as InventoryView
	assert_not_null(inv_view)
	inv_view.set_services(dialogs_svc, settings_svc)
	assert_eq((inv_view.get_node("%Aurum") as Label).text, "300")
	assert_eq((inv_view.get_node("%SpaceLabel") as Label).text, "1/48")

	var grid: ItemStackGridView = inv_view.get_node("%ItemStackGridView") as ItemStackGridView
	var helm_slot: SlotButtonView = grid.get_slots()[0]
	(helm_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 2)

	var detail_dialog: DialogView = dialogs_svc.get_current_dialog()
	var detail_view: ItemStackDetailView = detail_dialog.get_content_container().get_child(0) as ItemStackDetailView
	var actions_container: Control = detail_view.get_node("%ActionsContainer") as Control
	assert_eq(actions_container.get_child_count(), 1)
	var scrap_btn: Button = actions_container.get_child(0) as Button
	scrap_btn.pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 3)
	assert_true(inv_dialog.visible, "Inventory dialog must stay visible while ScrapConfirmView is open.")
	assert_true(detail_dialog.visible, "Item detail dialog must stay visible while ScrapConfirmView is open.")
	assert_gt(dialogs_svc.get_current_dialog().layer, detail_dialog.layer)

	var scrap_view_cancel: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	assert_not_null(scrap_view_cancel)
	(scrap_view_cancel.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 2)
	assert_eq(gs.get_inventory().stacks.size(), 1)
	assert_eq(gs.get_inventory().stacks[0].item.definition.id, "eq_helm")

	scrap_btn.pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 3)
	var scrap_view_confirm: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	assert_not_null(scrap_view_confirm)
	(scrap_view_confirm.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	dialogs_svc.close_all()

	var reloaded: Inventory = InventoryRepository.load_inventory(settings_svc.get_database(), registry)
	assert_not_null(reloaded)
	assert_eq(reloaded.wallet.aurum, 300)
	assert_eq(reloaded.stacks.size(), 1)
	assert_eq(reloaded.stacks[0].item.definition.id, "mat_iron")
	assert_eq(reloaded.stacks[0].quantity, 3)


func test_resource_catalog_and_starter_assets_load_cleanly() -> void:
	var catalog: ItemCatalog = ResourceLoader.load("res://data/item_catalog.tres") as ItemCatalog
	var starter: StarterInventoryConfig = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	assert_not_null(catalog)
	assert_not_null(starter)
	assert_eq(catalog.rarities.size(), 6)
	assert_eq(catalog.definitions.size(), 50)

	var registry: ItemRegistry = ItemRegistry.from_catalog(catalog)
	var legendary: Rarity = registry.get_rarity(ItemEnums.RarityType.LEGENDARY)
	assert_not_null(legendary)
	assert_eq(legendary.rarity_stat_modifiers.size(), 1)
	assert_eq(legendary.rarity_stat_modifiers[0].stat_type, StatEnums.Type.MAX_HEALTH)
	assert_almost_eq(legendary.rarity_stat_modifiers[0].value, 1.9, 0.001)

	assert_true(registry.has_definition("mat_apple"))
	assert_true(registry.has_definition("mat_iron_scrap"))
	assert_true(registry.has_definition("eq_iron_helm"))
	assert_true(registry.has_definition("con_cake"))

	var fixed_items: Array[Dictionary] = [
		{"id": "mat_green_slime", "rarity": ItemEnums.RarityType.COMMON, "icon": "res://assets/icons/icon_green_slime.png", "en": "Green Slime", "de": "Grüner Schleim"},
		{"id": "mat_purple_slime", "rarity": ItemEnums.RarityType.COMMON, "icon": "res://assets/icons/icon_purple_slime.png", "en": "Purple Slime", "de": "Violetter Schleim"},
		{"id": "mat_slime_core", "rarity": ItemEnums.RarityType.RARE, "icon": "res://assets/icons/icon_slime_core.png", "en": "Slime Core", "de": "Schleimkern"},
		{"id": "mat_slime_king_essence", "rarity": ItemEnums.RarityType.EPIC, "icon": "res://assets/icons/icon_slime_king_essence.png", "en": "Slime King Essence", "de": "Essenz des Schleimkönigs"},
		{"id": "key_stone_mountains", "rarity": ItemEnums.RarityType.EPIC, "icon": "res://assets/icons/icon_key_stone_mountains.png", "en": "Key to Stone Mountains", "de": "Schlüssel zum Steingebirge"},
		{"id": "mat_wolf_pelt", "rarity": ItemEnums.RarityType.COMMON, "icon": "res://assets/icons/icon_wolf_pelt.png", "en": "Wolf Pelt", "de": "Wolfsfell"},
		{"id": "mat_wolf_fang", "rarity": ItemEnums.RarityType.RARE, "icon": "res://assets/icons/icon_wolf_fang.png", "en": "Sharp Wolf Fang", "de": "Scharfer Wolfszahn"},
		{"id": "mat_alpha_wolf_claw", "rarity": ItemEnums.RarityType.EPIC, "icon": "res://assets/icons/icon_alpha_wolf_claw.png", "en": "Alpha Wolf Claw", "de": "Klaue des Alphawolfs"},
		{"id": "mat_toxic_cap", "rarity": ItemEnums.RarityType.COMMON, "icon": "res://assets/icons/icon_toxic_cap.png", "en": "Toxic Cap", "de": "Giftkappe"},
		{"id": "mat_venom_spore", "rarity": ItemEnums.RarityType.RARE, "icon": "res://assets/icons/icon_venom_spore.png", "en": "Venom Spore", "de": "Giftspore"},
		{"id": "mat_mycelium_heart", "rarity": ItemEnums.RarityType.EPIC, "icon": "res://assets/icons/icon_mycelium_heart.png", "en": "Mycelium Heart", "de": "Myzelherz"},
		{"id": "mat_razor_leaf", "rarity": ItemEnums.RarityType.COMMON, "icon": "res://assets/icons/icon_razor_leaf.png", "en": "Razor Leaf", "de": "Rasierblatt"},
		{"id": "mat_dandelion_fluff", "rarity": ItemEnums.RarityType.RARE, "icon": "res://assets/icons/icon_dandelion_fluff.png", "en": "Dandelion Fluff", "de": "Löwenzahnflaum"},
		{"id": "mat_sovereign_crown_petal", "rarity": ItemEnums.RarityType.EPIC, "icon": "res://assets/icons/icon_sovereign_crown_petal.png", "en": "Sovereign Dandelion Crown", "de": "Fürsten-Löwenzahnkrone"},
	]
	for fi: Dictionary in fixed_items:
		var fid: String = str(fi["id"])
		var fdef: ItemDefinition = registry.get_definition(fid)
		assert_not_null(fdef, "Missing item definition '%s'" % fid)
		var expected_rt: ItemEnums.RarityType = int(fi["rarity"]) as ItemEnums.RarityType
		assert_eq(fdef.get_fixed_rarity_type(), int(expected_rt))
		var created: Item = registry.create_item_from_record("", fid, ItemEnums.RarityType.MYTHIC, {})
		assert_not_null(created)
		assert_eq(created.rarity.rarity_type, expected_rt, "Fixed rarity must override requested rarity for '%s'" % fid)
		var fthumb: Texture2D = fdef.get_thumbnail()
		assert_not_null(fthumb)
		assert_eq(fthumb.resource_path, str(fi["icon"]))
		assert_eq(fthumb.get_size(), Vector2(24, 24))
		TranslationServer.set_locale("en")
		assert_eq(fdef.get_localized_name(), str(fi["en"]))
		TranslationServer.set_locale("de")
		assert_eq(fdef.get_localized_name(), str(fi["de"]))
	TranslationServer.set_locale("en")

	var cake_def: ConsumableDefinition = registry.get_definition("con_cake") as ConsumableDefinition
	assert_not_null(cake_def)
	assert_eq(cake_def.category, ItemEnums.ItemCategory.CONSUMABLE)
	assert_eq(cake_def.target_scope, ConsumableDefinition.TargetScope.TEAM)
	assert_eq(cake_def.duration_turns, 25)
	assert_eq(int(cake_def.stat_bonuses[StatEnums.Type.INTELLIGENCE]), 5)
	assert_eq(int(cake_def.stat_bonuses[StatEnums.Type.ENDURANCE]), 5)
	var cake_thumb: Texture2D = cake_def.get_thumbnail()
	assert_not_null(cake_thumb)
	assert_eq(cake_thumb.resource_path, "res://assets/icons/icon_cake.png")
	assert_eq(cake_thumb.get_size(), Vector2(24, 24))
	TranslationServer.set_locale("en")
	assert_eq(cake_def.get_localized_name(), "Cake")
	TranslationServer.set_locale("de")
	assert_eq(cake_def.get_localized_name(), "Kuchen")
	TranslationServer.set_locale("en")

	var apple_def: MaterialDefinition = registry.get_definition("mat_apple") as MaterialDefinition
	var iron_scrap_def: MaterialDefinition = registry.get_definition("mat_iron_scrap") as MaterialDefinition
	var helm_def: ArmorDefinition = registry.get_definition("eq_iron_helm") as ArmorDefinition
	assert_not_null(apple_def)
	assert_not_null(iron_scrap_def)
	assert_not_null(helm_def)

	var apple_thumb: Texture2D = apple_def.get_thumbnail()
	var iron_scrap_thumb: Texture2D = iron_scrap_def.get_thumbnail()
	var helm_thumb: Texture2D = helm_def.get_thumbnail()
	assert_not_null(apple_thumb)
	assert_not_null(iron_scrap_thumb)
	assert_not_null(helm_thumb)
	assert_eq(apple_thumb.resource_path, "res://assets/icons/icon_apple.png")
	assert_eq(iron_scrap_thumb.resource_path, "res://assets/icons/icon_iron_scrap.png")
	assert_eq(helm_thumb.resource_path, "res://assets/icons/icon_iron_helm.png")
	assert_eq(apple_thumb.get_size(), Vector2(24, 24))
	assert_eq(iron_scrap_thumb.get_size(), Vector2(24, 24))
	assert_eq(helm_thumb.get_size(), Vector2(24, 24))

	TranslationServer.set_locale("en")
	assert_eq(apple_def.get_localized_name(), "Apple")
	assert_eq(apple_def.get_localized_description(), "A crisp red apple.")
	assert_eq(iron_scrap_def.get_localized_name(), "Iron Scrap")
	assert_eq(iron_scrap_def.get_localized_description(), "Salvaged metal from scrapped gear.")
	assert_eq(helm_def.get_localized_name(), "Iron Helm")
	assert_eq(helm_def.get_localized_description(), "Sturdy starter iron helmet.")

	TranslationServer.set_locale("de")
	assert_eq(apple_def.get_localized_name(), "Apfel")
	assert_eq(apple_def.get_localized_description(), "Ein knackiger roter Apfel.")
	assert_eq(iron_scrap_def.get_localized_name(), "Eisenschrott")
	assert_eq(iron_scrap_def.get_localized_description(), "Wiederverwertetes Metall aus zerlegter Ausrüstung.")
	assert_eq(helm_def.get_localized_name(), "Eisenhelm")
	assert_eq(helm_def.get_localized_description(), "Robuster Eisenhelm für den Einstieg.")

	# Verify ItemContainer sorts using localized display names ("Common" < "Iron Scrap" in en; "Eisenschrott" < "Gewöhnlich" in de).
	var custom_def: MaterialDefinition = MaterialDefinition.new(
		"mat_custom_sort",
		"RARITY_COMMON",
		"",
		99,
		1,
		2,
		"",
		registry.get_all_rarities_profile()
	)
	var common_rarity: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var sort_inv: Inventory = Inventory.new(4, Wallet.new(0), [], "sort_loc_test")
	sort_inv.try_add_item(ItemQuantityPair.new(MaterialItem.new(iron_scrap_def, common_rarity), 1))
	sort_inv.try_add_item(ItemQuantityPair.new(MaterialItem.new(custom_def, common_rarity), 1))

	TranslationServer.set_locale("en")
	sort_inv.sort_stacks(ItemEnums.SortProperty.NAME, ItemEnums.SortProperty.NAME, ItemEnums.SortDirection.ASCENDING)
	assert_eq(sort_inv.stacks[0].item.definition.id, "mat_custom_sort")
	assert_eq(sort_inv.stacks[1].item.definition.id, "mat_iron_scrap")

	TranslationServer.set_locale("de")
	sort_inv.sort_stacks(ItemEnums.SortProperty.NAME, ItemEnums.SortProperty.NAME, ItemEnums.SortDirection.ASCENDING)
	assert_eq(sort_inv.stacks[0].item.definition.id, "mat_iron_scrap")
	assert_eq(sort_inv.stacks[1].item.definition.id, "mat_custom_sort")
	TranslationServer.set_locale("en")
	assert_eq(int(helm_def.base_stats[StatEnums.Type.MAX_HEALTH]), 10)
	assert_eq(int(helm_def.base_stats[StatEnums.Type.STRENGTH]), 7)
	assert_not_null(helm_def.scrap_profile)

	var rare_scrap: Array[ItemStack] = helm_def.scrap_profile.get_yield_for_rarity(ItemEnums.RarityType.RARE, registry)
	assert_eq(rare_scrap.size(), 1)
	assert_eq(rare_scrap[0].item.definition.id, "mat_iron_scrap")
	assert_eq(rare_scrap[0].quantity, int(2.0 * pow(1.2, 2.0)))

	var epic_scrap: Array[ItemStack] = helm_def.scrap_profile.get_yield_for_rarity(ItemEnums.RarityType.EPIC, registry)
	assert_eq(epic_scrap.size(), 1)
	assert_eq(epic_scrap[0].quantity, 3)

	var gs_autoload: GameStateService = get_node("/root/GameState") as GameStateService
	assert_true(gs_autoload.get_registry().has_definition("eq_iron_helm"))
	assert_true(gs_autoload.get_registry().has_definition("con_cake"))

	var viking_expected: Array[Dictionary] = [
		{"id": "eq_viking_helm", "en": "Viking Helm", "de": "Wikingerhelm", "icon": "res://assets/icons/icon_viking_helm.png", "overlay": "res://assets/sprites/equipment/chibi/viking_helm.png"},
		{"id": "eq_viking_chest", "en": "Viking Armor", "de": "Wikingerrüstung", "icon": "res://assets/icons/icon_viking_chest.png", "overlay": "res://assets/sprites/equipment/chibi/viking_chest.png"},
		{"id": "eq_viking_hands", "en": "Viking Bracers", "de": "Wikinger-Armschienen", "icon": "res://assets/icons/icon_viking_hands.png", "overlay": "res://assets/sprites/equipment/chibi/viking_hands.png"},
		{"id": "eq_viking_feet", "en": "Viking Boots", "de": "Wikingerstiefel", "icon": "res://assets/icons/icon_viking_feet.png", "overlay": "res://assets/sprites/equipment/chibi/viking_feet.png"},
		{"id": "eq_viking_sword", "en": "Viking Sword", "de": "Wikingerschwert", "icon": "res://assets/icons/icon_viking_sword.png", "overlay": "res://assets/sprites/equipment/chibi/viking_sword.png"},
		{"id": "eq_viking_shield", "en": "Viking Shield", "de": "Wikingerschild", "icon": "res://assets/icons/icon_viking_shield.png", "overlay": "res://assets/sprites/equipment/chibi/viking_shield.png"},
	]
	for entry: Dictionary in viking_expected:
		var vid: String = str(entry["id"])
		assert_true(registry.has_definition(vid), "Missing catalog definition %s" % vid)
		assert_true(gs_autoload.get_registry().has_definition(vid), "Missing autoload definition %s" % vid)
		var vdef: EquipmentDefinition = registry.get_definition(vid) as EquipmentDefinition
		assert_not_null(vdef)
		assert_not_null(vdef.get_thumbnail())
		assert_eq(vdef.get_thumbnail().resource_path, str(entry["icon"]))
		assert_not_null(vdef.get_visual())
		assert_not_null(vdef.get_visual().get_texture())
		assert_eq(vdef.get_visual().get_texture().resource_path, str(entry["overlay"]))
		TranslationServer.set_locale("en")
		assert_eq(vdef.get_localized_name(), str(entry["en"]))
		TranslationServer.set_locale("de")
		assert_eq(vdef.get_localized_name(), str(entry["de"]))
	var mage_expected: Array[Dictionary] = [
		{"id": "eq_mage_helm", "en": "Mage Hood", "de": "Magierkapuze", "icon": "res://assets/icons/icon_mage_helm.png", "overlay": "res://assets/sprites/equipment/chibi/mage_helm.png"},
		{"id": "eq_mage_chest", "en": "Mage Robe", "de": "Magierrobe", "icon": "res://assets/icons/icon_mage_chest.png", "overlay": "res://assets/sprites/equipment/chibi/mage_chest.png"},
		{"id": "eq_mage_hands", "en": "Mage Gloves", "de": "Magierhandschuhe", "icon": "res://assets/icons/icon_mage_hands.png", "overlay": "res://assets/sprites/equipment/chibi/mage_hands.png"},
		{"id": "eq_mage_feet", "en": "Mage Boots", "de": "Magierstiefel", "icon": "res://assets/icons/icon_mage_feet.png", "overlay": "res://assets/sprites/equipment/chibi/mage_feet.png"},
	]
	for entry: Dictionary in mage_expected:
		var mid: String = str(entry["id"])
		assert_true(registry.has_definition(mid), "Missing catalog definition %s" % mid)
		assert_true(gs_autoload.get_registry().has_definition(mid), "Missing autoload definition %s" % mid)
		var mdef: EquipmentDefinition = registry.get_definition(mid) as EquipmentDefinition
		assert_not_null(mdef)
		assert_not_null(mdef.get_thumbnail())
		assert_eq(mdef.get_thumbnail().resource_path, str(entry["icon"]))
		assert_not_null(mdef.get_visual())
		assert_not_null(mdef.get_visual().get_texture())
		assert_eq(mdef.get_visual().get_texture().resource_path, str(entry["overlay"]))
		if mid == "eq_mage_helm":
			assert_true(mdef.get_visual().uses_equipment_hair)
			assert_false(mdef.get_visual().hides_hair)
		TranslationServer.set_locale("en")
		assert_eq(mdef.get_localized_name(), str(entry["en"]))
		TranslationServer.set_locale("de")
		assert_eq(mdef.get_localized_name(), str(entry["de"]))
	var priest_expected: Array[Dictionary] = [
		{"id": "eq_priest_helm", "en": "Priest Hood", "de": "Priesterkapuze", "icon": "res://assets/icons/icon_priest_helm.png", "overlay": "res://assets/sprites/equipment/chibi/priest_helm.png"},
		{"id": "eq_priest_chest", "en": "Priest Robe", "de": "Priesterrobe", "icon": "res://assets/icons/icon_priest_chest.png", "overlay": "res://assets/sprites/equipment/chibi/priest_chest.png"},
		{"id": "eq_priest_hands", "en": "Priest Cuffs", "de": "Priesterstulpen", "icon": "res://assets/icons/icon_priest_hands.png", "overlay": "res://assets/sprites/equipment/chibi/priest_hands.png"},
		{"id": "eq_priest_feet", "en": "Priest Boots", "de": "Priesterstiefel", "icon": "res://assets/icons/icon_priest_feet.png", "overlay": "res://assets/sprites/equipment/chibi/priest_feet.png"},
	]
	for entry: Dictionary in priest_expected:
		var pid: String = str(entry["id"])
		assert_true(registry.has_definition(pid), "Missing catalog definition %s" % pid)
		assert_true(gs_autoload.get_registry().has_definition(pid), "Missing autoload definition %s" % pid)
		var pdef: EquipmentDefinition = registry.get_definition(pid) as EquipmentDefinition
		assert_not_null(pdef)
		assert_not_null(pdef.get_thumbnail())
		assert_eq(pdef.get_thumbnail().resource_path, str(entry["icon"]))
		assert_not_null(pdef.get_visual())
		assert_not_null(pdef.get_visual().get_texture())
		assert_eq(pdef.get_visual().get_texture().resource_path, str(entry["overlay"]))
		if pid == "eq_priest_helm":
			assert_true(pdef.get_visual().uses_equipment_hair)
			assert_false(pdef.get_visual().hides_hair)
		TranslationServer.set_locale("en")
		assert_eq(pdef.get_localized_name(), str(entry["en"]))
		TranslationServer.set_locale("de")
		assert_eq(pdef.get_localized_name(), str(entry["de"]))
	var ranger_expected: Array[Dictionary] = [
		{"id": "eq_ranger_helm", "en": "Ranger Hood", "de": "Waldläuferkapuze", "icon": "res://assets/icons/icon_ranger_helm.png", "overlay": "res://assets/sprites/equipment/chibi/ranger_helm.png"},
		{"id": "eq_ranger_chest", "en": "Ranger Tunic", "de": "Waldläufertunika", "icon": "res://assets/icons/icon_ranger_chest.png", "overlay": "res://assets/sprites/equipment/chibi/ranger_chest.png"},
		{"id": "eq_ranger_hands", "en": "Ranger Gloves", "de": "Waldläuferhandschuhe", "icon": "res://assets/icons/icon_ranger_hands.png", "overlay": "res://assets/sprites/equipment/chibi/ranger_hands.png"},
		{"id": "eq_ranger_feet", "en": "Ranger Boots", "de": "Waldläuferstiefel", "icon": "res://assets/icons/icon_ranger_feet.png", "overlay": "res://assets/sprites/equipment/chibi/ranger_feet.png"},
	]
	for entry: Dictionary in ranger_expected:
		var rid: String = str(entry["id"])
		assert_true(registry.has_definition(rid), "Missing catalog definition %s" % rid)
		assert_true(gs_autoload.get_registry().has_definition(rid), "Missing autoload definition %s" % rid)
		var rdef: EquipmentDefinition = registry.get_definition(rid) as EquipmentDefinition
		assert_not_null(rdef)
		assert_not_null(rdef.get_thumbnail())
		assert_eq(rdef.get_thumbnail().resource_path, str(entry["icon"]))
		assert_not_null(rdef.get_visual())
		assert_not_null(rdef.get_visual().get_texture())
		assert_eq(rdef.get_visual().get_texture().resource_path, str(entry["overlay"]))
		if rid == "eq_ranger_helm":
			assert_true(rdef.get_visual().uses_equipment_hair)
			assert_false(rdef.get_visual().hides_hair)
		TranslationServer.set_locale("en")
		assert_eq(rdef.get_localized_name(), str(entry["en"]))
		TranslationServer.set_locale("de")
		assert_eq(rdef.get_localized_name(), str(entry["de"]))
	TranslationServer.set_locale("en")


func test_starter_inventory_seeds_once_persists_and_reseeds_on_reset() -> void:
	var catalog: ItemCatalog = ResourceLoader.load("res://data/item_catalog.tres") as ItemCatalog
	var starter: StarterInventoryConfig = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	var catalog_registry: ItemRegistry = ItemRegistry.from_catalog(catalog)

	var expected_size: int = starter.inventory_size
	var expected_aurum: int = starter.starting_aurum
	var expected_apple_qty: int = starter.items[0].quantity
	var expected_scrap_qty: int = starter.items[1].quantity
	var expected_helm_rarity: ItemEnums.RarityType = starter.items[2].rarity_type

	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB, audio_a, haptics_a)
	var gs_a: GameStateService = GameStateService.new(
		settings_a,
		catalog_registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		starter
	)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var inv_a: Inventory = gs_a.get_inventory()
	assert_eq(inv_a.size, expected_size)
	assert_eq(inv_a.wallet.aurum, expected_aurum)
	assert_eq(inv_a.stacks.size(), 22)
	assert_eq(inv_a.stacks[0].item.definition.id, "mat_apple")
	assert_eq(inv_a.stacks[0].quantity, expected_apple_qty)
	assert_eq(inv_a.stacks[1].item.definition.id, "mat_iron_scrap")
	assert_eq(inv_a.stacks[1].quantity, expected_scrap_qty)
	assert_eq(inv_a.stacks[2].item.definition.id, "eq_iron_helm")
	assert_eq(inv_a.stacks[2].item.rarity.rarity_type, expected_helm_rarity)
	assert_eq(inv_a.stacks[3].item.definition.id, "eq_viking_helm")
	assert_eq(inv_a.stacks[4].item.definition.id, "eq_viking_chest")
	assert_eq(inv_a.stacks[5].item.definition.id, "eq_viking_hands")
	assert_eq(inv_a.stacks[6].item.definition.id, "eq_viking_feet")
	assert_eq(inv_a.stacks[7].item.definition.id, "eq_viking_sword")
	assert_eq(inv_a.stacks[8].item.definition.id, "eq_viking_shield")
	assert_eq(inv_a.stacks[9].item.definition.id, "con_cake")
	assert_true(inv_a.stacks[9].item is Consumable)
	assert_eq(inv_a.stacks[9].quantity, 5)
	assert_eq(inv_a.stacks[10].item.definition.id, "eq_mage_helm")
	assert_eq(inv_a.stacks[10].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[11].item.definition.id, "eq_mage_chest")
	assert_eq(inv_a.stacks[11].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[12].item.definition.id, "eq_mage_hands")
	assert_eq(inv_a.stacks[12].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[13].item.definition.id, "eq_mage_feet")
	assert_eq(inv_a.stacks[13].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[14].item.definition.id, "eq_priest_helm")
	assert_eq(inv_a.stacks[14].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[15].item.definition.id, "eq_priest_chest")
	assert_eq(inv_a.stacks[15].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[16].item.definition.id, "eq_priest_hands")
	assert_eq(inv_a.stacks[16].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[17].item.definition.id, "eq_priest_feet")
	assert_eq(inv_a.stacks[17].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[18].item.definition.id, "eq_ranger_helm")
	assert_eq(inv_a.stacks[18].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[19].item.definition.id, "eq_ranger_chest")
	assert_eq(inv_a.stacks[19].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[20].item.definition.id, "eq_ranger_hands")
	assert_eq(inv_a.stacks[20].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[21].item.definition.id, "eq_ranger_feet")
	assert_eq(inv_a.stacks[21].item.rarity.rarity_type, ItemEnums.RarityType.RARE)

	# Mutate inventory and verify reload does NOT duplicate starter items.
	inv_a.wallet.try_add_aurum(250)
	inv_a.try_remove_item(ItemQuantityPair.new(inv_a.stacks[0].item, 2))
	assert_eq(inv_a.stacks[0].quantity, expected_apple_qty - 2)

	remove_child(gs_a)
	remove_child(settings_a)

	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB, audio_b, haptics_b)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		catalog_registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		starter
	)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)

	var inv_b: Inventory = gs_b.get_inventory()
	assert_eq(inv_b.wallet.aurum, expected_aurum + 250)
	assert_eq(inv_b.stacks.size(), 22)
	assert_eq(inv_b.stacks[0].item.definition.id, "mat_apple")
	assert_eq(inv_b.stacks[0].quantity, expected_apple_qty - 2)
	assert_eq(inv_b.stacks[1].item.definition.id, "mat_iron_scrap")
	assert_eq(inv_b.stacks[1].quantity, expected_scrap_qty)
	assert_eq(inv_b.stacks[2].item.definition.id, "eq_iron_helm")

	# Resetting settings clears DB inventory and re-seeds cleanly from starter config.
	assert_true(settings_b.reset_all_settings())
	var inv_reset: Inventory = gs_b.get_inventory()
	assert_eq(inv_reset.wallet.aurum, expected_aurum)
	assert_eq(inv_reset.stacks.size(), 22)
	assert_eq(inv_reset.stacks[0].item.definition.id, "mat_apple")
	assert_eq(inv_reset.stacks[0].quantity, expected_apple_qty)
	assert_eq(inv_reset.stacks[1].item.definition.id, "mat_iron_scrap")
	assert_eq(inv_reset.stacks[1].quantity, expected_scrap_qty)
	assert_eq(inv_reset.stacks[2].item.definition.id, "eq_iron_helm")


func test_starter_inventory_upgrades_legacy_empty_db_and_respects_emptied_inventory() -> void:
	var catalog: ItemCatalog = ResourceLoader.load("res://data/item_catalog.tres") as ItemCatalog
	var starter: StarterInventoryConfig = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	var catalog_registry: ItemRegistry = ItemRegistry.from_catalog(catalog)

	# Simulate a pre-existing DB row (empty inventory, 0 aurum, no starter_seeded key).
	var seed_db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(seed_db.open())
	assert_true(InventoryRepository.save_inventory(
		seed_db,
		Inventory.new(48, Wallet.new(0), [], InventoryRepository.PLAYER_INVENTORY_ID)
	))
	seed_db.close()

	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB, audio_a, haptics_a)
	var gs_a: GameStateService = GameStateService.new(
		settings_a,
		catalog_registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		starter
	)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var inv_a: Inventory = gs_a.get_inventory()
	assert_eq(inv_a.wallet.aurum, starter.starting_aurum)
	assert_eq(inv_a.stacks.size(), 22)
	assert_eq(inv_a.stacks[0].item.definition.id, "mat_apple")
	assert_eq(inv_a.stacks[1].item.definition.id, "mat_iron_scrap")
	assert_eq(inv_a.stacks[2].item.definition.id, "eq_iron_helm")
	assert_eq(inv_a.stacks[10].item.definition.id, "eq_mage_helm")
	assert_eq(inv_a.stacks[10].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[11].item.definition.id, "eq_mage_chest")
	assert_eq(inv_a.stacks[11].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[12].item.definition.id, "eq_mage_hands")
	assert_eq(inv_a.stacks[12].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[13].item.definition.id, "eq_mage_feet")
	assert_eq(inv_a.stacks[13].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[14].item.definition.id, "eq_priest_helm")
	assert_eq(inv_a.stacks[14].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[15].item.definition.id, "eq_priest_chest")
	assert_eq(inv_a.stacks[15].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[16].item.definition.id, "eq_priest_hands")
	assert_eq(inv_a.stacks[16].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[17].item.definition.id, "eq_priest_feet")
	assert_eq(inv_a.stacks[17].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[18].item.definition.id, "eq_ranger_helm")
	assert_eq(inv_a.stacks[18].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[19].item.definition.id, "eq_ranger_chest")
	assert_eq(inv_a.stacks[19].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[20].item.definition.id, "eq_ranger_hands")
	assert_eq(inv_a.stacks[20].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(inv_a.stacks[21].item.definition.id, "eq_ranger_feet")
	assert_eq(inv_a.stacks[21].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(settings_a.get_database().get_value("inventory.starter_seeded.player_inventory", ""), "1")

	# Empty the inventory completely and spend all Aurum; reload must NOT re-seed.
	var pairs_to_remove: Array[ItemQuantityPair] = []
	for stack: ItemStack in inv_a.stacks:
		pairs_to_remove.append(ItemQuantityPair.new(stack.item, stack.quantity))
	for pair: ItemQuantityPair in pairs_to_remove:
		assert_true(inv_a.try_remove_item(pair).is_success)
	assert_true(inv_a.wallet.try_remove_aurum(starter.starting_aurum).is_success)
	assert_eq(inv_a.stacks.size(), 0)
	assert_eq(inv_a.wallet.aurum, 0)

	remove_child(gs_a)
	remove_child(settings_a)

	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB, audio_b, haptics_b)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		catalog_registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		starter
	)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)

	var inv_b: Inventory = gs_b.get_inventory()
	assert_eq(inv_b.wallet.aurum, 0)
	assert_eq(inv_b.stacks.size(), 0)

	remove_child(gs_b)
	remove_child(settings_b)

	# An unseeded DB with existing progress (aurum = 123, 0 stacks) keeps its progress.
	var progress_db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(progress_db.open())
	assert_true(progress_db.execute("DELETE FROM kv_store WHERE key = 'inventory.starter_seeded.player_inventory';"))
	assert_true(InventoryRepository.save_inventory(
		progress_db,
		Inventory.new(48, Wallet.new(123), [], InventoryRepository.PLAYER_INVENTORY_ID)
	))
	progress_db.close()

	var audio_c: AudioManager = AudioManager.new(2)
	var haptics_c: HapticsService = HapticsService.new()
	var settings_c: AppSettingsService = AppSettingsService.new(TEST_DB, audio_c, haptics_c)
	var gs_c: GameStateService = GameStateService.new(
		settings_c,
		catalog_registry,
		InventoryRepository.PLAYER_INVENTORY_ID,
		starter
	)
	add_child_autofree(audio_c)
	add_child_autofree(haptics_c)
	add_child_autofree(settings_c)
	add_child_autofree(gs_c)

	var inv_c: Inventory = gs_c.get_inventory()
	assert_eq(inv_c.wallet.aurum, 123)
	assert_eq(inv_c.stacks.size(), 0)
	assert_eq(settings_c.get_database().get_value("inventory.starter_seeded.player_inventory", ""), "1")


func test_sqlite_v15_to_v16_migration_and_is_new_persistence_round_trip() -> void:
	var data: Dictionary = _build_registry_and_defs()
	var registry: ItemRegistry = data["registry"] as ItemRegistry
	var apple_def: MaterialDefinition = data["apple_def"] as MaterialDefinition
	var helm_def: ArmorDefinition = data["helm_def"] as ArmorDefinition
	var common: Rarity = data["common"] as Rarity
	var epic: Rarity = data["epic"] as Rarity

	# 1. Seed a v15 database (before is_new column existed) with 1 stackable + 1 equipment stack.
	var db_v15: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v15.open(15), "Opening DB at v15 failed: %s" % db_v15.last_error)
	assert_eq(db_v15.get_schema_version(), 15)
	var legacy_inv: Inventory = Inventory.new(12, Wallet.new(50), [], "legacy_v15_inv")
	legacy_inv.try_add_item(ItemQuantityPair.new(MaterialItem.new(apple_def, common, "v15_apple"), 3), true)
	legacy_inv.try_add_item(ItemQuantityPair.new(Armor.new(helm_def, epic, null, "v15_helm"), 1), true)
	assert_true(InventoryRepository.save_inventory(db_v15, legacy_inv))
	db_v15.close()

	# 2. Upgrade to latest schema (v16+) and verify legacy rows default to is_new == false.
	var db_v16: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v16.open(), "Upgrading DB to latest schema failed: %s" % db_v16.last_error)
	assert_gte(db_v16.get_schema_version(), 16)
	var migrated_inv: Inventory = InventoryRepository.load_inventory(db_v16, registry, "legacy_v15_inv")
	assert_not_null(migrated_inv)
	assert_eq(migrated_inv.stacks.size(), 2)
	assert_false(migrated_inv.stacks[0].is_new)
	assert_false(migrated_inv.stacks[1].is_new)
	assert_eq(migrated_inv.get_unseen_stack_count(), 0)
	db_v16.close()

	# 3. Verify starter inventory seeds with 0 unseen stacks.
	DatabaseService.remove_database_files(TEST_DB)
	var catalog: ItemCatalog = ResourceLoader.load("res://data/item_catalog.tres") as ItemCatalog
	var starter: StarterInventoryConfig = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	var catalog_reg: ItemRegistry = ItemRegistry.from_catalog(catalog)

	var settings_s: AppSettingsService = AppSettingsService.new(TEST_DB)
	var gs_s: GameStateService = GameStateService.new(settings_s, catalog_reg, "starter_seen_inv", starter)
	add_child_autofree(settings_s)
	add_child_autofree(gs_s)
	assert_eq(gs_s.get_inventory().get_unseen_stack_count(), 0)
	remove_child(gs_s)
	remove_child(settings_s)

	# 4. Verify mark_new and mark_stack_seen auto-save and round-trip through GameStateService.
	DatabaseService.remove_database_files(TEST_DB)
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	var gs_a: GameStateService = GameStateService.new(settings_a, registry, "new_flag_inv")
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var inv_a: Inventory = gs_a.get_inventory()
	assert_true(inv_a.try_add_item(ItemQuantityPair.new(MaterialItem.new(apple_def, common, "new_apple"), 4), true).is_success)
	assert_true(inv_a.try_add_item(ItemQuantityPair.new(Armor.new(helm_def, epic, null, "new_helm"), 1), true).is_success)
	assert_false(gs_a.is_dirty(), "Adding unseen items must auto-save.")
	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	var gs_b: GameStateService = GameStateService.new(settings_b, registry, "new_flag_inv")
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)

	var inv_b: Inventory = gs_b.get_inventory()
	assert_eq(inv_b.stacks.size(), 2)
	assert_eq(inv_b.get_unseen_stack_count(), 2)
	assert_true(inv_b.stacks[0].is_new)
	assert_true(inv_b.stacks[1].is_new)

	assert_true(inv_b.mark_stack_seen(inv_b.stacks[0]))
	assert_false(gs_b.is_dirty(), "mark_stack_seen must auto-save via unseen_changed.")
	remove_child(gs_b)
	remove_child(settings_b)

	var settings_c: AppSettingsService = AppSettingsService.new(TEST_DB)
	var gs_c: GameStateService = GameStateService.new(settings_c, registry, "new_flag_inv")
	add_child_autofree(settings_c)
	add_child_autofree(gs_c)

	var inv_c: Inventory = gs_c.get_inventory()
	assert_eq(inv_c.get_unseen_stack_count(), 1)
	assert_false(inv_c.stacks[0].is_new)
	assert_true(inv_c.stacks[1].is_new)
