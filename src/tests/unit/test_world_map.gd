extends GutTest

## Unit & UI tests for MapDefinition, 10-stage chapters (StageChapterDefinition), stage-scaled drops,
## per-rarity DropChancesDialogView, WorldMapProgress unlocks, 2-stage map navigation, and Go to flow.

const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const WORLD_MAP_SCENE: PackedScene = preload("res://scenes/ui/dialogs/world_map_view.tscn")


func test_map_definitions_boss_every_10_stages_and_encounters() -> void:
	var maps: Array[MapDefinition] = MapDefinition.all_maps()
	assert_eq(maps.size(), 2)
	var expected_boss_ids: Array[String] = ["boss_slime_king", "boss_ash_lich"]
	var expected_chapters: Array[int] = [4, 3]

	for m_idx: int in range(maps.size()):
		var map_def: MapDefinition = maps[m_idx]
		var exp_ch: int = expected_chapters[m_idx]
		var exp_stages: int = exp_ch * 10
		assert_eq(map_def.order_index, m_idx)
		assert_eq(map_def.tier, m_idx + 1)
		assert_eq(map_def.stage_count, exp_stages)
		assert_eq(map_def.get_effective_stage_count(), exp_stages)
		assert_eq(map_def.stage_chapter_files.size(), exp_ch)
		assert_eq(map_def.get_chapters().size(), exp_ch)
		assert_false(map_def.is_boss_stage(1))
		assert_false(map_def.is_boss_stage(9))
		assert_true(map_def.is_boss_stage(10))
		assert_false(map_def.is_boss_stage(11))
		assert_true(map_def.is_boss_stage(20))
		assert_true(map_def.is_boss_stage(30))
		if map_def.id == "map_whispering_woods":
			assert_true(map_def.is_boss_stage(40))

		var normal_enc: StageEncounter = map_def.build_encounter(5)
		assert_false(normal_enc.is_boss_stage)
		assert_true(normal_enc.enemies.size() >= 3)
		for enemy: EnemyDefinition in normal_enc.enemies:
			assert_false(enemy.is_boss)

		var boss_enc: StageEncounter = map_def.build_encounter(10)
		assert_true(boss_enc.is_boss_stage)
		assert_true(boss_enc.enemies[0].is_boss)
		assert_eq(boss_enc.enemies[0].id, expected_boss_ids[m_idx])
		assert_gt(boss_enc.exp_reward, normal_enc.exp_reward)
		assert_gt(boss_enc.aurum_reward, normal_enc.aurum_reward)


