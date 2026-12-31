extends GutTest

## Unit & integration tests for Character stats/jobs/StatScaling, SQLite v6 spent_stats persistence,
## CharacterEquipmentController, ExpProgressView, EquipmentGroupView, SimpleStatContainerView,
## UnitStatsContainerView, PrimaryStatView, AllStatsView, and CharacterDetailView.

const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const ALL_STATS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/all_stats_view.tscn")
const STARTER_TEAM_PATH: String = "res://data/starter_team.tres"
const TEST_DB: String = "user://test_character_detail_unit.db"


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


func _make_test_gear_bundle() -> Dictionary:
	var catalog: ItemCatalog = ItemRegistry.load_default_catalog()
	var registry: ItemRegistry = ItemRegistry.from_catalog(catalog)
	var rarity_profile: RarityProfile = registry.get_all_rarities_profile()
	var common: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var rare: Rarity = registry.get_rarity(ItemEnums.RarityType.RARE)

	var helm_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_helm.png") as Texture2D
	var chest_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_chest.png") as Texture2D

	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"test_helm",
		"Test Helm",
		"Sturdy helm",
		1,
		20,
		50,
		helm_tex,
		{StatEnums.Type.P_DEFENSE: 10, StatEnums.Type.ENDURANCE: 2},
		ItemEnums.EquipmentSlot.HEAD,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(helm_tex, true)
	)
	var chest_def: ArmorDefinition = ArmorDefinition.new(
		"test_chest",
		"Test Plate",
		"Heavy chestplate",
		1,
		40,
		100,
		chest_tex,
		{StatEnums.Type.P_DEFENSE: 15, StatEnums.Type.MAX_HEALTH: 30},
		ItemEnums.EquipmentSlot.CHEST,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(chest_tex, false)
	)
	registry.register_definition(helm_def)
	registry.register_definition(chest_def)

	return {
		"registry": registry,
		"common": common,
		"rare": rare,
		"helm_def": helm_def,
		"chest_def": chest_def,
	}


func test_character_stats_job_scaling_spend_and_sqlite_v6_persistence() -> void:
	TranslationServer.set_locale("en")
	assert_eq(JobDefinition.get_for_class_id("knight").get_display_name(), "Knight")
	assert_eq(JobDefinition.get_for_class_id("mage").get_display_name(), "Mage")
	TranslationServer.set_locale("de")
	assert_eq(JobDefinition.get_for_class_id("knight").get_display_name(), "Ritter")
	assert_eq(JobDefinition.get_for_class_id("ranger").get_display_name(), "Waldläufer")
	TranslationServer.set_locale("en")

	assert_eq(JobDefinition.all_class_ids(), ["knight", "mage", "ranger", "cleric"])
	for cid: String in JobDefinition.all_class_ids():
		var crest_path: String = JobDefinition.get_crest_icon_path(cid)
		assert_false(crest_path.is_empty(), "Missing crest path for %s" % cid)
		assert_true(ResourceLoader.exists(crest_path), "Missing crest PNG at %s" % crest_path)
		var def_obj: JobDefinition = JobDefinition.get_for_class_id(cid)
		var crest_tex: Texture2D = def_obj.get_crest_icon_texture()
		assert_not_null(crest_tex)
		assert_eq(crest_tex.get_size(), Vector2(24.0, 24.0))

	# Verify MOVEMENT_SPEED was replaced by INITIATIVE and DEXTERITY -> INITIATIVE scaling
	assert_false(StatEnums.Type.has("MOVEMENT_SPEED"))
	assert_true(StatEnums.Type.has("INITIATIVE"))
	assert_eq(StatEnums.get_long_name_key(StatEnums.Type.INITIATIVE), "STAT_INITIATIVE_LONG")
	assert_eq(StatEnums.get_short_name_key(StatEnums.Type.INITIATIVE), "STAT_INITIATIVE_SHORT")

	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_eq(tr("STAT_INITIATIVE_LONG"), "Initiative")
	assert_eq(tr("STAT_INITIATIVE_SHORT"), "Init")
	TranslationServer.set_locale("de")
	assert_eq(tr("STAT_INITIATIVE_LONG"), "Initiative")
	assert_eq(tr("STAT_INITIATIVE_SHORT"), "Init")
	TranslationServer.set_locale(prev_locale)

	var mona: Character = Character.new("c_mona", "Mona", 100, "", 4, "knight")
	var total: StatGroup = mona.get_total_stats()
	var felix: Character = Character.new("c_felix", "Felix", 100, "", 0, "ranger")

	# Verify base + knight job + StatScaling propagation
	# Base: STR 5, DEX 5, END 5, HP 50, P.Dmg 5, P.Def 3, Init 10
	# Knight Job: END 6, STR 4, HP 60, P.Def 8
	# Scaling: END(11)*5=55 + STR(9)*2=18 HP, STR(5)*1.5(8)+STR(4)*1.5(6)=14 P.Dmg -> 19 P.Dmg, END(11)*1.2=13 P.Def, DEX(5)*1.0=5 Init -> 15 Init
	# Ranger Job: DEX 7 -> Felix DEX 12 -> 10 + 12 = 22 Init
	var base_str: int = total.get_by_type(StatEnums.Type.STRENGTH).get_value()
	var base_pdmg: int = total.get_by_type(StatEnums.Type.P_DAMAGE).get_value()
	var base_crit_res: int = total.get_by_type(StatEnums.Type.CRIT_RESISTANCE).get_value()
	assert_eq(base_str, 9)
	assert_eq(base_pdmg, 19)
	assert_eq(total.get_by_type(StatEnums.Type.CRIT_DAMAGE).get_value(), 150)
	assert_gt(total.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), 100)
	assert_eq(total.get_by_type(StatEnums.Type.INITIATIVE).get_value(), 15)
	assert_eq(felix.get_total_stats().get_by_type(StatEnums.Type.INITIATIVE).get_value(), 22)

	# Invalid spend on non-primary or > available fails cleanly
	assert_false(mona.spend_stat_point(StatEnums.Type.MAX_HEALTH, 1))
	assert_false(mona.spend_stat_point(StatEnums.Type.STRENGTH, 10))
	assert_eq(mona.progression.available_stat_points, 4)

	# Spend 2 primary STRENGTH points -> updates total STRENGTH, P_DAMAGE, and CRIT_RESISTANCE; CRIT_DAMAGE stays 150
	assert_true(mona.spend_stat_point(StatEnums.Type.STRENGTH, 2))
	assert_eq(mona.progression.available_stat_points, 2)
	assert_eq(total.get_by_type(StatEnums.Type.STRENGTH).get_value(), base_str + 2)
	assert_eq(total.get_by_type(StatEnums.Type.P_DAMAGE).get_value(), base_pdmg + 3)
	assert_eq(total.get_by_type(StatEnums.Type.CRIT_DAMAGE).get_value(), 150)
	assert_eq(total.get_by_type(StatEnums.Type.CRIT_RESISTANCE).get_value(), base_crit_res + 1)
	assert_eq(mona.get_spent_stats().get(StatEnums.Type.STRENGTH, 0), 2)

	# Spend 1 primary DEXTERITY point -> updates INITIATIVE by +1 (15 -> 16)
	assert_true(mona.spend_stat_point(StatEnums.Type.DEXTERITY, 1))
	assert_eq(mona.progression.available_stat_points, 1)
	assert_eq(total.get_by_type(StatEnums.Type.INITIATIVE).get_value(), 16)

	# Persist through TeamRepository -> SQLite v6 and reload cleanly
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var starter: StarterTeamConfig = ResourceLoader.load(STARTER_TEAM_PATH) as StarterTeamConfig
	var gs_a: GameStateService = GameStateService.new(settings_a, null, "det_inv", null, "det_team", starter)
	add_child_autofree(gs_a)

	assert_eq(settings_a.get_database().get_schema_version(), DatabaseMigrations.LATEST_SCHEMA_VERSION)
	var saved_mona: Character = gs_a.get_team().members[0].character
	var expected_pts_before: int = saved_mona.progression.available_stat_points
	if expected_pts_before < 2:
		saved_mona.progression.add_experience(500)
		expected_pts_before = saved_mona.progression.available_stat_points
	var str_before_save: int = saved_mona.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	var projected_delta: int = saved_mona.get_projected_primary_stat_delta(StatEnums.Type.STRENGTH, 2)
	assert_true(saved_mona.spend_stat_point(StatEnums.Type.STRENGTH, 2))
	assert_false(gs_a.is_team_dirty(), "Spending stat points must auto-save via Character.changed -> Team.changed.")

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, null, "det_inv", null, "det_team", starter)
	add_child_autofree(gs_b)

	var reloaded_mona: Character = gs_b.get_team().members[0].character
	assert_eq(reloaded_mona.progression.available_stat_points, expected_pts_before - 2)
	assert_eq(int(reloaded_mona.get_spent_stats().get(StatEnums.Type.STRENGTH, 0)), 2)
	assert_eq(reloaded_mona.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), str_before_save + projected_delta)


