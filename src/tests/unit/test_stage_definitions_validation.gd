extends GutTest

## Strict schema, key-whitelist, reference-integrity, 10-stage chapter continuity,
## loader override, and 100-stage readiness validation for chapter JSON stage definitions.

const CHAPTER_KEYS: Array[String] = [
	"schema_version", "map_id", "chapter_id", "chapter_index", "name_key", "defaults", "stages"
]
const DEFAULTS_KEYS: Array[String] = [
	"scale_base", "scale_step", "boss_scale_multiplier",
	"base_roll_count", "boss_bonus_rolls",
	"rarity_weights_override", "drop_table_ids", "extra_drops"
]
const DROP_TABLE_FILE_KEYS: Array[String] = [
	"schema_version", "id", "base_roll_count", "boss_bonus_rolls",
	"entries", "character_drops", "material_chance_drops", "rarity_weights_override"
]
const EXTRA_DROPS_KEYS: Array[String] = [
	"base_roll_count", "boss_bonus_rolls", "entries", "rune_drops", "character_drops", "material_chance_drops", "rarity_weights_override"
]
const MATERIAL_CHANCE_DROP_KEYS: Array[String] = [
	"item_id", "drop_chance", "min_quantity", "max_quantity", "rarity", "min_stage", "boss_only"
]
const DROP_ENTRY_KEYS: Array[String] = [
	"item_id", "weight", "min_quantity", "max_quantity", "min_stage", "boss_only", "min_rarity", "max_rarity"
]
const RUNE_DROP_KEYS: Array[String] = [
	"rune_id", "exact_stage", "drop_chance", "boss_drop_multiplier"
]
const CHAR_DROP_KEYS: Array[String] = [
	"class_id", "name_pool", "drop_chance", "min_stage", "boss_only", "starting_experience", "min_rarity", "max_rarity"
]
const STAGE_KEYS: Array[String] = [
	"stage", "type", "name_key", "is_boss", "recommended_level", "enemies",
	"scale_multiplier", "effective_scale", "exp_reward", "aurum_reward",
	"drop_table_ids", "extra_drops", "first_clear_rewards", "workstation",
	"prestige_reinforcements", "prestige_first_clear_overrides"
]
const ENEMY_OBJ_KEYS: Array[String] = [
	"id", "scale_mult", "effective_scale", "level", "formation_pos", "is_boss"
]
const WORKSTATION_KEYS: Array[String] = [
	"resource_id", "max_slots", "base_yield_per_hour", "bonus_stat", "preferred_class_ids"
]
const FIRST_CLEAR_KEYS: Array[String] = [
	"aurum", "items", "runes", "characters", "mastery_exp"
]
const FIRST_CLEAR_ITEM_KEYS: Array[String] = ["item_id", "quantity", "rarity"]
const FIRST_CLEAR_RUNE_KEYS: Array[String] = ["rune_id", "quantity", "rarity"]
const FIRST_CLEAR_CHAR_KEYS: Array[String] = ["class_id", "rarity", "starting_experience", "name"]


func before_each() -> void:
	GameConfiguration.reset_active()
	DropTableLoader.clear_cache()


func after_each() -> void:
	DropTableLoader.clear_cache()
	GameConfiguration.reset_active()


func test_all_map_chapter_jsons_pass_strict_schema_and_reference_validation() -> void:
	var map_cat: MapCatalog = ResourceLoader.load(MapDefinition.DEFAULT_CATALOG_PATH) as MapCatalog
	var enemy_cat: EnemyCatalog = ResourceLoader.load(EnemyDefinition.DEFAULT_CATALOG_PATH) as EnemyCatalog
	var item_reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	assert_not_null(map_cat)
	assert_not_null(enemy_cat)
	assert_not_null(item_reg)

	var enemy_ids: Dictionary = {}
	for enemy_def: EnemyDefinition in enemy_cat.enemies:
		if enemy_def != null and not enemy_def.id.is_empty():
			enemy_ids[enemy_def.id] = true

	var all_errors: Array[String] = []
	var known_table_ids: Dictionary = {}
	var dt_dir: DirAccess = DirAccess.open(DropTableLoader.DEFAULT_DIR)
	assert_not_null(dt_dir, "Drop table directory must exist: %s" % DropTableLoader.DEFAULT_DIR)
	if dt_dir != null:
		dt_dir.list_dir_begin()
		var fname: String = dt_dir.get_next()
		while not fname.is_empty():
			if not dt_dir.current_is_dir() and fname.ends_with(".json"):
				var stem: String = fname.trim_suffix(".json")
				var dt_path: String = "%s/%s" % [DropTableLoader.DEFAULT_DIR, fname]
				var raw_dt_text: String = FileAccess.get_file_as_string(dt_path)
				var dt_json: JSON = JSON.new()
				var dt_err: Error = dt_json.parse(raw_dt_text)
				if dt_err != OK or not (dt_json.data is Dictionary):
					all_errors.append("drop_tables: invalid JSON in '%s' (line %d: %s)" % [dt_path, dt_json.get_error_line(), dt_json.get_error_message()])
				else:
					var dt_errs: Array[String] = _validate_drop_table_file_dict(dt_json.data as Dictionary, stem, item_reg, dt_path)
					for e: String in dt_errs:
						all_errors.append(e)
					known_table_ids[stem] = true
			fname = dt_dir.get_next()
		dt_dir.list_dir_end()
	assert_gt(known_table_ids.size(), 0, "Expected at least one drop table JSON file.")

	for map_def: MapDefinition in map_cat.maps:
		assert_not_null(map_def)
		assert_false(map_def.stage_chapter_files.is_empty(), "Map '%s' must define at least 1 chapter file." % map_def.id)

		var seen_chapter_ids: Dictionary = {}
		var seen_stages: Dictionary = {}
		var expected_total: int = map_def.stage_chapter_files.size() * StageChapterDefinition.CHAPTER_STAGE_COUNT

		for file_idx: int in range(map_def.stage_chapter_files.size()):
			var path: String = map_def.stage_chapter_files[file_idx]
			if not FileAccess.file_exists(path):
				all_errors.append("%s: missing chapter file '%s'" % [map_def.id, path])
				continue
			var raw_text: String = FileAccess.get_file_as_string(path)
			var json: JSON = JSON.new()
			var err: Error = json.parse(raw_text)
			if err != OK or not (json.data is Dictionary):
				all_errors.append("%s: invalid JSON in '%s' (line %d: %s)" % [map_def.id, path, json.get_error_line(), json.get_error_message()])
				continue
			var chapter_dict: Dictionary = json.data as Dictionary
			var errs: Array[String] = _validate_chapter_dict(
				chapter_dict,
				map_def.id,
				file_idx + 1,
				enemy_ids,
				item_reg,
				seen_chapter_ids,
				seen_stages,
				path,
				known_table_ids
			)
			for e: String in errs:
				all_errors.append(e)

		for stage_num: int in range(1, expected_total + 1):
			if not seen_stages.has(stage_num):
				all_errors.append("%s: missing stage %d in contiguous range 1..%d" % [map_def.id, stage_num, expected_total])
		assert_eq(map_def.get_effective_stage_count(), expected_total, "Map '%s' effective stage count must match chapters * 10." % map_def.id)

		# Smoke check: build_encounter() for every battle stage
		for stage_num: int in range(1, map_def.get_effective_stage_count() + 1):
			if not map_def.is_battle_stage(stage_num):
				continue
			var enc: StageEncounter = map_def.build_encounter(stage_num)
			assert_not_null(enc, "%s stage %d encounter must not be null" % [map_def.id, stage_num])
			assert_false(enc.enemies.is_empty(), "%s stage %d enemies must not be empty" % [map_def.id, stage_num])
			assert_eq(enc.enemies.size(), enc.enemy_spawns.size(), "%s stage %d enemies/spawns count mismatch" % [map_def.id, stage_num])
			for e_def: EnemyDefinition in enc.enemies:
				assert_not_null(e_def)
			for spec: EnemySpawnSpec in enc.enemy_spawns:
				assert_not_null(spec)
				assert_not_null(spec.enemy_def)
			assert_not_null(enc.drop_table, "%s stage %d drop_table must not be null" % [map_def.id, stage_num])

	assert_eq(all_errors.size(), 0, "Chapter validation errors:\n" + "\n".join(all_errors))


