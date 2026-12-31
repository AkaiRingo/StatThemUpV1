extends GutTest

## Unit/integration tests for InventoryView, ItemStackGridView, SlotButtonView,
## SortOptionsView, ItemStackDetailView, StatGroupView, StatContributionsView,
## RewardView, ScrapConfirmView, AppSettingsService sorting persistence, and BottomNavigationView wiring.

const INVENTORY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/inventory_view.tscn")
const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const TEST_INVENTORY_DB: String = "user://test_inventory_view_settings.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_INVENTORY_DB)
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	DatabaseService.remove_database_files(TEST_INVENTORY_DB)
	await get_tree().process_frame


func _build_fixture() -> Dictionary:
	var common: Rarity = Rarity.new(ItemEnums.RarityType.COMMON, 100.0, [], 1.0, 1.0)
	var rare: Rarity = Rarity.new(ItemEnums.RarityType.RARE, 20.0, [], 1.5, 2.0)
	var epic: Rarity = Rarity.new(ItemEnums.RarityType.EPIC, 5.0, [], 2.0, 3.0)
	var profile: RarityProfile = RarityProfile.new([common, rare, epic])

	var apple_def: MaterialDefinition = MaterialDefinition.new(
		"mat_apple",
		"Apple",
		"Fresh red apple",
		99,
		5,
		10,
		"res://icon.svg",
		profile
	)
	var apple_common: MaterialItem = MaterialItem.new(apple_def, common, "apple_item")

	var iron_def: MaterialDefinition = MaterialDefinition.new(
		"mat_iron",
		"Iron Scrap",
		"Metal scrap",
		99,
		4,
		8,
		"res://icon.svg",
		profile
	)
	var iron_base: MaterialItem = MaterialItem.new(iron_def, common, "iron_base")
	var scrap_profile: ScrapProfile = ScrapProfile.new([ItemStack.new(iron_base, 2)])

	var helm_stats: StatGroup = StatGroup.new(
		StatEnums.ModifierCategory.BASE,
		{StatEnums.Type.P_DEFENSE: 10, StatEnums.Type.STRENGTH: 5}
	)
	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm",
		"Zulu Helm",
		"Heavy iron helm",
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
	var helm_epic: Armor = Armor.new(helm_def, epic, null, "helm_1")

	var inv: Inventory = Inventory.new(12, Wallet.new(1500), [], "inv_player")
	inv.try_add_item(ItemQuantityPair.new(apple_common, 10))
	inv.try_add_item(ItemQuantityPair.new(helm_epic, 1))

	return {
		"inventory": inv,
		"apple": apple_common,
		"helm": helm_epic,
		"iron_def": iron_def,
		"common": common,
	}


func test_empty_inventory_view_defaults() -> void:
	var view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	add_child_autofree(view)

	var space_lbl: Label = view.get_node("%SpaceLabel") as Label
	var aurum_lbl: Label = view.get_node("%Aurum") as Label
	var grid: ItemStackGridView = view.get_node("%ItemStackGridView") as ItemStackGridView
	var sort_opts: SortOptionsView = view.get_node("%SortOptionsView") as SortOptionsView
	var sort_primary: OptionButton = sort_opts.get_node("%SortPrimary") as OptionButton

	assert_eq(space_lbl.text, "0/48")
	assert_eq(aurum_lbl.text, "0")
	var aurum_icon: TextureRect = view.get_node("%AurumIcon") as TextureRect
	assert_not_null(aurum_icon)
	assert_true(aurum_icon.visible)
	assert_eq(aurum_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	assert_eq(grid.get_slots().size(), 48)
	assert_eq(sort_primary.item_count, 3)


func test_populated_inventory_rendering_and_live_updates() -> void:
	var fixture: Dictionary = _build_fixture()
	var inv: Inventory = fixture["inventory"] as Inventory
	var common: Rarity = fixture["common"] as Rarity
	var iron_def: MaterialDefinition = fixture["iron_def"] as MaterialDefinition

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	var toasts_svc: ToastService = ToastService.new()
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)
	add_child_autofree(toasts_svc)

	var view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view.set_services(dialogs_svc, settings_svc, toasts_svc)
	view.init(inv)
	add_child_autofree(view)

	var space_lbl: Label = view.get_node("%SpaceLabel") as Label
	var aurum_lbl: Label = view.get_node("%Aurum") as Label
	var grid: ItemStackGridView = view.get_node("%ItemStackGridView") as ItemStackGridView

	assert_eq(space_lbl.text, "2/12")
	assert_eq(aurum_lbl.text, "1,500")
	assert_eq(grid.get_slots().size(), 12)

	# Default sort is Name Ascending => Apple first, Zulu Helm second.
	var slots: Array[SlotButtonView] = grid.get_slots()
	assert_eq(slots[0].get_data().item.definition.display_name, "Apple")
	assert_true((slots[0].get_node("%QuantityControl") as Control).visible)
	assert_eq((slots[0].get_node("%QuantityLabel") as Label).text, "10")
	assert_not_null(slots[0].get_node("%TextureButton").texture_normal)

	assert_eq(slots[1].get_data().item.definition.display_name, "Zulu Helm")
	assert_false((slots[1].get_node("%QuantityControl") as Control).visible)
	assert_null(slots[2].get_data())

	# Wallet & Inventory changes update UI live.
	inv.wallet.try_add_aurum(500)
	assert_eq(aurum_lbl.text, "2,000")

	inv.try_add_item(ItemQuantityPair.new(MaterialItem.new(iron_def, common), 4))
	assert_eq(space_lbl.text, "3/12")


