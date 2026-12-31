extends GutTest

## Unit & UI tests for AP 8 equipment stat rolls, signed persistence in InventoryRepository & TeamRepository,
## repeatable RNG character drops on Boss 1-10, DropChancesDialogView, and BattleOutcomeDialogView lootbox character tiles.

const MAP_STAGES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const OUTCOME_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const ALL_STATS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/all_stats_view.tscn")
const STAT_CONTRIBUTIONS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/stat_contributions_view.tscn")
const TEAM_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/team_view.tscn")
const PARTY_CARD_SCENE: PackedScene = preload("res://scenes/ui/components/party_unit_card.tscn")
const TEST_DB: String = "user://test_ap8_eq_rolls.db"


func after_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)


func test_equipment_roll_bounds_application_clone_and_sqlite_round_trip() -> void:
	# Common 10 -> 9..11, Uncommon 10 -> 8..12, Rare 10 -> 8..13
	assert_eq(StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.COMMON), Vector2i(9, 11))
	assert_eq(StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.UNCOMMON), Vector2i(8, 12))
	assert_eq(StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.RARE), Vector2i(8, 13))
	assert_gt(
		StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.MYTHIC).y,
		StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.COMMON).y
	)
	assert_gte(
		StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.MYTHIC).x,
		StatRollService.get_equipment_stat_range(10, ItemEnums.RarityType.COMMON).x
	)

	var helm_def: ArmorDefinition = ResourceLoader.load("res://data/items/eq_iron_helm.tres") as ArmorDefinition
	var rare: Rarity = ResourceLoader.load("res://data/rarities/rare.tres") as Rarity
	assert_not_null(helm_def)
	assert_not_null(rare)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1337
	for _i: int in range(30):
		var offsets: Dictionary = StatRollService.roll_equipment_stat_offsets(helm_def, ItemEnums.RarityType.RARE, rng)
		for raw_k: Variant in offsets.keys():
			var st_type: StatEnums.Type = int(raw_k) as StatEnums.Type
			var base_v: int = int(helm_def.base_stats[st_type])
			var range_v: Vector2i = StatRollService.get_equipment_stat_range(base_v, ItemEnums.RarityType.RARE)
			var rolled_v: int = base_v + int(offsets[raw_k])
			assert_gte(rolled_v, range_v.x)
			assert_lte(rolled_v, range_v.y)

	# Signed offset application & clone preservation
	var signed_rolls: Dictionary = {
		StatEnums.Type.MAX_HEALTH: 2,
		StatEnums.Type.STRENGTH: -1,
	}
	var base_helm: Armor = Armor.new(helm_def, rare, null, "h_base")
	var rolled_helm: Armor = Armor.new(helm_def, rare, null, "h_rolled", signed_rolls)
	var cloned_helm: Armor = rolled_helm.clone_item("h_clone") as Armor

	assert_eq(rolled_helm.get_stat_roll_offset(StatEnums.Type.MAX_HEALTH), 2)
	assert_eq(rolled_helm.get_stat_roll_offset(StatEnums.Type.STRENGTH), -1)
	assert_eq(cloned_helm.get_stat_roll_offset(StatEnums.Type.MAX_HEALTH), 2)
	assert_eq(cloned_helm.get_stat_roll_offset(StatEnums.Type.STRENGTH), -1)
	# Rare multiplier is 1.2: HP (10+2)*1.2=14 vs 10*1.2=12; STR (7-1)*1.2=7 vs 7*1.2=8
	assert_gt(
		rolled_helm.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value(),
		base_helm.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	)
	assert_lt(
		rolled_helm.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(),
		base_helm.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	)

	# Persistence round-trip through BOTH InventoryRepository and TeamRepository
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open())

	var inv: Inventory = Inventory.new(20, Wallet.new(0), [EquipmentStack.new(rolled_helm)], "ap8_inv")
	assert_true(InventoryRepository.save_inventory(db, inv))
	var reloaded_inv: Inventory = InventoryRepository.load_inventory(db, registry, "ap8_inv")
	assert_not_null(reloaded_inv)
	var reloaded_inv_helm: Armor = reloaded_inv.stacks[0].item as Armor
	assert_eq(reloaded_inv_helm.get_stat_roll_offset(StatEnums.Type.MAX_HEALTH), 2)
	assert_eq(reloaded_inv_helm.get_stat_roll_offset(StatEnums.Type.STRENGTH), -1)

	var eq_group: EquipmentGroup = EquipmentGroup.new([cloned_helm])
	var hero: Character = Character.new("h_eq_roll", "Mona", 0, "", 0, "knight", null, eq_group)
	var team: Team = Team.new([Member.new(hero, true, 0)], "ap8_eq_team")
	assert_true(TeamRepository.save_team(db, team))
	var reloaded_team: Team = TeamRepository.load_team(db, "ap8_eq_team", registry)
	assert_not_null(reloaded_team)
	var reloaded_eq: Armor = reloaded_team.members[0].character.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD) as Armor
	assert_not_null(reloaded_eq)
	assert_eq(reloaded_eq.get_stat_roll_offset(StatEnums.Type.MAX_HEALTH), 2)
	assert_eq(reloaded_eq.get_stat_roll_offset(StatEnums.Type.STRENGTH), -1)
	db.close()