func test_schema_validator_rejects_typos_gaps_bad_refs_and_invalid_contracts() -> void:
	var item_reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var enemy_ids: Dictionary = {"goblin_raider": true}
	var known_tables: Dictionary = {"dt_t1_materials": true}

	# Helper to build a minimal valid 10-stage chapter
	var valid_stages: Array = []
	for s: int in range(1, 11):
		valid_stages.append({"stage": s, "type": "battle", "enemies": ["goblin_raider"]})
	var base_doc: Dictionary = {
		"schema_version": 1,
		"map_id": "test_map",
		"chapter_id": "test_ch01",
		"chapter_index": 1,
		"defaults": {
			"base_roll_count": 2,
			"boss_bonus_rolls": 2,
			"drop_table_ids": ["dt_t1_materials"]
		},
		"stages": valid_stages,
	}

	var clean_errs: Array[String] = _validate_chapter_dict(base_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "valid.json", known_tables)
	assert_eq(clean_errs.size(), 0, "Baseline doc must pass: " + "\n".join(clean_errs))

	# Unknown typo keys ("enemys", "dropchance"), removed legacy fields ("drop_table_mode", inline "drop_table"), unknown drop_table_id
	var typo_doc: Dictionary = base_doc.duplicate(true)
	var st0: Dictionary = (typo_doc["stages"] as Array)[0] as Dictionary
	st0["enemys"] = ["goblin_raider"]
	st0["drop_table_mode"] = "merge"
	st0["drop_table"] = {"entries": []}
	st0["drop_table_ids"] = ["dt_does_not_exist"]
	st0["extra_drops"] = {
		"rune_drops": [{"rune_id": "rune_might", "exact_stage": 2, "dropchance": 0.5}]
	}
	var typo_errs: Array[String] = _validate_chapter_dict(typo_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "typo.json", known_tables)
	assert_true(_has_error_containing(typo_errs, "enemys"))
	assert_true(_has_error_containing(typo_errs, "drop_table_mode"))
	assert_true(_has_error_containing(typo_errs, "unknown key 'drop_table'"))
	assert_true(_has_error_containing(typo_errs, "dt_does_not_exist"))
	assert_true(_has_error_containing(typo_errs, "dropchance"))
	assert_true(_has_error_containing(typo_errs, "exact_stage 2"))

	# Drop-table file validation rejects rune_drops, id/filename mismatch, and bad schema_version
	var bad_dt_file: Dictionary = {
		"schema_version": 2,
		"id": "wrong_id",
		"entries": [{"item_id": "missing_item", "min_rarity": "ultra_mythic"}],
		"rune_drops": [{"rune_id": "rune_might", "drop_chance": 0.2}],
		"character_drops": [{"class_id": "paladin", "drop_chance": 0.2}],
	}
	var dt_file_errs: Array[String] = _validate_drop_table_file_dict(bad_dt_file, "expected_id", item_reg, "expected_id.json")
	assert_true(_has_error_containing(dt_file_errs, "schema_version"))
	assert_true(_has_error_containing(dt_file_errs, "wrong_id"))
	assert_true(_has_error_containing(dt_file_errs, "rune_drops"))
	assert_true(_has_error_containing(dt_file_errs, "missing_item"))
	assert_true(_has_error_containing(dt_file_errs, "ultra_mythic"))
	assert_true(_has_error_containing(dt_file_errs, "paladin"))

	# Wrong schema_version & wrong stage count (!= 10)
	var bad_ver_doc: Dictionary = base_doc.duplicate(true)
	bad_ver_doc["schema_version"] = 2
	(bad_ver_doc["stages"] as Array).pop_back()
	var ver_errs: Array[String] = _validate_chapter_dict(bad_ver_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "ver.json", known_tables)
	assert_true(_has_error_containing(ver_errs, "schema_version"))
	assert_true(_has_error_containing(ver_errs, "exactly 10"))

	# Non-contiguous stage number
	var gap_doc: Dictionary = base_doc.duplicate(true)
	((gap_doc["stages"] as Array)[9] as Dictionary)["stage"] = 11
	var gap_errs: Array[String] = _validate_chapter_dict(gap_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "gap.json", known_tables)
	assert_true(_has_error_containing(gap_errs, "expected stage 10"))

	# Invalid references (enemy_id, item_id, rune_id, class_id, rarity, bonus_stat)
	var ref_doc: Dictionary = base_doc.duplicate(true)
	((ref_doc["stages"] as Array)[0] as Dictionary)["enemies"] = ["unknown_enemy"]
	(ref_doc["defaults"] as Dictionary)["extra_drops"] = {
		"entries": [{"item_id": "missing_item", "min_rarity": "ultra_mythic"}],
		"rune_drops": [{"rune_id": "mat_apple", "exact_stage": 1, "drop_chance": 0.2}],
		"character_drops": [{"class_id": "paladin", "drop_chance": 0.2}],
	}
	(ref_doc["stages"] as Array)[1] = {
		"stage": 2,
		"type": "resource",
		"workstation": {
			"resource_id": "missing_wood",
			"max_slots": 0,
			"base_yield_per_hour": -5.0,
			"bonus_stat": "NOT_A_STAT",
			"preferred_class_ids": ["wizard"]
		}
	}
	var ref_errs: Array[String] = _validate_chapter_dict(ref_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "refs.json", known_tables)
	assert_true(_has_error_containing(ref_errs, "unknown_enemy"))
	assert_true(_has_error_containing(ref_errs, "missing_item"))
	assert_true(_has_error_containing(ref_errs, "ultra_mythic"))
	assert_true(_has_error_containing(ref_errs, "mat_apple"))
	assert_true(_has_error_containing(ref_errs, "paladin"))
	assert_true(_has_error_containing(ref_errs, "missing_wood"))
	assert_true(_has_error_containing(ref_errs, "max_slots"))
	assert_true(_has_error_containing(ref_errs, "base_yield_per_hour"))
	assert_true(_has_error_containing(ref_errs, "NOT_A_STAT"))
	assert_true(_has_error_containing(ref_errs, "wizard"))

	# Prestige optional fields: valid config passes, invalid refs/keys rejected
	var prestige_ok_doc: Dictionary = base_doc.duplicate(true)
	var pst0: Dictionary = (prestige_ok_doc["stages"] as Array)[0] as Dictionary
	pst0["prestige_reinforcements"] = ["goblin_raider"]
	pst0["prestige_first_clear_overrides"] = {
		"2": {"aurum": 100, "mastery_exp": 25},
		"6": {"aurum": 300, "mastery_exp": 150, "items": [{"item_id": "mat_apple", "quantity": 4, "rarity": "rare"}]},
	}
	var prestige_ok_errs: Array[String] = _validate_chapter_dict(prestige_ok_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "p_ok.json", known_tables)
	assert_eq(prestige_ok_errs.size(), 0, "Valid prestige fields must pass: " + "\n".join(prestige_ok_errs))

	var prestige_bad_doc: Dictionary = base_doc.duplicate(true)
	var pbst0: Dictionary = (prestige_bad_doc["stages"] as Array)[0] as Dictionary
	pbst0["prestige_reinforcements"] = ["no_such_enemy"]
	pbst0["prestige_first_clear_overrides"] = {
		"abc": {"aurum": 10},
		"5": {"aurum": 50, "mastery_exp": -5, "unknown_fc": 1},
	}
	var prestige_bad_errs: Array[String] = _validate_chapter_dict(prestige_bad_doc, "test_map", 1, enemy_ids, item_reg, {}, {}, "p_bad.json", known_tables)
	assert_true(_has_error_containing(prestige_bad_errs, "no_such_enemy"))
	assert_true(_has_error_containing(prestige_bad_errs, "prestige_first_clear_overrides"))
	assert_true(_has_error_containing(prestige_bad_errs, "mastery_exp"))
	assert_true(_has_error_containing(prestige_bad_errs, "unknown_fc"))

	# material_chance_drops validation: valid passes, invalid item_id / drop_chance / rarity / typo rejected
	var mcd_ok_dt: Dictionary = {
		"schema_version": 1,
		"id": "dt_mcd_ok",
		"material_chance_drops": [
			{"item_id": "mat_slime_core", "drop_chance": 0.08, "min_quantity": 1, "max_quantity": 2, "rarity": "rare", "min_stage": 1, "boss_only": false}
		],
	}
	var mcd_ok_errs: Array[String] = _validate_drop_table_file_dict(mcd_ok_dt, "dt_mcd_ok", item_reg, "dt_mcd_ok.json")
	assert_eq(mcd_ok_errs.size(), 0, "Valid material_chance_drops must pass: " + "\n".join(mcd_ok_errs))

	var mcd_bad_dt: Dictionary = {
		"schema_version": 1,
		"id": "dt_mcd_bad",
		"material_chance_drops": [
			{"item_id": "unknown_mat", "drop_chance": 0.0, "rarity": "not_a_rarity", "extra_typo": 1},
			{"item_id": "mat_slime_core", "drop_chance": 1.5, "min_quantity": 3, "max_quantity": 1, "min_stage": 0},
		],
	}
	var mcd_bad_errs: Array[String] = _validate_drop_table_file_dict(mcd_bad_dt, "dt_mcd_bad", item_reg, "dt_mcd_bad.json")
	assert_true(_has_error_containing(mcd_bad_errs, "unknown_mat"))
	assert_true(_has_error_containing(mcd_bad_errs, "drop_chance"))
	assert_true(_has_error_containing(mcd_bad_errs, "not_a_rarity"))
	assert_true(_has_error_containing(mcd_bad_errs, "extra_typo"))
	assert_true(_has_error_containing(mcd_bad_errs, "max_quantity"))
	assert_true(_has_error_containing(mcd_bad_errs, "min_stage"))

	# Slime chapter 1-1..1-10 drop wiring check
	var woods: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var enc_s1: StageEncounter = woods.build_encounter(1)
	var enc_s3: StageEncounter = woods.build_encounter(3)
	var enc_s10: StageEncounter = woods.build_encounter(10)
	assert_eq(enc_s1.drop_table.get_eligible_entries(1, false).size(), 1)
	assert_eq(enc_s1.drop_table.get_eligible_entries(1, false)[0].item_definition_id, "mat_green_slime")
	assert_eq(enc_s1.drop_table.get_eligible_material_chance_drops(1, false).size(), 1)
	assert_eq(enc_s1.drop_table.get_eligible_material_chance_drops(1, false)[0].item_definition_id, "mat_slime_core")
	var s3_entry_ids: Array[String] = []
	for e: StageDropEntry in enc_s3.drop_table.get_eligible_entries(3, false):
		s3_entry_ids.append(e.item_definition_id)
	assert_true(s3_entry_ids.has("mat_green_slime"))
	assert_true(s3_entry_ids.has("mat_purple_slime"))
	var s10_mat_ids: Array[String] = []
	for me: MaterialChanceDropEntry in enc_s10.drop_table.get_eligible_material_chance_drops(10, true):
		s10_mat_ids.append(me.item_definition_id)
	assert_true(s10_mat_ids.has("mat_slime_core"))
	assert_true(s10_mat_ids.has("mat_slime_king_essence"))
	assert_eq(enc_s3.drop_table.get_eligible_material_chance_drops(3, false).size(), 1)

	# Wolf chapter 1-11..1-20 drop wiring check
	var enc_s11: StageEncounter = woods.build_encounter(11)
	var enc_s20: StageEncounter = woods.build_encounter(20)
	var s11_entry_ids: Array[String] = []
	for e: StageDropEntry in enc_s11.drop_table.get_eligible_entries(11, false):
		s11_entry_ids.append(e.item_definition_id)
	assert_true(s11_entry_ids.has("mat_wolf_pelt"))
	var s11_mat_ids: Array[String] = []
	for me: MaterialChanceDropEntry in enc_s11.drop_table.get_eligible_material_chance_drops(11, false):
		s11_mat_ids.append(me.item_definition_id)
	assert_true(s11_mat_ids.has("mat_wolf_fang"))
	var s20_mat_ids: Array[String] = []
	for me: MaterialChanceDropEntry in enc_s20.drop_table.get_eligible_material_chance_drops(20, true):
		s20_mat_ids.append(me.item_definition_id)
	assert_true(s20_mat_ids.has("mat_wolf_fang"))
	assert_true(s20_mat_ids.has("mat_alpha_wolf_claw"))