func test_sorting_and_persistence_via_app_settings() -> void:
	var fixture: Dictionary = _build_fixture()
	var inv: Inventory = fixture["inventory"] as Inventory

	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_a, haptics_a)
	var dialogs_a: DialogService = DialogService.new()
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)
	add_child_autofree(dialogs_a)

	var view_a: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view_a.set_services(dialogs_a, settings_a)
	view_a.init(inv)
	add_child_autofree(view_a)

	var sort_opts_a: SortOptionsView = view_a.get_node("%SortOptionsView") as SortOptionsView
	var sort_primary: OptionButton = sort_opts_a.get_node("%SortPrimary") as OptionButton
	var sort_direction: OptionButton = sort_opts_a.get_node("%SortDirection") as OptionButton
	var grid_a: ItemStackGridView = view_a.get_node("%ItemStackGridView") as ItemStackGridView

	var rarity_idx: int = sort_primary.get_item_index(int(ItemEnums.SortProperty.RARITY))
	var desc_idx: int = sort_direction.get_item_index(int(ItemEnums.SortDirection.DESCENDING))
	sort_primary.select(rarity_idx)
	sort_primary.item_selected.emit(rarity_idx)
	sort_direction.select(desc_idx)
	sort_direction.item_selected.emit(desc_idx)

	# Epic Helm should now be first.
	assert_eq(grid_a.get_slots()[0].get_data().item.definition.display_name, "Zulu Helm")

	# Re-open settings and view from same DB to confirm persistence.
	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_b, haptics_b)
	var dialogs_b: DialogService = DialogService.new()
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)
	add_child_autofree(dialogs_b)

	var view_b: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view_b.set_services(dialogs_b, settings_b)
	view_b.init(inv)
	add_child_autofree(view_b)

	var sort_opts_b: SortOptionsView = view_b.get_node("%SortOptionsView") as SortOptionsView
	var loaded_primary: OptionButton = sort_opts_b.get_node("%SortPrimary") as OptionButton
	var loaded_direction: OptionButton = sort_opts_b.get_node("%SortDirection") as OptionButton
	var grid_b: ItemStackGridView = view_b.get_node("%ItemStackGridView") as ItemStackGridView
	assert_eq(loaded_primary.get_selected_id(), int(ItemEnums.SortProperty.RARITY))
	assert_eq(loaded_direction.get_selected_id(), int(ItemEnums.SortDirection.DESCENDING))
	assert_eq(grid_b.get_slots()[0].get_data().item.definition.display_name, "Zulu Helm")


