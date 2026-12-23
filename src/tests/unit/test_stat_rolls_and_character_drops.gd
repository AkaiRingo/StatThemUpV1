extends GutTest

## Unit & UI tests for AP 8 equipment stat rolls, signed persistence in InventoryRepository & TeamRepository,
## repeatable RNG character drops on Boss 1-10, DropChancesDialogView, and BattleOutcomeDialogView recruits section.

const MAP_STAGES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const OUTCOME_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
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
	assert_true(boss_enc.drop_table.get_eligible_character_drops(9, false).is_empty())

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

	# Verify BattleOutcomeDialogView renders RecruitsSection for dropped characters
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	outcome_view.init(res1, [{"character": team.members[0].character, "level_before": 1, "level_after": 1, "exp_before": 0, "exp_after": 0, "exp_gained": 0}])
	add_child_autofree(outcome_view)
	await get_tree().process_frame
	assert_eq(outcome_view.get_recruit_row_count(), 1)
	assert_true((outcome_view.get_node("%RecruitsSection") as Control).visible)

	# Verify MapStagesDialogView shows character drop slot on Boss 1-10 without altering item drop slot count
	var progress: WorldMapProgress = WorldMapProgress.new()
	progress.mark_stage_cleared("map_whispering_woods", 9)
	progress.select_stage("map_whispering_woods", 10)
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var stages_view: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	stages_view.init("map_whispering_woods", progress, registry, local_dialogs)
	local_dialogs.open(stages_view, false)
	await get_tree().process_frame

	assert_eq(stages_view.get_drop_slots().size(), 3)
	var char_slots: Array[SlotButtonView] = stages_view.get_character_drop_slots()
	assert_eq(char_slots.size(), 1)
	assert_not_null(char_slots[0].get_neutral_icon())

	# Tapping character drop slot opens DropChancesDialogView with recruit probability
	char_slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var chances_view: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
	assert_not_null(chances_view)
	assert_eq(chances_view.get_rarity_row_count(), 1)
	assert_true((chances_view.get_node("%OverallChanceLabel") as Label).text.contains("35.0%"))

	local_dialogs.close_all()
	await get_tree().process_frame