func test_loader_spawn_overrides_drop_tables_and_graceful_invalid_fallbacks() -> void:
	# Missing chapter path & missing drop table ID return gracefully
	assert_null(StageChapterLoader.load_chapter("res://data/maps/stages/does_not_exist.json", false))
	var missing_dt: StageDropTable = DropTableLoader.compose_drop_table(["dt_definitely_missing"], {}, {}, 1, false)
	assert_not_null(missing_dt)
	assert_true(missing_dt.entries.is_empty())
	assert_eq(missing_dt.base_roll_count, DropTableLoader.DEFAULT_BASE_ROLL_COUNT)
	assert_eq(missing_dt.boss_bonus_rolls, DropTableLoader.DEFAULT_BOSS_BONUS_ROLLS)

	# Register in-memory tables to test composition, roll-count/rarity priority, neutral defaults, and auto exact_stage
	DropTableLoader.register_memory_table("t_base", {
		"schema_version": 1,
		"id": "t_base",
		"base_roll_count": 2,
		"boss_bonus_rolls": 1,
		"rarity_weights_override": {"common": 5.0},
		"entries": [{"item_id": "mat_apple", "weight": 2.0}]
	})
	DropTableLoader.register_memory_table("t_extra_rolls", {
		"schema_version": 1,
		"id": "t_extra_rolls",
		"base_roll_count": 3,
		"boss_bonus_rolls": 4,
		"rarity_weights_override": {"uncommon": 3.0},
		"entries": [{"item_id": "mat_iron_scrap", "weight": 1.5}],
		"character_drops": [{"class_id": "ranger", "drop_chance": 0.4}]
	})
	DropTableLoader.register_memory_table("t_replace", {
		"schema_version": 1,
		"id": "t_replace",
		"base_roll_count": 5,
		"boss_bonus_rolls": 0,
		"entries": [{"item_id": "eq_iron_helm", "weight": 4.0}]
	})

	# Verify priority order: stage_extra_drops > chapter_defaults.extra_drops > chapter_defaults > drop_tables (max rolls / last rarity)
	var composed_tables_only: StageDropTable = DropTableLoader.compose_drop_table(["t_base", "t_extra_rolls"], {}, {}, 4)
	assert_eq(composed_tables_only.entries.size(), 2)
	assert_eq(composed_tables_only.base_roll_count, 3)
	assert_eq(composed_tables_only.boss_bonus_rolls, 4)
	assert_almost_eq(float(composed_tables_only.rarity_weights_override[ItemEnums.RarityType.UNCOMMON]), 3.0, 0.001)
	assert_eq(composed_tables_only.character_drops.size(), 1)
	assert_eq(composed_tables_only.character_drops[0].min_stage, 1)
	assert_false(composed_tables_only.character_drops[0].boss_only)

	var composed_ch_override: StageDropTable = DropTableLoader.compose_drop_table(
		["t_base", "t_extra_rolls"],
		{"base_roll_count": 6, "rarity_weights_override": {"rare": 2.0}, "extra_drops": {"boss_bonus_rolls": 7}},
		{},
		4
	)
	assert_eq(composed_ch_override.base_roll_count, 6)
	assert_eq(composed_ch_override.boss_bonus_rolls, 7)
	assert_almost_eq(float(composed_ch_override.rarity_weights_override[ItemEnums.RarityType.RARE]), 2.0, 0.001)

	var composed_st_override: StageDropTable = DropTableLoader.compose_drop_table(
		["t_base", "t_extra_rolls"],
		{"base_roll_count": 6, "extra_drops": {"base_roll_count": 7, "boss_bonus_rolls": 8, "rarity_weights_override": {"epic": 1.0}}},
		{"base_roll_count": 9, "boss_bonus_rolls": 10, "rarity_weights_override": {"legendary": 1.0}, "rune_drops": [{"rune_id": "rune_might", "drop_chance": 0.5}]},
		4
	)
	assert_eq(composed_st_override.base_roll_count, 9)
	assert_eq(composed_st_override.boss_bonus_rolls, 10)
	assert_almost_eq(float(composed_st_override.rarity_weights_override[ItemEnums.RarityType.LEGENDARY]), 1.0, 0.001)
	assert_eq(composed_st_override.rune_drops.size(), 1)
	assert_eq(composed_st_override.rune_drops[0].exact_stage, 4)

	var chapter: StageChapterDefinition = StageChapterLoader.parse_chapter_dict({
		"schema_version": 1,
		"map_id": "override_map",
		"chapter_id": "ov_ch01",
		"chapter_index": 1,
		"defaults": {
			"scale_base": 1.2,
			"scale_step": 0.25,
			"boss_scale_multiplier": 1.8,
			"base_roll_count": 2,
			"boss_bonus_rolls": 1,
			"rarity_weights_override": {"rare": 2.0, "epic": 1.0},
			"drop_table_ids": ["t_base"]
		},
		"stages": [
			{
				"stage": 1,
				"type": "battle",
				"recommended_level": 7,
				"scale_multiplier": 0.8,
				"exp_reward": 123,
				"aurum_reward": 456,
				"enemies": [
					{
						"id": "goblin_raider",
						"scale_mult": 1.5,
						"level": 9,
						"formation_pos": [0.33, 0.66],
						"is_boss": true
					},
					{
						"id": "forest_archer",
						"effective_scale": 2.5
					},
					"nonexistent_enemy_id"
				],
				"first_clear_rewards": {
					"aurum": 50,
					"items": [{"item_id": "mat_apple", "quantity": 2, "rarity": "uncommon"}]
				}
			},
			{
				"stage": 2,
				"type": "battle",
				"effective_scale": 3.0,
				"enemies": [{"id": "goblin_raider", "scale_mult": 0.5}],
				"extra_drops": {
					"entries": [{"item_id": "mat_iron_scrap", "weight": 3.0}],
					"rune_drops": [{"rune_id": "rune_might", "drop_chance": 0.25}],
					"character_drops": [{"class_id": "ranger", "drop_chance": 0.3}]
				}
			},
			{
				"stage": 3,
				"type": "battle",
				"enemies": ["goblin_raider"],
				"drop_table_ids": ["t_replace"],
				"extra_drops": {
					"base_roll_count": 5
				}
			},
			{
				"stage": 4,
				"type": "resource",
				"name_key": "STAGE_OAK_GROVE",
				"workstation": {
					"resource_id": "mat_apple",
					"max_slots": 2,
					"base_yield_per_hour": 12.0,
					"bonus_stat": "STRENGTH",
					"preferred_class_ids": ["knight", "ranger"]
				}
			}
		]
	}, "in_memory.json")

	var map_def: MapDefinition = MapDefinition.new({
		"id": "override_map",
		"tier": 1,
		"chapters": [chapter],
	})

	# Invalid enemy ID skipped gracefully without crash
	var enc1: StageEncounter = map_def.build_encounter(1)
	assert_eq(enc1.enemies.size(), 2)
	assert_eq(enc1.enemy_spawns.size(), 2)
	assert_eq(enc1.recommended_level, 7)
	assert_eq(enc1.exp_reward, 123)
	assert_eq(enc1.aurum_reward, 456)
	assert_eq(int(enc1.first_clear_rewards.get("aurum", 0)), 50)
	assert_almost_eq(enc1.scale_base, 1.2, 0.001)
	assert_almost_eq(enc1.scale_step, 0.25, 0.001)
	assert_almost_eq(enc1.boss_scale_multiplier, 1.8, 0.001)

	var weights_1: Dictionary = enc1.drop_table.get_rarity_weights_for_stage(1, 1, false)
	assert_eq(float(weights_1[ItemEnums.RarityType.COMMON]), 0.0)
	assert_almost_eq(float(weights_1[ItemEnums.RarityType.RARE]), 2.0, 0.001)

	var engine: CombatEngine = CombatEngine.new()
	var hero_m: Member = Member.new(Character.new("ov_h", "Hero", 0, "", 0, "knight"), true, 0)
	engine.setup([hero_m], enc1, RandomNumberGenerator.new())
	assert_eq(engine.enemies.size(), 2)
	var u0: CombatUnit = engine.enemies[0]
	var u1: CombatUnit = engine.enemies[1]
	assert_true(u0.is_boss)
	assert_eq(u0.level, 9)
	assert_almost_eq(u0.formation_position.x, 0.33, 0.001)
	assert_almost_eq(u0.formation_position.y, 0.66, 0.001)
	var expected_u0_stats: StatGroup = u0.enemy_def.build_scaled_stats(1, 1, 0.8 * 1.5, -1.0, 1.8, 1.2, 0.25, 1)
	assert_eq(u0.max_hp, expected_u0_stats.get_by_type(StatEnums.Type.MAX_HEALTH).get_value())
	var expected_u1_stats: StatGroup = u1.enemy_def.build_scaled_stats(1, 1, 1.0, 2.5, 1.8, 1.2, 0.25, -1)
	assert_eq(u1.max_hp, expected_u1_stats.get_by_type(StatEnums.Type.MAX_HEALTH).get_value())

	# Stage effective_scale * enemy scale_mult + extra_drops merge + auto exact_stage + neutral min_stage/boss_only
	var enc2: StageEncounter = map_def.build_encounter(2)
	assert_eq(enc2.drop_table.entries.size(), 2)
	assert_eq(enc2.drop_table.rune_drops.size(), 1)
	assert_eq(enc2.drop_table.rune_drops[0].exact_stage, 2)
	assert_eq(enc2.drop_table.character_drops.size(), 1)
	assert_eq(enc2.drop_table.character_drops[0].min_stage, 1)
	assert_false(enc2.drop_table.character_drops[0].boss_only)
	var engine2: CombatEngine = CombatEngine.new()
	engine2.setup([hero_m], enc2, RandomNumberGenerator.new())
	var expected_u2_stats: StatGroup = engine2.enemies[0].enemy_def.build_scaled_stats(1, 2, 0.5, 3.0, 1.8, 1.2, 0.25, -1)
	assert_eq(engine2.enemies[0].max_hp, expected_u2_stats.get_by_type(StatEnums.Type.MAX_HEALTH).get_value())

	# Stage drop_table_ids replacement & resource passthrough
	var enc3: StageEncounter = map_def.build_encounter(3)
	assert_eq(enc3.drop_table.entries.size(), 1)
	assert_eq(enc3.drop_table.entries[0].item_definition_id, "eq_iron_helm")
	assert_eq(enc3.drop_table.base_roll_count, 5)
	var enc4: StageEncounter = map_def.build_encounter(4)
	assert_true(enc4.is_resource_stage())
	assert_false(enc4.is_battle_stage())
	assert_eq(int(enc4.workstation_config.get("max_slots", 0)), 2)