func test_repeatable_rng_character_drops_and_drop_chances_and_outcome_ui() -> void:
	var woods: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	assert_not_null(woods)
	var boss_enc: StageEncounter = woods.build_encounter(10)
	assert_true(boss_enc.is_boss_stage)
	assert_false(boss_enc.drop_table.get_eligible_character_drops(10, true).is_empty())
	assert_true(woods.build_encounter(9).drop_table.get_eligible_character_drops(9, false).is_empty())

	# Verify repeatable character drops work across multiple clears via deterministic 100% entry
	var guaranteed_entry: CharacterDropEntry = CharacterDropEntry.new({
		"base_class_id": "ranger",
		"drop_chance": 1.0,
		"min_stage": 10,
		"boss_only": true,
	})
	var custom_table: StageDropTable = StageDropTable.new([], 1, 0, [guaranteed_entry])
	var custom_enc: StageEncounter = StageEncounter.new({
		"map_id": "map_whispering_woods",
		"map_tier": 1,
		"stage_number": 10,
		"is_boss_stage": true,
		"enemies": boss_enc.enemies,
		"drop_table": custom_table,
	})

	var team: Team = Team.new([Member.new(Character.new("lead", "Mona", 0, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8080

	var res1: CombatResult = CombatRewardService.settle_victory(custom_enc, team, inv, registry, null, rng, 5)
	var res2: CombatResult = CombatRewardService.settle_victory(custom_enc, team, inv, registry, null, rng, 6)
	assert_eq(res1.recruited_characters.size(), 1)
	assert_eq(res2.recruited_characters.size(), 1)
	assert_ne(res1.recruited_characters[0].id, res2.recruited_characters[0].id)
	assert_eq(team.members.size(), 3, "Both repeated boss drops must be added to the team roster.")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	# Verify BattleOutcomeDialogView renders dropped characters inside OutcomeLootGrid and opens CharacterDetailView on click
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	outcome_view.init(res1, [{"character": team.members[0].character, "level_before": 1, "level_after": 1, "exp_before": 0, "exp_after": 0, "exp_gained": 0}], local_dialogs)
	local_dialogs.open(outcome_view, false)
	await get_tree().process_frame
	assert_null(outcome_view.find_child("RecruitsSection", true, false))
	assert_true((outcome_view.get_node("%LootSection") as Control).visible)
	var outcome_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	var expected_cur_count: int = (1 if res1.exp_awarded > 0 else 0) + (1 if res1.aurum_awarded > 0 else 0)
	assert_eq(outcome_slots.size(), expected_cur_count + res1.granted_stacks.size() + res1.recruited_characters.size())
	var char_slot: SlotButtonView = outcome_slots[outcome_slots.size() - 1]
	assert_eq(char_slot.get_character(), res1.recruited_characters[0])
	assert_null(char_slot.get_data())

	char_slot.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var opened_char_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(opened_char_detail)
	assert_eq(opened_char_detail.get_character(), res1.recruited_characters[0])
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)

	# Verify MapStagesDialogView shows character drop slot on Boss 1-10 without altering item drop slot count
	var progress: WorldMapProgress = WorldMapProgress.new()
	progress.mark_stage_cleared("map_whispering_woods", 9)
	progress.select_stage("map_whispering_woods", 10)

	var stages_view: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	stages_view.init("map_whispering_woods", progress, registry, local_dialogs)
	var stages_dialog: DialogView = local_dialogs.open(stages_view, false)
	await get_tree().process_frame

	assert_eq(stages_view.get_drop_slots().size(), 3)
	var char_slots: Array[SlotButtonView] = stages_view.get_character_drop_slots()
	assert_eq(char_slots.size(), 1)
	assert_not_null(char_slots[0].get_neutral_icon())

	# Tapping character drop slot opens DropChancesDialogView with per-rarity breakdown summing to 35.0%
	char_slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(stages_dialog.visible, "Parent MapStagesDialogView must stay visible when character DropChancesDialogView opens.")
	var chances_view: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
	assert_not_null(chances_view)
	assert_eq(chances_view.get_rarity_row_count(), 4)
	assert_true((chances_view.get_node("%OverallChanceLabel") as Label).text.contains("35.0%"))
	var chance_info: Dictionary = chances_view.get_chance_info()
	var sum_pct: float = 0.0
	for r_entry: Dictionary in chance_info["rarity_chances"] as Array:
		sum_pct += float(r_entry["stage_chance_pct"])
	assert_almost_eq(sum_pct, 35.0, 0.01)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_character_rarity_scaling_contributions_and_no_double_multiply() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var rarities: Array[ItemEnums.RarityType] = ItemEnums.all_rarity_types()
	assert_eq(rarities.size(), 6)

	var prev_hp: int = 0
	var prev_str: int = 0
	var heroes_by_type: Dictionary = {}
	for rt: ItemEnums.RarityType in rarities:
		var r_res: Rarity = registry.get_rarity(rt)
		assert_not_null(r_res)
		var ch: Character = Character.new("ch_%d" % int(rt), "Hero", 0, "", 0, "knight", null, null, {}, [], {}, r_res)
		heroes_by_type[rt] = ch
		assert_eq(ch.get_rarity_type(), rt)
		var total: StatGroup = ch.get_total_stats()
		var hp_val: int = total.get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
		var str_val: int = total.get_by_type(StatEnums.Type.STRENGTH).get_value()
		if prev_hp > 0:
			assert_gt(hp_val, prev_hp, "MAX_HEALTH must increase monotonically with rarity.")
			assert_gt(str_val, prev_str, "STRENGTH must increase monotonically with rarity.")
		prev_hp = hp_val
		prev_str = str_val

	# Common has no RARITY contribution
	var common_hero: Character = heroes_by_type[ItemEnums.RarityType.COMMON] as Character
	assert_false(common_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_contributions().has(StatEnums.ModifierCategory.RARITY))

	# Verify exact multiplier matching for Rare (1.2x), Legendary (1.8x + HP 1.9x), Mythic (2.3x + HP 2.5x)
	var rare_hero: Character = heroes_by_type[ItemEnums.RarityType.RARE] as Character
	var legendary_hero: Character = heroes_by_type[ItemEnums.RarityType.LEGENDARY] as Character
	var mythic_hero: Character = heroes_by_type[ItemEnums.RarityType.MYTHIC] as Character
	# Knight raw base+job: STR = 5+4=9, END = 5+6=11, raw MAX_HEALTH = 50+60=110
	assert_eq(rare_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), int(round(9.0 * 1.2)))
	var rare_str_contrib: Dictionary = rare_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_contributions()
	assert_eq(int(rare_str_contrib.get(StatEnums.ModifierCategory.RARITY, 0)), int(round(9.0 * 1.2)) - 9)
	assert_eq(legendary_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), int(round(9.0 * 1.8)))
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), int(round(9.0 * 2.3)))
	# Base INITIATIVE (10) is exempt from direct character rarity scaling; DEXTERITY (5) still scales and binds 1:1
	assert_eq(legendary_hero.get_total_stats().get_by_type(StatEnums.Type.INITIATIVE).get_value(), 10 + int(round(5.0 * 1.8)))
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.INITIATIVE).get_value(), 10 + int(round(5.0 * 2.3)))
	# Rate stats (CRIT_DAMAGE, ATTACK_SPEED, BLOCK_CHANCE) stay exempt from character rarity multiplication
	assert_eq(legendary_hero.get_total_stats().get_by_type(StatEnums.Type.CRIT_DAMAGE).get_value(), 150)
	assert_eq(legendary_hero.get_total_stats().get_by_type(StatEnums.Type.ATTACK_SPEED).get_value(), 10)
	assert_eq(legendary_hero.get_total_stats().get_by_type(StatEnums.Type.BLOCK_CHANCE).get_value(), 5)
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.CRIT_DAMAGE).get_value(), 150)
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.ATTACK_SPEED).get_value(), 10)
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.BLOCK_CHANCE).get_value(), 5)
	var mythic_cleric: Character = Character.new("ch_myth_cleric", "Clara", 0, "", 0, "cleric", null, null, {}, [], {}, registry.get_rarity(ItemEnums.RarityType.MYTHIC))
	assert_eq(mythic_cleric.get_total_stats().get_by_type(StatEnums.Type.CRIT_DAMAGE).get_value(), 150)
	assert_eq(mythic_cleric.get_total_stats().get_by_type(StatEnums.Type.ATTACK_SPEED).get_value(), 10)

	# Verify Stat group rarity contribution matches exact Equipment.apply_to_stat_group behavior for MAX_HEALTH (base+job=110)
	var leg_hp_tmp: Stat = Stat.new(StatEnums.Type.MAX_HEALTH, 110, StatEnums.ModifierCategory.BASE)
	leg_hp_tmp.multiply(1.8, StatEnums.ModifierCategory.RARITY)
	leg_hp_tmp.multiply(1.9, StatEnums.ModifierCategory.RARITY)
	var leg_hp_contrib: Dictionary = legendary_hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_contributions()
	var leg_raw_rarity_hp: int = leg_hp_tmp.get_value() - 110
	var leg_str_rarity: int = int(round(9.0 * 1.8)) - 9
	var leg_end_rarity: int = int(round(11.0 * 1.8)) - 11
	var leg_expected_hp_rarity: int = leg_raw_rarity_hp + int(round(float(leg_str_rarity) * 2.0)) + int(round(float(leg_end_rarity) * 5.0))
	assert_eq(int(leg_hp_contrib.get(StatEnums.ModifierCategory.RARITY, 0)), leg_expected_hp_rarity)

	var myth_hp_tmp: Stat = Stat.new(StatEnums.Type.MAX_HEALTH, 110, StatEnums.ModifierCategory.BASE)
	myth_hp_tmp.multiply(2.3, StatEnums.ModifierCategory.RARITY)
	myth_hp_tmp.multiply(2.5, StatEnums.ModifierCategory.RARITY)
	var myth_hp_contrib: Dictionary = mythic_hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_contributions()
	var myth_raw_rarity_hp: int = myth_hp_tmp.get_value() - 110
	var myth_str_rarity: int = int(round(9.0 * 2.3)) - 9
	var myth_end_rarity: int = int(round(11.0 * 2.3)) - 11
	var myth_expected_hp_rarity: int = myth_raw_rarity_hp + int(round(float(myth_str_rarity) * 2.0)) + int(round(float(myth_end_rarity) * 5.0))
	assert_eq(int(myth_hp_contrib.get(StatEnums.ModifierCategory.RARITY, 0)), myth_expected_hp_rarity)

	# StatContributionsView shows localized MOD_RARITY in EN and DE
	var contrib_view: StatContributionsView = STAT_CONTRIBUTIONS_SCENE.instantiate() as StatContributionsView
	contrib_view.init(rare_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH), rare_hero)
	add_child_autofree(contrib_view)
	await get_tree().process_frame
	var contrib_texts_en: String = ""
	for child: Node in (contrib_view.get_node("%Contributions") as Node).get_children():
		if child is KeyValuePairView:
			contrib_texts_en += (child.get_node("%KeyLabel") as Label).text + " "
	assert_true(contrib_texts_en.contains("Rarity"))
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	var contrib_texts_de: String = ""
	for child: Node in (contrib_view.get_node("%Contributions") as Node).get_children():
		if child is KeyValuePairView:
			contrib_texts_de += (child.get_node("%KeyLabel") as Label).text + " "
	assert_true(contrib_texts_de.contains("Seltenheit"))
	TranslationServer.set_locale("en")

	# Equipped gear and team buffs must NOT be double-multiplied by character rarity
	var helm_def: ArmorDefinition = ResourceLoader.load("res://data/items/eq_iron_helm.tres") as ArmorDefinition
	var common_r: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var helm: Armor = Armor.new(helm_def, common_r, null, "eq_no_double")
	var helm_str: int = helm.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	var myth_str_before_gear: int = mythic_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	mythic_hero.equipment_group.swap_or_add_equipment(helm)
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), myth_str_before_gear + helm_str)

	var buff: TeamBuff = TeamBuff.new({
		"id": "test_str_buff",
		"name_key": "ITEM_CON_CAKE_NAME",
		"stat_bonuses": {StatEnums.Type.STRENGTH: 5},
		"remaining_turns": 3,
		"max_duration_turns": 3,
	})
	var myth_str_before_buff: int = mythic_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	var buff_team: Team = Team.new([Member.new(mythic_hero, true, 0)], "buff_team", [buff])
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), myth_str_before_buff + 5)
	buff_team.clear_buffs()
	assert_eq(mythic_hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), myth_str_before_buff)

	TranslationServer.set_locale(prev_locale)