func test_character_equipment_controller_equip_dequip_replace_and_full_inventory_rollback() -> void:
	var gear: Dictionary = _make_test_gear_bundle()
	var common: Rarity = gear["common"] as Rarity
	var rare: Rarity = gear["rare"] as Rarity
	var helm_def: ArmorDefinition = gear["helm_def"] as ArmorDefinition
	var chest_def: ArmorDefinition = gear["chest_def"] as ArmorDefinition

	var helm_common: Armor = Armor.new(helm_def, common, null, "eq_hc")
	var helm_rare: Armor = Armor.new(helm_def, rare, null, "eq_hr")
	var chest_common: Armor = Armor.new(chest_def, common, null, "eq_cc")

	var inv: Inventory = Inventory.new(3, Wallet.new(0), [
		EquipmentStack.new(helm_common),
		EquipmentStack.new(helm_rare),
		EquipmentStack.new(chest_common),
	])
	var hero: Character = Character.new("c_eq", "Karl", 0, "", 0, "knight")
	var ctrl: CharacterEquipmentController = CharacterEquipmentController.new(inv)

	var available_heads: Array[ItemStack] = ctrl.get_available_equipment_for_slot(ItemEnums.EquipmentSlot.HEAD)
	assert_eq(available_heads.size(), 2)
	assert_eq(available_heads[0].item.id, "eq_hr", "Rare helm should sort ahead of common helm.")

	var hp_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	assert_true(ctrl.equip(hero, helm_common))
	assert_eq(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), helm_common)
	assert_gt(hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), hp_before)
	assert_eq(inv.stacks.size(), 2)

	# Replace common helm with rare helm -> common helm returns to inventory
	var old_stack: EquipmentStack = EquipmentStack.new(helm_common)
	assert_true(ctrl.replace(hero, old_stack, helm_rare))
	assert_eq(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), helm_rare)
	assert_eq(inv.stacks.size(), 2)
	assert_true(inv.has_sufficient_quantity(ItemQuantityPair.new(helm_common, 1)))

	# Fill remaining inventory slot, then dequip must fail cleanly without dropping item
	var filler_chest: Armor = Armor.new(chest_def, common, null, "eq_filler")
	assert_true(inv.try_add_item(ItemQuantityPair.new(filler_chest, 1)).is_success)
	assert_eq(inv.stacks.size(), 3)
	assert_false(ctrl.dequip(hero, EquipmentStack.new(helm_rare)))
	assert_eq(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), helm_rare)

	# Free space, then dequip succeeds
	assert_true(inv.try_remove_item(ItemQuantityPair.new(filler_chest, 1)).is_success)
	assert_true(ctrl.dequip(hero, EquipmentStack.new(helm_rare)))
	assert_null(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))


func test_character_detail_view_ui_visuals_stats_equipment_dialogs_and_cleanup() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("CHARACTER_ALL_STATS"), "All Stats")
	assert_eq(TranslationServer.translate("CHARACTER_SKILLS"), "Skills")
	assert_eq(TranslationServer.translate("CHARACTER_PASSIVES"), "Passives")
	assert_eq(TranslationServer.translate("CHARACTER_GEAR"), "Gear")
	assert_eq(TranslationServer.translate("BTN_DEQUIP"), "Dequip")
	assert_eq(TranslationServer.translate("BTN_REPLACE"), "Replace")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("CHARACTER_ALL_STATS"), "Alle Werte")
	assert_eq(TranslationServer.translate("CHARACTER_SKILLS"), "Fähigkeiten")
	assert_eq(TranslationServer.translate("CHARACTER_PASSIVES"), "Passiv")
	assert_eq(TranslationServer.translate("CHARACTER_GEAR"), "Ausrüstung")
	assert_eq(TranslationServer.translate("BTN_DEQUIP"), "Ablegen")
	assert_eq(TranslationServer.translate("BTN_REPLACE"), "Ersetzen")
	TranslationServer.set_locale("en")

	var gear: Dictionary = _make_test_gear_bundle()
	var common: Rarity = gear["common"] as Rarity
	var rare: Rarity = gear["rare"] as Rarity
	var helm_def: ArmorDefinition = gear["helm_def"] as ArmorDefinition
	var helm_common: Armor = Armor.new(helm_def, common, null, "ui_hc")
	var helm_rare: Armor = Armor.new(helm_def, rare, null, "ui_hr")

	var inv: Inventory = Inventory.new(12, Wallet.new(0), [
		EquipmentStack.new(helm_common),
		EquipmentStack.new(helm_rare),
	])
	var hero: Character = Character.new(
		"c_ui", "Aria", 250, "", -1, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_toasts)

	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail.set_services(local_dialogs, inv, local_toasts)
	detail.init(hero)
	local_dialogs.open(detail, true)
	await get_tree().process_frame

	assert_eq((detail.get_node("%NameLabel") as Label).text, "Aria")
	assert_null(detail.get_node_or_null("%JobLabel"), "Text JobLabel should be replaced by JobCrestIcon.")
	var job_crest: TextureRect = detail.get_job_crest_icon()
	assert_not_null(job_crest)
	assert_true(job_crest.visible)
	assert_not_null(job_crest.texture)
	assert_eq(job_crest.texture.get_size(), Vector2(24.0, 24.0))
	assert_eq(job_crest.texture.resource_path, JobDefinition.get_crest_icon_path("mage"))
	assert_eq(job_crest.tooltip_text, "Mage")
	var visuals: CharacterVisuals = detail.get_node("%CharacterVisuals") as CharacterVisuals
	assert_not_null(visuals)
	assert_not_null(visuals.get_layer_texture("body"))

	# Verify 3 active mage class skills are populated inside SkillsContainer
	var skill_btns: Array[SlotButtonView] = detail.get_skill_slot_buttons()
	assert_eq(skill_btns.size(), 3)
	for sk_btn: SlotButtonView in skill_btns:
		assert_not_null(sk_btn.get_placeholder_icon())
		assert_true(sk_btn.is_placeholder_visible())
		assert_false((sk_btn.get_node("%TextureButton") as TextureButton).tooltip_text.is_empty())

	# Localization change updates JobCrestIcon tooltip live
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(job_crest.tooltip_text, "Magier")
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	assert_eq(job_crest.tooltip_text, "Mage")

	# Verify 12 summary stats with distinct P_DEFENSE and M_DEFENSE
	var summary_stats: Array[Stat] = detail.get_simple_stats()
	assert_eq(summary_stats.size(), 12)
	var types_seen: Array[int] = []
	for s: Stat in summary_stats:
		assert_false(types_seen.has(int(s.type)), "Duplicate stat type in SimpleStatContainer: %d" % int(s.type))
		types_seen.append(int(s.type))
	assert_true(types_seen.has(int(StatEnums.Type.P_DEFENSE)))
	assert_true(types_seen.has(int(StatEnums.Type.M_DEFENSE)))

	# Verify stat points badge and live EXP updates
	var initial_pts: int = hero.progression.available_stat_points
	assert_true((detail.get_node("%AvailableStatPointsBadge") as Control).visible)
	assert_eq((detail.get_node("%AvailableStatPointsLabel") as Label).text, str(initial_pts))
	hero.progression.add_experience(400)
	await get_tree().process_frame
	assert_gt(hero.progression.available_stat_points, initial_pts)
	assert_eq((detail.get_node("%AvailableStatPointsLabel") as Label).text, str(hero.progression.available_stat_points))

	# Verify 9 equipment slots rendered with 24x24 placeholder icons and localized tooltips
	var equip_group: EquipmentGroupView = detail.get_equipment_container()
	assert_eq(equip_group.get_child_count(), 9)
	for slot: ItemEnums.EquipmentSlot in EquipmentGroupView.DISPLAYED_SLOTS:
		var slot_icon_path: String = ItemEnums.get_equipment_slot_icon_path(slot)
		assert_false(slot_icon_path.is_empty(), "Missing icon path for EquipmentSlot %d" % int(slot))
		assert_true(ResourceLoader.exists(slot_icon_path), "Missing texture at %s" % slot_icon_path)
		var slot_btn: SlotButtonView = equip_group.get_slot_button(slot)
		assert_not_null(slot_btn)
		assert_not_null(slot_btn.get_placeholder_icon())
		assert_eq(slot_btn.get_placeholder_icon().get_size(), Vector2(24.0, 24.0))
		assert_true(slot_btn.is_placeholder_visible())
		assert_eq(slot_btn.tooltip_text, TranslationServer.translate(ItemEnums.get_slot_key(slot)))

	var head_slot: SlotButtonView = equip_group.get_slot_button(ItemEnums.EquipmentSlot.HEAD)
	assert_not_null(head_slot)
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(head_slot.tooltip_text, "Kopf")
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	assert_eq(head_slot.tooltip_text, "Head")

	# Flow 0: Click empty CHEST slot with no matching gear in inventory -> shows info toast, pushes no dialog
	var chest_slot: SlotButtonView = equip_group.get_slot_button(ItemEnums.EquipmentSlot.CHEST)
	assert_not_null(chest_slot)
	(chest_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(local_toasts.is_showing())
	assert_eq(local_toasts.get_active_message(), TranslationServer.translate("CHARACTER_NO_GEAR_FOR_SLOT"))
	local_toasts.clear()

	# Flow 1: Click empty HEAD slot -> ItemGridView -> pick rare helm -> ItemStackDetailView -> Equip
	(head_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var grid_view: ItemGridView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemGridView
	assert_not_null(grid_view)
	var first_item_slot: SlotButtonView = (grid_view.get_node("%ItemStackGridView") as ItemStackGridView).get_slots()[0]
	(first_item_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var item_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	var equip_btn: Button = item_detail.get_node("%ActionsContainer").get_child(0) as Button
	equip_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), helm_rare)
	assert_eq(local_dialogs.get_stack_count(), 1)
	head_slot = equip_group.get_slot_button(ItemEnums.EquipmentSlot.HEAD)
	assert_false(head_slot.is_placeholder_visible())
	assert_true(equip_group.get_slot_button(ItemEnums.EquipmentSlot.CHEST).is_placeholder_visible())

	# Flow 2: Click occupied HEAD slot -> Replace -> ItemGridView -> compare view -> Equip common helm
	(head_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var occupied_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	var replace_btn: Button = occupied_detail.get_node("%ActionsContainer").get_child(1) as Button
	replace_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var replace_grid: ItemGridView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemGridView
	assert_not_null(replace_grid)
	var cand_slot: SlotButtonView = (replace_grid.get_node("%ItemStackGridView") as ItemStackGridView).get_slots()[0]
	(cand_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var compare_view: ItemStackCompareView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackCompareView
	assert_not_null(compare_view)
	var compare_equip_btn: Button = (compare_view.get_node("%ItemB") as ItemStackDetailView).get_node("%ActionsContainer").get_child(0) as Button
	compare_equip_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), helm_common)
	assert_true(inv.has_sufficient_quantity(ItemQuantityPair.new(helm_rare, 1)))

	# Flow 3: Click occupied HEAD slot -> Dequip -> helm returns to inventory
	head_slot = equip_group.get_slot_button(ItemEnums.EquipmentSlot.HEAD)
	(head_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var dequip_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	var dequip_btn: Button = dequip_detail.get_node("%ActionsContainer").get_child(0) as Button
	dequip_btn.pressed.emit()
	await get_tree().process_frame
	assert_null(hero.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))
	assert_eq(inv.stacks.size(), 2)
	assert_true(equip_group.get_slot_button(ItemEnums.EquipmentSlot.HEAD).is_placeholder_visible())

	# Flow 4: Click All Stats button -> opens AllStatsView
	(detail.get_node("%AllStatsButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var all_stats: AllStatsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as AllStatsView
	assert_not_null(all_stats)
	assert_eq(all_stats.get_character(), hero)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_all_stats_view_allocation_reset_save_and_cleanup() -> void:
	var hero: Character = Character.new("c_all", "Felix", 0, "", 3, "ranger")
	var str_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	var pdmg_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(960.0, 1200.0)
	host.size = Vector2(960.0, 1200.0)
	add_child_autofree(host)

	var view: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	view.set_dialog_service(local_dialogs)
	view.init(hero)
	host.add_child(view)
	await get_tree().process_frame

	var unit_stats: UnitStatsContainerView = view.get_unit_stats_container()
	var str_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.STRENGTH)
	var end_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.ENDURANCE)
	var pts_label: Label = view.get_node("%AvailableStatPointsValueLabel") as Label
	var reset_btn: Button = view.get_node("%ResetButton") as Button
	var save_btn: Button = view.get_node("%SaveButton") as Button

	assert_eq(pts_label.text, "3")
	assert_true(reset_btn.disabled)
	assert_true(save_btn.disabled)
	assert_true((str_row.get_node("%SubtractButton") as Button).disabled)

	# Spend all 3 temporarily (2 STR + 1 END) -> remaining becomes 0 and + buttons disable
	(str_row.get_node("%AddButton") as Button).pressed.emit()
	(str_row.get_node("%AddButton") as Button).pressed.emit()
	(end_row.get_node("%AddButton") as Button).pressed.emit()
	assert_eq(pts_label.text, "0")
	assert_true((str_row.get_node("%AddButton") as Button).disabled)
	assert_true((end_row.get_node("%AddButton") as Button).disabled)
	assert_false(reset_btn.disabled)
	assert_false(save_btn.disabled)

	# Reset restores pending allocations without modifying hero
	reset_btn.pressed.emit()
	assert_eq(pts_label.text, "3")
	assert_eq(str_row.get_spent_points(), 0)
	assert_eq(hero.progression.available_stat_points, 3)

	# Allocate 2 STR, then decrement 1, then add 1 back, then Save -> persists to Character + derived P_DAMAGE
	(str_row.get_node("%AddButton") as Button).pressed.emit()
	(str_row.get_node("%AddButton") as Button).pressed.emit()
	(str_row.get_node("%SubtractButton") as Button).pressed.emit()
	(str_row.get_node("%AddButton") as Button).pressed.emit()
	assert_eq(str_row.get_spent_points(), 2)
	assert_eq(pts_label.text, "1")

	save_btn.pressed.emit()
	assert_eq(hero.progression.available_stat_points, 1)
	assert_eq(pts_label.text, "1")
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), str_before + 2)
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value(), pdmg_before + 3)
	assert_false((str_row.get_node("%AddButton") as Button).disabled)
	assert_true(reset_btn.disabled)
	assert_true(save_btn.disabled)

	host.remove_child(view)
	assert_false(reset_btn.pressed.is_connected(Callable(view, "_on_reset_button_pressed")))
	assert_false(save_btn.pressed.is_connected(Callable(view, "_on_save_button_pressed")))
	assert_false(hero.progression.stat_points_changed.is_connected(Callable(view, "_on_character_points_changed")))
	view.queue_free()