func test_100_stage_support_and_resource_stage_skipping() -> void:
	var chapters: Array[StageChapterDefinition] = []
	var default_dt: StageDropTable = StageDropTable.create_for_tier(1)
	for ch_idx: int in range(1, 11):
		var stages: Array[StageDefinition] = []
		var start_s: int = (ch_idx - 1) * 10 + 1
		for offset: int in range(10):
			var s_num: int = start_s + offset
			if s_num == 35:
				stages.append(StageDefinition.new({
					"stage_number": s_num,
					"stage_type": StageDefinition.TYPE_RESOURCE,
					"workstation_config": {
						"resource_id": "mat_apple",
						"max_slots": 2,
						"base_yield_per_hour": 10.0,
					}
				}))
			else:
				stages.append(StageDefinition.new({
					"stage_number": s_num,
					"stage_type": StageDefinition.TYPE_BATTLE,
					"is_boss": (s_num % 10 == 0),
					"enemy_spawns": [EnemySpawnSpec.new({"enemy_id": "boss_briar_warlord" if (s_num % 10 == 0) else "goblin_raider"})],
				}))
		chapters.append(StageChapterDefinition.new({
			"schema_version": 1,
			"map_id": "map_hundred",
			"chapter_id": "h_ch%02d" % ch_idx,
			"chapter_index": ch_idx,
			"default_drop_table": default_dt,
			"stages": stages,
		}))

	var map_100: MapDefinition = MapDefinition.new({
		"id": "map_hundred",
		"order_index": 0,
		"tier": 1,
		"chapters": chapters,
	})
	var next_stages: Array[StageDefinition] = []
	for next_s: int in range(1, 11):
		next_stages.append(StageDefinition.new({
			"stage_number": next_s,
			"stage_type": StageDefinition.TYPE_BATTLE,
			"is_boss": (next_s == 10),
			"enemy_spawns": [EnemySpawnSpec.new({"enemy_id": "boss_briar_warlord" if (next_s == 10) else "goblin_raider"})],
		}))
	var next_chapter: StageChapterDefinition = StageChapterDefinition.new({
		"schema_version": 1,
		"map_id": "map_hundred_next",
		"chapter_id": "hn_ch01",
		"chapter_index": 1,
		"default_drop_table": default_dt,
		"stages": next_stages,
	})
	var map_hundred_next: MapDefinition = MapDefinition.new({
		"id": "map_hundred_next",
		"order_index": 1,
		"tier": 2,
		"chapters": [next_chapter],
	})
	var map_cat: MapCatalog = MapCatalog.new()
	map_cat.maps = [map_100, map_hundred_next]
	var cfg: GameConfiguration = GameConfiguration.load_default().duplicate(false) as GameConfiguration
	cfg.map_catalog = map_cat
	GameConfiguration.set_active(cfg)

	assert_eq(map_100.get_effective_stage_count(), 100)
	assert_eq(map_100.stage_count, 100)
	assert_eq(map_100.get_unlock_next_map_stage(), 50)

	var w_30: Dictionary = default_dt.get_rarity_weights_for_stage(1, 30, false, 100)
	var w_50: Dictionary = default_dt.get_rarity_weights_for_stage(1, 50, false, 100)
	var w_100: Dictionary = default_dt.get_rarity_weights_for_stage(1, 100, false, 100)
	assert_lt(float(w_50[ItemEnums.RarityType.COMMON]), float(w_30[ItemEnums.RarityType.COMMON]))
	assert_lt(float(w_100[ItemEnums.RarityType.COMMON]), float(w_50[ItemEnums.RarityType.COMMON]))

	var prog: WorldMapProgress = WorldMapProgress.new({}, "map_hundred", 1)
	prog.mark_stage_cleared("map_hundred", 35)
	assert_true(prog.is_stage_cleared("map_hundred", 35))
	assert_true(prog.is_stage_unlocked("map_hundred", 36))
	assert_true(prog.select_stage("map_hundred", 35))

	# AFK skips resource stage 35 and selects battle stage 34
	var afk_info: Dictionary = AfkService.resolve_effective_stage(null, prog)
	assert_eq(str(afk_info.get("map_id", "")), "map_hundred")
	assert_eq(int(afk_info.get("stage_number", 0)), 34)

	var afk_state: AfkState = AfkState.new()
	assert_true(afk_state.begin_offline_session("map_hundred", 75, 1000))
	assert_eq(afk_state.target_stage, 75)
	prog.mark_stage_cleared("map_hundred", 49)
	assert_false(prog.is_map_unlocked("map_hundred_next"))
	prog.mark_stage_cleared("map_hundred", 50)
	assert_true(prog.is_map_unlocked("map_hundred_next"))
	assert_true(prog.is_stage_unlocked("map_hundred_next", 1))
	assert_true(prog.is_stage_unlocked("map_hundred", 51))
	prog.mark_stage_cleared("map_hundred", 100)
	assert_true(prog.is_stage_cleared("map_hundred", 100))

	# Balancing simulator accepts stages up to 100 and skips resource stage 35
	var parsed: Array[int] = CombatBalancingSimulator.parse_stages({"stages": [34, 35, 100]}, map_100)
	assert_eq(parsed, [34, 35, 100])
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var matrix_report: Dictionary = CombatBalancingSimulator.run_matrix({
		"defaults": {"map_id": "map_hundred", "runs": 1, "base_seed": 11, "max_turns": 5},
		"scenarios": [{"name": "skip_res", "stages": [34, 35, 100]}],
	}, reg)
	var scen_results: Array = matrix_report["scenarios"] as Array
	assert_eq(scen_results.size(), 2)
	assert_eq(int((scen_results[0] as Dictionary)["stage_number"]), 34)
	assert_eq(int((scen_results[1] as Dictionary)["stage_number"]), 100)