func test_stage_chapters_load_explicit_waves_and_drop_modes() -> void:
	var woods: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	assert_not_null(woods)
	var chapters: Array[StageChapterDefinition] = woods.get_chapters()
	assert_eq(chapters.size(), 4)
	for chapter: StageChapterDefinition in chapters:
		assert_eq(chapter.get_stage_count(), StageChapterDefinition.CHAPTER_STAGE_COUNT)
		assert_not_null(chapter.default_drop_table)

	var enc_s1: StageEncounter = woods.build_encounter(1)
	var enc_s7: StageEncounter = woods.build_encounter(7)
	var enc_s11: StageEncounter = woods.build_encounter(11)
	var enc_s21: StageEncounter = woods.build_encounter(21)
	assert_eq(enc_s1.enemies.size(), 1)
	assert_eq(enc_s1.enemies[0].id, "green_slime")
	assert_gt(enc_s7.enemies.size(), enc_s1.enemies.size())
	assert_eq(enc_s11.enemies[0].id, "wolf")
	assert_eq(woods.build_encounter(20).enemies[0].id, "boss_alpha_wolf")
	assert_eq(enc_s21.enemies[0].id, "mushroom")
	assert_eq(woods.build_encounter(30).enemies[0].id, "boss_elite_mushroom")
	assert_eq(woods.build_encounter(31).enemies[0].id, "razor_weed")
	assert_eq(woods.build_encounter(32).enemies[2].id, "dandelion_healer")
	assert_eq(woods.build_encounter(40).enemies[0].id, "boss_elite_razor_weed")
	assert_ne(enc_s1.drop_table, enc_s11.drop_table)
	assert_ne(enc_s11.drop_table, enc_s21.drop_table)

	# Custom in-memory chapter with EnemySpawnSpec, drop_table_ids inheritance/override, and extra_drops merge
	DropTableLoader.clear_cache()
	DropTableLoader.register_memory_table("wm_base", {
		"schema_version": 1,
		"id": "wm_base",
		"entries": [
			{"item_id": "mat_apple", "weight": 2.0}
		]
	})
	DropTableLoader.register_memory_table("wm_override", {
		"schema_version": 1,
		"id": "wm_override",
		"base_roll_count": 4,
		"boss_bonus_rolls": 2,
		"entries": [
			{"item_id": "eq_iron_helm", "weight": 5.0}
		]
	})
	var custom_chapter: StageChapterDefinition = StageChapterLoader.parse_chapter_dict({
		"schema_version": 1,
		"map_id": "custom_chapter_map",
		"chapter_id": "custom_ch01",
		"chapter_index": 1,
		"defaults": {
			"scale_base": 1.0,
			"scale_step": 0.10,
			"boss_scale_multiplier": 1.5,
			"base_roll_count": 2,
			"boss_bonus_rolls": 1,
			"drop_table_ids": ["wm_base"]
		},
		"stages": [
			{
				"stage": 1,
				"type": "battle",
				"enemies": ["goblin_raider", "goblin_raider"]
			},
			{
				"stage": 2,
				"type": "battle",
				"enemies": [{"id": "swamp_shaman", "scale_mult": 1.25}],
				"extra_drops": {
					"entries": [{"item_id": "mat_iron_scrap", "weight": 3.0}]
				}
			},
			{
				"stage": 3,
				"type": "battle",
				"is_boss": true,
				"enemies": ["boss_briar_warlord"],
				"drop_table_ids": ["wm_override"],
				"extra_drops": {
					"base_roll_count": 4
				}
			}
		]
	})
	DropTableLoader.clear_cache()
	var custom_map: MapDefinition = MapDefinition.new({
		"id": "custom_chapter_map",
		"tier": 2,
		"chapters": [custom_chapter],
	})
	assert_eq(custom_map.get_effective_stage_count(), 3)
	assert_false(custom_map.is_boss_stage(2))
	assert_true(custom_map.is_boss_stage(3))
	assert_eq(custom_map.build_encounter(1).enemies.size(), 2)
	assert_eq(custom_map.build_encounter(1).drop_table.entries.size(), 1)
	assert_eq(custom_map.build_encounter(2).enemies[0].id, "swamp_shaman")
	assert_almost_eq(custom_map.build_encounter(2).enemy_spawns[0].scale_mult, 1.25, 0.001)
	assert_eq(custom_map.build_encounter(2).drop_table.entries.size(), 2)
	assert_true(custom_map.build_encounter(3).enemies[0].is_boss)
	assert_eq(custom_map.build_encounter(3).drop_table.entries.size(), 1)
	assert_eq(custom_map.build_encounter(3).drop_table.entries[0].item_definition_id, "eq_iron_helm")
	assert_eq(custom_map.build_encounter(3).drop_table.base_roll_count, 4)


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

	# Deduplicated unique drop previews & exact per-rarity drop chances
	var unique_boss: Array[Dictionary] = t1_table.get_unique_drop_previews(registry, 1, 10, true)
	assert_eq(unique_boss.size(), 3, "Duplicate eq_iron_helm entries must be merged on boss stage.")
	var helm_chances: Dictionary = t1_table.get_item_drop_chances(registry, "eq_iron_helm", 1, 10, true)
	assert_gt(float(helm_chances["overall_chance_pct"]), 0.0)
	assert_lte(float(helm_chances["overall_chance_pct"]), 100.0)
	assert_false((helm_chances["rarity_chances"] as Array).is_empty())

	var t1_s1_apple: Dictionary = t1_table.get_item_drop_chances(registry, "mat_apple", 1, 1, false)
	var has_mythic_t1_s1: bool = false
	for entry: Dictionary in t1_s1_apple["rarity_chances"] as Array:
		if int(entry["rarity"]) == int(ItemEnums.RarityType.MYTHIC):
			has_mythic_t1_s1 = true
	assert_false(has_mythic_t1_s1)

	var t3_boss_helm: Dictionary = t3_table.get_item_drop_chances(registry, "eq_iron_helm", 3, 30, true)
	var has_mythic_t3_boss: bool = false
	for entry: Dictionary in t3_boss_helm["rarity_chances"] as Array:
		if int(entry["rarity"]) == int(ItemEnums.RarityType.MYTHIC) and float(entry["stage_chance_pct"]) > 0.0:
			has_mythic_t3_boss = true
	assert_true(has_mythic_t3_boss)

	# 100-stage scaling and rarity_weights_override
	var w_100_s30: Dictionary = t1_table.get_rarity_weights_for_stage(1, 30, false, 100)
	var w_100_s60: Dictionary = t1_table.get_rarity_weights_for_stage(1, 60, false, 100)
	var w_100_s100: Dictionary = t1_table.get_rarity_weights_for_stage(1, 100, false, 100)
	assert_lt(float(w_100_s60[ItemEnums.RarityType.COMMON]), float(w_100_s30[ItemEnums.RarityType.COMMON]))
	assert_gt(float(w_100_s100[ItemEnums.RarityType.RARE]), float(w_100_s60[ItemEnums.RarityType.RARE]))

	var override_table: StageDropTable = StageDropTable.new(
		[],
		2,
		2,
		[],
		[],
		{ItemEnums.RarityType.RARE: 1.0, ItemEnums.RarityType.EPIC: 0.5}
	)
	var w_override: Dictionary = override_table.get_rarity_weights_for_stage(1, 1, false, 100)
	assert_eq(float(w_override[ItemEnums.RarityType.COMMON]), 0.0)
	assert_almost_eq(float(w_override[ItemEnums.RarityType.RARE]), 1.0, 0.001)
	assert_almost_eq(float(w_override[ItemEnums.RarityType.EPIC]), 0.5, 0.001)