func test_all_stats_view_max_button_allocates_remaining_points() -> void:
	var hero: Character = Character.new("c_max", "Aria", 0, "", 5, "mage")
	var str_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	var end_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(960.0, 1200.0)
	host.size = Vector2(960.0, 1200.0)
	add_child_autofree(host)

	var view: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	view.set_dialog_service(local_dialogs)
	view.init(hero)
	host.add_child(view)
	await get_tree().process_frame

	var unit_stats: UnitStatsContainerView = view.get_unit_stats_container()
	var str_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.STRENGTH)
	var end_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.ENDURANCE)
	var str_max_btn: Button = str_row.get_node("%MaxButton") as Button
	var end_max_btn: Button = end_row.get_node("%MaxButton") as Button
	var pts_label: Label = view.get_node("%AvailableStatPointsValueLabel") as Label
	var reset_btn: Button = view.get_node("%ResetButton") as Button
	var save_btn: Button = view.get_node("%SaveButton") as Button

	assert_false(str_max_btn.disabled)
	assert_false(end_max_btn.disabled)
	assert_eq(pts_label.text, "5")

	# Pressing Max allocates all 5 points into STRENGTH cleanly
	str_max_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 5)
	assert_eq(pts_label.text, "0")
	assert_true((str_row.get_node("%AddButton") as Button).disabled)
	assert_true(str_max_btn.disabled)
	assert_true(end_max_btn.disabled)

	# Reset restores 5 points & re-enables Max buttons
	reset_btn.pressed.emit()
	assert_eq(pts_label.text, "5")
	assert_eq(str_row.get_spent_points(), 0)
	assert_false(str_max_btn.disabled)
	assert_false(end_max_btn.disabled)

	# Allocate 2 END first, then Max STR -> allocates only the 3 remaining points
	(end_row.get_node("%AddButton") as Button).pressed.emit()
	(end_row.get_node("%AddButton") as Button).pressed.emit()
	assert_eq(pts_label.text, "3")
	str_max_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 3)
	assert_eq(end_row.get_spent_points(), 2)
	assert_eq(pts_label.text, "0")
	assert_true(str_max_btn.disabled)
	assert_true(end_max_btn.disabled)

	# Decrement 1 STR -> 1 remaining, Max END fills remaining cleanly
	(str_row.get_node("%SubtractButton") as Button).pressed.emit()
	assert_eq(pts_label.text, "1")
	assert_false(end_max_btn.disabled)
	end_max_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 2)
	assert_eq(end_row.get_spent_points(), 3)
	assert_eq(pts_label.text, "0")

	# Save persists exact totals to Character & leaves Max disabled with 0 left
	save_btn.pressed.emit()
	assert_eq(hero.progression.available_stat_points, 0)
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), str_before + 2)
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value(), end_before + 3)
	assert_true(str_max_btn.disabled)
	assert_true(end_max_btn.disabled)

	host.remove_child(view)
	assert_false(str_max_btn.pressed.is_connected(Callable(str_row, "_on_max_pressed")))
	view.queue_free()
	await get_tree().process_frame


