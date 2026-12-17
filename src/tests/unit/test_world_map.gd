extends GutTest

## Unit & UI tests for MapDefinition, boss every 10 stages, stage-scaled drops,
## WorldMapProgress unlocks, BottomNavigationView integration, and WorldMapView.

const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const WORLD_MAP_SCENE: PackedScene = preload("res://scenes/ui/dialogs/world_map_view.tscn")


func test_map_definitions_boss_every_10_stages_and_encounters() -> void:
	var maps: Array[MapDefinition] = MapDefinition.all_maps()
	assert_eq(maps.size(), 3)

	for m_idx: int in range(maps.size()):
		var map_def: MapDefinition = maps[m_idx]
		assert_eq(map_def.order_index, m_idx)
		assert_eq(map_def.tier, m_idx + 1)
		assert_eq(map_def.stage_count, 30)
		assert_false(map_def.is_boss_stage(1))
		assert_false(map_def.is_boss_stage(9))
		assert_true(map_def.is_boss_stage(10))
		assert_false(map_def.is_boss_stage(11))
		assert_true(map_def.is_boss_stage(20))
		assert_true(map_def.is_boss_stage(30))

		var normal_enc: StageEncounter = map_def.build_encounter(5)
		assert_false(normal_enc.is_boss_stage)
		assert_true(normal_enc.enemies.size() >= 3)
		for enemy: EnemyDefinition in normal_enc.enemies:
			assert_false(enemy.is_boss)

		var boss_enc: StageEncounter = map_def.build_encounter(10)
		assert_true(boss_enc.is_boss_stage)
		assert_true(boss_enc.enemies[0].is_boss)
		assert_eq(boss_enc.enemies[0].id, map_def.boss_enemy_id)
		assert_gt(boss_enc.exp_reward, normal_enc.exp_reward)
		assert_gt(boss_enc.aurum_reward, normal_enc.aurum_reward)


func test_stage_drop_table_rarity_progression_and_real_item_rolling() -> void:
	var catalog: ItemCatalog = ItemRegistry.load_default_catalog()
	assert_not_null(catalog)
	var registry: ItemRegistry = ItemRegistry.from_catalog(catalog)

	var t1_table: StageDropTable = StageDropTable.create_for_tier(1)
	var t3_table: StageDropTable = StageDropTable.create_for_tier(3)

	var w_t1_s1: Dictionary = t1_table.get_rarity_weights_for_stage(1, 1, false)
	var w_t1_boss: Dictionary = t1_table.get_rarity_weights_for_stage(1, 10, true)
	var w_t3_boss: Dictionary = t3_table.get_rarity_weights_for_stage(3, 30, true)

	assert_eq(float(w_t1_s1[ItemEnums.RarityType.MYTHIC]), 0.0)
	assert_gt(float(w_t1_boss[ItemEnums.RarityType.RARE]), float(w_t1_s1[ItemEnums.RarityType.RARE]))
	assert_gt(float(w_t3_boss[ItemEnums.RarityType.LEGENDARY]), 0.0)
	assert_gt(float(w_t3_boss[ItemEnums.RarityType.MYTHIC]), 0.0)
	assert_lt(float(w_t3_boss[ItemEnums.RarityType.COMMON]), float(w_t1_s1[ItemEnums.RarityType.COMMON]))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 424242
	var normal_drops: Array[ItemQuantityPair] = t1_table.roll_drops(registry, 1, 5, false, rng)
	assert_false(normal_drops.is_empty())
	for pair: ItemQuantityPair in normal_drops:
		assert_not_null(pair.item)
		assert_gt(pair.quantity, 0)

	var boss_drops: Array[ItemQuantityPair] = t3_table.roll_drops(registry, 3, 30, true, rng)
	assert_false(boss_drops.is_empty())
	for b_pair: ItemQuantityPair in boss_drops:
		assert_not_null(b_pair.item)
		assert_gt(b_pair.quantity, 0)

	var previews: Array[Dictionary] = t1_table.get_preview_entries(registry, 1, 10, true)
	assert_false(previews.is_empty())