func test_click_material_hides_actions_and_consumable_emits_use() -> void:
	var fixture: Dictionary = _build_fixture()
	var inv: Inventory = fixture["inventory"] as Inventory
	var common: Rarity = fixture["common"] as Rarity

	var potion_def: ConsumableDefinition = ConsumableDefinition.new(
		"con_potion",
		"Health Potion",
		"Restores HP",
		20,
		10,
		25,
		"res://icon.svg"
	)
	inv.try_add_item(ItemQuantityPair.new(Consumable.new(potion_def, common, "potion_1"), 2))

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)

	var view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view.set_services(dialogs_svc, settings_svc)
	view.init(inv)
	add_child_autofree(view)
	watch_signals(view)

	var grid: ItemStackGridView = view.get_node("%ItemStackGridView") as ItemStackGridView
	var apple_slot: SlotButtonView = grid.get_slots()[0]
	assert_eq(apple_slot.get_data().item.definition.id, "mat_apple")
	(apple_slot.get_node("%TextureButton") as TextureButton).pressed.emit()

	assert_eq(dialogs_svc.get_stack_count(), 1)
	var detail: ItemStackDetailView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_not_null(detail)
	assert_false((detail.get_node("%EquipmentDetails") as Control).visible)
	assert_true((detail.get_node("%Quantity") as Label).visible)
	assert_eq((detail.get_node("%Quantity") as Label).text, "10")
	assert_eq((detail.get_node("%SellPrice") as Label).text, "5")
	assert_eq((detail.get_node("%BuyPrice") as Label).text, "10")
	var sell_icon: TextureRect = detail.get_node("%SellAurumIcon") as TextureRect
	var buy_icon: TextureRect = detail.get_node("%BuyAurumIcon") as TextureRect
	assert_not_null(sell_icon)
	assert_not_null(buy_icon)
	assert_true(sell_icon.visible)
	assert_true(buy_icon.visible)
	assert_eq(sell_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	assert_eq(buy_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)

	var apple_actions: Control = detail.get_node("%ActionsContainer") as Control
	assert_eq(apple_actions.get_child_count(), 0)
	assert_false(apple_actions.visible)
	dialogs_svc.close_all()

	var potion_slot: SlotButtonView = grid.get_slots()[1]
	assert_eq(potion_slot.get_data().item.definition.id, "con_potion")
	(potion_slot.get_node("%TextureButton") as TextureButton).pressed.emit()

	assert_eq(dialogs_svc.get_stack_count(), 1)
	var potion_detail: ItemStackDetailView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_not_null(potion_detail)
	var potion_actions: Control = potion_detail.get_node("%ActionsContainer") as Control
	assert_true(potion_actions.visible)
	assert_eq(potion_actions.get_child_count(), 1)
	var use_btn: Button = potion_actions.get_child(0) as Button
	assert_eq(use_btn.text, "Use")
	use_btn.pressed.emit()

	assert_signal_emitted_with_parameters(view, "use_requested", [potion_slot.get_data()])
	dialogs_svc.close_all()


func test_click_armor_stats_contributions_equip_and_scrap_reward_flow() -> void:
	var fixture: Dictionary = _build_fixture()
	var inv: Inventory = fixture["inventory"] as Inventory
	var helm: Armor = fixture["helm"] as Armor

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)

	var view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view.set_services(dialogs_svc, settings_svc)
	view.init(inv)
	add_child_autofree(view)
	watch_signals(view)

	var grid: ItemStackGridView = view.get_node("%ItemStackGridView") as ItemStackGridView
	var helm_slot: SlotButtonView = grid.get_slots()[1]
	assert_eq(helm_slot.get_data().item, helm)
	(helm_slot.get_node("%TextureButton") as TextureButton).pressed.emit()

	assert_eq(dialogs_svc.get_stack_count(), 1)
	var detail: ItemStackDetailView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_not_null(detail)
	assert_true((detail.get_node("%EquipmentDetails") as Control).visible)

	# Locate Physical Defense StatView (10 * 2.0 Epic = 20) and open StatContributionsView.
	var stat_group_view: StatGroupView = detail.get_node("%StatGroupView") as StatGroupView
	var pdef_view: StatView = null
	for child: Node in stat_group_view.get_children():
		if child is StatView and (child.get_node("%DisplayName") as Label).text == "P.Def":
			pdef_view = child as StatView
			break
	assert_not_null(pdef_view)
	assert_eq((pdef_view.get_node("%Value") as Label).text, "20")

	(pdef_view.get_node("%Button") as TextureButton).pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 2)
	var contrib_view: StatContributionsView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_not_null(contrib_view)
	var total_kvp: KeyValuePairView = contrib_view.get_node("%Total") as KeyValuePairView
	assert_eq((total_kvp.get_node("%KeyLabel") as Label).text, "= Physical Defense")
	assert_eq((total_kvp.get_node("%ValueLabel") as Label).text, "20")

	dialogs_svc.close_current()
	assert_eq(dialogs_svc.get_stack_count(), 1)

	# Equipment details show only Scrap action (no Equip button in inventory).
	var detail_dialog: DialogView = dialogs_svc.get_current_dialog()
	var actions_container: Control = detail.get_node("%ActionsContainer") as Control
	assert_eq(actions_container.get_child_count(), 1)
	var scrap_btn: Button = actions_container.get_child(0) as Button
	assert_eq(scrap_btn.text, "Scrap")
	scrap_btn.pressed.emit()

	assert_eq(dialogs_svc.get_stack_count(), 2)
	assert_true(detail_dialog.visible, "Opening ScrapConfirmView must keep ItemStackDetailView visible.")
	assert_gt(dialogs_svc.get_current_dialog().layer, detail_dialog.layer)
	var scrap_view: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	assert_not_null(scrap_view)
	assert_eq(scrap_view.theme_type_variation, &"AccentPanel")
	assert_eq((scrap_view.get_node("%TitleLabel") as Label).text, "Scrap Equipment?")
	assert_true("Zulu Helm" in (scrap_view.get_node("%BodyLabel") as Label).text)
	var preview_slots: Array[SlotButtonView] = (scrap_view.get_node("%ItemGridView").get_node("%ItemStackGridView") as ItemStackGridView).get_slots()
	assert_eq(preview_slots.size(), 1)
	assert_eq(preview_slots[0].get_data().item.definition.display_name, "Iron Scrap")
	# Epic is index 3 => int(2 * 1.2^3) = int(3.456) = 3
	assert_eq(preview_slots[0].get_data().quantity, 3)

	# 1. Cancel must abort scrapping and leave equipment intact.
	(scrap_view.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 1, "Cancelling scrap should keep ItemStackDetailView open.")
	assert_eq(inv.stacks.size(), 2)
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.id == "helm_1"))
	assert_false(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron"))

	# 2. External dismiss (Back / Overlay) must also abort scrapping cleanly.
	scrap_btn.pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 2)
	dialogs_svc.close_current()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 1)
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.id == "helm_1"))
	assert_false(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron"))

	# 3. Verify live locale refresh on ScrapConfirmView and confirm scrapping.
	scrap_btn.pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 2)
	var scrap_view_2: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	assert_not_null(scrap_view_2)
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((scrap_view_2.get_node("%TitleLabel") as Label).text, "Ausrüstung zerlegen?")
	assert_eq((scrap_view_2.get_node("%ConfirmButton") as Button).text, "Zerlegen")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	(scrap_view_2.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame

	assert_eq(dialogs_svc.get_stack_count(), 0, "Scrap completion should close ItemStackDetailView as well.")
	assert_eq(inv.stacks.size(), 2, "Inventory should contain Apple and newly added Iron Scrap (Helm removed).")
	var found_iron: bool = false
	var found_helm: bool = false
	for stack: ItemStack in inv.stacks:
		if stack.item.definition.id == "mat_iron":
			found_iron = true
			assert_eq(stack.quantity, 3)
		elif stack.item.id == "helm_1":
			found_helm = true
	assert_true(found_iron)
	assert_false(found_helm)


func test_bottom_navigation_passes_inventory_and_clean_exit_tree() -> void:
	var fixture: Dictionary = _build_fixture()
	var inv: Inventory = fixture["inventory"] as Inventory

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	nav.set_inventory(inv)
	add_child_autofree(nav)

	(nav.get_node("%InventoryButton") as BaseButton).pressed.emit()
	assert_eq(local_dialogs.get_stack_count(), 1)
	var inv_view: InventoryView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as InventoryView
	assert_not_null(inv_view)
	assert_eq(inv_view.get_data(), inv)
	assert_eq((inv_view.get_node("%Aurum") as Label).text, "1,500")

	local_dialogs.close_all()
	await get_tree().process_frame
	assert_false(inv.changed.is_connected(Callable(inv_view, "_on_inventory_changed")))
	assert_false(inv.wallet.aurum_changed.is_connected(Callable(inv_view, "_on_aurum_changed")))


func test_item_detail_and_stats_localize_and_refresh_on_locale_change() -> void:
	const DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
	var helm_def: ArmorDefinition = ResourceLoader.load("res://data/items/eq_iron_helm.tres") as ArmorDefinition
	var rare: Rarity = ResourceLoader.load("res://data/rarities/rare.tres") as Rarity
	assert_not_null(helm_def)
	assert_not_null(rare)

	var helm_item: Armor = Armor.new(helm_def, rare, null, "helm_loc_1")
	var stack: ItemStack = EquipmentStack.new(helm_item)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	TranslationServer.set_locale("en")
	var detail: ItemStackDetailView = DETAIL_SCENE.instantiate() as ItemStackDetailView
	detail.set_dialog_service(local_dialogs)
	detail.init(stack)
	local_dialogs.open(detail, false)
	await get_tree().process_frame

	assert_eq((detail.get_node("%DisplayName") as Label).text, "Iron Helm")
	assert_eq((detail.get_node("%Description") as Label).text, "Sturdy starter iron helmet.")
	assert_eq((detail.get_node("%Rarity") as Label).text, "Rare")

	var stat_group_view: StatGroupView = detail.get_node("%StatGroupView") as StatGroupView
	var str_view: StatView = null
	for child: Node in stat_group_view.get_children():
		if child is StatView and (child.get_node("%DisplayName") as Label).text == "Str":
			str_view = child as StatView
			break
	assert_not_null(str_view)

	# Switch locale live while the dialog is open and verify NOTIFICATION_TRANSLATION_CHANGED refreshes UI.
	TranslationServer.set_locale("de")
	await get_tree().process_frame

	assert_eq((detail.get_node("%DisplayName") as Label).text, "Eisenhelm")
	assert_eq((detail.get_node("%Description") as Label).text, "Robuster Eisenhelm für den Einstieg.")
	assert_eq((detail.get_node("%Rarity") as Label).text, "Selten")

	var labels_de: Array[String] = []
	for child: Node in stat_group_view.get_children():
		if child is StatView and (child as StatView).visible:
			labels_de.append((child.get_node("%DisplayName") as Label).text)
	assert_true(labels_de.has("LP Max"))
	assert_true(labels_de.has("Stä"))
	assert_true(labels_de.has("Aus"))
	assert_eq((str_view.get_node("%DisplayName") as Label).text, "Stä")

	(str_view.get_node("%Button") as TextureButton).pressed.emit()
	assert_eq(local_dialogs.get_stack_count(), 2)
	var contrib_view: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_not_null(contrib_view)

	var contrib_keys: Array[String] = []
	for row_node: Node in contrib_view.get_node("%Contributions").get_children():
		if row_node is KeyValuePairView:
			contrib_keys.append(((row_node as KeyValuePairView).get_node("%KeyLabel") as Label).text)
	assert_true(contrib_keys.has("+ Basis"))
	assert_true(contrib_keys.has("+ Seltenheit"))
	assert_eq(((contrib_view.get_node("%Total") as KeyValuePairView).get_node("%KeyLabel") as Label).text, "= Stärke")

	local_dialogs.close_all()


func test_category_filter_bar_filters_items_live_updates_and_empty_state() -> void:
	var fixture: Dictionary = _build_fixture()
	var inv: Inventory = fixture["inventory"] as Inventory
	var helm: Armor = fixture["helm"] as Armor

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)

	TranslationServer.set_locale("en")
	var view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view.set_services(dialogs_svc, settings_svc)
	view.init(inv)
	add_child_autofree(view)
	await get_tree().process_frame

	var filter_btn: Button = view.get_filter_button()
	var grid: ItemStackGridView = view.get_node("%ItemStackGridView") as ItemStackGridView
	var empty_lbl: Label = view.get_node("%EmptyFilterLabel") as Label
	var space_lbl: Label = view.get_node("%SpaceLabel") as Label

	assert_not_null(filter_btn)
	assert_eq(filter_btn.text, "All")
	assert_not_null(filter_btn.icon)
	assert_eq(filter_btn.icon.get_size(), Vector2(24, 24))

	filter_btn.pressed.emit()
	await get_tree().process_frame
	var filter_dialog: InventoryFilterDialogView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as InventoryFilterDialogView
	assert_not_null(filter_dialog)
	var buttons: Array[Button] = filter_dialog.get_filter_buttons()
	assert_eq(buttons.size(), 8)
	for btn: Button in buttons:
		assert_not_null(btn.icon)
		assert_eq(btn.icon.get_size(), Vector2(24, 24))

	assert_eq(filter_dialog.get_filter_button(ItemEnums.FILTER_ALL).text, "All")
	assert_eq(filter_dialog.get_filter_button(int(ItemEnums.ItemCategory.ARMOR)).text, "Armor")
	assert_eq(filter_dialog.get_filter_button(int(ItemEnums.ItemCategory.RUNE)).text, "Rune")
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(filter_dialog.get_filter_button(ItemEnums.FILTER_ALL).text, "Alle")
	assert_eq(filter_dialog.get_filter_button(int(ItemEnums.ItemCategory.ARMOR)).text, "Rüstung")
	assert_eq(filter_dialog.get_filter_button(int(ItemEnums.ItemCategory.RUNE)).text, "Rune")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Default FILTER_ALL shows full capacity grid (12 slots).
	assert_eq(view.get_selected_category_filter(), ItemEnums.FILTER_ALL)
	assert_false(empty_lbl.visible)
	assert_true(grid.visible)
	assert_eq(grid.get_slots().size(), 12)

	# Switch to ARMOR via filter dialog => only 1 slot (Zulu Helm), SpaceLabel keeps total count.
	filter_dialog.get_filter_button(int(ItemEnums.ItemCategory.ARMOR)).pressed.emit()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 0)
	assert_eq(view.get_selected_category_filter(), int(ItemEnums.ItemCategory.ARMOR))
	assert_eq(filter_btn.text, "Armor")
	assert_false(empty_lbl.visible)
	assert_true(grid.visible)
	assert_eq(grid.get_slots().size(), 1)
	assert_eq(grid.get_slots()[0].get_data().item.definition.id, "eq_helm")
	assert_eq(space_lbl.text, "2/12")

	# Switch to MATERIAL filter => only Apple.
	filter_btn.pressed.emit()
	await get_tree().process_frame
	var filter_dialog_2: InventoryFilterDialogView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as InventoryFilterDialogView
	filter_dialog_2.get_filter_button(int(ItemEnums.ItemCategory.MATERIAL)).pressed.emit()
	await get_tree().process_frame
	assert_false(empty_lbl.visible)
	assert_true(grid.visible)
	assert_eq(grid.get_slots().size(), 1)
	assert_eq(grid.get_slots()[0].get_data().item.definition.id, "mat_apple")

	# Switch to QUEST filter (0 items) => EmptyFilterLabel shown, grid hidden.
	view.set_category_filter(int(ItemEnums.ItemCategory.QUEST))
	assert_true(empty_lbl.visible)
	assert_false(grid.visible)

	# Switch back to ARMOR, then remove last armor => live update shows EmptyFilterLabel.
	view.set_category_filter(int(ItemEnums.ItemCategory.ARMOR))
	assert_false(empty_lbl.visible)
	assert_eq(grid.get_slots().size(), 1)
	inv.try_remove_item(ItemQuantityPair.new(helm, 1))
	assert_true(empty_lbl.visible)
	assert_false(grid.visible)

	# Switching back to FILTER_ALL restores the full 12-slot grid cleanly.
	view.set_category_filter(ItemEnums.FILTER_ALL)
	assert_false(empty_lbl.visible)
	assert_true(grid.visible)
	assert_eq(grid.get_slots().size(), 12)