func test_character_detail_view_skill_slot_click_opens_skill_detail() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var aria: Character = Character.new(
		"mage_aria", "Aria", 100, "", 1, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(local_dialogs)
	detail_view.init(aria)

	var char_dialog: DialogView = local_dialogs.open(detail_view, false)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	var aria_m: int = aria.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var expected_fb: int = maxi(1, roundi(float(aria_m) * 1.50))

	var skill_btns: Array[SlotButtonView] = detail_view.get_skill_slot_buttons()
	assert_gte(skill_btns.size(), 3)
	var tooltip_tex_btn: TextureButton = skill_btns[0].get_node_or_null("%TextureButton") as TextureButton
	assert_not_null(tooltip_tex_btn)
	assert_false(tooltip_tex_btn.tooltip_text.contains("{") or tooltip_tex_btn.tooltip_text.contains("[url="))
	assert_true(tooltip_tex_btn.tooltip_text.contains("%d (150%% M.Dmg)" % expected_fb))

	skill_btns[0].pressed.emit()
	await get_tree().process_frame

	assert_eq(local_dialogs.get_stack_count(), 2)
	var top_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(top_dialog)
	assert_true(char_dialog.visible)
	assert_gt(top_dialog.layer, char_dialog.layer)
	var skill_view: SkillDetailView = top_dialog.get_content_container().get_child(0) as SkillDetailView
	assert_not_null(skill_view)
	assert_eq(skill_view.get_skill().id, "mage_fireball")
	assert_eq(skill_view.get_owner_character(), aria)
	assert_eq((skill_view.get_node("%SkillNameLabel") as Label).text, "Fireball")
	assert_null(skill_view.find_child("EffectsSection", true, false))
	assert_null(skill_view.find_child("ReservedBadge", true, false))
	assert_null(skill_view.find_child("EffectInfoPanel", true, false))

	var desc_rt: RichTextLabel = skill_view.get_description_rich_text()
	assert_not_null(desc_rt)
	assert_true(desc_rt.text.contains("[url=status:burn]"))
	assert_true(desc_rt.get_parsed_text().contains("%d (150%% M.Dmg)" % expected_fb))
	assert_null(skill_view.find_child("EffectHintLabel", true, false))

	desc_rt.meta_clicked.emit("status:burn")
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var effect_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(effect_dialog)
	assert_true(char_dialog.visible)
	assert_true(top_dialog.visible)
	assert_gt(effect_dialog.layer, top_dialog.layer)
	assert_true(effect_dialog.is_back_button_visible())
	var effect_view: SkillEffectDetailView = effect_dialog.get_content_container().get_child(0) as SkillEffectDetailView
	assert_not_null(effect_view)
	assert_eq(effect_view.get_status_id(), "burn")
	assert_eq(effect_view.get_title_label().text, "Burn")
	assert_true(effect_view.get_description_label().text.contains("30%"))
	assert_eq(effect_view.get_meta_label().text, "2 turns")
	assert_not_null((effect_view.get_node("%EffectIcon") as TextureRect).texture)

	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(top_dialog.visible)

	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_all_stats_view_min_button_and_green_derived_stat_preview() -> void:
	var hero: Character = Character.new("c_min_preview", "Marcus", 0, "", 5, "knight")
	var hp_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var pdef_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var pdmg_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(960.0, 1200.0)
	host.size = Vector2(960.0, 1200.0)
	add_child_autofree(host)

	var view: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	view.set_dialog_service(local_dialogs)
	view.init(hero)
	host.add_child(view)
	await get_tree().process_frame

	var unit_stats: UnitStatsContainerView = view.get_unit_stats_container()
	var str_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.STRENGTH)
	var end_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.ENDURANCE)
	var int_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.INTELLIGENCE)

	var str_min_btn: Button = str_row.get_node("%MinButton") as Button
	var end_min_btn: Button = end_row.get_node("%MinButton") as Button
	var int_min_btn: Button = int_row.get_node("%MinButton") as Button
	var str_sub_btn: Button = str_row.get_node("%SubtractButton") as Button
	var str_add_btn: Button = str_row.get_node("%AddButton") as Button
	var end_add_btn: Button = end_row.get_node("%AddButton") as Button
	var int_max_btn: Button = int_row.get_node("%MaxButton") as Button

	var hp_view: StatView = unit_stats.get_stat_view(StatEnums.Type.MAX_HEALTH)
	var pdmg_view: StatView = unit_stats.get_stat_view(StatEnums.Type.P_DAMAGE)
	var pdef_view: StatView = unit_stats.get_stat_view(StatEnums.Type.P_DEFENSE)
	var mdmg_view: StatView = unit_stats.get_stat_view(StatEnums.Type.M_DAMAGE)
	var str_stat_view: StatView = unit_stats.get_stat_view(StatEnums.Type.STRENGTH)

	var pts_label: Label = view.get_node("%AvailableStatPointsValueLabel") as Label
	var reset_btn: Button = view.get_node("%ResetButton") as Button
	var save_btn: Button = view.get_node("%SaveButton") as Button

	# Min sits on the left side of Subtract and starts disabled with zero previews
	assert_lt(str_min_btn.position.x, str_sub_btn.position.x)
	assert_true(str_min_btn.disabled)
	assert_true(end_min_btn.disabled)
	assert_eq(hp_view.get_preview_delta(), 0)
	assert_eq(pdmg_view.get_preview_delta(), 0)
	assert_eq(pdef_view.get_preview_delta(), 0)
	assert_eq(mdmg_view.get_preview_delta(), 0)
	assert_false((pdmg_view.get_node("%PreviewDelta") as Control).visible)

	# +1 STR shows green +2 on P_DAMAGE (round(1 * 1.5)), +2 on MAX_HEALTH (1 * 2.0), +1 on STRENGTH primary StatView, leaves M_DAMAGE hidden
	str_add_btn.pressed.emit()
	assert_eq(pdmg_view.get_preview_delta(), 2)
	var pdmg_delta_lbl: Label = pdmg_view.get_node("%PreviewDelta") as Label
	assert_true(pdmg_delta_lbl.visible)
	assert_eq(pdmg_delta_lbl.text, "+2")
	var pdmg_col: Color = pdmg_delta_lbl.get_theme_color("font_color")
	assert_gt(pdmg_col.g, pdmg_col.r)
	assert_gt(pdmg_col.g, pdmg_col.b)
	assert_eq(str_stat_view.get_preview_delta(), 1)
	assert_true((str_stat_view.get_node("%PreviewDelta") as Control).visible)
	assert_eq(hp_view.get_preview_delta(), 2)
	assert_true((hp_view.get_node("%PreviewDelta") as Control).visible)
	assert_eq(mdmg_view.get_preview_delta(), 0)
	assert_false((mdmg_view.get_node("%PreviewDelta") as Control).visible)
	assert_false(str_min_btn.disabled)

	# +2 END adds +10 MAX_HEALTH (total +12 with +1 STR) and +2 P_DEFENSE
	end_add_btn.pressed.emit()
	end_add_btn.pressed.emit()
	assert_eq(hp_view.get_preview_delta(), 12)
	assert_eq((hp_view.get_node("%PreviewDelta") as Label).text, "+12")
	assert_eq(pdef_view.get_preview_delta(), 2)
	assert_eq((pdef_view.get_node("%PreviewDelta") as Label).text, "+2")
	assert_eq(pts_label.text, "2")

	# STR Min resets only STR to 0 while keeping END allocation intact
	str_min_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 0)
	assert_eq(pdmg_view.get_preview_delta(), 0)
	assert_false((pdmg_view.get_node("%PreviewDelta") as Control).visible)
	assert_eq(str_stat_view.get_preview_delta(), 0)
	assert_true(str_min_btn.disabled)
	assert_true(str_sub_btn.disabled)
	assert_eq(pts_label.text, "3")
	assert_eq(end_row.get_spent_points(), 2)
	assert_eq(hp_view.get_preview_delta(), 10)
	assert_eq(pdef_view.get_preview_delta(), 2)

	# INT Max allocates remaining 3 points -> M_DAMAGE +6; Reset clears all previews
	int_max_btn.pressed.emit()
	assert_eq(int_row.get_spent_points(), 3)
	assert_eq(mdmg_view.get_preview_delta(), 6)
	assert_eq((mdmg_view.get_node("%PreviewDelta") as Label).text, "+6")
	assert_eq(pts_label.text, "0")

	reset_btn.pressed.emit()
	assert_eq(hp_view.get_preview_delta(), 0)
	assert_eq(pdmg_view.get_preview_delta(), 0)
	assert_eq(pdef_view.get_preview_delta(), 0)
	assert_eq(mdmg_view.get_preview_delta(), 0)
	assert_eq(str_stat_view.get_preview_delta(), 0)
	assert_true(str_min_btn.disabled)
	assert_true(end_min_btn.disabled)
	assert_true(int_min_btn.disabled)

	# Save commits exact previewed derived totals and clears previews cleanly
	end_add_btn.pressed.emit()
	end_add_btn.pressed.emit()
	str_add_btn.pressed.emit()
	str_add_btn.pressed.emit()
	str_add_btn.pressed.emit()
	save_btn.pressed.emit()

	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), hp_before + 16)
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), pdef_before + 2)
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value(), pdmg_before + 5)
	assert_eq(hp_view.get_preview_delta(), 0)
	assert_eq(pdmg_view.get_preview_delta(), 0)
	assert_eq(pdef_view.get_preview_delta(), 0)
	assert_true(str_min_btn.disabled)
	assert_true(end_min_btn.disabled)

	host.remove_child(view)
	assert_false(str_min_btn.pressed.is_connected(Callable(str_row, "_on_min_pressed")))
	view.queue_free()
	await get_tree().process_frame