func test_character_stat_spending_and_all_stats_previews_scale_with_rarity() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var mythic_r: Rarity = registry.get_rarity(ItemEnums.RarityType.MYTHIC)
	var rare_r: Rarity = registry.get_rarity(ItemEnums.RarityType.RARE)

	for r_obj: Rarity in [rare_r, mythic_r]:
		var hero: Character = Character.new("ch_spend_%d" % int(r_obj.rarity_type), "Rowan", 0, "", 4, "knight", null, null, {}, [], {}, r_obj)
		var str_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
		var expected_delta_str: int = hero.get_projected_primary_stat_delta(StatEnums.Type.STRENGTH, 2)
		if r_obj == mythic_r:
			# Mythic STR 9->11: round(9*2.3)=21, round(11*2.3)=25 => delta 4
			assert_eq(expected_delta_str, 4)

		var host: Control = Control.new()
		host.custom_minimum_size = Vector2(960.0, 1200.0)
		host.size = Vector2(960.0, 1200.0)
		add_child_autofree(host)

		var all_stats: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
		all_stats.init(hero)
		host.add_child(all_stats)
		await get_tree().process_frame

		var unit_stats: UnitStatsContainerView = all_stats.get_unit_stats_container()
		var str_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.STRENGTH)
		var str_stat_view: StatView = unit_stats.get_stat_view(StatEnums.Type.STRENGTH)
		var pdmg_view: StatView = unit_stats.get_stat_view(StatEnums.Type.P_DAMAGE)
		var pdmg_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value()
		var dex_row: PrimaryStatView = unit_stats.get_primary_stat_view(StatEnums.Type.DEXTERITY)
		var dex_stat_view: StatView = unit_stats.get_stat_view(StatEnums.Type.DEXTERITY)
		var init_view: StatView = unit_stats.get_stat_view(StatEnums.Type.INITIATIVE)
		var dex_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.DEXTERITY).get_value()
		var init_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.INITIATIVE).get_value()
		var expected_delta_dex: int = hero.get_projected_primary_stat_delta(StatEnums.Type.DEXTERITY, 2)

		(str_row.get_node("%AddButton") as Button).pressed.emit()
		(str_row.get_node("%AddButton") as Button).pressed.emit()
		(dex_row.get_node("%AddButton") as Button).pressed.emit()
		(dex_row.get_node("%AddButton") as Button).pressed.emit()
		await get_tree().process_frame

		assert_eq(str_stat_view.get_preview_delta(), expected_delta_str)
		assert_eq(pdmg_view.get_preview_delta(), int(round(float(expected_delta_str) * 1.5)))
		assert_eq(dex_stat_view.get_preview_delta(), expected_delta_dex)
		assert_eq(init_view.get_preview_delta(), expected_delta_dex)
		var previewed_pdmg_delta: int = pdmg_view.get_preview_delta()
		var previewed_init_delta: int = init_view.get_preview_delta()

		(all_stats.get_node("%SaveButton") as Button).pressed.emit()
		await get_tree().process_frame

		assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), str_before + expected_delta_str)
		assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value(), pdmg_before + previewed_pdmg_delta)
		assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.DEXTERITY).get_value(), dex_before + expected_delta_dex)
		assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.INITIATIVE).get_value(), init_before + previewed_init_delta)
		host.queue_free()
		await get_tree().process_frame