func test_world_map_progress_unlocks_and_serialization() -> void:
	var progress: WorldMapProgress = WorldMapProgress.new()
	assert_true(progress.is_map_unlocked("map_whispering_woods"))
	assert_false(progress.is_map_unlocked("map_stone_mountains"))
	assert_null(MapDefinition.get_by_id("map_ashen_crypt"))
	assert_null(MapDefinition.get_by_id("map_obsidian_citadel"))
	assert_true(progress.is_stage_unlocked("map_whispering_woods", 1))
	assert_false(progress.is_stage_unlocked("map_whispering_woods", 2))
	assert_false(progress.select_stage("map_whispering_woods", 2))

	progress.mark_stage_cleared("map_whispering_woods", 1)
	assert_true(progress.is_stage_cleared("map_whispering_woods", 1))
	assert_true(progress.is_stage_unlocked("map_whispering_woods", 2))
	assert_true(progress.select_stage("map_whispering_woods", 2))

	# Clearing all 40 stages of map_whispering_woods does NOT unlock KEY_ITEM map_stone_mountains
	progress.mark_stage_cleared("map_whispering_woods", 40)
	assert_false(progress.is_map_unlocked("map_stone_mountains"))
	assert_false(progress.is_stage_unlocked("map_stone_mountains", 1))

	# Explicit key unlock unlocks map_stone_mountains permanently
	assert_true(progress.unlock_map("map_stone_mountains", 1700000123))
	assert_false(progress.unlock_map("map_stone_mountains", 1700000999))
	assert_true(progress.is_map_unlocked("map_stone_mountains"))
	assert_true(progress.is_stage_unlocked("map_stone_mountains", 1))

	# STAGE_CLEAR compatibility mode still works for maps configured with UnlockMode.STAGE_CLEAR
	var sc_chapter: StageChapterDefinition = StageChapterLoader.parse_chapter_dict({
		"schema_version": 1,
		"map_id": "test_sc_map1",
		"chapter_id": "sc1_ch01",
		"chapter_index": 1,
		"stages": [{"stage": 1, "type": "battle", "enemies": ["green_slime"]}],
	}, "sc1.json")
	var sc_chapter2: StageChapterDefinition = StageChapterLoader.parse_chapter_dict({
		"schema_version": 1,
		"map_id": "test_sc_map2",
		"chapter_id": "sc2_ch01",
		"chapter_index": 1,
		"stages": [{"stage": 1, "type": "battle", "enemies": ["green_slime"]}],
	}, "sc2.json")
	var orig_cfg: GameConfiguration = GameConfiguration.get_active()
	var sc_cfg: GameConfiguration = orig_cfg.duplicate(false) as GameConfiguration
	var sc_cat: MapCatalog = MapCatalog.new()
	sc_cat.maps = [
		MapDefinition.new({"id": "test_sc_map1", "order_index": 0, "tier": 1, "unlock_mode": MapDefinition.UnlockMode.FREE, "unlock_next_map_stage": 1, "chapters": [sc_chapter]}),
		MapDefinition.new({"id": "test_sc_map2", "order_index": 1, "tier": 2, "unlock_mode": MapDefinition.UnlockMode.STAGE_CLEAR, "chapters": [sc_chapter2]}),
	]
	sc_cfg.map_catalog = sc_cat
	GameConfiguration.set_active(sc_cfg)
	var sc_prog: WorldMapProgress = WorldMapProgress.new({}, "test_sc_map1", 1)
	assert_false(sc_prog.is_map_unlocked("test_sc_map2"))
	sc_prog.mark_stage_cleared("test_sc_map1", 1)
	assert_true(sc_prog.is_map_unlocked("test_sc_map2"))
	GameConfiguration.reset_active()

	var snapshot: Dictionary = progress.to_dict()
	var restored: WorldMapProgress = WorldMapProgress.from_dict(snapshot)
	assert_eq(restored.get_highest_cleared_stage("map_whispering_woods"), 40)
	assert_true(restored.is_map_unlocked("map_stone_mountains"))
	assert_eq(restored.selected_map_id, "map_whispering_woods")
	assert_eq(restored.selected_stage, 2)

	# SQLite v20 persistence roundtrip for unlocked_maps_json
	var wm_db_path: String = "user://test_world_map_v20.db"
	DatabaseService.remove_database_files(wm_db_path)
	var wm_db: DatabaseService = DatabaseService.new(wm_db_path)
	assert_true(wm_db.open(DatabaseMigrations.LATEST_SCHEMA_VERSION))
	assert_true(WorldAfkRepository.save_world_progress(wm_db, progress, WorldAfkRepository.PLAYER_WORLD_ID))
	var loaded_prog: WorldMapProgress = WorldAfkRepository.load_world_progress(wm_db, WorldAfkRepository.PLAYER_WORLD_ID)
	assert_not_null(loaded_prog)
	assert_true(loaded_prog.is_map_unlocked("map_stone_mountains"))
	assert_eq(int(loaded_prog.unlocked_map_ids["map_stone_mountains"]), 1700000123)
	wm_db.close()
	DatabaseService.remove_database_files(wm_db_path)