func test_all_stats_view_shows_all_stats_without_scroll_and_stat_descriptions() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["en", "de"]:
		TranslationServer.set_locale(loc)
		for st_type: StatEnums.Type in StatEnums.all_types():
			var d_key: String = StatEnums.get_description_key(st_type)
			var desc: String = StatEnums.get_description(st_type)
			assert_false(d_key.is_empty(), "Expected desc_key for StatEnums.Type %d" % int(st_type))
			assert_false(desc.is_empty(), "Expected localized description for %s (%s)" % [d_key, loc])
			assert_ne(desc, d_key, "Expected translated string instead of raw key for %s (%s)" % [d_key, loc])
	TranslationServer.set_locale("en")
	assert_true(StatEnums.get_description(StatEnums.Type.INITIATIVE).contains("diminishing returns"))
	assert_true(StatEnums.get_description(StatEnums.Type.STRENGTH).contains("Crit Resistance"))
	assert_true(StatEnums.get_description(StatEnums.Type.CRIT_DAMAGE).contains("300%"))
	TranslationServer.set_locale("de")
	assert_true(StatEnums.get_description(StatEnums.Type.ENDURANCE).contains("physische Verteidigung"))
	assert_true(StatEnums.get_description(StatEnums.Type.STRENGTH).contains("Krit-Resistenz"))
	assert_true(StatEnums.get_description(StatEnums.Type.CRIT_DAMAGE).contains("300 %"))
	TranslationServer.set_locale("en")

	var hero: Character = Character.new("c_desc", "Aria", 200, "", 2, "mage")
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1920.0)
	host.size = Vector2(1080.0, 1920.0)
	add_child_autofree(host)

	var view: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	view.set_dialog_service(local_dialogs)
	view.init(hero)
	host.add_child(view)
	await get_tree().process_frame

	var unit_stats: UnitStatsContainerView = view.get_unit_stats_container()
	var scroll: ScrollContainer = unit_stats.get_node("%ScrollContainer") as ScrollContainer
	var sections_vbox: VBoxContainer = unit_stats.get_node("%SectionsVBox") as VBoxContainer
	assert_not_null(scroll)
	assert_not_null(sections_vbox)
	assert_gte(scroll.size.y, sections_vbox.size.y, "All derived stat sections must fit without scrolling on 1080x1920.")
	assert_lte(view.get_combined_minimum_size().y, 1560.0)

	var init_stat_view: StatView = unit_stats.get_stat_view(StatEnums.Type.INITIATIVE)
	var mp_reg_view: StatView = unit_stats.get_stat_view(StatEnums.Type.MANA_REGENERATION)
	assert_not_null(init_stat_view)
	assert_not_null(mp_reg_view)
	assert_eq((init_stat_view.get_node("%Button") as TextureButton).tooltip_text, StatEnums.get_description(StatEnums.Type.INITIATIVE))
	assert_eq((mp_reg_view.get_node("%Button") as TextureButton).tooltip_text, StatEnums.get_description(StatEnums.Type.MANA_REGENERATION))

	(init_stat_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var contrib_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(contrib_dlg)
	var contrib_view: StatContributionsView = contrib_dlg.get_content_container().get_child(0) as StatContributionsView
	assert_not_null(contrib_view)
	assert_eq((contrib_view.get_node("%StatTitleLabel") as Label).text, "Initiative")
	var desc_lbl: Label = contrib_view.get_description_label()
	assert_true(desc_lbl.visible)
	assert_eq(desc_lbl.text, StatEnums.get_description(StatEnums.Type.INITIATIVE))

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((contrib_view.get_node("%StatTitleLabel") as Label).text, "Initiative")
	assert_eq(desc_lbl.text, "Zugtempo-Wertung für die Aktionsleiste (1.000) mit abnehmendem Ertrag bis zu 2x Grundtempo. Höhere Init handelt zuerst; antippen zeigt das Stage-Tempo.")
	assert_true(desc_lbl.text.contains("abnehmendem Ertrag"))

	local_dialogs.close_all()
	await get_tree().process_frame
	TranslationServer.set_locale("en")

	# Mage now receives MANA_REGENERATION contributions from WISDOM * 0.2
	(mp_reg_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var mp_contrib: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_eq((mp_contrib.get_node("%StatTitleLabel") as Label).text, "Mana Regeneration")
	assert_true(mp_contrib.get_description_label().visible)
	assert_eq(mp_contrib.get_description_label().text, "Bonus mana gained each turn (+10 base).")
	assert_true((mp_contrib.get_node("%DescriptionSeparator") as HSeparator).visible)

	local_dialogs.close_all()
	await get_tree().process_frame

	# Also test a zero-contribution stat (no duplicate separator between description & total)
	var fire_dmg_view: StatView = unit_stats.get_stat_view(StatEnums.Type.FIRE_DAMAGE)
	assert_not_null(fire_dmg_view)
	(fire_dmg_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var fire_contrib: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_eq((fire_contrib.get_node("%StatTitleLabel") as Label).text, "Fire Damage")
	assert_true(fire_contrib.get_description_label().visible)
	assert_eq(fire_contrib.get_description_label().text, "Increases fire damage dealt.")
	assert_false((fire_contrib.get_node("%DescriptionSeparator") as HSeparator).visible)

	local_dialogs.close_all()
	TranslationServer.set_locale(prev_locale)
	await get_tree().process_frame


func test_all_stats_view_shows_class_crest_and_localized_tooltip() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var mage: Character = Character.new("c_crest_m", "Lyra", 100, "", 2, "mage")
	var view: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	view.init(mage)
	add_child_autofree(view)
	await get_tree().process_frame

	var crest: TextureRect = view.get_class_crest_icon()
	assert_not_null(crest)
	assert_true(crest.visible)
	assert_eq(crest.texture, mage.job.get_crest_icon_texture())
	assert_eq(crest.tooltip_text, mage.job.get_display_name())

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(crest.tooltip_text, mage.job.get_display_name())
	TranslationServer.set_locale(prev_locale)


func test_all_stats_view_plus_minus_five_buttons_clamping_and_layout() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var hero: Character = Character.new("c_step_five", "Elena", 0, "", 12, "knight")
	var str_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1050.0, 1560.0)
	host.size = Vector2(1050.0, 1560.0)
	add_child_autofree(host)

	var view: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	view.set_dialog_service(local_dialogs)
	view.init(hero)
	host.add_child(view)
	await get_tree().process_frame

	var unit_stats: UnitStatsContainerView = view.get_unit_stats_container()
	var str_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.STRENGTH)
	var end_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.ENDURANCE)
	var dex_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.DEXTERITY)
	var pts_label: Label = view.get_node("%AvailableStatPointsValueLabel") as Label
	var save_btn: Button = view.get_node("%SaveButton") as Button

	var min_btn: Button = str_row.get_node("%MinButton") as Button
	var sub_five_btn: Button = str_row.get_node("%SubtractFiveButton") as Button
	var sub_btn: Button = str_row.get_node("%SubtractButton") as Button
	var spent_lbl: Label = str_row.get_node("%SpentStatPointsLabel") as Label
	var add_btn: Button = str_row.get_node("%AddButton") as Button
	var add_five_btn: Button = str_row.get_node("%AddFiveButton") as Button
	var max_btn: Button = str_row.get_node("%MaxButton") as Button
	var end_sub_five_btn: Button = end_row.get_node("%SubtractFiveButton") as Button
	var end_add_five_btn: Button = end_row.get_node("%AddFiveButton") as Button
	var dex_add_five_btn: Button = dex_row.get_node("%AddFiveButton") as Button
	var str_stat_view: StatView = unit_stats.get_stat_view(StatEnums.Type.STRENGTH)

	assert_eq(sub_five_btn.text, "-5")
	assert_eq(add_five_btn.text, "+5")
	assert_lt(min_btn.position.x, sub_five_btn.position.x)
	assert_lt(sub_five_btn.position.x, sub_btn.position.x)
	assert_lt(sub_btn.position.x, spent_lbl.position.x)
	assert_lt(spent_lbl.position.x, add_btn.position.x)
	assert_lt(add_btn.position.x, add_five_btn.position.x)
	assert_lt(add_five_btn.position.x, max_btn.position.x)

	assert_true(sub_five_btn.disabled)
	assert_false(add_five_btn.disabled)
	assert_eq(pts_label.text, "12")

	# +5 twice on STRENGTH -> 5 then 10 spent, 2 remaining, green preview updated, -5 enabled
	add_five_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 5)
	assert_eq(pts_label.text, "7")
	assert_eq(str_stat_view.get_preview_delta(), 5)
	assert_true((str_stat_view.get_node("%PreviewDelta") as Control).visible)
	assert_false(sub_five_btn.disabled)

	add_five_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 10)
	assert_eq(pts_label.text, "2")
	assert_eq(str_stat_view.get_preview_delta(), 10)

	# +5 on ENDURANCE with 2 remaining clamps to +2 -> 0 remaining, add controls disabled across rows
	end_add_five_btn.pressed.emit()
	assert_eq(end_row.get_spent_points(), 2)
	assert_eq(pts_label.text, "0")
	assert_true(add_btn.disabled)
	assert_true(add_five_btn.disabled)
	assert_true(max_btn.disabled)
	assert_true((end_row.get_node("%AddButton") as Button).disabled)
	assert_true(end_add_five_btn.disabled)
	assert_true((end_row.get_node("%MaxButton") as Button).disabled)
	assert_false(end_sub_five_btn.disabled)

	# -5 on ENDURANCE with 2 spent clamps to -2 -> 0 spent, 2 remaining, ENDURANCE subtract disabled, add re-enabled
	end_sub_five_btn.pressed.emit()
	assert_eq(end_row.get_spent_points(), 0)
	assert_eq(pts_label.text, "2")
	assert_true((end_row.get_node("%SubtractButton") as Button).disabled)
	assert_true(end_sub_five_btn.disabled)
	assert_true((end_row.get_node("%MinButton") as Button).disabled)
	assert_false(add_btn.disabled)
	assert_false(add_five_btn.disabled)
	assert_false(max_btn.disabled)
	assert_false(end_add_five_btn.disabled)

	# -5 on STRENGTH with 10 spent -> 5 spent, 7 remaining, -5 stays enabled
	sub_five_btn.pressed.emit()
	assert_eq(str_row.get_spent_points(), 5)
	assert_eq(pts_label.text, "7")
	assert_eq(str_stat_view.get_preview_delta(), 5)
	assert_false(sub_five_btn.disabled)

	# German locale ("Geschicklichkeit") with active +5 preview fits inside DialogView on 1080x1920
	TranslationServer.set_locale("de")
	dex_add_five_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(dex_row.get_spent_points(), 5)
	assert_lte(view.get_combined_minimum_size().x, 1050.0)
	assert_lte(view.get_combined_minimum_size().y, 1560.0)
	(dex_row.get_node("%SubtractFiveButton") as Button).pressed.emit()
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	assert_eq(dex_row.get_spent_points(), 0)

	# Save commits +5 STRENGTH, leaves 7 available, resets spent to 0, disables -5
	save_btn.pressed.emit()
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), str_before + 5)
	assert_eq(hero.progression.available_stat_points, 7)
	assert_eq(str_row.get_spent_points(), 0)
	assert_true(sub_five_btn.disabled)

	host.remove_child(view)
	assert_false(sub_five_btn.pressed.is_connected(Callable(str_row, "_on_subtract_five_pressed")))
	assert_false(add_five_btn.pressed.is_connected(Callable(str_row, "_on_add_five_pressed")))
	view.queue_free()
	TranslationServer.set_locale(prev_locale)
	await get_tree().process_frame