func test_character_drop_rarity_bounds_combat_and_afk_services() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42042

	# Tier 1 boss drops never roll Mythic
	var t1_entry: CharacterDropEntry = CharacterDropEntry.new({
		"base_class_id": "ranger",
		"drop_chance": 1.0,
		"min_stage": 10,
		"boss_only": true,
		"min_rarity": ItemEnums.RarityType.COMMON,
		"max_rarity": ItemEnums.RarityType.EPIC,
	})
	var t1_table: StageDropTable = StageDropTable.new([], 1, 0, [t1_entry])
	for _i: int in range(60):
		var dropped: Array[Character] = t1_table.roll_character_drops(10, true, rng, 1, registry)
		assert_eq(dropped.size(), 1)
		assert_lte(int(dropped[0].get_rarity_type()), int(ItemEnums.RarityType.EPIC))
		assert_ne(dropped[0].get_rarity_type(), ItemEnums.RarityType.MYTHIC)

	# Tier 3 Boss drops can roll Legendary and Mythic within bounds
	var t3_entry: CharacterDropEntry = CharacterDropEntry.new({
		"base_class_id": "mage",
		"drop_chance": 1.0,
		"min_stage": 10,
		"boss_only": true,
		"min_rarity": ItemEnums.RarityType.RARE,
		"max_rarity": ItemEnums.RarityType.MYTHIC,
	})
	var t3_table: StageDropTable = StageDropTable.new([], 1, 0, [t3_entry])
	var saw_legendary_or_mythic: bool = false
	for _j: int in range(120):
		var dropped_t3: Array[Character] = t3_table.roll_character_drops(30, true, rng, 3, registry)
		assert_eq(dropped_t3.size(), 1)
		assert_gte(int(dropped_t3[0].get_rarity_type()), int(ItemEnums.RarityType.RARE))
		if int(dropped_t3[0].get_rarity_type()) >= int(ItemEnums.RarityType.LEGENDARY):
			saw_legendary_or_mythic = true
	assert_true(saw_legendary_or_mythic, "Tier 3 Boss character drops should roll Legendary or Mythic rarities.")

	# CombatRewardService & AfkService pass map_tier and registry so recruited characters receive rarity
	var enc_t3: StageEncounter = StageEncounter.new({
		"map_id": "map_tier3_test",
		"map_tier": 3,
		"stage_number": 30,
		"is_boss_stage": true,
		"enemies": MapDefinition.get_by_id("map_stone_mountains").build_encounter(30).enemies,
		"drop_table": t3_table,
	})
	var team: Team = Team.new([Member.new(Character.new("lead_r", "Mona", 0, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var combat_res: CombatResult = CombatRewardService.settle_victory(enc_t3, team, inv, registry, null, rng, 4)
	assert_eq(combat_res.recruited_characters.size(), 1)
	assert_not_null(combat_res.recruited_characters[0].rarity)
	assert_gte(int(combat_res.recruited_characters[0].get_rarity_type()), int(ItemEnums.RarityType.RARE))

	var t1_default_table: StageDropTable = StageDropTable.create_for_tier(1)
	assert_eq(t1_default_table.character_drops[0].min_rarity, ItemEnums.RarityType.COMMON)
	assert_eq(t1_default_table.character_drops[0].max_rarity, ItemEnums.RarityType.EPIC)
	var t3_default_table: StageDropTable = StageDropTable.create_for_tier(3)
	assert_eq(t3_default_table.character_drops[0].min_rarity, ItemEnums.RarityType.RARE)
	assert_eq(t3_default_table.character_drops[0].max_rarity, ItemEnums.RarityType.MYTHIC)

	# AfkService claim assigns rarity to recruited characters
	var afk_team: Team = Team.new([Member.new(Character.new("afk_lead", "Mona", 0, "", 0, "knight"), true, 0)])
	var afk_inv: Inventory = Inventory.new(20, Wallet.new(0))
	var afk_state: AfkState = AfkState.new()
	var t0: int = 1_700_000_000
	assert_true(afk_state.begin_offline_session("map_whispering_woods", 10, t0))
	assert_eq(afk_state.end_offline_session(t0 + 10 * AfkState.SECONDS_PER_VICTORY), 8 * AfkState.SECONDS_PER_VICTORY)
	var afk_res: AfkClaimResult = AfkService.claim_rewards(afk_state, afk_team, afk_inv, registry, t0 + 10 * AfkState.SECONDS_PER_VICTORY, rng)
	for recruited: Character in afk_res.recruited_characters:
		assert_not_null(recruited.rarity)
		assert_lte(int(recruited.get_rarity_type()), int(ItemEnums.RarityType.EPIC))


func test_sqlite_v10_to_v11_migration_and_starter_team_rarity_persistence() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var db_v10: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v10.open(10))
	assert_eq(db_v10.get_schema_version(), 10)
	var legacy_hero: Character = Character.new("legacy_v10", "OldHero", 0, "", 0, "knight")
	var legacy_team: Team = Team.new([Member.new(legacy_hero, true, 0)], "mig_team")
	assert_true(TeamRepository.save_team(db_v10, legacy_team))
	db_v10.close()

	var db_v11: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v11.open(11))
	assert_eq(db_v11.get_schema_version(), 11)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 11)
	var loaded_legacy: Team = TeamRepository.load_team(db_v11, "mig_team", registry)
	assert_not_null(loaded_legacy)
	assert_eq(loaded_legacy.members[0].character.get_rarity_type(), ItemEnums.RarityType.COMMON)

	# Save & reload a Mythic character and verify rarity + exact stats round-trip
	var mythic_r: Rarity = registry.get_rarity(ItemEnums.RarityType.MYTHIC)
	var mythic_hero: Character = Character.new("myth_v11", "Vesper", 200, "", -1, "mage", null, null, {}, [], {StatEnums.Type.INTELLIGENCE: 2}, mythic_r)
	var expected_int: int = mythic_hero.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value()
	var expected_hp: int = mythic_hero.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var team_v11: Team = Team.new([Member.new(mythic_hero, true, 0)], "myth_team")
	assert_true(TeamRepository.save_team(db_v11, team_v11))
	var reloaded_v11: Team = TeamRepository.load_team(db_v11, "myth_team", registry)
	assert_not_null(reloaded_v11)
	var rel_ch: Character = reloaded_v11.members[0].character
	assert_eq(rel_ch.get_rarity_type(), ItemEnums.RarityType.MYTHIC)
	assert_eq(rel_ch.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), expected_int)
	assert_eq(rel_ch.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), expected_hp)
	db_v11.close()

	# StarterTeamConfig preserves configured rarity_type
	var starter_cfg: StarterTeamConfig = StarterTeamConfig.new()
	starter_cfg.members = [
		StarterMemberEntry.new("st_leg", "LegHero", 0, Character.DEFAULT_SPRITE_PATH, true, 0, "knight", CharacterAppearance.SkinTone.FAIR, CharacterAppearance.HairStyle.SHORT, CharacterAppearance.HairColor.BLONDE, [], Member.UNSET_FORMATION_POSITION, ItemEnums.RarityType.LEGENDARY),
	]
	var starter_team: Team = starter_cfg.create_team("st_rarity_team", registry)
	assert_eq(starter_team.members[0].character.get_rarity_type(), ItemEnums.RarityType.LEGENDARY)
	var base_common_hp: int = Character.new("st_cmp", "Cmp", 0, "", 0, "knight").get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	assert_gt(starter_team.members[0].character.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), base_common_hp)