func _validate_chapter_dict(
	doc: Dictionary,
	expected_map_id: String,
	expected_chapter_index: int,
	enemy_ids: Dictionary,
	item_reg: ItemRegistry,
	seen_chapter_ids: Dictionary,
	seen_stages: Dictionary,
	source_path: String,
	known_table_ids: Dictionary = {}
) -> Array[String]:
	var errors: Array[String] = []
	_check_whitelist(doc, CHAPTER_KEYS, source_path, errors)

	if not doc.has("schema_version") or not StageChapterLoader.is_json_int(doc["schema_version"]) or int(doc["schema_version"]) != StageChapterDefinition.SCHEMA_VERSION:
		errors.append("%s: schema_version must be integer %d" % [source_path, StageChapterDefinition.SCHEMA_VERSION])

	var map_id: String = str(doc.get("map_id", "")).strip_edges()
	if map_id != expected_map_id:
		errors.append("%s: map_id '%s' does not match owner '%s'" % [source_path, map_id, expected_map_id])

	var chapter_id: String = str(doc.get("chapter_id", "")).strip_edges()
	if chapter_id.is_empty():
		errors.append("%s: chapter_id is required and must be non-empty" % source_path)
	elif seen_chapter_ids.has(chapter_id):
		errors.append("%s: duplicate chapter_id '%s'" % [source_path, chapter_id])
	else:
		seen_chapter_ids[chapter_id] = true

	if not doc.has("chapter_index") or not StageChapterLoader.is_json_int(doc["chapter_index"]) or int(doc["chapter_index"]) != expected_chapter_index:
		errors.append("%s: chapter_index must be integer %d" % [source_path, expected_chapter_index])

	if doc.has("defaults"):
		if not (doc["defaults"] is Dictionary):
			errors.append("%s: defaults must be an object" % source_path)
		else:
			var defs: Dictionary = doc["defaults"] as Dictionary
			_check_whitelist(defs, DEFAULTS_KEYS, source_path + ".defaults", errors)
			if defs.has("scale_base") and float(defs["scale_base"]) <= 0.0:
				errors.append("%s.defaults: scale_base must be > 0" % source_path)
			if defs.has("scale_step") and float(defs["scale_step"]) < 0.0:
				errors.append("%s.defaults: scale_step must be >= 0" % source_path)
			if defs.has("boss_scale_multiplier") and float(defs["boss_scale_multiplier"]) <= 0.0:
				errors.append("%s.defaults: boss_scale_multiplier must be > 0" % source_path)
			if defs.has("base_roll_count") and (not StageChapterLoader.is_json_int(defs["base_roll_count"]) or int(defs["base_roll_count"]) < 1):
				errors.append("%s.defaults: base_roll_count must be integer >= 1" % source_path)
			if defs.has("boss_bonus_rolls") and (not StageChapterLoader.is_json_int(defs["boss_bonus_rolls"]) or int(defs["boss_bonus_rolls"]) < 0):
				errors.append("%s.defaults: boss_bonus_rolls must be integer >= 0" % source_path)
			if defs.has("rarity_weights_override"):
				_validate_rarity_weights(defs["rarity_weights_override"], source_path + ".defaults.rarity_weights_override", errors)
			if defs.has("drop_table_ids"):
				_validate_drop_table_ids(defs["drop_table_ids"], source_path + ".defaults.drop_table_ids", errors, known_table_ids)
			if defs.has("extra_drops"):
				_validate_extra_drops(defs["extra_drops"], item_reg, source_path + ".defaults.extra_drops", errors, -1)

	if not doc.has("stages") or not (doc["stages"] is Array):
		errors.append("%s: stages array is required" % source_path)
		return errors

	var stages: Array = doc["stages"] as Array
	if stages.size() != StageChapterDefinition.CHAPTER_STAGE_COUNT:
		errors.append("%s: stages must contain exactly %d entries (found %d)" % [source_path, StageChapterDefinition.CHAPTER_STAGE_COUNT, stages.size()])

	var start_stage: int = (expected_chapter_index - 1) * StageChapterDefinition.CHAPTER_STAGE_COUNT + 1
	for s_idx: int in range(stages.size()):
		var raw_stage: Variant = stages[s_idx]
		var s_ctx: String = "%s.stages[%d]" % [source_path, s_idx]
		if not (raw_stage is Dictionary):
			errors.append("%s: stage entry must be an object" % s_ctx)
			continue
		var st: Dictionary = raw_stage as Dictionary
		_check_whitelist(st, STAGE_KEYS, s_ctx, errors)

		var expected_s_num: int = start_stage + s_idx
		if not st.has("stage") or not StageChapterLoader.is_json_int(st["stage"]):
			errors.append("%s: stage must be an integer" % s_ctx)
		else:
			var s_num: int = int(st["stage"])
			if s_num != expected_s_num:
				errors.append("%s: expected stage %d, found %d" % [s_ctx, expected_s_num, s_num])
			if seen_stages.has(s_num):
				errors.append("%s: duplicate stage number %d" % [s_ctx, s_num])
			else:
				seen_stages[s_num] = true

		var s_type: String = str(st.get("type", StageDefinition.TYPE_BATTLE)).strip_edges().to_lower()
		if s_type != StageDefinition.TYPE_BATTLE and s_type != StageDefinition.TYPE_RESOURCE:
			errors.append("%s: invalid type '%s'" % [s_ctx, s_type])

		if st.has("scale_multiplier") and float(st["scale_multiplier"]) <= 0.0:
			errors.append("%s: scale_multiplier must be > 0" % s_ctx)
		if st.has("effective_scale") and float(st["effective_scale"]) <= 0.0:
			errors.append("%s: effective_scale must be > 0" % s_ctx)
		if st.has("recommended_level") and (not StageChapterLoader.is_json_int(st["recommended_level"]) or int(st["recommended_level"]) < 1):
			errors.append("%s: recommended_level must be integer >= 1" % s_ctx)
		if st.has("exp_reward") and (not StageChapterLoader.is_json_int(st["exp_reward"]) or int(st["exp_reward"]) < 0):
			errors.append("%s: exp_reward must be integer >= 0" % s_ctx)
		if st.has("aurum_reward") and (not StageChapterLoader.is_json_int(st["aurum_reward"]) or int(st["aurum_reward"]) < 0):
			errors.append("%s: aurum_reward must be integer >= 0" % s_ctx)

		if st.has("drop_table_ids"):
			_validate_drop_table_ids(st["drop_table_ids"], s_ctx + ".drop_table_ids", errors, known_table_ids)
		if st.has("extra_drops"):
			_validate_extra_drops(st["extra_drops"], item_reg, s_ctx + ".extra_drops", errors, expected_s_num)

		if st.has("first_clear_rewards"):
			_validate_first_clear_rewards(st["first_clear_rewards"], item_reg, s_ctx + ".first_clear_rewards", errors)

		if st.has("prestige_reinforcements"):
			if not (st["prestige_reinforcements"] is Array):
				errors.append("%s.prestige_reinforcements: must be an array" % s_ctx)
			else:
				var pr_arr: Array = st["prestige_reinforcements"] as Array
				for pr_idx: int in range(pr_arr.size()):
					var pr_val: Variant = pr_arr[pr_idx]
					if not (pr_val is String):
						errors.append("%s.prestige_reinforcements[%d]: must be a string" % [s_ctx, pr_idx])
					else:
						var pr_eid: String = str(pr_val).strip_edges()
						if not enemy_ids.has(pr_eid):
							errors.append("%s.prestige_reinforcements[%d]: unknown enemy_id '%s'" % [s_ctx, pr_idx, pr_eid])

		if st.has("prestige_first_clear_overrides"):
			if not (st["prestige_first_clear_overrides"] is Dictionary):
				errors.append("%s.prestige_first_clear_overrides: must be an object" % s_ctx)
			else:
				var pfco: Dictionary = st["prestige_first_clear_overrides"] as Dictionary
				for raw_pkey: Variant in pfco.keys():
					var pkey: String = str(raw_pkey).strip_edges()
					if not pkey.is_valid_int() or int(pkey) < 1 or int(pkey) > GameConfiguration.get_max_prestige_level():
						errors.append("%s.prestige_first_clear_overrides: invalid prestige key '%s'" % [s_ctx, pkey])
					else:
						_validate_first_clear_rewards(pfco[raw_pkey], item_reg, "%s.prestige_first_clear_overrides.%s" % [s_ctx, pkey], errors)

		if s_type == StageDefinition.TYPE_BATTLE:
			if not st.has("enemies") or not (st["enemies"] is Array) or (st["enemies"] as Array).is_empty():
				errors.append("%s: battle stage must have non-empty enemies array" % s_ctx)
			else:
				var e_arr: Array = st["enemies"] as Array
				for e_idx: int in range(e_arr.size()):
					var raw_e: Variant = e_arr[e_idx]
					var e_ctx: String = "%s.enemies[%d]" % [s_ctx, e_idx]
					if raw_e is String:
						var eid: String = str(raw_e).strip_edges()
						if not enemy_ids.has(eid):
							errors.append("%s: unknown enemy_id '%s'" % [e_ctx, eid])
					elif raw_e is Dictionary:
						var e_obj: Dictionary = raw_e as Dictionary
						_check_whitelist(e_obj, ENEMY_OBJ_KEYS, e_ctx, errors)
						var obj_eid: String = str(e_obj.get("id", "")).strip_edges()
						if not enemy_ids.has(obj_eid):
							errors.append("%s: unknown enemy_id '%s'" % [e_ctx, obj_eid])
						if e_obj.has("scale_mult") and float(e_obj["scale_mult"]) <= 0.0:
							errors.append("%s: scale_mult must be > 0" % e_ctx)
						if e_obj.has("effective_scale") and float(e_obj["effective_scale"]) <= 0.0:
							errors.append("%s: effective_scale must be > 0" % e_ctx)
						if e_obj.has("level") and (not StageChapterLoader.is_json_int(e_obj["level"]) or int(e_obj["level"]) < 1):
							errors.append("%s: level must be integer >= 1" % e_ctx)
						if e_obj.has("formation_pos"):
							var fp: Variant = e_obj["formation_pos"]
							if not (fp is Array) or (fp as Array).size() != 2:
								errors.append("%s: formation_pos must be [x, y]" % e_ctx)
					else:
						errors.append("%s: enemy entry must be string or object" % e_ctx)

		if s_type == StageDefinition.TYPE_RESOURCE:
			if not st.has("workstation"):
				errors.append("%s: resource stage must define workstation object" % s_ctx)
			else:
				_validate_workstation(st["workstation"], item_reg, s_ctx + ".workstation", errors)
		elif st.has("workstation"):
			_validate_workstation(st["workstation"], item_reg, s_ctx + ".workstation", errors)

	return errors