func test_item_stack_compare_view_shows_item_to_item_stat_diffs() -> void:
	const COMPARE_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_compare_view.tscn")
	var blank_def: ArmorDefinition = ArmorDefinition.new()
	blank_def.id = "test_cmp_helm"
	blank_def.display_name = "Test Helm"
	blank_def.description = "Compare test helm"
	blank_def.slot = ItemEnums.EquipmentSlot.HEAD
	var common: Rarity = ResourceLoader.load("res://data/rarities/common.tres") as Rarity
	assert_not_null(common)

	var stats_a: StatGroup = StatGroup.new(StatEnums.ModifierCategory.BASE, {
		StatEnums.Type.STRENGTH: 15,
		StatEnums.Type.ENDURANCE: 10,
		StatEnums.Type.P_DEFENSE: 8,
		StatEnums.Type.INITIATIVE: 4,
	})
	var stats_b: StatGroup = StatGroup.new(StatEnums.ModifierCategory.BASE, {
		StatEnums.Type.STRENGTH: 12,
		StatEnums.Type.ENDURANCE: 14,
		StatEnums.Type.P_DEFENSE: 8,
		StatEnums.Type.MAX_MANA: 20,
	})
	var stack_a: EquipmentStack = EquipmentStack.new(Armor.new(blank_def, common, stats_a, "cmp_a"))
	var stack_b: EquipmentStack = EquipmentStack.new(Armor.new(blank_def, common, stats_b, "cmp_b"))

	var compare_view: ItemStackCompareView = COMPARE_SCENE.instantiate() as ItemStackCompareView
	compare_view.init({"stack": stack_a}, {"stack": stack_b})
	add_child_autofree(compare_view)
	await get_tree().process_frame

	var item_b_view: ItemStackDetailView = compare_view.get_node("%ItemB") as ItemStackDetailView
	var sgv: StatGroupView = item_b_view.get_stat_group_view()

	# Decreased shared stat: 12 (-3) in red
	var str_row: StatView = sgv.get_stat_view(StatEnums.Type.STRENGTH)
	assert_not_null(str_row)
	assert_true(str_row.visible)
	assert_eq((str_row.get_node("%Value") as Label).text, "12")
	var str_delta: Label = str_row.get_node("%PreviewDelta") as Label
	assert_true(str_delta.visible)
	assert_eq(str_delta.text, "(-3)")
	assert_eq(str_delta.get_theme_color(&"font_color"), StatView.PREVIEW_NEGATIVE_COLOR)

	# Increased shared stat: 14 (+4) in green
	var end_row: StatView = sgv.get_stat_view(StatEnums.Type.ENDURANCE)
	assert_not_null(end_row)
	assert_true(end_row.visible)
	var end_delta: Label = end_row.get_node("%PreviewDelta") as Label
	assert_true(end_delta.visible)
	assert_eq(end_delta.text, "(+4)")
	assert_eq(end_delta.get_theme_color(&"font_color"), StatView.PREVIEW_POSITIVE_COLOR)

	# Unchanged shared stat: delta hidden
	var pdef_row: StatView = sgv.get_stat_view(StatEnums.Type.P_DEFENSE)
	assert_not_null(pdef_row)
	assert_true(pdef_row.visible)
	assert_false((pdef_row.get_node("%PreviewDelta") as Label).visible)

	# Brand-new stat on candidate item: full green line, delta hidden
	var mana_row: StatView = sgv.get_stat_view(StatEnums.Type.MAX_MANA)
	assert_not_null(mana_row)
	assert_true(mana_row.visible)
	assert_true(mana_row.is_compare_new_stat())
	assert_eq((mana_row.get_node("%Value") as Label).text, "20")
	assert_eq((mana_row.get_node("%DisplayName") as Label).get_theme_color(&"font_color"), StatView.PREVIEW_POSITIVE_COLOR)
	assert_eq((mana_row.get_node("%Value") as Label).get_theme_color(&"font_color"), StatView.PREVIEW_POSITIVE_COLOR)
	assert_false((mana_row.get_node("%PreviewDelta") as Label).visible)

	# Lost stat present on equipped item only: 0 (-4) in red
	var init_row: StatView = sgv.get_stat_view(StatEnums.Type.INITIATIVE)
	assert_not_null(init_row)
	assert_true(init_row.visible)
	assert_true(init_row.is_compare_lost_stat())
	assert_eq((init_row.get_node("%Value") as Label).text, "0")
	assert_eq((init_row.get_node("%DisplayName") as Label).get_theme_color(&"font_color"), StatView.PREVIEW_NEGATIVE_COLOR)
	var init_delta: Label = init_row.get_node("%PreviewDelta") as Label
	assert_true(init_delta.visible)
	assert_eq(init_delta.text, "(-4)")
	assert_eq(init_delta.get_theme_color(&"font_color"), StatView.PREVIEW_NEGATIVE_COLOR)