func test_character_rarity_ui_visuals_localization_and_team_sorting() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())

	var rare_ch: Character = Character.new("ui_rare", "Alpha", 100, "", 0, "ranger", null, null, {}, [], {}, registry.get_rarity(ItemEnums.RarityType.RARE))
	var epic_ch: Character = Character.new("ui_epic", "Zeta", 100, "", 0, "mage", null, null, {}, [], {}, registry.get_rarity(ItemEnums.RarityType.EPIC))
	var myth_ch: Character = Character.new("ui_myth", "Beta", 100, "", 0, "knight", null, null, {}, [], {}, registry.get_rarity(ItemEnums.RarityType.MYTHIC))

	# 1. CharacterDetailView rarity label, color, preview border, and EN/DE switch
	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail.init(epic_ch)
	add_child_autofree(detail)
	await get_tree().process_frame
	var det_rarity_lbl: Label = detail.get_node("%RarityLabel") as Label
	assert_true(det_rarity_lbl.visible)
	assert_eq(det_rarity_lbl.text, "Epic")
	assert_eq(det_rarity_lbl.get_theme_color(&"font_color"), RarityColorMapper.map(epic_ch.rarity))
	var preview_style: StyleBoxFlat = (detail.get_node("%CharacterPreview") as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(preview_style.border_color, RarityColorMapper.map(epic_ch.rarity))
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(det_rarity_lbl.text, "Episch")
	TranslationServer.set_locale("en")

	# 2. AllStatsView rarity label, color, and EN/DE switch without overflowing height budget
	var all_stats: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	all_stats.init(myth_ch)
	add_child_autofree(all_stats)
	await get_tree().process_frame
	var all_rarity_lbl: Label = all_stats.get_node("%RarityLabel") as Label
	assert_true(all_rarity_lbl.visible)
	assert_eq(all_rarity_lbl.text, "Mythic")
	assert_eq(all_rarity_lbl.get_theme_color(&"font_color"), RarityColorMapper.map(myth_ch.rarity))
	assert_lte(all_stats.get_combined_minimum_size().y, 1560.0)
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(all_rarity_lbl.text, "Mythisch")
	TranslationServer.set_locale("en")

	# 3. BattleOutcomeDialogView renders dropped character as a regular lootbox slot with class crest icon and rarity frame
	var outcome_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"recruited_characters": [epic_ch],
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	outcome_view.init(outcome_res, [])
	add_child_autofree(outcome_view)
	await get_tree().process_frame
	assert_null(outcome_view.find_child("RecruitsSection", true, false))
	assert_true((outcome_view.get_node("%LootSection") as Control).visible)
	var loot_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_eq(loot_slots.size(), 1)
	var epic_slot: SlotButtonView = loot_slots[0]
	assert_eq(epic_slot.get_character(), epic_ch)
	assert_null(epic_slot.get_data())
	assert_eq((epic_slot.get_node("%TextureButton") as TextureButton).texture_normal, epic_ch.job.get_crest_icon_texture())
	assert_false((epic_slot.get_node("%QuantityControl") as Control).visible)
	var epic_bg_style: StyleBoxFlat = (epic_slot.get_node("%Background") as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_not_null(epic_bg_style)
	assert_eq(epic_bg_style.border_color, RarityColorMapper.map(epic_ch.rarity, 1.0))
	assert_eq(epic_bg_style.bg_color, RarityColorMapper.map(epic_ch.rarity, 0.12))

	# 4. TeamView sorts active first, then higher rarity first, then alphabetical
	var team: Team = Team.new([
		Member.new(rare_ch, true, 0),
		Member.new(myth_ch, true, 1),
		Member.new(epic_ch, false, -1),
	])
	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.init(team)
	add_child_autofree(team_view)
	await get_tree().process_frame
	var m_views: Array[MemberView] = team_view.get_member_views()
	assert_eq(m_views.size(), 3)
	assert_eq(m_views[0].display_name, "Beta") # Active Mythic
	assert_eq(m_views[1].display_name, "Alpha") # Active Rare
	assert_eq(m_views[2].display_name, "Zeta") # Inactive Epic
	var myth_palette: MemberCardPalette = m_views[0].get_card_palette()
	var rare_palette: MemberCardPalette = m_views[1].get_card_palette()
	var epic_palette: MemberCardPalette = m_views[2].get_card_palette()
	assert_eq(m_views[0].get_card_frame().get_palette(), myth_palette)
	assert_eq(m_views[0].get_inner_trim().get_palette(), myth_palette)
	assert_eq(m_views[0].get_level_plaque().get_palette(), myth_palette)
	assert_eq(m_views[0].get_name_plaque().get_palette(), myth_palette)
	assert_eq(myth_palette.rarity_type, ItemEnums.RarityType.MYTHIC)
	assert_eq(rare_palette.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(epic_palette.rarity_type, ItemEnums.RarityType.EPIC)
	assert_ne(myth_palette.frame_mid, rare_palette.frame_mid)
	assert_ne(rare_palette.frame_mid, epic_palette.frame_mid)
	assert_ne(myth_palette.plaque_bg, epic_palette.plaque_bg)
	assert_eq((m_views[0].get_node("%Name") as Label).text, "BETA")
	assert_eq((m_views[0].get_node("%Name") as Label).get_theme_color(&"font_color"), myth_palette.plaque_text)
	assert_eq((m_views[0].get_node("%Name") as Label).get_theme_constant(&"outline_size"), 0)
	assert_eq(myth_palette.rarity_accent, RarityColorMapper.map(myth_ch.rarity, 1.0))

	# 5. PartyUnitCard styles PortraitBg border with character rarity color
	var card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
	card.init(rare_ch)
	add_child_autofree(card)
	await get_tree().process_frame
	var p_bg_style: StyleBoxFlat = (card.get_node("%PortraitBg") as Panel).get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(p_bg_style.border_color, RarityColorMapper.map(rare_ch.rarity, 1.0))

	TranslationServer.set_locale(prev_locale)


func test_outcome_lootbox_mixed_items_and_characters_afk_and_auto_close_pause() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var apple_def: ItemDefinition = ResourceLoader.load("res://data/items/mat_apple.tres") as ItemDefinition
	var common_r: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var rare_r: Rarity = registry.get_rarity(ItemEnums.RarityType.RARE)
	var myth_r: Rarity = registry.get_rarity(ItemEnums.RarityType.MYTHIC)
	assert_not_null(apple_def)

	var apple_stack: ItemStack = ItemStack.new(Item.new(apple_def, common_r, "loot_apple"), 3)
	var rare_knight: Character = Character.new("loot_knight", "Rowan", 50, "", 0, "knight", null, null, {}, [], {}, rare_r)
	var myth_mage: Character = Character.new("loot_mage", "Vesper", 120, "", 0, "mage", null, null, {}, [], {}, myth_r)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var mixed_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"granted_stacks": [apple_stack],
		"recruited_characters": [rare_knight, myth_mage],
	})

	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	outcome_view.init(mixed_res, [], local_dialogs)
	local_dialogs.open(outcome_view, false)
	outcome_view.enable_auto_close(5.0)
	await get_tree().process_frame

	assert_null(outcome_view.find_child("RecruitsSection", true, false))
	assert_true((outcome_view.get_node("%LootSection") as Control).visible)
	var slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_eq(slots.size(), 3)
	assert_eq(slots[0].get_data(), apple_stack)
	assert_null(slots[0].get_character())
	assert_eq(slots[1].get_character(), rare_knight)
	assert_eq((slots[1].get_node("%TextureButton") as TextureButton).texture_normal, rare_knight.job.get_crest_icon_texture())
	assert_eq(((slots[1].get_node("%Background") as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat).border_color, RarityColorMapper.map(rare_r, 1.0))
	assert_eq(slots[2].get_character(), myth_mage)
	assert_eq((slots[2].get_node("%TextureButton") as TextureButton).texture_normal, myth_mage.job.get_crest_icon_texture())
	assert_eq(((slots[2].get_node("%Background") as PanelContainer).get_theme_stylebox(&"panel") as StyleBoxFlat).border_color, RarityColorMapper.map(myth_r, 1.0))

	# Clicking item opens ItemStackDetailView
	slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(local_dialogs.get_current_dialog().get_content_container().get_child(0) is ItemStackDetailView)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Clicking first character opens CharacterDetailView and pauses auto-close countdown
	var remaining_before_open: float = outcome_view.get_auto_close_remaining()
	slots[1].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var knight_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(knight_detail)
	assert_eq(knight_detail.get_character(), rare_knight)
	outcome_view._process(10.0)
	assert_true(outcome_view.is_auto_close_active())
	assert_almost_eq(outcome_view.get_auto_close_remaining(), remaining_before_open, 0.25)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Clicking second character opens its matching CharacterDetailView
	slots[2].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var mage_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(mage_detail)
	assert_eq(mage_detail.get_character(), myth_mage)
	local_dialogs.close_all()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)

	# AFK claim outcome also places recruited characters in OutcomeLootGrid within height budget
	var afk_res: AfkClaimResult = AfkClaimResult.new({
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"victories_claimed": 2,
		"exp_awarded": 100,
		"aurum_awarded": 50,
		"granted_stacks": [apple_stack],
		"recruited_characters": [rare_knight],
	})
	var afk_outcome: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	afk_outcome.init_afk_claim(afk_res, [], local_dialogs)
	local_dialogs.open(afk_outcome, false)
	await get_tree().process_frame

	assert_null(afk_outcome.find_child("RecruitsSection", true, false))
	assert_lte(afk_outcome.get_combined_minimum_size().y, 1550.0)
	var afk_slots: Array[SlotButtonView] = afk_outcome.get_loot_grid().get_slots()
	assert_eq(afk_slots.size(), 4)
	assert_not_null(afk_slots[0].get_currency_reward())
	assert_eq(afk_slots[0].get_currency_reward().amount, 100)
	assert_not_null(afk_slots[1].get_currency_reward())
	assert_eq(afk_slots[1].get_currency_reward().amount, 50)
	assert_eq(afk_slots[3].get_character(), rare_knight)
	afk_slots[3].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var afk_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(afk_detail)
	assert_eq(afk_detail.get_character(), rare_knight)
	local_dialogs.close_all()
	await get_tree().process_frame