func test_world_map_progress_unlocks_and_serialization() -> void:
	var progress: WorldMapProgress = WorldMapProgress.new()
	assert_true(progress.is_map_unlocked("map_whispering_woods"))
	assert_false(progress.is_map_unlocked("map_ashen_crypt"))
	assert_false(progress.is_map_unlocked("map_obsidian_citadel"))
	assert_true(progress.is_stage_unlocked("map_whispering_woods", 1))
	assert_false(progress.is_stage_unlocked("map_whispering_woods", 2))
	assert_false(progress.select_stage("map_whispering_woods", 2))

	progress.mark_stage_cleared("map_whispering_woods", 1)
	assert_true(progress.is_stage_cleared("map_whispering_woods", 1))
	assert_true(progress.is_stage_unlocked("map_whispering_woods", 2))
	assert_true(progress.select_stage("map_whispering_woods", 2))

	# Clearing all 30 stages of chapter 1 unlocks chapter 2 stage 1
	progress.mark_stage_cleared("map_whispering_woods", 30)
	assert_true(progress.is_map_unlocked("map_ashen_crypt"))
	assert_true(progress.is_stage_unlocked("map_ashen_crypt", 1))
	assert_false(progress.is_map_unlocked("map_obsidian_citadel"))

	var snapshot: Dictionary = progress.to_dict()
	var restored: WorldMapProgress = WorldMapProgress.from_dict(snapshot)
	assert_eq(restored.get_highest_cleared_stage("map_whispering_woods"), 30)
	assert_true(restored.is_map_unlocked("map_ashen_crypt"))
	assert_eq(restored.selected_map_id, "map_whispering_woods")
	assert_eq(restored.selected_stage, 2)


func test_world_map_view_ui_navigation_drops_localization_and_cleanup() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var progress: WorldMapProgress = WorldMapProgress.new()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1000.0, 1200.0)
	host.size = Vector2(1000.0, 1200.0)
	add_child_autofree(host)

	var view: WorldMapView = WORLD_MAP_SCENE.instantiate() as WorldMapView
	view.init(progress, registry)
	host.add_child(view)
	await get_tree().process_frame

	assert_eq((view.get_node("%TitleLabel") as Label).text, "NAV_MAP")
	assert_eq(view.get_map_tab_buttons().size(), 3)
	assert_false(view.get_map_tab_buttons()[0].disabled)
	assert_true(view.get_map_tab_buttons()[1].disabled)
	assert_true(view.get_map_tab_buttons()[2].disabled)
	assert_eq(view.get_stage_buttons().size(), 30)
	assert_false(view.get_stage_buttons()[0].disabled)
	assert_true(view.get_stage_buttons()[1].disabled)
	assert_true(view.get_stage_buttons()[9].text.contains("BOSS"))

	# Clearing up to stage 9 unlocks stage 10 (boss stage)
	progress.mark_stage_cleared("map_whispering_woods", 9)
	await get_tree().process_frame
	assert_false(view.get_stage_buttons()[9].disabled)
	assert_true(view.select_stage(10))
	await get_tree().process_frame

	assert_true((view.get_node("%StageHeaderLabel") as Label).text.contains("BOSS"))
	assert_gt((view.get_node("%EnemiesList") as VBoxContainer).get_child_count(), 0)
	assert_gt((view.get_node("%DropsRow") as HBoxContainer).get_child_count(), 0)

	var launched_battles: Array = []
	view.battle_requested.connect(func(m_id: String, s_num: int) -> void:
		launched_battles.append([m_id, s_num])
	)
	(view.get_node("%BattleButton") as Button).pressed.emit()
	assert_eq(launched_battles.size(), 1)
	assert_eq(launched_battles[0][0], "map_whispering_woods")
	assert_eq(launched_battles[0][1], 10)

	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((view.get_node("%TitleLabel") as Label).text, "NAV_MAP")
	assert_true((view.get_node("%RecommendedLevelLabel") as Label).text.contains("Empf."))
	TranslationServer.set_locale(prev_locale)

	# Removing from tree disconnects progress.changed cleanly
	host.remove_child(view)
	view.queue_free()
	await get_tree().process_frame
	assert_false(progress.changed.is_connected(Callable(view, "_on_progress_changed")))

	# BottomNavigationView.open_map() wires GameStateService WorldMapProgress cleanly
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	add_child_autofree(nav)
	await get_tree().process_frame

	var dlg: DialogView = nav.open_map(progress)
	await get_tree().process_frame
	assert_not_null(dlg)
	var opened_map: WorldMapView = dlg.get_content_container().get_child(0) as WorldMapView
	assert_not_null(opened_map)
	assert_eq(opened_map.get_progress(), progress)
	local_dialogs.close_all()
	await get_tree().process_frame