func test_skill_order_controls_party_card_sync_and_sqlite_v8_persistence() -> void:
	const PARTY_CARD_SCENE: PackedScene = preload("res://scenes/ui/components/party_unit_card.tscn")
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var aria: Character = Character.new(
		"c_ord_aria", "Aria", 100, "", 0, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(local_dialogs)
	detail_view.init(aria)
	local_dialogs.open(detail_view, false)
	await get_tree().process_frame

	var party_card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
	party_card.init(aria)
	add_child_autofree(party_card)
	await get_tree().process_frame

	# Default boundary states
	assert_true(detail_view.get_skill_move_left_button(0).disabled)
	assert_false(detail_view.get_skill_move_right_button(0).disabled)
	assert_false(detail_view.get_skill_move_left_button(2).disabled)
	assert_true(detail_view.get_skill_move_right_button(2).disabled)

	# Move slot 2 left twice -> [arcane_meteor, fireball, frost_nova]
	detail_view.get_skill_move_left_button(2).pressed.emit()
	detail_view.get_skill_move_left_button(1).pressed.emit()
	await get_tree().process_frame

	var ordered: Array[SkillDefinition] = aria.get_skills()
	assert_eq(ordered[0].id, "mage_arcane_meteor")
	assert_eq(ordered[1].id, "mage_fireball")
	assert_eq(ordered[2].id, "mage_frost_nova")
	assert_eq(party_card.resolve_skill_definition(0).id, "mage_arcane_meteor")

	# Clicking slot 0 now opens Arcane Meteor in SkillDetailView
	detail_view.get_skill_slot_buttons()[0].pressed.emit()
	await get_tree().process_frame
	var skill_view: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(skill_view)
	assert_eq(skill_view.get_skill().id, "mage_arcane_meteor")
	local_dialogs.close_all()
	await get_tree().process_frame

	# SQLite v7 -> v8 migration & TeamRepository round-trip persistence
	var db_path: String = "user://test_ap7_skill_order_v8.db"
	DatabaseService.remove_database_files(db_path)
	var db: DatabaseService = DatabaseService.new(db_path)
	assert_true(db.open(7), "Opening DB at v7 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 7)
	db.close()

	assert_true(db.open(8), "Upgrading DB to v8 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 8)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 8)
	var v8_cols: Array[Dictionary] = db.fetch_all("PRAGMA table_info(team_members);")
	var has_skill_order_col: bool = false
	for col: Dictionary in v8_cols:
		if str(col.get("name", "")) == "skill_order_json":
			has_skill_order_col = true
			break
	assert_true(has_skill_order_col, "Migration v8 must add skill_order_json column to team_members.")
	db.close()

	assert_true(db.open(), "Upgrading DB to latest schema failed: %s" % db.last_error)
	var team: Team = Team.new([Member.new(aria, true, 0)], "ap7_team")
	assert_true(TeamRepository.save_team(db, team))
	var reloaded_team: Team = TeamRepository.load_team(db, "ap7_team", null)
	assert_not_null(reloaded_team)
	var reloaded_aria: Character = reloaded_team.members[0].character
	var reloaded_skills: Array[SkillDefinition] = reloaded_aria.get_skills()
	assert_eq(reloaded_skills[0].id, "mage_arcane_meteor")
	assert_eq(reloaded_skills[1].id, "mage_fireball")
	assert_eq(reloaded_skills[2].id, "mage_frost_nova")
	db.close()
	DatabaseService.remove_database_files(db_path)


func test_stat_contributions_view_shows_stage_rating_estimates_and_hides_non_rating() -> void:
	const CONTRIB_SCENE: PackedScene = preload("res://scenes/ui/dialogs/stat_contributions_view.tscn")
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")

	var ranger: Character = Character.new("c_rat_r", "Vex", 400, "", 0, "ranger")
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(10)
	var total: StatGroup = ranger.get_total_stats()

	var crit_stat: Stat = total.get_by_type(StatEnums.Type.CRIT_CHANCE)
	var view: StatContributionsView = CONTRIB_SCENE.instantiate() as StatContributionsView
	view.init(crit_stat, ranger, enc)
	add_child_autofree(view)
	await get_tree().process_frame

	assert_true(view.is_stage_estimate_visible())
	var expected_crit: Dictionary = CombatRatingFormula.estimate_stage_rating_summary(
		StatEnums.Type.CRIT_CHANCE,
		crit_stat.get_value(),
		ranger.progression.level,
		enc
	)
	assert_eq(view.get_stage_estimate_label().text, str(expected_crit["text"]))
	assert_true(view.get_stage_estimate_label().text.contains("1-10"))

	# Live DE translation refresh
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_true(view.get_stage_estimate_label().text.contains("Auf Stage 1-10"))
	TranslationServer.set_locale("en")

	# AIM rating shows Hit Chance estimate
	var aim_stat: Stat = total.get_by_type(StatEnums.Type.AIM)
	view.init(aim_stat, ranger, enc)
	await get_tree().process_frame
	assert_true(view.is_stage_estimate_visible())
	assert_true(view.get_stage_estimate_label().text.contains("Hit Chance"))

	# INITIATIVE shows stage turn-speed estimate in EN and DE
	var init_stat: Stat = total.get_by_type(StatEnums.Type.INITIATIVE)
	view.init(init_stat, ranger, enc)
	await get_tree().process_frame
	assert_true(view.is_stage_estimate_visible())
	var expected_init: Dictionary = CombatRatingFormula.estimate_stage_rating_summary(
		StatEnums.Type.INITIATIVE,
		init_stat.get_value(),
		ranger.progression.level,
		enc
	)
	assert_eq(view.get_stage_estimate_label().text, str(expected_init["text"]))
	assert_true(view.get_stage_estimate_label().text.contains("turns vs. enemies"))
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_true(view.get_stage_estimate_label().text.contains("Züge vs. Gegner"))
	TranslationServer.set_locale("en")

	# Non-rating stat hides estimate panel
	var str_stat: Stat = total.get_by_type(StatEnums.Type.STRENGTH)
	view.init(str_stat, ranger, enc)
	await get_tree().process_frame
	assert_false(view.is_stage_estimate_visible())

	# Item stat without owner character hides estimate panel
	view.init(crit_stat, null, enc)
	await get_tree().process_frame
	assert_false(view.is_stage_estimate_visible())

	TranslationServer.set_locale(prev_locale)


func test_character_stat_rolls_and_sqlite_v9_persistence() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 202608
	var rolled_hero: Character = Character.create_rolled("knight", "Rowan", rng)
	var base_knight: Character = Character.new("k_base", "Base", 0, "", 0, "knight")
	var rolls: Dictionary = rolled_hero.get_stat_rolls()
	assert_true(rolled_hero.has_stat_rolls())
	for raw_k: Variant in rolls.keys():
		var st_type: StatEnums.Type = int(raw_k) as StatEnums.Type
		var offset: int = int(rolls[raw_k])
		var range_v: Vector2i = StatRollService.get_character_primary_roll_range("knight", st_type)
		assert_gte(offset, range_v.x)
		assert_lte(offset, range_v.y)
		var rolled_val: int = rolled_hero.get_total_stats().get_by_type(st_type).get_value()
		var base_val: int = base_knight.get_total_stats().get_by_type(st_type).get_value()
		assert_eq(rolled_val, base_val + offset)

	# Explicitly test negative & positive offsets round-tripping through SQLite v8 -> v9
	var custom_rolls: Dictionary = {
		StatEnums.Type.STRENGTH: -2,
		StatEnums.Type.ENDURANCE: 3,
	}
	var custom_hero: Character = Character.new(
		"c_v9_signed",
		"Soren",
		0,
		Character.DEFAULT_SPRITE_PATH,
		0,
		"mage",
		CharacterAppearance.new(CharacterAppearance.SkinTone.TAN, CharacterAppearance.HairStyle.SPIKY, CharacterAppearance.HairColor.BLACK),
		null,
		{},
		[],
		custom_rolls
	)

	var db_path: String = "user://test_ap8_stat_rolls_v9.db"
	DatabaseService.remove_database_files(db_path)
	var db: DatabaseService = DatabaseService.new(db_path)
	assert_true(db.open(8), "Opening DB at v8 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 8)
	db.close()

	assert_true(db.open(9), "Upgrading DB to v9 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 9)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 9)

	var team: Team = Team.new([Member.new(custom_hero, true, 0)], "ap8_team")
	assert_true(TeamRepository.save_team(db, team))
	var reloaded_team: Team = TeamRepository.load_team(db, "ap8_team", null)
	assert_not_null(reloaded_team)
	var reloaded_hero: Character = reloaded_team.members[0].character
	assert_eq(int(reloaded_hero.get_stat_rolls().get(StatEnums.Type.STRENGTH, 0)), -2)
	assert_eq(int(reloaded_hero.get_stat_rolls().get(StatEnums.Type.ENDURANCE, 0)), 3)
	assert_eq(reloaded_hero.get_stat_roll_total(), 1)
	db.close()
	DatabaseService.remove_database_files(db_path)


func test_character_detail_view_skill_boxes_do_not_overlap_and_use_arrow_icons() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1920.0)
	host.size = Vector2(1080.0, 1920.0)
	add_child_autofree(host)

	var aria: Character = Character.new("c_layout_aria", "Aria", 100, "", 0, "mage")
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_anchors_preset(Control.PRESET_TOP_WIDE)
	detail_view.init(aria)
	host.add_child(detail_view)
	await get_tree().process_frame
	await get_tree().process_frame

	var skill_btns: Array[SlotButtonView] = detail_view.get_skill_slot_buttons()
	assert_eq(skill_btns.size(), 3)
	var slot_rects: Array[Rect2] = []
	for i: int in range(skill_btns.size()):
		var slot_btn: SlotButtonView = skill_btns[i]
		var slot_wrap: Control = slot_btn.get_parent() as Control
		assert_not_null(slot_wrap)
		var slot_rect: Rect2 = slot_btn.get_global_rect()
		var wrap_rect: Rect2 = slot_wrap.get_global_rect()
		assert_gte(slot_rect.position.x, wrap_rect.position.x - 0.5)
		assert_gte(slot_rect.position.y, wrap_rect.position.y - 0.5)
		assert_lte(slot_rect.end.x, wrap_rect.end.x + 0.5)
		assert_lte(slot_rect.end.y, wrap_rect.end.y + 0.5)
		assert_almost_eq(slot_btn.size.x, 148.0, 0.5)
		assert_almost_eq(slot_btn.size.y, 148.0, 0.5)
		slot_rects.append(slot_rect)

		var left_btn: Button = detail_view.get_skill_move_left_button(i)
		var right_btn: Button = detail_view.get_skill_move_right_button(i)
		assert_not_null(left_btn)
		assert_not_null(right_btn)
		assert_almost_eq(left_btn.size.x, 72.0, 0.5)
		assert_almost_eq(left_btn.size.y, 72.0, 0.5)
		assert_almost_eq(right_btn.size.x, 72.0, 0.5)
		assert_almost_eq(right_btn.size.y, 72.0, 0.5)
		assert_lte(left_btn.get_global_rect().end.x, right_btn.get_global_rect().position.x + 0.5)
		assert_eq(left_btn.text, "")
		assert_eq(right_btn.text, "")
		assert_not_null(left_btn.icon)
		assert_not_null(right_btn.icon)
		assert_eq(left_btn.icon.resource_path, "res://assets/sprites/ui_arrow_left.png")
		assert_eq(right_btn.icon.resource_path, "res://assets/sprites/ui_arrow_right.png")
		assert_eq(left_btn.icon.get_size(), Vector2(32.0, 32.0))
		assert_eq(right_btn.icon.get_size(), Vector2(32.0, 32.0))
		assert_lte(slot_rect.end.y, left_btn.get_global_rect().position.y + 0.5)
		assert_lte(slot_rect.end.y, right_btn.get_global_rect().position.y + 0.5)

	for i: int in range(slot_rects.size() - 1):
		assert_lte(slot_rects[i].end.x, slot_rects[i + 1].position.x + 0.5)

	var skills_container: Control = detail_view.get_node("%SkillsContainer") as Control
	var passives_container: Control = detail_view.get_node("%PassivesContainer") as Control
	assert_not_null(skills_container)
	assert_not_null(passives_container)
	assert_lte(skills_container.get_global_rect().end.x, passives_container.get_global_rect().position.x + 0.5)

	assert_eq(passives_container.get_child_count(), 3)
	for passive_child: Node in passives_container.get_children():
		var passive_slot: SlotButtonView = passive_child as SlotButtonView
		assert_not_null(passive_slot)
		assert_almost_eq(passive_slot.size.x, 148.0, 0.5)
		assert_almost_eq(passive_slot.size.y, 148.0, 0.5)

	var equip_container: EquipmentGroupView = detail_view.get_equipment_container()
	assert_not_null(equip_container)
	assert_eq(equip_container.get_child_count(), EquipmentGroupView.DISPLAYED_SLOTS.size())
	for slot_type: ItemEnums.EquipmentSlot in EquipmentGroupView.DISPLAYED_SLOTS:
		var equip_slot: SlotButtonView = equip_container.get_slot_button(slot_type)
		assert_not_null(equip_slot)
		assert_almost_eq(equip_slot.size.x, 148.0, 0.5)
		assert_almost_eq(equip_slot.size.y, 148.0, 0.5)

	var min_size: Vector2 = detail_view.get_combined_minimum_size()
	assert_lte(min_size.x, 1050.0)
	assert_lte(min_size.y, 1550.0)


func test_character_detail_empty_equipment_slot_hints_and_live_updates() -> void:
	var gear: Dictionary = _make_test_gear_bundle()
	var registry: ItemRegistry = gear["registry"] as ItemRegistry
	var rarity_profile: RarityProfile = registry.get_all_rarities_profile()
	var common: Rarity = gear["common"] as Rarity
	var rare: Rarity = gear["rare"] as Rarity
	var helm_def: ArmorDefinition = gear["helm_def"] as ArmorDefinition
	var chest_def: ArmorDefinition = gear["chest_def"] as ArmorDefinition

	var sword_def: EquipmentDefinition = EquipmentDefinition.new(
		"test_hint_sword",
		"Hint Sword",
		"",
		1,
		ItemEnums.ItemCategory.WEAPON,
		15,
		30,
		null,
		{StatEnums.Type.P_DAMAGE: 12},
		ItemEnums.EquipmentSlot.MAIN_HAND,
		"",
		rarity_profile
	)
	var legs_def: ArmorDefinition = ArmorDefinition.new(
		"test_hint_legs",
		"Hint Greaves",
		"",
		1,
		12,
		24,
		null,
		{StatEnums.Type.P_DEFENSE: 6},
		ItemEnums.EquipmentSlot.LEGS,
		"",
		rarity_profile
	)
	var misc_def: ItemDefinition = ItemDefinition.new(
		"test_hint_misc",
		"Hint Pebble",
		"",
		99,
		ItemEnums.ItemCategory.MATERIAL,
		1,
		2,
		null,
		rarity_profile
	)

	var helm_a: Armor = Armor.new(helm_def, common, null, "cd_helm_a")
	var helm_b: Armor = Armor.new(helm_def, rare, null, "cd_helm_b")
	var chest_inv: Armor = Armor.new(chest_def, common, null, "cd_chest_inv")
	var chest_eq: Armor = Armor.new(chest_def, rare, null, "cd_chest_eq")
	var sword_a: Equipment = Equipment.new(sword_def, common, null, "cd_sword_a")
	var legs_a: Armor = Armor.new(legs_def, common, null, "cd_legs_a")
	var misc_item: Item = Item.new(misc_def, common)

	var inv: Inventory = Inventory.new(12, Wallet.new(0), [
		EquipmentStack.new(helm_a),
		EquipmentStack.new(helm_b),
		EquipmentStack.new(chest_inv),
		EquipmentStack.new(sword_a),
		ItemStack.new(misc_item, 3),
	])
	var hero: Character = Character.new("cd_hint_hero", "Aria", 250, "", 1, "mage")
	hero.equipment_group.swap_or_add_equipment(chest_eq)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_toasts)

	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail.set_services(local_dialogs, inv, local_toasts)
	detail.init(hero)
	add_child_autofree(detail)
	await get_tree().process_frame

	var equip_group: EquipmentGroupView = detail.get_equipment_container()
	assert_eq(
		equip_group.get_hinted_empty_slots(),
		[ItemEnums.EquipmentSlot.HEAD, ItemEnums.EquipmentSlot.MAIN_HAND]
	)

	var head_slot: SlotButtonView = equip_group.get_slot_button(ItemEnums.EquipmentSlot.HEAD)
	var main_hand_slot: SlotButtonView = equip_group.get_slot_button(ItemEnums.EquipmentSlot.MAIN_HAND)
	var chest_slot: SlotButtonView = equip_group.get_slot_button(ItemEnums.EquipmentSlot.CHEST)
	var legs_slot: SlotButtonView = equip_group.get_slot_button(ItemEnums.EquipmentSlot.LEGS)

	assert_null(head_slot.get_node_or_null("%EmptySlotHintHighlight"))
	assert_null(head_slot.get_node_or_null("%EmptySlotHintBadge"))
	assert_true(head_slot.is_empty_slot_hint_visible())
	assert_eq(head_slot.get_empty_slot_hint_count(), 2)
	var head_hint_icon: TextureRect = head_slot.get_empty_slot_hint_icon()
	assert_not_null(head_hint_icon)
	assert_true(head_hint_icon.visible)
	assert_not_null(head_hint_icon.texture)
	assert_eq(head_hint_icon.texture.resource_path, "res://assets/icons/icon_hint_exclamation.png")
	assert_eq(head_hint_icon.texture.get_size(), Vector2(24.0, 24.0))
	assert_eq(head_hint_icon.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(head_hint_icon.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(head_slot.is_placeholder_visible())

	assert_true(main_hand_slot.is_empty_slot_hint_visible())
	assert_true(main_hand_slot.get_empty_slot_hint_icon().visible)
	assert_eq(main_hand_slot.get_empty_slot_hint_count(), 1)
	assert_false(chest_slot.is_empty_slot_hint_visible())
	assert_false(legs_slot.is_empty_slot_hint_visible())

	for sk_btn: SlotButtonView in detail.get_skill_slot_buttons():
		assert_false(sk_btn.is_empty_slot_hint_visible())

	# Live reactivity: equipping sword removes MAIN_HAND hint
	var eq_ctrl: CharacterEquipmentController = detail.get_equipment_controller()
	assert_true(eq_ctrl.equip(hero, sword_a))
	await get_tree().process_frame
	assert_eq(equip_group.get_hinted_empty_slots(), [ItemEnums.EquipmentSlot.HEAD])

	# Removing both helms from inventory removes HEAD hint
	assert_true(inv.try_remove_item(ItemQuantityPair.new(helm_a, 1)).is_success)
	assert_true(inv.try_remove_item(ItemQuantityPair.new(helm_b, 1)).is_success)
	await get_tree().process_frame
	assert_eq(equip_group.get_hinted_empty_slots(), [])

	# Adding legs gear adds LEGS hint
	assert_true(inv.try_add_item(ItemQuantityPair.new(legs_a, 1)).is_success)
	await get_tree().process_frame
	assert_eq(equip_group.get_hinted_empty_slots(), [ItemEnums.EquipmentSlot.LEGS])

	# Dequipping sword restores MAIN_HAND hint
	assert_true(eq_ctrl.dequip(hero, EquipmentStack.new(sword_a)))
	await get_tree().process_frame
	assert_eq(
		equip_group.get_hinted_empty_slots(),
		[ItemEnums.EquipmentSlot.LEGS, ItemEnums.EquipmentSlot.MAIN_HAND]
	)

	# Clean signal disconnect when removed from tree
	detail.get_parent().remove_child(detail)
	assert_false(inv.changed.is_connected(Callable(detail, "_on_inventory_changed")))
	detail.queue_free()


func test_character_detail_view_renders_rarity_sigil_backdrop_behind_visuals() -> void:
	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	var detail_b: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	add_child_autofree(detail)
	add_child_autofree(detail_b)
	await get_tree().process_frame

	var preview: PanelContainer = detail.get_node("%CharacterPreview") as PanelContainer
	var backdrop: ColorRect = detail.get_magic_circle_backdrop()
	var preview_center: Control = preview.get_node("PreviewCenter") as Control
	assert_not_null(backdrop)
	assert_eq(backdrop, detail.get_node("%MagicCircleBackdrop") as ColorRect)
	assert_eq(backdrop.get_parent(), preview)
	assert_lt(backdrop.get_index(), preview_center.get_index(), "MagicCircleBackdrop must render behind PreviewCenter.")
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	var mat: ShaderMaterial = backdrop.material as ShaderMaterial
	var mat_b: ShaderMaterial = detail_b.get_magic_circle_backdrop().material as ShaderMaterial
	assert_not_null(mat)
	assert_not_null(mat.shader)
	assert_eq(mat.shader.resource_path, "res://assets/shaders/member_card_backdrop.gdshader")
	assert_ne(mat, mat_b, "Each CharacterDetailView must own a unique ShaderMaterial.")

	var card_sz_param: Vector2 = mat.get_shader_parameter(&"card_size") as Vector2
	assert_almost_eq(card_sz_param.x, backdrop.size.x, 1.0)
	assert_almost_eq(card_sz_param.y, backdrop.size.y, 1.0)

	for r_type: ItemEnums.RarityType in ItemEnums.all_rarity_types():
		var hero: Character = Character.new("sigil_d_%d" % int(r_type), "Hero", 100, "", 0, "mage", null, null, {}, [], {}, Rarity.get_default(r_type))
		detail.init(hero)
		var expected_pal: MemberCardPalette = MemberCardPalette.for_rarity_type(r_type, true)
		assert_eq(detail.get_preview_palette().rarity_type, r_type)
		assert_almost_eq(float(mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
		assert_almost_eq(float(mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
		assert_eq(int(mat.get_shader_parameter(&"sigil_points")), expected_pal.sigil_points)
		assert_eq(mat.get_shader_parameter(&"sigil_color") as Color, expected_pal.sigil_color)
		assert_eq(mat.get_shader_parameter(&"bg_edge_color") as Color, expected_pal.bg_edge)

		var preview_style: StyleBoxFlat = preview.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_not_null(preview_style)
		assert_eq(preview_style.border_color, RarityColorMapper.map_type(r_type, 1.0))
		assert_eq(preview_style.bg_color.a, 1.0)
		assert_eq(preview_style.content_margin_left, 4.0)

	# init(null) hides the sigil cleanly.
	detail.init(null)
	assert_almost_eq(float(mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)

	# Removing from tree disconnects resized cleanly.
	detail.get_parent().remove_child(detail)
	assert_false(backdrop.resized.is_connected(Callable(detail, "_on_preview_backdrop_resized")))
	detail.queue_free()