func test_world_map_view_ui_navigation_drops_localization_and_cleanup() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var progress: WorldMapProgress = WorldMapProgress.new()
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1400.0)
	host.size = Vector2(1040.0, 1400.0)
	add_child_autofree(host)

	# 1. Stage 1 Dialog: WorldMapView (scrollable height-limited map list)
	var view: WorldMapView = WORLD_MAP_SCENE.instantiate() as WorldMapView
	view.init(progress, registry, local_dialogs)
	local_dialogs.open(view, false)
	await get_tree().process_frame

	var title_lbl: Label = view.get_node("%TitleLabel") as Label
	assert_eq(title_lbl.text, "NAV_MAP")
	assert_false(title_lbl.has_theme_color_override(&"font_color"))
	assert_null(view.get_node_or_null("%ProgressSummaryLabel"))
	assert_null(view.get_node_or_null("%CurrentInfoPanel"))
	assert_null(view.get_node_or_null("%CurrentStageLabel"))
	assert_null(view.get_node_or_null("%CurrentMapDescLabel"))
	assert_null(view.get_node_or_null("%SelectMapHintLabel"))
	assert_lte(view.get_combined_minimum_size().y, 1550.0)
	var all_maps: Array[MapDefinition] = MapDefinition.all_maps()
	assert_eq(all_maps.size(), 2)
	assert_not_null(all_maps[0].battle_background)
	assert_not_null(all_maps[1].battle_background)
	assert_ne(all_maps[0].battle_background, all_maps[1].battle_background)
	var map_buttons: Array[Button] = view.get_map_buttons()
	assert_eq(map_buttons.size(), 2)
	var expected_map_names: Array[String] = ["Stone Mountains", "Whispering Woods"]
	var expected_progress_texts: Array[String] = ["Locked", "0/40 Cleared"]
	var maps_scroll: ScrollContainer = view.get_node("%MapsScroll") as ScrollContainer
	var expected_scroll_h: float = 2.0 * WorldMapView.MAP_CARD_MIN_HEIGHT + WorldMapView.MAPS_LIST_SEPARATION
	assert_almost_eq(maps_scroll.custom_minimum_size.y, expected_scroll_h, 1.0)
	for i: int in range(map_buttons.size()):
		var map_def: MapDefinition = all_maps[all_maps.size() - 1 - i]
		var map_btn: Button = map_buttons[i]
		assert_eq(map_btn.mouse_filter, Control.MOUSE_FILTER_PASS)
		assert_eq(map_btn.focus_mode, Control.FOCUS_NONE)
		assert_gte(map_btn.custom_minimum_size.y, 180.0)
		var bg_rect: TextureRect = map_btn.get_node_or_null("BackgroundClip/BackgroundRect") as TextureRect
		assert_not_null(bg_rect)
		var expected_bg: Texture2D = map_def.battle_background if map_def.battle_background != null else WorldMapView.FALLBACK_MAP_BACKGROUND
		assert_eq(bg_rect.texture, expected_bg)
		assert_eq(bg_rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(bg_rect.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
		var found_labels: Array[Node] = map_btn.find_children("*", "Label", true, false)
		var is_key_locked: bool = (not map_def.id.is_empty() and map_btn.disabled and map_def.unlock_mode == MapDefinition.UnlockMode.KEY_ITEM)
		assert_eq(found_labels.size(), 3 if is_key_locked else 2, "Map card label count mismatch.")
		if is_key_locked:
			var lock_hint_lbl: Label = map_btn.find_child("LockHintLabel", true, false) as Label
			assert_not_null(lock_hint_lbl)
			assert_true(lock_hint_lbl.text.contains("Key to Stone Mountains"))
		var name_lbl: Label = map_btn.find_child("MapNameLabel", true, false) as Label
		var progress_lbl: Label = map_btn.find_child("ProgressLabel", true, false) as Label
		assert_not_null(name_lbl)
		assert_not_null(progress_lbl)
		assert_eq(name_lbl.text, expected_map_names[i])
		assert_false(name_lbl.text.contains("Tier"))
		assert_eq(progress_lbl.text, expected_progress_texts[i])
	assert_true(map_buttons[0].disabled)
	assert_false(map_buttons[1].disabled)

	# 2. Tap Map 1 (Whispering Woods, bottom) -> opens MapStagesDialogView stacked on DialogService
	progress.mark_stage_cleared("map_whispering_woods", 9)
	await get_tree().process_frame
	var updated_progress_lbl: Label = view.get_map_buttons()[1].find_child("ProgressLabel", true, false) as Label
	assert_not_null(updated_progress_lbl)
	assert_eq(updated_progress_lbl.text, "9/40 Cleared")
	view.get_map_buttons()[1].pressed.emit()
	await get_tree().process_frame

	assert_eq(local_dialogs.get_stack_count(), 2)
	var stages_view: MapStagesDialogView = view.get_active_stages_view()
	assert_not_null(stages_view)
	assert_lte(stages_view.get_combined_minimum_size().y, 1550.0)

	# Verify layout: detail panel TOP, 2x5 stage scroll BELOW, "Go to" button at BOTTOM
	var detail_panel: Control = stages_view.get_node("%StageDetailPanel") as Control
	var grid_scroll: ScrollContainer = stages_view.get_node("%StageGridScroll") as ScrollContainer
	var stage_grid: GridContainer = stages_view.get_node("%StageGrid") as GridContainer
	var go_to_btn: Button = stages_view.get_go_to_button()
	assert_lt(detail_panel.global_position.y, grid_scroll.global_position.y)
	assert_gt(go_to_btn.global_position.y, grid_scroll.global_position.y)
	assert_eq(stage_grid.columns, 2)
	assert_eq((grid_scroll.get_node("StageGridMargin") as Control).mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_eq(stage_grid.mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_almost_eq(grid_scroll.custom_minimum_size.y, 448.0, 2.0)
	assert_eq(go_to_btn.text, "Go to")

	var stage_buttons: Array[Button] = stages_view.get_stage_buttons()
	assert_eq(stage_buttons.size(), 40)
	for stage_btn: Button in stage_buttons:
		assert_eq(stage_btn.mouse_filter, Control.MOUSE_FILTER_PASS)
		assert_eq(stage_btn.focus_mode, Control.FOCUS_NONE)
	assert_false(stage_buttons[0].disabled)
	assert_false(stage_buttons[9].disabled)
	assert_true(stage_buttons[9].text.contains("BOSS"))
	assert_true(stage_buttons[10].disabled)

	assert_true(stages_view.select_stage(10))
	await get_tree().process_frame
	var stage_title_lbl: Label = stages_view.get_node("%MapTitleLabel") as Label
	assert_true(stage_title_lbl.text.contains("Whispering Woods"))
	assert_true(stage_title_lbl.text.contains("Stage 1-10"))
	assert_true(stage_title_lbl.text.contains("BOSS"))
	assert_false(stage_title_lbl.text.contains("Tier"))
	assert_null(stages_view.get_node_or_null("%RecommendedLevelLabel"))
	assert_null(stages_view.get_node_or_null("%EnemiesTapHintLabel"))
	assert_null(stages_view.get_node_or_null("%DropsTapHintLabel"))
	assert_null(stages_view.get_node_or_null("%FirstClearStatusLabel"))
	assert_eq((stages_view.get_node("%DropsHeaderLabel") as Label).text, "Drops")
	var fc_hdr_col: Color = (stages_view.get_node("%FirstClearHeaderLabel") as Label).get_theme_color(&"font_color")
	var en_hdr_col: Color = (stages_view.get_node("%EnemiesHeaderLabel") as Label).get_theme_color(&"font_color")
	assert_eq(fc_hdr_col, en_hdr_col)
	assert_gt((stages_view.get_node("%EnemiesList") as HFlowContainer).get_child_count(), 0)
	var enemy_card_0: Control = stages_view.get_enemy_buttons()[0].get_parent() as Control
	var fc_slot_0: SlotButtonView = stages_view.get_first_clear_slots()[0]
	var drop_slot_0: SlotButtonView = stages_view.get_currency_drop_slots()[0]
	assert_eq(enemy_card_0.size, drop_slot_0.size)
	assert_eq(fc_slot_0.size, drop_slot_0.size)

	# 3. Currency tiles (EXP & Aurum) + neutral icon-only drop slots -> tapping opens DropChancesDialogView
	assert_null(stages_view.get_node_or_null("%RewardsLabel"))
	var currency_slots: Array[SlotButtonView] = stages_view.get_currency_drop_slots()
	assert_eq(currency_slots.size(), 2)
	assert_not_null(currency_slots[0].get_currency_reward())
	assert_eq(currency_slots[0].get_currency_reward().kind, CurrencyRewardEntry.Kind.EXP)
	assert_not_null(currency_slots[1].get_currency_reward())
	assert_eq(currency_slots[1].get_currency_reward().kind, CurrencyRewardEntry.Kind.AURUM)

	var drop_slots: Array[SlotButtonView] = stages_view.get_drop_slots()
	assert_eq(drop_slots.size(), 3)
	assert_not_null(drop_slots[0].get_neutral_definition())
	assert_null(drop_slots[0].get_data())
	var mat_chance_slots: Array[SlotButtonView] = stages_view.get_material_chance_drop_slots()
	assert_eq(mat_chance_slots.size(), 2, "Stage 1-10 must expose Slime Core & Slime King Essence material chance drops.")
	assert_not_null(mat_chance_slots[0].get_neutral_definition())

	var stages_dialog: DialogView = local_dialogs.get_current_dialog()
	currency_slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var cur_chances_view: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
	assert_not_null(cur_chances_view)
	assert_eq(cur_chances_view.get_rarity_row_count(), 0)
	assert_eq((cur_chances_view.get_node("%OverallChanceLabel") as Label).text, "Drop chance: 100%")
	local_dialogs.close_current()
	await get_tree().process_frame

	drop_slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	assert_true(stages_dialog.visible, "Parent MapStagesDialogView must stay visible when DropChancesDialogView opens.")
	assert_true(stages_dialog.is_overlay_visible())
	var chances_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_true(chances_dialog.is_back_button_visible())
	var chances_view: DropChancesDialogView = chances_dialog.get_content_container().get_child(0) as DropChancesDialogView
	assert_not_null(chances_view)
	assert_null(chances_view.get_node_or_null("%CloseButton"))
	assert_gt(chances_view.get_rarity_row_count(), 0)
	var item_slot_node: SlotButtonView = chances_view.get_node("%ItemSlot") as SlotButtonView
	assert_eq(item_slot_node.size, Vector2(104.0, 104.0))
	var chance_text: String = (chances_view.get_node("%OverallChanceLabel") as Label).text
	assert_true(chance_text.begins_with("Drop chance: ") and chance_text.ends_with("%"))
	var back_btn: Button = chances_dialog.get_node("%BackButton") as Button
	back_btn.pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_eq(local_dialogs.get_current_dialog(), stages_dialog)
	assert_true(stages_dialog.visible)

	# Tapping material_chance_drop slot opens DropChancesDialogView with fixed rarity row
	mat_chance_slots[1].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var mc_chances_view: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
	assert_not_null(mc_chances_view)
	assert_eq(mc_chances_view.get_rarity_row_count(), 1)
	assert_true((mc_chances_view.get_node("%OverallChanceLabel") as Label).text.contains("20.0%"))
	local_dialogs.close_current()
	await get_tree().process_frame

	# 4. Localization EN/DE check on Go to button & Drops label
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(go_to_btn.text, "Gehe zu")
	assert_eq((stages_view.get_node("%DropsHeaderLabel") as Label).text, "Beute")
	TranslationServer.set_locale(prev_locale)
	await get_tree().process_frame

	# 5. "Go to" emits stage_go_to_requested
	var go_to_events: Array = []
	view.stage_go_to_requested.connect(func(m_id: String, s_num: int) -> void:
		go_to_events.append([m_id, s_num])
	)
	go_to_btn.pressed.emit()
	assert_eq(go_to_events.size(), 1)
	assert_eq(go_to_events[0][0], "map_whispering_woods")
	assert_eq(go_to_events[0][1], 10)

	local_dialogs.close_all()
	await get_tree().process_frame

	# 6. Removing from tree disconnects progress.changed cleanly
	var standalone_view: WorldMapView = WORLD_MAP_SCENE.instantiate() as WorldMapView
	standalone_view.init(progress, registry, local_dialogs)
	host.add_child(standalone_view)
	await get_tree().process_frame
	host.remove_child(standalone_view)
	standalone_view.queue_free()
	await get_tree().process_frame
	assert_false(progress.changed.is_connected(Callable(standalone_view, "_on_progress_changed")))

	# 7. BottomNavigationView.open_map() wires GameStateService WorldMapProgress cleanly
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


func test_map_stages_dialog_enemy_portraits_open_enemy_detail_view() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var progress: WorldMapProgress = WorldMapProgress.new()
	for s: int in range(1, 28):
		progress.mark_stage_cleared("map_whispering_woods", s)
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var map_stages_scene: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
	var stages_view: MapStagesDialogView = map_stages_scene.instantiate() as MapStagesDialogView
	stages_view.init("map_whispering_woods", progress, registry, local_dialogs, 10)
	var stages_dlg: DialogView = local_dialogs.open(stages_view, false)
	await get_tree().process_frame

	var enc_10: StageEncounter = stages_view.get_current_encounter()
	assert_not_null(enc_10)
	assert_eq(enc_10.enemies.size(), 3)
	assert_true(stages_view.get_node("%EnemiesList") is HFlowContainer)
	var enemy_btns: Array[Button] = stages_view.get_enemy_buttons()
	var enemy_vis: Array[CharacterVisuals] = stages_view.get_enemy_visuals()
	assert_eq(enemy_btns.size(), 3)
	assert_eq(enemy_vis.size(), 3)
	for i: int in range(enemy_vis.size()):
		var enemy_card: Control = enemy_btns[i].get_parent() as Control
		assert_eq(enemy_card.custom_minimum_size, MapStagesDialogView.ENEMY_ICON_SLOT_SIZE)
		assert_null(enemy_card.find_child("EnemyNameLabel", true, false))
		assert_null(enemy_card.find_child("TargetPrefLabel", true, false))
		assert_false(enemy_vis[i].auto_play)
		assert_not_null(enemy_vis[i].get_layer_texture("body"))
		assert_eq(enemy_vis[i].get_layer_texture("body"), enc_10.enemies[i].sprite_texture)
		assert_null(enemy_vis[i].get_layer_texture("head"))
		assert_eq(enemy_vis[i].modulate, enc_10.enemies[i].visual_tint)

	assert_true(enemy_btns[0].get_theme_stylebox(&"hover") is StyleBoxEmpty)
	assert_null(stages_view.get_node_or_null("%EnemiesTapHintLabel"))

	# Clicking Boss enemy opens EnemyDetailView stacked above MapStagesDialogView
	enemy_btns = stages_view.get_enemy_buttons()
	enemy_btns[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(stages_dlg.visible)
	var boss_dlg: DialogView = local_dialogs.get_current_dialog()
	assert_true(boss_dlg.is_back_button_visible())
	var boss_detail: EnemyDetailView = boss_dlg.get_content_container().get_child(0) as EnemyDetailView
	assert_not_null(boss_detail)
	assert_eq((boss_detail.get_node("%PortraitPanel") as Control).custom_minimum_size, Vector2(168.0, 168.0))
	assert_false((boss_detail.get_node("%ActiveEffectsSection") as Control).visible)
	assert_true(boss_detail.get_unit().is_boss)
	assert_eq(boss_detail.get_unit().enemy_def.id, "boss_slime_king")
	var expected_boss_unit: CombatUnit = CombatUnit.from_enemy(enc_10.enemies[0], enc_10.map_tier, enc_10.stage_number, 0, enc_10.recommended_level)
	assert_eq(boss_detail.get_unit().max_hp, expected_boss_unit.max_hp)

	# Back returns to MapStagesDialogView; clicking non-boss Goblin Raider opens its details
	(boss_dlg.get_node("%BackButton") as Button).pressed.emit()
	assert_true(await wait_for_signal(local_dialogs.stack_changed, 1.0))
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(local_dialogs.get_current_dialog(), stages_dlg)

	stages_view.get_enemy_buttons()[1].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var minion_detail: EnemyDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as EnemyDetailView
	assert_not_null(minion_detail)
	assert_false(minion_detail.get_unit().is_boss)
	assert_eq(minion_detail.get_unit().enemy_def.id, "green_slime")

	local_dialogs.close_current()
	await get_tree().process_frame

	# 5-enemy stage (Whispering Woods Stage 28) still fits inside dialog height budget
	assert_true(stages_view.select_stage(28))
	await get_tree().process_frame
	assert_eq(stages_view.get_enemy_buttons().size(), 5)
	assert_lte(stages_view.get_combined_minimum_size().y, 1550.0)

	var first_btn: Button = stages_view.get_enemy_buttons()[0]
	var saved_cb: Callable = first_btn.pressed.get_connections()[0]["callable"] as Callable
	local_dialogs.close_all()
	await get_tree().process_frame
	if is_instance_valid(first_btn):
		assert_false(first_btn.pressed.is_connected(saved_cb))
	TranslationServer.set_locale(prev_locale)