func _validate_drop_table_file_dict(doc: Dictionary, expected_id: String, item_reg: ItemRegistry, source_path: String) -> Array[String]:
	var errors: Array[String] = []
	_check_whitelist(doc, DROP_TABLE_FILE_KEYS, source_path, errors)
	if not doc.has("schema_version") or not StageChapterLoader.is_json_int(doc["schema_version"]) or int(doc["schema_version"]) != DropTableLoader.SCHEMA_VERSION:
		errors.append("%s: schema_version must be integer %d" % [source_path, DropTableLoader.SCHEMA_VERSION])
	var table_id: String = str(doc.get("id", "")).strip_edges()
	if table_id.is_empty() or table_id != expected_id:
		errors.append("%s: id '%s' must match filename '%s'" % [source_path, table_id, expected_id])
	_validate_drop_fields(doc, item_reg, source_path, errors, false, -1)
	return errors


func _validate_drop_table_ids(raw_ids: Variant, ctx: String, errors: Array[String], known_table_ids: Dictionary = {}) -> void:
	if not (raw_ids is Array):
		errors.append("%s: must be an array" % ctx)
		return
	var arr: Array = raw_ids as Array
	for i: int in range(arr.size()):
		var raw_id: Variant = arr[i]
		if not (raw_id is String):
			errors.append("%s[%d]: must be a string" % [ctx, i])
			continue
		var tid: String = str(raw_id).strip_edges()
		if tid.is_empty():
			errors.append("%s[%d]: must be non-empty" % [ctx, i])
			continue
		var exists: bool = known_table_ids.has(tid) if not known_table_ids.is_empty() else DropTableLoader.table_exists(tid)
		if not exists:
			errors.append("%s[%d]: unknown drop_table_id '%s'" % [ctx, i, tid])


func _validate_extra_drops(raw_dt: Variant, item_reg: ItemRegistry, ctx: String, errors: Array[String], expected_stage_num: int) -> void:
	if not (raw_dt is Dictionary):
		errors.append("%s: must be an object" % ctx)
		return
	var dt: Dictionary = raw_dt as Dictionary
	_check_whitelist(dt, EXTRA_DROPS_KEYS, ctx, errors)
	_validate_drop_fields(dt, item_reg, ctx, errors, true, expected_stage_num)


func _validate_drop_fields(
	dt: Dictionary,
	item_reg: ItemRegistry,
	ctx: String,
	errors: Array[String],
	allow_rune_drops: bool,
	expected_stage_num: int
) -> void:
	if dt.has("base_roll_count") and (not StageChapterLoader.is_json_int(dt["base_roll_count"]) or int(dt["base_roll_count"]) < 1):
		errors.append("%s: base_roll_count must be integer >= 1" % ctx)
	if dt.has("boss_bonus_rolls") and (not StageChapterLoader.is_json_int(dt["boss_bonus_rolls"]) or int(dt["boss_bonus_rolls"]) < 0):
		errors.append("%s: boss_bonus_rolls must be integer >= 0" % ctx)
	if dt.has("rarity_weights_override"):
		_validate_rarity_weights(dt["rarity_weights_override"], ctx + ".rarity_weights_override", errors)

	if dt.has("entries"):
		if not (dt["entries"] is Array):
			errors.append("%s.entries: must be an array" % ctx)
		else:
			var arr: Array = dt["entries"] as Array
			for i: int in range(arr.size()):
				var ec: String = "%s.entries[%d]" % [ctx, i]
				if not (arr[i] is Dictionary):
					errors.append("%s: must be an object" % ec)
					continue
				var e: Dictionary = arr[i] as Dictionary
				_check_whitelist(e, DROP_ENTRY_KEYS, ec, errors)
				var iid: String = str(e.get("item_id", "")).strip_edges()
				if item_reg.get_definition(iid) == null:
					errors.append("%s: unknown item_id '%s'" % [ec, iid])
				if e.has("min_rarity") and not StageChapterLoader.is_valid_rarity_value(e["min_rarity"]):
					errors.append("%s: invalid min_rarity '%s'" % [ec, str(e["min_rarity"])])
				if e.has("max_rarity") and not StageChapterLoader.is_valid_rarity_value(e["max_rarity"]):
					errors.append("%s: invalid max_rarity '%s'" % [ec, str(e["max_rarity"])])

	if allow_rune_drops and dt.has("rune_drops"):
		if not (dt["rune_drops"] is Array):
			errors.append("%s.rune_drops: must be an array" % ctx)
		else:
			var r_arr: Array = dt["rune_drops"] as Array
			for i: int in range(r_arr.size()):
				var rc: String = "%s.rune_drops[%d]" % [ctx, i]
				if not (r_arr[i] is Dictionary):
					errors.append("%s: must be an object" % rc)
					continue
				var r: Dictionary = r_arr[i] as Dictionary
				_check_whitelist(r, RUNE_DROP_KEYS, rc, errors)
				var rid: String = str(r.get("rune_id", "")).strip_edges()
				var r_def: ItemDefinition = item_reg.get_definition(rid)
				if r_def == null or not (r_def is RuneDefinition):
					errors.append("%s: rune_id '%s' must reference a RuneDefinition" % [rc, rid])
				if r.has("exact_stage"):
					if not StageChapterLoader.is_json_int(r["exact_stage"]):
						errors.append("%s: exact_stage must be an integer" % rc)
					elif expected_stage_num > 0 and int(r["exact_stage"]) != expected_stage_num:
						errors.append("%s: exact_stage %d must match stage %d" % [rc, int(r["exact_stage"]), expected_stage_num])

	if dt.has("character_drops"):
		if not (dt["character_drops"] is Array):
			errors.append("%s.character_drops: must be an array" % ctx)
		else:
			var c_arr: Array = dt["character_drops"] as Array
			for i: int in range(c_arr.size()):
				var cc: String = "%s.character_drops[%d]" % [ctx, i]
				if not (c_arr[i] is Dictionary):
					errors.append("%s: must be an object" % cc)
					continue
				var c: Dictionary = c_arr[i] as Dictionary
				_check_whitelist(c, CHAR_DROP_KEYS, cc, errors)
				var cid: String = str(c.get("class_id", "")).strip_edges().to_lower()
				if not ClassVisualProfile.KNOWN_CLASSES.has(cid):
					errors.append("%s: unknown class_id '%s'" % [cc, cid])
				if c.has("min_rarity") and not StageChapterLoader.is_valid_rarity_value(c["min_rarity"]):
					errors.append("%s: invalid min_rarity '%s'" % [cc, str(c["min_rarity"])])
				if c.has("max_rarity") and not StageChapterLoader.is_valid_rarity_value(c["max_rarity"]):
					errors.append("%s: invalid max_rarity '%s'" % [cc, str(c["max_rarity"])])

	if dt.has("material_chance_drops"):
		if not (dt["material_chance_drops"] is Array):
			errors.append("%s.material_chance_drops: must be an array" % ctx)
		else:
			var m_arr: Array = dt["material_chance_drops"] as Array
			for i: int in range(m_arr.size()):
				var mc: String = "%s.material_chance_drops[%d]" % [ctx, i]
				if not (m_arr[i] is Dictionary):
					errors.append("%s: must be an object" % mc)
					continue
				var m: Dictionary = m_arr[i] as Dictionary
				_check_whitelist(m, MATERIAL_CHANCE_DROP_KEYS, mc, errors)
				var mid: String = str(m.get("item_id", "")).strip_edges()
				if item_reg.get_definition(mid) == null:
					errors.append("%s: unknown item_id '%s'" % [mc, mid])
				if not m.has("drop_chance"):
					errors.append("%s: missing drop_chance" % mc)
				else:
					var dc: float = float(m["drop_chance"])
					if dc <= 0.0 or dc > 1.0:
						errors.append("%s: drop_chance must be > 0.0 and <= 1.0" % mc)
				if m.has("rarity") and not StageChapterLoader.is_valid_rarity_value(m["rarity"]):
					errors.append("%s: invalid rarity '%s'" % [mc, str(m["rarity"])])
				var min_q: int = 1
				if m.has("min_quantity"):
					if not StageChapterLoader.is_json_int(m["min_quantity"]) or int(m["min_quantity"]) < 1:
						errors.append("%s: min_quantity must be integer >= 1" % mc)
					else:
						min_q = int(m["min_quantity"])
				if m.has("max_quantity"):
					if not StageChapterLoader.is_json_int(m["max_quantity"]) or int(m["max_quantity"]) < min_q:
						errors.append("%s: max_quantity must be integer >= min_quantity" % mc)
				if m.has("min_stage") and (not StageChapterLoader.is_json_int(m["min_stage"]) or int(m["min_stage"]) < 1):
					errors.append("%s: min_stage must be integer >= 1" % mc)
				if m.has("boss_only") and not (m["boss_only"] is bool):
					errors.append("%s: boss_only must be boolean" % mc)