func test_batch_scrap_selection_quick_presets_preview_and_confirm_flow() -> void:
	var common: Rarity = Rarity.new(ItemEnums.RarityType.COMMON, 100.0, [], 1.0, 1.0)
	var uncommon: Rarity = Rarity.new(ItemEnums.RarityType.UNCOMMON, 50.0, [], 1.2, 1.5)
	var rare: Rarity = Rarity.new(ItemEnums.RarityType.RARE, 20.0, [], 1.5, 2.0)
	var epic: Rarity = Rarity.new(ItemEnums.RarityType.EPIC, 5.0, [], 2.0, 3.0)
	var profile: RarityProfile = RarityProfile.new([common, uncommon, rare, epic])

	var apple_def: MaterialDefinition = MaterialDefinition.new(
		"mat_apple", "Apple", "Fresh red apple", 99, 5, 10, "res://icon.svg", profile
	)
	var potion_def: ConsumableDefinition = ConsumableDefinition.new(
		"con_potion", "Health Potion", "Restores HP", 20, 10, 25, "res://icon.svg", profile
	)
	var iron_def: MaterialDefinition = MaterialDefinition.new(
		"mat_iron_scrap", "ITEM_MAT_IRON_SCRAP_NAME", "ITEM_MAT_IRON_SCRAP_DESC", 99, 4, 8, "res://icon.svg", profile
	)
	var iron_base: MaterialItem = MaterialItem.new(iron_def, common, "batch_iron_base")
	var scrap_profile: ScrapProfile = ScrapProfile.new([ItemStack.new(iron_base, 5)])

	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm", "Helm", "Iron helm", 1, 50, 120, "res://icon.svg", null,
		ItemEnums.EquipmentSlot.HEAD, "", profile, scrap_profile
	)
	var shield_def: ArmorDefinition = ArmorDefinition.new(
		"eq_shield", "Kite Shield", "Sturdy shield", 1, 60, 140, "res://icon.svg", null,
		ItemEnums.EquipmentSlot.OFF_HAND, "", profile, scrap_profile
	)
	var sword_def: EquipmentDefinition = EquipmentDefinition.new(
		"eq_sword", "Long Sword", "Steel blade", 1, ItemEnums.ItemCategory.WEAPON,
		70, 160, "res://icon.svg", null, ItemEnums.EquipmentSlot.MAIN_HAND, "", profile, scrap_profile
	)

	var apple: MaterialItem = MaterialItem.new(apple_def, common, "batch_apple")
	var potion: Consumable = Consumable.new(potion_def, common, "batch_potion")
	var helm_common: Armor = Armor.new(helm_def, common, null, "batch_helm_c")
	var sword_uncommon: Equipment = Equipment.new(sword_def, uncommon, null, "batch_sword_u")
	var shield_rare: Armor = Armor.new(shield_def, rare, null, "batch_shield_r")
	var helm_epic: Armor = Armor.new(helm_def, epic, null, "batch_helm_e")

	# Full 6/6 inventory so atomic batch scrap capacity logic is exercised too.
	var inv: Inventory = Inventory.new(6, Wallet.new(100), [], "inv_batch_view")
	inv.try_add_item(ItemQuantityPair.new(apple, 3))
	inv.try_add_item(ItemQuantityPair.new(potion, 2))
	inv.try_add_item(ItemQuantityPair.new(helm_common, 1))
	inv.try_add_item(ItemQuantityPair.new(sword_uncommon, 1))
	inv.try_add_item(ItemQuantityPair.new(shield_rare, 1))
	inv.try_add_item(ItemQuantityPair.new(helm_epic, 1))
	assert_eq(inv.stacks.size(), 6)

	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	var toasts_svc: ToastService = ToastService.new()
	toasts_svc.set_animation_duration(0.0)
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)
	add_child_autofree(toasts_svc)

	var view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	view.set_services(dialogs_svc, settings_svc, toasts_svc)
	view.init(inv)
	add_child_autofree(view)
	await get_tree().process_frame

	var grid: ItemStackGridView = view.get_node("%ItemStackGridView") as ItemStackGridView
	var batch_btn: Button = view.get_node("%BatchScrapButton") as Button
	var batch_bar: BatchSelectionBarView = view.get_node("%BatchSelectionBarView") as BatchSelectionBarView
	var sort_opts: SortOptionsView = view.get_node("%SortOptionsView") as SortOptionsView

	assert_false(view.is_batch_scrap_mode())
	assert_false(batch_bar.visible)
	assert_false(batch_btn.disabled)
	assert_eq(batch_btn.text, "Scrap")

	# Starting batch scrap while viewing Materials switches category filter to All automatically.
	view.set_category_filter(int(ItemEnums.ItemCategory.MATERIAL))
	assert_eq(view.get_selected_category_filter(), int(ItemEnums.ItemCategory.MATERIAL))
	batch_btn.pressed.emit()
	assert_true(view.is_batch_scrap_mode())
	assert_eq(view.get_selected_category_filter(), ItemEnums.FILTER_ALL)
	assert_true(batch_bar.visible)
	assert_eq(batch_btn.text, "Done")

	# Non-scrappable items (Apple, Health Potion) are marked ineligible & disabled, cannot be selected.
	for slot: SlotButtonView in grid.get_slots():
		var stack: ItemStack = slot.get_data()
		if stack == null:
			continue
		var tex_btn: TextureButton = slot.get_node("%TextureButton") as TextureButton
		if stack.item.id == "batch_apple" or stack.item.id == "batch_potion":
			assert_false(slot.is_selection_eligible())
			assert_true(tex_btn.disabled)
		else:
			assert_true(slot.is_selection_eligible())
			assert_false(tex_btn.disabled)

	grid.toggle_stack_selection(inv.stacks[0], true)
	assert_eq(view.get_selected_batch_stacks().size(), 0)

	# Quick-select presets (Common=5, Uncommon=6, Rare=7, Epic=8).
	batch_bar.get_rarity_button(ItemEnums.RarityType.COMMON).pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 1)
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Iron Scrap x5")
	assert_eq(batch_bar.get_confirm_button().text, "Scrap (1)")

	batch_bar.get_rarity_button(ItemEnums.RarityType.UNCOMMON).pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 2)
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Iron Scrap x11")

	batch_bar.get_rarity_button(ItemEnums.RarityType.RARE).pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 3)
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Iron Scrap x18")

	batch_bar.get_select_all_button().pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 4)
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Iron Scrap x26")

	batch_bar.get_clear_button().pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 0)
	assert_true(batch_bar.get_confirm_button().disabled)

	# Quick-select respects active category filter (Armor only => Common Helm + Rare Shield).
	view.set_category_filter(int(ItemEnums.ItemCategory.ARMOR))
	batch_bar.get_rarity_button(ItemEnums.RarityType.RARE).pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 2)
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Iron Scrap x12")

	# Back to All keeps selection, then manually tap Epic Helm slot (total 5 + 7 + 8 = 20).
	view.set_category_filter(ItemEnums.FILTER_ALL)
	assert_eq(view.get_selected_batch_stacks().size(), 2)
	for slot: SlotButtonView in grid.get_slots():
		if slot.get_data() != null and slot.get_data().item.id == "batch_helm_e":
			(slot.get_node("%TextureButton") as TextureButton).pressed.emit()
			break
	assert_eq(view.get_selected_batch_stacks().size(), 3)
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Iron Scrap x20")
	assert_eq(batch_bar.get_confirm_button().text, "Scrap (3)")

	# Re-sorting in batch mode preserves selected items.
	var sort_primary: OptionButton = sort_opts.get_node("%SortPrimary") as OptionButton
	var rarity_idx: int = sort_primary.get_item_index(int(ItemEnums.SortProperty.RARITY))
	sort_primary.select(rarity_idx)
	sort_primary.item_selected.emit(rarity_idx)
	assert_eq(view.get_selected_batch_stacks().size(), 3)

	# Open ScrapConfirmView for 3 items (including 1 Epic) and verify EN/DE locale refresh.
	batch_bar.get_confirm_button().pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 1)
	var scrap_view: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	assert_not_null(scrap_view)
	assert_eq(scrap_view.get_equipment_items().size(), 3)
	var body_en: String = (scrap_view.get_node("%BodyLabel") as Label).text
	assert_true("Scrap 3 items?" in body_en)
	assert_true("1 Epic+" in body_en)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	var body_de: String = (scrap_view.get_node("%BodyLabel") as Label).text
	assert_true("3 Items zerlegen?" in body_de)
	assert_true("1 Episch+" in body_de)
	assert_eq((batch_bar.get_node("%SelectedCountLabel") as Label).text, "3 ausgewählt")
	assert_eq(batch_bar.get_rarity_button(ItemEnums.RarityType.RARE).text, "<= Selten")
	assert_eq((batch_bar.get_node("%PreviewLabel") as Label).text, "-> Eisenschrott x20")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Cancelling keeps batch mode & selection intact without modifying inventory.
	(scrap_view.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 0)
	assert_true(view.is_batch_scrap_mode())
	assert_eq(view.get_selected_batch_stacks().size(), 3)
	assert_eq(inv.stacks.size(), 6)

	# Confirming executes atomic batch scrap at full 6/6 capacity -> removes 3 gear, adds Iron Scrap x20.
	batch_bar.get_confirm_button().pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 1)
	var scrap_view_2: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	(scrap_view_2.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame

	assert_eq(dialogs_svc.get_stack_count(), 0)
	assert_false(view.is_batch_scrap_mode())
	assert_false(batch_bar.visible)
	assert_eq(batch_btn.text, "Scrap")
	assert_false(batch_btn.disabled)
	assert_eq(inv.stacks.size(), 4)
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.id == "batch_sword_u"))
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron_scrap" and s.quantity == 20))
	assert_eq(toasts_svc.get_active_message(), "Scrapped 3 items.")
	toasts_svc.clear()

	# Batch scrap the last remaining equipment -> BatchScrapButton becomes disabled.
	batch_btn.pressed.emit()
	assert_true(view.is_batch_scrap_mode())
	batch_bar.get_select_all_button().pressed.emit()
	assert_eq(view.get_selected_batch_stacks().size(), 1)
	batch_bar.get_confirm_button().pressed.emit()
	var scrap_view_3: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	(scrap_view_3.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame

	assert_false(view.is_batch_scrap_mode())
	assert_true(batch_btn.disabled)
	assert_eq(inv.stacks.size(), 3)
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron_scrap" and s.quantity == 26))
	assert_eq(toasts_svc.get_active_message(), "Scrapped 1 item.")

	# Batch scrap confirm keeps parent InventoryView dialog visible.
	var keep_inv: Inventory = Inventory.new(6, Wallet.new(0), [], "inv_batch_keep_parent")
	keep_inv.try_add_item(ItemQuantityPair.new(Armor.new(helm_def, common, null, "batch_keep_helm"), 1))
	var keep_view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	keep_view.set_services(dialogs_svc, settings_svc, toasts_svc)
	keep_view.init(keep_inv)
	var keep_inv_dialog: DialogView = dialogs_svc.open(keep_view, false)
	await get_tree().process_frame
	(keep_view.get_node("%BatchScrapButton") as Button).pressed.emit()
	var keep_batch_bar: BatchSelectionBarView = keep_view.get_node("%BatchSelectionBarView") as BatchSelectionBarView
	keep_batch_bar.get_select_all_button().pressed.emit()
	keep_batch_bar.get_confirm_button().pressed.emit()
	assert_eq(dialogs_svc.get_stack_count(), 2)
	assert_true(keep_inv_dialog.visible, "Opening batch ScrapConfirmView must keep InventoryView dialog visible.")
	assert_gt(dialogs_svc.get_current_dialog().layer, keep_inv_dialog.layer)
	var keep_scrap_view: ScrapConfirmView = dialogs_svc.get_current_dialog().get_content_container().get_child(0) as ScrapConfirmView
	(keep_scrap_view.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 1)
	dialogs_svc.close_all()
	await get_tree().process_frame


func test_new_item_badges_clear_on_inspect_close_filter_and_bottom_nav_badge() -> void:
	const ITEM_GRID_SCENE: PackedScene = preload("res://scenes/ui/components/item_grid_view.tscn")

	var common: Rarity = Rarity.new(ItemEnums.RarityType.COMMON, 100.0, [], 1.0, 1.0)
	var rare: Rarity = Rarity.new(ItemEnums.RarityType.RARE, 20.0, [], 1.5, 2.0)
	var profile: RarityProfile = RarityProfile.new([common, rare])

	var apple_def: MaterialDefinition = MaterialDefinition.new(
		"mat_apple_nb", "Apple", "Fresh apple", 99, 5, 10, "res://icon.svg", profile
	)
	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm_nb", "Iron Helm", "Heavy helm", 1, 50, 120, "res://icon.svg", null, ItemEnums.EquipmentSlot.HEAD, "", profile
	)
	var sword_def: EquipmentDefinition = EquipmentDefinition.new(
		"eq_sword_nb", "Long Sword", "Steel blade", 1, ItemEnums.ItemCategory.WEAPON, 60, 140, "res://icon.svg", null, ItemEnums.EquipmentSlot.MAIN_HAND, "", profile
	)

	var inv: Inventory = Inventory.new(120, Wallet.new(0), [], "inv_new_badges")
	var dialogs_svc: DialogService = DialogService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_INVENTORY_DB)
	add_child_autofree(dialogs_svc)
	add_child_autofree(settings_svc)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(dialogs_svc)
	nav.set_inventory(inv)
	add_child_autofree(nav)
	await get_tree().process_frame

	var inv_nav_btn: BottomNavButton = nav.get_inventory_button()
	assert_not_null(inv_nav_btn)
	assert_null(inv_nav_btn.get_node_or_null("%BadgePanel"))
	assert_null(inv_nav_btn.get_node_or_null("%BadgeLabel"))
	var nav_badge_icon: TextureRect = inv_nav_btn.get_badge_icon()
	assert_not_null(nav_badge_icon)
	assert_false(nav_badge_icon.visible)
	assert_not_null(nav_badge_icon.texture)
	assert_eq(nav_badge_icon.texture.resource_path, "res://assets/icons/icon_hint_exclamation.png")
	assert_eq(nav_badge_icon.texture.get_size(), Vector2(24.0, 24.0))
	assert_eq(nav_badge_icon.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(nav_badge_icon.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_false(inv_nav_btn.is_badge_visible())
	assert_eq(inv_nav_btn.get_badge_count(), 0)

	# Add 1 unseen material and 1 unseen armor; nav badge updates live.
	assert_true(inv.try_add_item(ItemQuantityPair.new(MaterialItem.new(apple_def, common, "nb_apple"), 2), true).is_success)
	assert_true(inv_nav_btn.is_badge_visible())
	assert_true(nav_badge_icon.visible)
	assert_eq(inv_nav_btn.get_badge_count(), 1)

	assert_true(inv.try_add_item(ItemQuantityPair.new(Armor.new(helm_def, rare, null, "nb_helm"), 1), true).is_success)
	assert_true(nav_badge_icon.visible)
	assert_eq(inv_nav_btn.get_badge_count(), 2)

	# Pressed state shifts the exclamation badge icon downward matching the beveled sprite.
	inv_nav_btn.button_down.emit()
	assert_eq(nav_badge_icon.offset_top, BottomNavButton.BADGE_NORMAL_TOP + BottomNavButton.BADGE_PRESSED_OFFSET_Y)
	inv_nav_btn.button_up.emit()
	assert_eq(nav_badge_icon.offset_top, BottomNavButton.BADGE_NORMAL_TOP)

	# Open InventoryView with ARMOR filter pre-selected; Apple stays unseen (hidden by filter), Helm is visible.
	var inv_view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	inv_view.set_services(dialogs_svc, settings_svc)
	inv_view.set_category_filter(int(ItemEnums.ItemCategory.ARMOR))
	inv_view.init(inv)
	dialogs_svc.open(inv_view, false)
	await get_tree().process_frame

	var grid: ItemStackGridView = inv_view.get_node("%ItemStackGridView") as ItemStackGridView
	assert_eq(grid.get_slots().size(), 1)
	var helm_slot: SlotButtonView = grid.get_slots()[0]
	assert_null(helm_slot.get_node_or_null("%NewBadge"))
	assert_null(helm_slot.get_node_or_null("%NewBadgeLabel"))
	assert_true(helm_slot.is_new_badge_visible())
	var helm_new_icon: TextureRect = helm_slot.get_new_badge_icon()
	assert_not_null(helm_new_icon)
	assert_true(helm_new_icon.visible)
	assert_not_null(helm_new_icon.texture)
	assert_eq(helm_new_icon.texture.resource_path, "res://assets/icons/icon_hint_exclamation.png")
	assert_eq(helm_new_icon.texture.get_size(), Vector2(24.0, 24.0))
	assert_eq(helm_new_icon.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(helm_new_icon.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	# Closing InventoryView clears only the displayed unseen item (Helm); filtered-out Apple stays new.
	dialogs_svc.close_all()
	await get_tree().process_frame
	assert_eq(inv.get_unseen_stack_count(), 1)
	assert_true(inv.stacks[0].is_new, "Apple hidden by category filter must remain unseen.")
	assert_false(inv.stacks[1].is_new, "Displayed Helm must be marked seen on close.")
	assert_eq(inv_nav_btn.get_badge_count(), 1)

	# Reopen InventoryView showing ALL: clicking an unseen slot clears NEW badge in-place without rebuilding slots.
	var inv_view_2: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	inv_view_2.set_services(dialogs_svc, settings_svc)
	inv_view_2.init(inv)
	dialogs_svc.open(inv_view_2, false)
	await get_tree().process_frame

	var grid_2: ItemStackGridView = inv_view_2.get_node("%ItemStackGridView") as ItemStackGridView
	var apple_slot: SlotButtonView = grid_2.get_slots()[0]
	assert_eq(apple_slot.get_data().item.definition.id, "mat_apple_nb")
	assert_true(apple_slot.is_new_badge_visible())
	(apple_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame

	assert_true(is_instance_valid(apple_slot), "Clicking an unseen stack must NOT rebuild grid slots.")
	assert_false(apple_slot.is_new_badge_visible())
	assert_eq(inv.get_unseen_stack_count(), 0)
	assert_false(inv_nav_btn.is_badge_visible())
	assert_eq(dialogs_svc.get_stack_count(), 2)

	# An item dropped while ItemStackDetailView is covering InventoryView stays unseen if closed via close_all().
	assert_true(inv.try_add_item(ItemQuantityPair.new(Equipment.new(sword_def, common, null, "nb_sword_covered"), 1), true).is_success)
	await get_tree().process_frame
	assert_eq(inv.get_unseen_stack_count(), 1)
	dialogs_svc.close_all()
	await get_tree().process_frame
	assert_eq(inv.get_unseen_stack_count(), 1, "Sword dropped behind detail dialog must remain unseen on close_all().")

	# Returning via close_current() reveals InventoryView so it records the Sword and clears it on close.
	var inv_view_3: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	inv_view_3.set_services(dialogs_svc, settings_svc)
	inv_view_3.init(inv)
	dialogs_svc.open(inv_view_3, false)
	await get_tree().process_frame
	var grid_3: ItemStackGridView = inv_view_3.get_node("%ItemStackGridView") as ItemStackGridView
	(grid_3.get_slots()[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 2)

	var late_sword: Equipment = Equipment.new(sword_def, rare, null, "nb_sword_late")
	assert_true(inv.try_add_item(ItemQuantityPair.new(late_sword, 1), true).is_success)
	await get_tree().process_frame
	dialogs_svc.close_current()
	await get_tree().process_frame
	assert_eq(dialogs_svc.get_stack_count(), 1)
	dialogs_svc.close_all()
	await get_tree().process_frame
	assert_eq(inv.get_unseen_stack_count(), 0, "Returning to InventoryView before closing should mark newly revealed items seen.")

	# ItemGridView picker shows NEW badge and clears is_new on click.
	var picker_sword: Equipment = Equipment.new(sword_def, rare, null, "nb_sword_picker")
	assert_true(inv.try_add_item(ItemQuantityPair.new(picker_sword, 1), true).is_success)
	var picker_stack: ItemStack = inv.stacks[inv.stacks.size() - 1]
	assert_true(picker_stack.is_new)

	var picker_grid: ItemGridView = ITEM_GRID_SCENE.instantiate() as ItemGridView
	picker_grid.set_dialog_service(dialogs_svc)
	picker_grid.set_inventory(inv)
	picker_grid.init([picker_stack], 0, "Select Weapon", null, true)
	dialogs_svc.open(picker_grid, false)
	await get_tree().process_frame
	var picker_slot: SlotButtonView = picker_grid.get_slots()[0]
	assert_true(picker_slot.is_new_badge_visible())
	(picker_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_false(picker_stack.is_new)
	assert_false(picker_slot.is_new_badge_visible())
	dialogs_svc.close_all()
	await get_tree().process_frame

	# 100 unseen stacks keeps BottomNavButton exclamation icon visible and signals disconnect cleanly on remove_child.
	for i: int in range(100):
		inv.try_add_item(ItemQuantityPair.new(Equipment.new(sword_def, common, null, "nb_cap_%d" % i), 1), true)
	assert_eq(inv_nav_btn.get_badge_count(), 100)
	assert_true(inv_nav_btn.is_badge_visible())
	assert_true(nav_badge_icon.visible)

	remove_child(nav)
	assert_false(inv.changed.is_connected(Callable(nav, "_refresh_inventory_badge")))
	assert_false(inv.unseen_changed.is_connected(Callable(nav, "_refresh_inventory_badge")))
	nav.queue_free()