func _validate_first_clear_rewards(raw_fc: Variant, item_reg: ItemRegistry, ctx: String, errors: Array[String]) -> void:
	if not (raw_fc is Dictionary):
		errors.append("%s: must be an object" % ctx)
		return
	var fc: Dictionary = raw_fc as Dictionary
	_check_whitelist(fc, FIRST_CLEAR_KEYS, ctx, errors)
	if fc.has("mastery_exp") and (not StageChapterLoader.is_json_int(fc["mastery_exp"]) or int(fc["mastery_exp"]) < 0):
		errors.append("%s: mastery_exp must be integer >= 0" % ctx)
	if fc.has("items") and fc["items"] is Array:
		var items: Array = fc["items"] as Array
		for i: int in range(items.size()):
			var ic: String = "%s.items[%d]" % [ctx, i]
			if not (items[i] is Dictionary):
				errors.append("%s: must be an object" % ic)
				continue
			var it: Dictionary = items[i] as Dictionary
			_check_whitelist(it, FIRST_CLEAR_ITEM_KEYS, ic, errors)
			var iid: String = str(it.get("item_id", "")).strip_edges()
			if item_reg.get_definition(iid) == null:
				errors.append("%s: unknown item_id '%s'" % [ic, iid])
			if it.has("rarity") and not StageChapterLoader.is_valid_rarity_value(it["rarity"]):
				errors.append("%s: invalid rarity '%s'" % [ic, str(it["rarity"])])
	if fc.has("runes") and fc["runes"] is Array:
		var runes: Array = fc["runes"] as Array
		for i: int in range(runes.size()):
			var rc: String = "%s.runes[%d]" % [ctx, i]
			if not (runes[i] is Dictionary):
				errors.append("%s: must be an object" % rc)
				continue
			var ru: Dictionary = runes[i] as Dictionary
			_check_whitelist(ru, FIRST_CLEAR_RUNE_KEYS, rc, errors)
			var rid: String = str(ru.get("rune_id", "")).strip_edges()
			var r_def: ItemDefinition = item_reg.get_definition(rid)
			if r_def == null or not (r_def is RuneDefinition):
				errors.append("%s: rune_id '%s' must reference a RuneDefinition" % [rc, rid])
			if ru.has("rarity") and not StageChapterLoader.is_valid_rarity_value(ru["rarity"]):
				errors.append("%s: invalid rarity '%s'" % [rc, str(ru["rarity"])])
	if fc.has("characters") and fc["characters"] is Array:
		var chars: Array = fc["characters"] as Array
		for i: int in range(chars.size()):
			var cc: String = "%s.characters[%d]" % [ctx, i]
			if not (chars[i] is Dictionary):
				errors.append("%s: must be an object" % cc)
				continue
			var ch: Dictionary = chars[i] as Dictionary
			_check_whitelist(ch, FIRST_CLEAR_CHAR_KEYS, cc, errors)
			var cid: String = str(ch.get("class_id", "")).strip_edges().to_lower()
			if not ClassVisualProfile.KNOWN_CLASSES.has(cid):
				errors.append("%s: unknown class_id '%s'" % [cc, cid])
			if ch.has("rarity") and not StageChapterLoader.is_valid_rarity_value(ch["rarity"]):
				errors.append("%s: invalid rarity '%s'" % [cc, str(ch["rarity"])])


func _validate_workstation(raw_ws: Variant, item_reg: ItemRegistry, ctx: String, errors: Array[String]) -> void:
	if not (raw_ws is Dictionary):
		errors.append("%s: must be an object" % ctx)
		return
	var ws: Dictionary = raw_ws as Dictionary
	_check_whitelist(ws, WORKSTATION_KEYS, ctx, errors)
	var res_id: String = str(ws.get("resource_id", "")).strip_edges()
	if item_reg.get_definition(res_id) == null:
		errors.append("%s: unknown resource_id '%s'" % [ctx, res_id])
	if not ws.has("max_slots") or not StageChapterLoader.is_json_int(ws["max_slots"]) or int(ws["max_slots"]) < 1:
		errors.append("%s: max_slots must be integer >= 1" % ctx)
	if not ws.has("base_yield_per_hour") or float(ws["base_yield_per_hour"]) <= 0.0:
		errors.append("%s: base_yield_per_hour must be > 0.0" % ctx)
	if ws.has("bonus_stat"):
		var b_stat: String = str(ws["bonus_stat"]).strip_edges().to_upper()
		if not StatEnums.Type.has(b_stat):
			errors.append("%s: unknown bonus_stat '%s'" % [ctx, b_stat])
	if ws.has("preferred_class_ids"):
		if not (ws["preferred_class_ids"] is Array):
			errors.append("%s: preferred_class_ids must be an array" % ctx)
		else:
			for raw_cid: Variant in ws["preferred_class_ids"] as Array:
				var cid: String = str(raw_cid).strip_edges().to_lower()
				if not ClassVisualProfile.KNOWN_CLASSES.has(cid):
					errors.append("%s: unknown preferred class_id '%s'" % [ctx, cid])


func _validate_rarity_weights(raw_w: Variant, ctx: String, errors: Array[String]) -> void:
	if not (raw_w is Dictionary):
		errors.append("%s: must be an object" % ctx)
		return
	var w_dict: Dictionary = raw_w as Dictionary
	for raw_k: Variant in w_dict.keys():
		if not StageChapterLoader.is_valid_rarity_value(raw_k):
			errors.append("%s: invalid rarity key '%s'" % [ctx, str(raw_k)])
		if float(w_dict[raw_k]) < 0.0:
			errors.append("%s: negative weight for '%s'" % [ctx, str(raw_k)])


func _check_whitelist(dict: Dictionary, allowed: Array[String], ctx: String, errors: Array[String]) -> void:
	for raw_k: Variant in dict.keys():
		var k: String = str(raw_k)
		if not allowed.has(k):
			errors.append("%s: unknown key '%s'" % [ctx, k])


func _has_error_containing(errors: Array[String], needle: String) -> bool:
	for err: String in errors:
		if err.contains(needle):
			return true
	return false


func test_first_clear_rewards_granted_once_for_aurum_items_runes_and_characters() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var enc: StageEncounter = StageEncounter.new({
		"map_id": "map_whispering_woods",
		"map_tier": 1,
		"stage_number": 3,
		"enemies": [EnemyDefinition.get_by_id("goblin_raider")],
		"recommended_level": 2,
		"exp_reward": 30,
		"aurum_reward": 15,
		"drop_table": null,
		"first_clear_rewards": {
			"aurum": 40,
			"items": [
				{"item_id": "mat_apple", "quantity": 3, "rarity": "common"},
				{"item_id": "eq_iron_helm", "quantity": 1, "rarity": "uncommon"},
			],
			"runes": [
				{"rune_id": "rune_might", "quantity": 1, "rarity": "rare"},
			],
			"characters": [
				{"class_id": "ranger", "rarity": "uncommon", "starting_experience": 100, "name": "Kael"},
			],
		},
	})

	var team: Team = Team.new([Member.new(Character.new("fc_lead", "Mona", 0, "", 0, "knight"), true, 0)])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var progress: WorldMapProgress = WorldMapProgress.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242

	# First clear grants all guaranteed bonuses once
	var res1: CombatResult = CombatRewardService.settle_victory(enc, team, inv, reg, progress, rng, 4)
	assert_true(res1.was_first_clear)
	assert_true(res1.has_first_clear_rewards())
	assert_eq(res1.first_clear_aurum_awarded, 40)
	assert_eq(res1.aurum_awarded, 55)
	assert_eq(inv.wallet.aurum, 55)
	assert_eq(res1.first_clear_granted_stacks.size(), 3)
	assert_eq(res1.first_clear_recruited_characters.size(), 1)
	var recruited: Character = res1.first_clear_recruited_characters[0]
	assert_eq(recruited.base_class_id, "ranger")
	assert_eq(recruited.get_rarity_type(), ItemEnums.RarityType.UNCOMMON)
	assert_eq(recruited.display_name, "Kael")
	assert_eq(recruited.progression.experience, 100)
	assert_eq(team.members.size(), 2)
	assert_true(progress.is_rune_discovered("rune_might"))
	assert_true(res1.newly_discovered_rune_ids.has("rune_might"))
	assert_eq(inv.stacks.size(), 3)

	# Second clear grants only base rewards
	var res2: CombatResult = CombatRewardService.settle_victory(enc, team, inv, reg, progress, rng, 3)
	assert_false(res2.was_first_clear)
	assert_false(res2.has_first_clear_rewards())
	assert_eq(res2.first_clear_aurum_awarded, 0)
	assert_true(res2.first_clear_granted_stacks.is_empty())
	assert_true(res2.first_clear_recruited_characters.is_empty())
	assert_eq(res2.aurum_awarded, 15)
	assert_eq(inv.wallet.aurum, 70)
	assert_eq(team.members.size(), 2)
	assert_eq(inv.stacks.size(), 3)

	# Null progress never triggers was_first_clear
	var res_no_prog: CombatResult = CombatRewardService.settle_victory(enc, null, Inventory.new(10, Wallet.new(0)), reg, null, rng, 2)
	assert_false(res_no_prog.was_first_clear)
	assert_false(res_no_prog.has_first_clear_rewards())
	assert_eq(res_no_prog.first_clear_aurum_awarded, 0)
	assert_true(res_no_prog.first_clear_granted_stacks.is_empty())


func test_first_clear_rewards_ui_preview_and_outcome_dialog_and_localization() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1400.0)
	host.size = Vector2(1040.0, 1400.0)
	add_child_autofree(host)

	var progress: WorldMapProgress = WorldMapProgress.new()
	progress.mark_stage_cleared("map_whispering_woods", 9)

	var map_stages_scene: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
	var stages_view: MapStagesDialogView = map_stages_scene.instantiate() as MapStagesDialogView
	stages_view.init("map_whispering_woods", progress, reg, local_dialogs, 5)
	var stages_dlg: DialogView = local_dialogs.open(stages_view, false)
	await get_tree().process_frame

	# Stage 5 has Aurum (currency tile) + Kael Ranger first-clear reward; FirstClearStatusLabel removed
	assert_true(stages_view.is_first_clear_section_visible())
	assert_eq(stages_view.get_first_clear_slots().size(), 2)
	var fc_hdr: Label = stages_view.get_node("%FirstClearHeaderLabel") as Label
	assert_true(fc_hdr.text.contains("First Clear Bonus"))
	assert_false(fc_hdr.text.contains("+25 Aurum"))
	assert_not_null(stages_view.get_first_clear_slots()[0].get_currency_reward())
	assert_eq(stages_view.get_first_clear_slots()[0].get_currency_reward().amount, 25)
	assert_null(stages_view.get_node_or_null("%FirstClearStatusLabel"))
	assert_lte(stages_view.get_combined_minimum_size().y, 1550.0)

	# Tapping first-clear character slot opens CharacterDetailView
	stages_view.get_first_clear_slots()[1].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var char_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(char_detail)
	local_dialogs.close_current()
	await get_tree().process_frame

	# Stage 10 uncleared; localization EN/DE; tapping item slot opens ItemStackDetailView
	assert_true(stages_view.select_stage(10))
	await get_tree().process_frame
	assert_true(stages_view.is_first_clear_section_visible())
	assert_eq(stages_view.get_first_clear_slots().size(), 2)
	assert_false(fc_hdr.text.contains("+25 Aurum"))
	assert_not_null(stages_view.get_first_clear_slots()[0].get_currency_reward())
	assert_eq(stages_view.get_first_clear_slots()[0].get_currency_reward().amount, 25)
	assert_lte(stages_view.get_combined_minimum_size().y, 1550.0)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_true(fc_hdr.text.contains("Erstabschluss-Bonus"))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	var fc_slot_10: SlotButtonView = stages_view.get_first_clear_slots()[1]
	var saved_cb: Callable = fc_slot_10.pressed.get_connections()[0]["callable"] as Callable
	fc_slot_10.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var item_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_not_null(item_detail)
	local_dialogs.close_current()
	await get_tree().process_frame

	# Stage 2 now has default 25 Aurum first_clear_rewards; verify all 60 stages across both maps
	assert_true(stages_view.select_stage(2))
	await get_tree().process_frame
	assert_true(stages_view.is_first_clear_section_visible())
	assert_eq(stages_view.get_first_clear_slots()[0].get_currency_reward().amount, 25)
	for m_def: MapDefinition in MapDefinition.all_maps():
		for s_num: int in range(1, m_def.get_effective_stage_count() + 1):
			var s_enc: StageEncounter = m_def.build_encounter(s_num)
			assert_false(s_enc.first_clear_rewards.is_empty(), "%s stage %d must have first_clear_rewards" % [m_def.id, s_num])

	# Clean disconnect check on close_all
	local_dialogs.close_all()
	await get_tree().process_frame
	if is_instance_valid(fc_slot_10):
		assert_false(fc_slot_10.pressed.is_connected(saved_cb))
	assert_true(is_instance_valid(stages_dlg) == false or not stages_dlg.is_inside_tree())

	# BattleOutcomeDialogView stress test: 6 heroes + merged first-clear & regular LootSection
	var participants: Array[Dictionary] = []
	for i: int in range(6):
		var h: Character = Character.new("fc_out_h_%d" % i, "Hero%d" % i, 120, "", -1, "knight")
		participants.append({"character": h, "level_before": 1, "level_after": 2, "exp_before": 0, "exp_after": 120, "exp_gained": 120})
	var shield_item: Item = reg.create_item_from_record("fc_sh", "eq_viking_shield", ItemEnums.RarityType.RARE, {})
	var apple_item_reg: Item = reg.create_item_from_record("reg_ap", "mat_apple", ItemEnums.RarityType.COMMON, {})
	var apple_item_fc: Item = reg.create_item_from_record("fc_ap", "mat_apple", ItemEnums.RarityType.COMMON, {})
	var fc_stacks: Array[ItemStack] = [
		EquipmentStack.new(shield_item as Equipment),
		ItemStack.new(apple_item_fc, 3),
	]
	var fc_chars: Array[Character] = [Character.new("fc_kael", "Kael", 100, "", 0, "ranger", null, null, {}, [], {}, ItemEnums.RarityType.UNCOMMON)]
	var reg_stacks: Array[ItemStack] = [ItemStack.new(apple_item_reg, 2)]

	var first_clear_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"exp_awarded": 120,
		"aurum_awarded": 210,
		"granted_stacks": reg_stacks,
		"was_first_clear": true,
		"first_clear_aurum_awarded": 150,
		"first_clear_mastery_exp_awarded": 75,
		"first_clear_granted_stacks": fc_stacks,
		"first_clear_recruited_characters": fc_chars,
	})
	var outcome_scene: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
	var outcome_view: BattleOutcomeDialogView = outcome_scene.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(first_clear_res, participants, local_dialogs)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_null(outcome_view.get_node_or_null("%FirstClearSection"))
	assert_null(outcome_view.get_node_or_null("%FirstClearLootGrid"))
	var out_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_eq(out_slots.size(), 6)
	assert_not_null(out_slots[0].get_currency_reward())
	assert_eq(out_slots[0].get_currency_reward().kind, CurrencyRewardEntry.Kind.EXP)
	assert_eq(out_slots[0].get_currency_reward().amount, 120)
	assert_not_null(out_slots[1].get_currency_reward())
	assert_eq(out_slots[1].get_currency_reward().kind, CurrencyRewardEntry.Kind.AURUM)
	assert_eq(out_slots[1].get_currency_reward().amount, 210)
	assert_not_null(out_slots[2].get_currency_reward())
	assert_eq(out_slots[2].get_currency_reward().kind, CurrencyRewardEntry.Kind.MASTERY_EXP)
	assert_eq(out_slots[2].get_currency_reward().amount, 75)
	assert_true(out_slots[2].get_currency_reward().is_first_clear)
	assert_not_null(out_slots[3].get_data())
	assert_eq(out_slots[3].get_data().item.definition.id, "mat_apple")
	assert_eq(out_slots[3].get_data().quantity, 5)
	assert_eq(reg_stacks[0].quantity, 2)
	assert_eq(fc_stacks[1].quantity, 3)
	assert_eq(out_slots[4].get_data(), fc_stacks[0])
	assert_eq(out_slots[5].get_character(), fc_chars[0])
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	var reloaded_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_eq(reloaded_slots[3].get_data().quantity, 5)

	# Repeat clear includes only regular loot
	var repeat_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"exp_awarded": 120,
		"aurum_awarded": 60,
		"granted_stacks": reg_stacks,
		"was_first_clear": false,
	})
	outcome_view.init(repeat_res, participants, local_dialogs)
	await get_tree().process_frame
	var repeat_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_eq(repeat_slots.size(), 3)
	assert_eq(repeat_slots[0].get_currency_reward().kind, CurrencyRewardEntry.Kind.EXP)
	assert_eq(repeat_slots[0].get_currency_reward().amount, 120)
	assert_eq(repeat_slots[1].get_currency_reward().kind, CurrencyRewardEntry.Kind.AURUM)
	assert_eq(repeat_slots[1].get_currency_reward().amount, 60)
	assert_eq(repeat_slots[2].get_data(), reg_stacks[0])

	# First-clear-only Aurum edge case
	var fc_only_aurum_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"aurum_awarded": 0,
		"was_first_clear": true,
		"first_clear_aurum_awarded": 150,
	})
	outcome_view.init(fc_only_aurum_res, participants, local_dialogs)
	await get_tree().process_frame
	var fc_only_slots: Array[SlotButtonView] = outcome_view.get_loot_grid().get_slots()
	assert_eq(fc_only_slots.size(), 1)
	assert_not_null(fc_only_slots[0].get_currency_reward())
	assert_eq(fc_only_slots[0].get_currency_reward().kind, CurrencyRewardEntry.Kind.AURUM)
	assert_eq(fc_only_slots[0].get_currency_reward().amount, 150)
	assert_true(fc_only_slots[0].get_currency_reward().is_first_clear)

	host.remove_child(outcome_view)
	outcome_view.queue_free()
	TranslationServer.set_locale(prev_locale)
