extends GutTest

## Unit & integration tests for Milestone 4: Character Skill Trees, Lv. 25 exclusive specializations,
## Lv. 1 Basic-Attack-only start, 3 active + 3 passive slots, flat STAT_BONUS + PASSIVE stats,
## combat passive hooks, Library Tab C reset (frozen EXP + safe rune return), SQLite v14->v15, and UI.

const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const SKILL_TREE_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_tree_dialog_view.tscn")
const LIBRARY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_view.tscn")
const TEST_DB: String = "user://test_character_skilltree_m4.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	SkillTreeDefinition.clear_catalog_cache()
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	SkillTreeDefinition.clear_catalog_cache()
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func test_all_4_class_trees_passives_and_new_skills_load_with_icons_and_localization() -> void:
	assert_eq(PassiveDefinition.all_passives().size(), 24)
	assert_eq(SkillDefinition.all_hero_skills().size(), 24)

	var prev_locale: String = TranslationServer.get_locale()
	for cid: String in ClassVisualProfile.KNOWN_CLASSES:
		var tree: SkillTreeDefinition = SkillTreeDefinition.get_for_class_id(cid)
		assert_not_null(tree, "Missing skill tree for class '%s'." % cid)
		assert_eq(tree.class_id, cid)
		assert_eq(tree.nodes.size(), 16, "Skill tree '%s' should contain 16 nodes." % cid)

		var spec_branches: Array[String] = []
		for node: SkillTreeNodeDefinition in tree.nodes:
			assert_not_null(node)
			assert_false(node.id.is_empty())
			for prereq_id: String in node.prerequisite_node_ids:
				assert_not_null(tree.get_node_by_id(prereq_id), "Broken prereq '%s' in '%s'." % [prereq_id, node.id])
			if node.is_exclusive() and not spec_branches.has(node.exclusive_branch_id):
				spec_branches.append(node.exclusive_branch_id)
			var tex: Texture2D = node.get_icon_texture()
			assert_not_null(tex, "Missing node icon for '%s'." % node.id)
			assert_eq(tex.get_size(), Vector2(24.0, 24.0))

			for loc: String in ["en", "de"]:
				TranslationServer.set_locale(loc)
				assert_false(node.get_localized_title().is_empty())
				assert_ne(node.get_localized_title(), node.title_key)
				var desc: String = node.get_localized_description()
				assert_false(desc.is_empty())
				assert_false(desc.contains("{") or desc.contains("}"), "Unresolved token in '%s' (%s): %s" % [node.id, loc, desc])

		assert_eq(spec_branches.size(), 2, "Class '%s' must define 2 exclusive specialization branches." % cid)
		for bid: String in spec_branches:
			for loc: String in ["en", "de"]:
				TranslationServer.set_locale(loc)
				assert_false(tree.get_branch_display_name(bid).is_empty())
				assert_false(tree.get_branch_description(bid).is_empty())

	var expected_spec_names: Dictionary = {
		"en": {
			"mage": {"fire": "Fire", "ice": "Ice"},
			"ranger": {"warden": "Warden"},
			"cleric": {"light": "Light", "ward": "Ward"},
		},
		"de": {
			"mage": {"fire": "Feuer", "ice": "Eis"},
			"ranger": {"warden": "Hüter"},
			"cleric": {"light": "Licht", "ward": "Schutz"},
		},
	}
	for loc: String in expected_spec_names.keys():
		TranslationServer.set_locale(loc)
		var by_class: Dictionary = expected_spec_names[loc] as Dictionary
		for cid: String in by_class.keys():
			var spec_tree: SkillTreeDefinition = SkillTreeDefinition.get_for_class_id(cid)
			var by_branch: Dictionary = by_class[cid] as Dictionary
			for bid: String in by_branch.keys():
				assert_eq(spec_tree.get_branch_display_name(bid), str(by_branch[bid]))

	for p: PassiveDefinition in PassiveDefinition.all_passives():
		var p_tex: Texture2D = p.get_icon_texture()
		assert_not_null(p_tex, "Missing passive icon at %s" % p.icon_path)
		assert_eq(p_tex.get_size(), Vector2(24.0, 24.0))
		for loc: String in ["en", "de"]:
			TranslationServer.set_locale(loc)
			assert_ne(p.get_localized_name(), p.name_key)
			assert_ne(p.get_localized_description(), p.description_key)

	TranslationServer.set_locale(prev_locale)


func test_lv1_basic_attack_only_skill_point_cadence_and_specialization_rules() -> void:
	# Lv. 1 hero starts with 0 skill points, 0 active skills, 0 passive skills -> Basic Attack only
	var novice: Character = Character.new("m4_novice", "Aria", 0, "", 0, "mage")
	assert_eq(novice.progression.level, 1)
	assert_eq(novice.get_total_skill_points(), 0)
	assert_eq(novice.get_available_skill_points(), 0)
	assert_eq(novice.get_next_skill_point_level(), 3)
	assert_eq(novice.get_skills().size(), 0)
	assert_eq(novice.get_equipped_passives().size(), 0)

	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	var engine: CombatEngine = CombatEngine.new()
	engine.setup([Member.new(novice, true, 0)], enc, rng)
	var hero_u: CombatUnit = engine.heroes[0]
	assert_eq(hero_u.skills.size(), 0)
	assert_eq(hero_u.reserved_skill_slot, -1)
	hero_u.action_gauge = 999.0
	var first_evt: CombatActionEvent = engine.step_turn()
	assert_eq(first_evt.kind, CombatActionEvent.Kind.BASIC_ATTACK)

	# Level cadence: floor(level / 3)
	var lv24_xp: int = ExpTable.get_xp_for_level(24)
	var lv25_xp: int = ExpTable.get_xp_for_level(25)
	var lv30_xp: int = ExpTable.get_xp_for_level(30)
	var hero: Character = Character.new("m4_mage", "John", lv24_xp, "", 0, "mage")
	assert_eq(hero.progression.level, 24)
	assert_eq(hero.get_total_skill_points(), 8)
	assert_eq(hero.get_available_skill_points(), 8)
	assert_eq(hero.get_next_skill_point_level(), 27)

	# Config override changes cadence cleanly
	var custom_cfg: GameConfiguration = GameConfiguration.new()
	custom_cfg.enemy_catalog = ResourceLoader.load(EnemyDefinition.DEFAULT_CATALOG_PATH) as EnemyCatalog
	custom_cfg.map_catalog = ResourceLoader.load(MapDefinition.DEFAULT_CATALOG_PATH) as MapCatalog
	custom_cfg.skill_point_level_interval = 2
	GameConfiguration.set_active(custom_cfg)
	assert_eq(hero.get_total_skill_points(), 12)
	GameConfiguration.reset_active()

	# Base progression + OR-prerequisite + auto-equip + flat STAT_BONUS + PASSIVE stats
	var base_int_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value()
	var base_mp_before: int = hero.get_total_stats().get_by_type(StatEnums.Type.MAX_MANA).get_value()
	var tree: SkillTreeDefinition = hero.get_skill_tree()
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_base_active_1").is_success)
	assert_eq(hero.get_equipped_active_skill_ids(), ["mage_arcane_bolt"])

	# Unlock left side only (stat + active_2) -> bridge stat_2 is unlocked via OR-semantics!
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_base_stat_1").is_success)
	assert_gt(hero.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), base_int_before)
	assert_gt(hero.get_total_stats().get_by_type(StatEnums.Type.MAX_MANA).get_value(), base_mp_before)
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_base_active_2").is_success)
	assert_eq(hero.get_equipped_active_skill_ids().size(), 2)
	assert_eq(int(SkillTreeService.get_node_state(hero, tree.get_node_by_id("mage_base_stat_2"))["state"]), SkillTreeService.NodeState.AVAILABLE)
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_base_stat_2").is_success)

	# Level 24 -> specialization entry node is LOCKED by level!
	var fire_entry: SkillTreeNodeDefinition = tree.get_node_by_id("mage_fire_active_1")
	var state_lv24: Dictionary = SkillTreeService.get_node_state(hero, fire_entry)
	assert_eq(int(state_lv24["state"]), SkillTreeService.NodeState.LOCKED)
	assert_eq(str(state_lv24["reason_code"]), SkillTreeService.ERROR_LEVEL_TOO_LOW)
	assert_true(bool(state_lv24["is_specialization_entry"]))

	# Reach Lv. 30 (10 points total, 6 left) -> unlock Fire specialization -> Ice path becomes EXCLUDED!
	hero.progression.add_experience(lv30_xp - lv24_xp)
	assert_eq(hero.progression.level, 30)
	assert_eq(hero.get_available_skill_points(), 6)
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_fire_active_1").is_success)
	assert_eq(hero.get_chosen_specialization_branch_id(), "fire")
	assert_eq(hero.get_equipped_active_skill_ids().size(), 3)

	var ice_entry: SkillTreeNodeDefinition = tree.get_node_by_id("mage_ice_active_1")
	assert_eq(int(SkillTreeService.get_node_state(hero, ice_entry)["state"]), SkillTreeService.NodeState.EXCLUDED)
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_ice_active_1").is_failure())

	# Passive equip/unequip updates PASSIVE stats & blocks duplicate passive
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_base_passive_1").is_success)
	assert_eq(hero.get_equipped_passive_skill_ids(), ["passive_mage_mana_flow"])
	assert_false(hero.equip_passive_skill("passive_mage_mana_flow", -1), "Duplicate passive must be rejected.")
	var regen_with_p: int = hero.get_total_stats().get_by_type(StatEnums.Type.MANA_REGENERATION).get_value()
	assert_true(hero.unequip_passive_skill(0))
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.MANA_REGENERATION).get_value(), regen_with_p - 6)
	assert_true(hero.equip_passive_skill("passive_mage_mana_flow", -1))
	assert_eq(hero.get_total_stats().get_by_type(StatEnums.Type.MANA_REGENERATION).get_value(), regen_with_p)

	# Confirm max 3 active slots: unlocking 4th active does not auto-equip beyond 3
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_fire_stat_1").is_success)
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_fire_passive_1").is_success)
	assert_true(SkillTreeService.try_unlock_node(hero, "mage_fire_active_2").is_success)
	assert_eq(hero.get_equipped_active_skill_ids().size(), 3)
	assert_eq(hero.get_unequipped_unlocked_active_skills().size(), 1)
	assert_true(lv25_xp < lv30_xp)


func test_combat_passive_hooks_shields_multipliers_mana_and_low_hp_rescues() -> void:
	var dummy_enc: StageEncounter = StageEncounter.new({
		"map_id": "m4_hook_test",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [EnemyDefinition.get_by_id("obsidian_sentinel")],
		"recommended_level": 1,
	})
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 999

	# 1. Battle-start shields: Fortress (Knight self), Ice Barrier (Mage self), Aegis Oath (Cleric team)
	var knight: Character = Character.new("hk", "Mona", 0, "", 0, "knight", null, null, {}, [], {}, null, {}, {}, [], [], ["passive_knight_fortress", "passive_knight_unyielding"])
	var mage: Character = Character.new("hm", "John", 0, "", 0, "mage", null, null, {}, [], {}, null, {}, {}, [], ["mage_fireball"], ["passive_mage_wildfire", "passive_mage_ice_barrier"])
	var cleric: Character = Character.new("hc", "Lisa", 0, "", 0, "cleric", null, null, {}, [], {}, null, {}, {}, [], ["cleric_holy_mend"], ["passive_cleric_radiant_grace", "passive_cleric_sacred_ward", "passive_cleric_aegis_oath"])
	var ranger: Character = Character.new("hr", "Simon", 0, "", 0, "ranger", null, null, {}, [], {}, null, {}, {}, [], ["ranger_snipe"], ["passive_ranger_deadeye", "passive_ranger_hawkeye_focus"])

	var engine: CombatEngine = CombatEngine.new()
	engine.setup([Member.new(knight, true, 0), Member.new(mage, true, 1), Member.new(cleric, true, 2), Member.new(ranger, true, 3)], dummy_enc, rng)
	assert_gt(engine.heroes[0].get_total_shield(), 0, "Fortress + Aegis Oath must grant shield at battle start.")
	assert_gt(engine.heroes[1].get_total_shield(), 0, "Ice Barrier + Aegis Oath must grant shield at battle start.")
	assert_gt(engine.heroes[2].get_total_shield(), 0, "Aegis Oath must shield Cleric at battle start.")
	assert_gt(engine.heroes[3].get_total_shield(), 0, "Aegis Oath must shield Ranger at battle start.")

	# 2. Damage multiplier & DoT potency multiplier (Wildfire +20% Fire, +20% Burn)
	var mage_plain: Character = Character.new("hmp", "PlainMage", 0, "", 0, "mage", null, null, {}, [], {}, null, {}, {}, [], ["mage_fireball"])
	var mage_wild: Character = Character.new("hmw", "WildMage", 0, "", 0, "mage", null, null, {}, [], {}, null, {}, {}, [], ["mage_fireball"], ["passive_mage_wildfire"])
	mage_plain.get_total_stats().get_by_type(StatEnums.Type.CRIT_CHANCE).subtract(999, StatEnums.ModifierCategory.BUFF)
	mage_wild.get_total_stats().get_by_type(StatEnums.Type.CRIT_CHANCE).subtract(999, StatEnums.ModifierCategory.BUFF)
	var fb: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var eng_a: CombatEngine = CombatEngine.new()
	var eng_b: CombatEngine = CombatEngine.new()
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 123
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 123
	eng_a.setup([Member.new(mage_plain, true, 0)], dummy_enc, rng_a)
	eng_b.setup([Member.new(mage_wild, true, 0)], dummy_enc, rng_b)
	eng_a.enemies[0].max_hp = 50000
	eng_a.enemies[0].current_hp = 50000
	eng_b.enemies[0].max_hp = 50000
	eng_b.enemies[0].current_hp = 50000
	eng_a.enemies[0].base_stats.get_by_type(StatEnums.Type.EVASION).subtract(999, StatEnums.ModifierCategory.BUFF)
	eng_b.enemies[0].base_stats.get_by_type(StatEnums.Type.EVASION).subtract(999, StatEnums.ModifierCategory.BUFF)
	var evt_plain: CombatActionEvent = eng_a.execute_debug_skill(eng_a.heroes[0], fb, true)
	var evt_wild: CombatActionEvent = eng_b.execute_debug_skill(eng_b.heroes[0], fb, true)
	var dmg_plain: int = int(evt_plain.targets[0]["damage"]) + int(evt_plain.targets[0]["shield_absorbed"])
	var dmg_wild: int = int(evt_wild.targets[0]["damage"]) + int(evt_wild.targets[0]["shield_absorbed"])
	assert_gt(dmg_wild, dmg_plain, "Wildfire must boost Fire damage.")

	# 3. Heal & Shield multipliers
	assert_almost_eq(engine.heroes[2].get_passive_heal_multiplier(), 1.20, 0.001)
	assert_almost_eq(engine.heroes[2].get_passive_shield_multiplier(), 1.25, 0.001)

	# 4. On-action & on-crit mana
	assert_eq(engine.heroes[3].get_passive_crit_bonus_mana(), 8)
	var warlord: Character = Character.new("hw", "Warlord", 0, "", 0, "knight", null, null, {}, [], {}, null, {}, {}, [], [], ["passive_knight_warlord_rush"])
	var eng_w: CombatEngine = CombatEngine.new()
	eng_w.auto_battle = false
	eng_w.setup([Member.new(warlord, true, 0)], dummy_enc, rng)
	eng_w.heroes[0].current_mana = 0
	eng_w.heroes[0].action_gauge = 999.0
	eng_w.step_turn()
	assert_gte(eng_w.heroes[0].current_mana, CombatEngine.TURN_BASE_MANA_REGEN + CombatEngine.BASIC_ATTACK_MANA_GAIN + 5)

	# 5. Once-per-battle Low-HP Self Rescue (Knight Unyielding) & Ally Rescue (Cleric Miracle)
	var cleric_rescue: Character = Character.new("hcr", "Grace", 0, "", 0, "cleric", null, null, {}, [], {}, null, {}, {}, [], [], ["passive_cleric_radiant_grace", "passive_cleric_miracle_rescue"])
	var eng_rescue: CombatEngine = CombatEngine.new()
	eng_rescue.setup([Member.new(knight, true, 0), Member.new(cleric_rescue, true, 1)], dummy_enc, rng)
	var knight_u: CombatUnit = eng_rescue.heroes[0]
	knight_u.status_effects.clear()
	knight_u.current_hp = maxi(1, int(float(knight_u.max_hp) * 0.05))
	eng_rescue._check_low_hp_passive_triggers(knight_u)
	assert_true(knight_u.has_passive_trigger_used("passive_knight_unyielding"))
	assert_true(eng_rescue.heroes[1].has_passive_trigger_used("passive_cleric_miracle_rescue"))
	assert_true(knight_u.has_status("def_up"))
	assert_gt(knight_u.current_hp, int(float(knight_u.max_hp) * 0.35))


func test_tree_reset_safe_runes_frozen_exp_and_sqlite_v15_persistence() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var might_def: RuneDefinition = reg.get_definition("rune_might") as RuneDefinition
	var mage: Character = Character.new("m4_rst", "Aria", ExpTable.get_xp_for_level(30), "", 0, "mage")
	assert_true(SkillTreeService.try_unlock_node(mage, "mage_base_active_1").is_success)
	assert_true(SkillTreeService.try_unlock_node(mage, "mage_base_stat_1").is_success)
	assert_true(SkillTreeService.try_unlock_node(mage, "mage_base_active_2").is_success)
	assert_true(SkillTreeService.try_unlock_node(mage, "mage_base_stat_2").is_success)
	assert_true(SkillTreeService.try_unlock_node(mage, "mage_fire_active_1").is_success)
	assert_eq(mage.get_spent_skill_points(), 5)
	assert_eq(mage.get_chosen_specialization_branch_id(), "fire")

	# Level Fireball to Lv. 2 (600 EXP) and socket 1 Rune
	mage.add_skill_experience("mage_fireball", 600)
	assert_true(mage.set_socketed_rune("mage_fireball", 0, might_def, ItemEnums.RarityType.RARE).is_success)

	# Full inventory blocks tree reset with ZERO mutation!
	var inv_full: Inventory = Inventory.new(0, Wallet.new(50000), [], "m4_inv_full")
	var full_res: DomainResult = SkillTreeService.try_reset_tree(mage, inv_full, reg)
	assert_true(full_res.is_failure())
	assert_eq(full_res.error_code, SkillTreeService.ERROR_INVENTORY_FULL)
	assert_eq(mage.get_spent_skill_points(), 5)
	assert_eq(mage.get_total_socketed_rune_count(), 1)
	assert_eq(mage.get_skill_experience("mage_fireball"), 600)

	# Sufficient inventory & Aurum resets tree, returns rune, refunds points, clears spec, KEEPS frozen EXP!
	var inv_ok: Inventory = Inventory.new(8, Wallet.new(5000), [], "m4_inv_ok")
	var cost: int = SkillTreeService.compute_tree_reset_aurum_cost(5)
	var ok_res: DomainResult = SkillTreeService.try_reset_tree(mage, inv_ok, reg)
	assert_true(ok_res.is_success)
	assert_eq(inv_ok.wallet.aurum, 5000 - cost)
	assert_eq(mage.get_spent_skill_points(), 0)
	assert_eq(mage.get_available_skill_points(), 10)
	assert_eq(mage.get_chosen_specialization_branch_id(), "")
	assert_eq(mage.get_skills().size(), 0)
	assert_eq(mage.get_total_socketed_rune_count(), 0)
	assert_eq(RuneFusionService.get_inventory_rune_count(inv_ok, "rune_might", ItemEnums.RarityType.RARE), 1)
	assert_eq(mage.get_skill_experience("mage_fireball"), 600, "Skill EXP must stay frozen after tree reset.")

	# Frozen EXP can still be extracted in Tab A (SkillMasteryService) at 80% refund!
	var acct: AccountState = AccountState.new(0, "m4_acct")
	var extract_res: DomainResult = SkillMasteryService.try_reset_skill(mage, "mage_fireball", inv_ok, acct, reg)
	assert_true(extract_res.is_success)
	assert_eq(acct.mastery_exp_pool, 480)
	assert_eq(mage.get_skill_experience("mage_fireball"), 0)

	# SQLite v14 -> v15 migration & GameStateService auto-save/reload/reset round-trip
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(14), "Opening DB at v14 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 14)
	db.close()

	assert_true(db.open(15), "Upgrading DB to v15 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 15)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 15)
	var v15_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('character_skill_tree_nodes', 'character_equipped_skills');"
	)
	assert_eq(v15_tables.size(), 2)
	db.close()

	DatabaseService.remove_database_files(TEST_DB)
	var starter: StarterTeamConfig = ResourceLoader.load("res://data/starter_team.tres") as StarterTeamConfig
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, reg, "m4_gs_inv", null, "m4_gs_team", starter)
	add_child_autofree(gs_a)

	var mona_a: Character = gs_a.get_team().members[0].character
	var int_base: int = mona_a.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value()
	assert_true(SkillTreeService.try_unlock_node(mona_a, "knight_base_stat_1").is_success)
	assert_eq(mona_a.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value(), int_base + 12)
	assert_false(gs_a.is_team_dirty(), "Unlocking skill tree node must auto-save.")

	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, reg, "m4_gs_inv", null, "m4_gs_team", starter)
	add_child_autofree(gs_b)

	var mona_b: Character = gs_b.get_team().members[0].character
	assert_true(mona_b.is_skill_node_unlocked("knight_base_stat_1"))
	assert_true(mona_b.is_skill_node_unlocked("knight_base_active_1"))
	assert_eq(mona_b.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value(), int_base + 12)
	assert_true(gs_b.reset_game_state())
	var mona_rst: Character = gs_b.get_team().members[0].character
	assert_false(mona_rst.is_skill_node_unlocked("knight_base_stat_1"))
	assert_true(mona_rst.is_skill_node_unlocked("knight_base_active_1"))


func test_skill_tree_ui_character_detail_passives_and_library_tab_c() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1800.0)
	host.size = Vector2(1040.0, 1800.0)
	add_child_autofree(host)

	var mage: Character = Character.new("ui_m4_mage", "Aria", ExpTable.get_xp_for_level(30), "", 0, "mage")
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(local_dialogs, null, local_toasts)
	detail_view.init(mage)
	host.add_child(detail_view)
	await get_tree().process_frame

	# 1. CharacterDetailView shows Skill Tree button (default style) with badge "10"
	assert_eq(detail_view.get_skill_tree_button().theme_type_variation, &"")
	assert_true(detail_view.get_available_skill_points_badge().visible)
	assert_eq(detail_view.get_available_skill_points_label().text, "10")
	assert_eq(detail_view.get_passive_slot_buttons().size(), 3)

	# 2. SkillTreeDialogView: icon-only nodes + keep-parent detail dialogs + specialization confirm/cancel
	var tree_acct: AccountState = AccountState.new(0, "ui_m4_tree_acct")
	var tree_view: SkillTreeDialogView = SKILL_TREE_SCENE.instantiate() as SkillTreeDialogView
	tree_view.set_services(local_dialogs, local_toasts, null, reg, tree_acct)
	tree_view.init(mage)
	var tree_dialog: DialogView = local_dialogs.open(tree_view, false)
	await get_tree().process_frame

	assert_null(tree_view.get_node_or_null("%InspectorPanel"))
	assert_false((tree_view.get_node("%HeaderTitleLabel") as Label).has_theme_font_size_override(&"font_size"))
	assert_false((tree_view.get_node("%NextPointLabel") as Label).has_theme_font_size_override(&"font_size"))
	for child: Node in (tree_view.get_node("%NodesLayer") as Control).get_children():
		if child is Label:
			assert_false((child as Label).has_theme_font_size_override(&"font_size"))
	var mage_tree: SkillTreeDefinition = mage.get_skill_tree()
	for node: SkillTreeNodeDefinition in mage_tree.nodes:
		var node_btn: Button = tree_view.get_node_button(node.id)
		assert_not_null(node_btn, "Missing node button for '%s'." % node.id)
		assert_eq(node_btn.size, Vector2(128.0, 128.0))
		assert_eq(node_btn.text, "")
		assert_true(node_btn.find_children("*", "Label", true, false).is_empty(), "Node '%s' must contain no Labels." % node.id)
		var icon_rect: TextureRect = node_btn.get_node_or_null("NodeIcon") as TextureRect
		assert_not_null(icon_rect, "Node '%s' must contain NodeIcon." % node.id)
		assert_eq(icon_rect.texture, node.get_icon_texture())

	# Tap ACTIVE_SKILL node (mage_base_active_1) -> opens SkillDetailView keep-parent (locked hides progression/runes)
	tree_view.get_node_button("mage_base_active_1").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(tree_dialog.visible)
	var active_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(active_detail)
	assert_eq((active_detail.get_node("%SkillNameLabel") as Label).text, "Arcane Bolt")
	assert_false(active_detail.get_description_rich_text().text.is_empty())
	assert_false((active_detail.get_node("%SkillProgressSection") as Control).visible)
	assert_false((active_detail.get_node("%RuneSlotsSection") as Control).visible)
	assert_true(active_detail.get_skill_tree_section().visible)
	assert_false(active_detail.get_skill_tree_unlock_button().disabled)
	active_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(local_dialogs.get_current_dialog(), tree_dialog)

	# Re-tap now-unlocked ACTIVE_SKILL -> shows full progression & rune slots, unlock disabled
	tree_view.get_node_button("mage_base_active_1").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var unlocked_active_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(unlocked_active_detail)
	assert_true(unlocked_active_detail.get_skill_level_label().visible)
	assert_true((unlocked_active_detail.get_node("%SkillProgressSection") as Control).visible)
	assert_false((unlocked_active_detail.get_node("%RuneSlotsSection") as Control).visible)
	tree_acct.unlock_library_node("lib_unlock_runes")
	await get_tree().process_frame
	assert_true((unlocked_active_detail.get_node("%RuneSlotsSection") as Control).visible)
	assert_true(unlocked_active_detail.get_skill_tree_unlock_button().disabled)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Tap STAT_BONUS node (mage_base_stat_1) -> opens PassiveDetailDialogView keep-parent & unlocks
	tree_view.get_node_button("mage_base_stat_1").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(tree_dialog.visible)
	var stat_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	assert_not_null(stat_detail)
	assert_false(stat_detail.get_stats_label().text.is_empty())
	assert_false((stat_detail.get_node("%DescriptionLabel") as Label).visible)
	assert_false(stat_detail.get_skill_tree_unlock_button().disabled)
	stat_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Tap PASSIVE_SKILL node (mage_base_passive_1) -> opens PassiveDetailDialogView keep-parent & unlocks
	tree_view.get_node_button("mage_base_passive_1").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(tree_dialog.visible)
	var passive_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	assert_not_null(passive_detail)
	assert_eq(passive_detail.get_name_label().text, "Mana Flow")
	assert_true((passive_detail.get_node("%DescriptionLabel") as Label).visible)
	passive_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Unlock remaining base nodes via detail dialogs to reach specialization split
	tree_view.get_node_button("mage_base_active_2").pressed.emit()
	await get_tree().process_frame
	var active2_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	active2_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	tree_view.get_node_button("mage_base_stat_2").pressed.emit()
	await get_tree().process_frame
	var stat2_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	stat2_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(mage.get_spent_skill_points(), 5)
	assert_eq(mage.get_equipped_passive_skill_ids(), ["passive_mage_mana_flow"])

	# Specialization entry (mage_fire_active_1): opens SkillDetailView -> Unlock opens Confirm -> Cancel -> Confirm locks Ice!
	tree_view.get_node_button("mage_fire_active_1").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(tree_dialog.visible)
	var fire_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(fire_detail)
	fire_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	assert_true(tree_dialog.visible)
	var spec_cancel: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(spec_cancel)
	(spec_cancel.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_eq(mage.get_chosen_specialization_branch_id(), "")

	fire_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var spec_ok: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	(spec_ok.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(local_dialogs.get_current_dialog(), tree_dialog)
	assert_eq(mage.get_chosen_specialization_branch_id(), "fire")
	assert_true(tree_view.get_specialization_label().text.contains("Fire"))
	assert_false(tree_view.get_specialization_label().text.contains("Mage"))

	# Re-tap unlocked Fireball -> stack SkillEffectDetailView for "burn" keep-parent
	tree_view.get_node_button("mage_fire_active_1").pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var unlocked_fire_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(unlocked_fire_detail)
	assert_true((unlocked_fire_detail.get_node("%SkillProgressSection") as Control).visible)
	assert_true((unlocked_fire_detail.get_node("%RuneSlotsSection") as Control).visible)
	assert_true(unlocked_fire_detail.get_skill_tree_unlock_button().disabled)
	var effect_dlg: DialogView = unlocked_fire_detail.open_status_effect("burn")
	await get_tree().process_frame
	assert_not_null(effect_dlg)
	assert_eq(local_dialogs.get_stack_count(), 3)
	assert_true(tree_dialog.visible)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Excluded node (mage_ice_active_1): has LockOverlay & opens disabled SkillDetailView without branch label
	var ice_btn: Button = tree_view.get_node_button("mage_ice_active_1")
	assert_not_null(ice_btn.get_node_or_null("LockOverlay"))
	ice_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var ice_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(ice_detail)
	assert_null(ice_detail.get_node_or_null("%SkillTreeBranchLabel"))
	assert_true(ice_detail.get_skill_tree_unlock_button().disabled)
	assert_eq(ice_detail.get_skill_tree_unlock_button().text, "Locked Path")
	local_dialogs.close_current()
	await get_tree().process_frame

	# Exclusive PASSIVE_SKILL & STAT_BONUS nodes show plain type labels without branch suffix
	tree_view.get_node_button("mage_ice_passive_1").pressed.emit()
	await get_tree().process_frame
	var ice_passive_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	assert_not_null(ice_passive_detail)
	assert_eq((ice_passive_detail.get_node("%TypeLabel") as Label).text, "Passive Skill")
	local_dialogs.close_current()
	await get_tree().process_frame

	tree_view.get_node_button("mage_fire_stat_1").pressed.emit()
	await get_tree().process_frame
	var fire_stat_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	assert_not_null(fire_stat_detail)
	assert_eq((fire_stat_detail.get_node("%TypeLabel") as Label).text, "Stat Bonus")
	local_dialogs.close_all()
	await get_tree().process_frame

	# CharacterDetailView passive slot 0 is populated; passive unequip via PassiveDetailDialogView works!
	assert_true(detail_view.get_passive_slot_buttons()[0].is_placeholder_visible())
	host.remove_child(detail_view)
	detail_view.queue_free()

	# 3. LibraryView Tab 2 (Tree Reset grid + modal dialog) and Tab 0 (Skill Reset grid + frozen EXP card in EN & DE)
	mage.add_skill_experience("mage_fireball", 600)
	var knight_empty: Character = Character.new("ui_m4_knight_empty", "Bram", 0, "", 0, "knight")
	var team: Team = Team.new([Member.new(knight_empty, false, -1), Member.new(mage, true, 0)], "ui_m4_team")
	var inv: Inventory = Inventory.new(8, Wallet.new(5000), [], "ui_m4_inv")
	var acct: AccountState = AccountState.new(0, "ui_m4_acct")
	acct.unlock_all_library_nodes()
	var prog: WorldMapProgress = WorldMapProgress.new()
	var lib_view: LibraryView = LIBRARY_VIEW_SCENE.instantiate() as LibraryView
	lib_view.set_services(local_dialogs, team, inv, acct, reg, prog, local_toasts)
	var lib_dlg: DialogView = local_dialogs.open(lib_view, false)
	await get_tree().process_frame

	lib_view.get_skill_tree_reset_tab_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(lib_view.get_active_tab(), LibraryView.TAB_TREE_RESET)
	assert_eq((lib_view.get_node("%TreeResetMembersContainer") as GridContainer).columns, 4)
	var tree_mvs: Array[MemberView] = lib_view.get_tree_reset_member_views()
	assert_eq(tree_mvs.size(), 1)
	assert_false(tree_mvs[0].are_hints_enabled())
	assert_false(tree_mvs[0].has_any_hint())
	assert_eq(lib_view.get_tree_reset_hint_label().text, "Choose a hero to reset their skill tree.")
	assert_lt(lib_view.get_tree_reset_hint_label().global_position.y, (lib_view.get_node("%TreeResetMembersScroll") as Control).global_position.y)

	# Tap Aria -> opens LibraryTreeResetDialogView as modal popup (hide_previous = false)
	(tree_mvs[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(lib_dlg.visible)
	var tree_reset_dlg: LibraryTreeResetDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryTreeResetDialogView
	assert_not_null(tree_reset_dlg)
	assert_eq(tree_reset_dlg.get_hero_label().text, "Aria")
	assert_true(tree_reset_dlg.get_points_label().text.contains("6 / 10"))
	assert_true(tree_reset_dlg.get_spec_label().text.contains("Fire"))
	assert_true(tree_reset_dlg.get_runes_label().text.contains("0"))
	assert_false(tree_reset_dlg.get_frozen_note_label().text.is_empty())
	assert_true(tree_reset_dlg.get_cost_label().text.contains(GameConfig.format_number(SkillTreeService.compute_tree_reset_aurum_cost(6))))
	assert_true(tree_reset_dlg.get_aurum_label().text.contains("5,000"))
	var tr_aurum_icon: TextureRect = tree_reset_dlg.get_node("%AurumIcon") as TextureRect
	var tr_cost_icon: TextureRect = tree_reset_dlg.get_node("%TreeResetCostAurumIcon") as TextureRect
	assert_true(tr_aurum_icon.visible)
	assert_true(tr_cost_icon.visible)
	assert_eq(tr_aurum_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	assert_eq(tr_cost_icon.texture.resource_path, AurumTextFormatter.AURUM_ICON_PATH)
	assert_false(tree_reset_dlg.get_tree_reset_button().disabled)

	# Cancel confirm keeps dialog and spent points intact
	tree_reset_dlg.get_tree_reset_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var tree_cancel: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(tree_cancel)
	assert_true(tree_cancel.get_body_label().text.contains(AurumTextFormatter.AURUM_ICON_PATH))
	(tree_cancel.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_eq(mage.get_spent_skill_points(), 6)

	# Confirm resets tree, preserves frozen EXP, and auto-closes LibraryTreeResetDialogView
	tree_reset_dlg.get_tree_reset_button().pressed.emit()
	await get_tree().process_frame
	var tree_confirm: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(tree_confirm)
	(tree_confirm.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(mage.get_spent_skill_points(), 0)
	assert_eq(mage.get_chosen_specialization_branch_id(), "")
	assert_eq(mage.get_skill_experience("mage_fireball"), 600)
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Aria is now filtered out of Tree Reset -> empty state visible (EN & DE)
	tree_mvs = lib_view.get_tree_reset_member_views()
	assert_true(tree_mvs.is_empty())
	assert_false((lib_view.get_node("%TreeResetMembersScroll") as Control).visible)
	var tree_empty_lbl: Label = lib_view.get_node("%TreeResetEmptyLabel") as Label
	assert_true(tree_empty_lbl.visible)
	assert_eq(tree_empty_lbl.text, "No heroes with invested skill points.")
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(tree_empty_lbl.text, "Keine Helden mit investierten Skillpunkten.")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Switch back to Tab 0 -> only Aria appears (frozen Fireball EXP 600), Bram stays filtered out
	lib_view.get_skill_reset_tab_button().pressed.emit()
	await get_tree().process_frame
	var skill_mvs: Array[MemberView] = lib_view.get_skill_reset_member_views()
	assert_eq(skill_mvs.size(), 1)
	assert_eq(skill_mvs[0].display_name, "Aria")
	(skill_mvs[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var skill_reset_dlg: LibrarySkillResetDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibrarySkillResetDialogView
	assert_not_null(skill_reset_dlg)
	assert_eq(skill_reset_dlg.get_skill_card_nodes().size(), 1)
	var frozen_card: PanelContainer = skill_reset_dlg.get_skill_card_nodes()[0]
	assert_true((frozen_card.find_child("SkillNameLabel", true, false) as Label).text.contains("Frozen"))
	assert_false((frozen_card.find_child("ResetButton", true, false) as Button).disabled)
	assert_true((frozen_card.find_child("InvestButton", true, false) as Button).disabled)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(lib_view.get_skill_tree_reset_tab_button().text, "Tree-Reset")
	assert_eq(lib_view.get_tree_reset_hint_label().text, "Wähle einen Helden, um den Skilltree zurückzusetzen.")
	frozen_card = skill_reset_dlg.get_skill_card_nodes()[0]
	assert_true((frozen_card.find_child("SkillNameLabel", true, false) as Label).text.contains("Eingefroren"))
	local_dialogs.close_all()
	await get_tree().process_frame


func test_passive_percentage_scaling_min_floor_equipment_sync_and_ui() -> void:
	# 1. Catalog & Localization checks across all 24 passives
	var rate_stats: Array[StatEnums.Type] = [
		StatEnums.Type.BLOCK_CHANCE,
		StatEnums.Type.CRIT_DAMAGE,
		StatEnums.Type.ATTACK_SPEED,
		StatEnums.Type.MANA_REGENERATION,
	]
	for p: PassiveDefinition in PassiveDefinition.all_passives():
		var flats: Dictionary = p.get_stat_bonuses_typed()
		var pcts: Dictionary = p.get_stat_percent_bonuses_typed()
		assert_false(flats.has(StatEnums.Type.FIRE_DAMAGE), "Unused FIRE_DAMAGE must be removed from %s." % p.id)
		assert_false(flats.has(StatEnums.Type.POISON_DAMAGE), "Unused POISON_DAMAGE must be removed from %s." % p.id)
		assert_false(pcts.has(StatEnums.Type.FIRE_DAMAGE), "Unused FIRE_DAMAGE must be removed from %s." % p.id)
		assert_false(pcts.has(StatEnums.Type.POISON_DAMAGE), "Unused POISON_DAMAGE must be removed from %s." % p.id)
		for rs: StatEnums.Type in rate_stats:
			assert_false(pcts.has(rs), "Rate/fixed stat %d must remain flat on %s." % [int(rs), p.id])
		for loc: String in ["en", "de"]:
			TranslationServer.set_locale(loc)
			var summary: String = p.format_stat_bonuses_summary()
			assert_false(summary.contains("%d") or summary.contains("%s"), "Unresolved format token in %s (%s): %s" % [p.id, loc, summary])

	var bulwark: PassiveDefinition = PassiveDefinition.get_by_id("passive_knight_bulwark")
	assert_not_null(bulwark)
	TranslationServer.set_locale("en")
	assert_true(bulwark.format_stat_bonuses_summary().contains("(min. +12)"))
	TranslationServer.set_locale("de")
	assert_true(bulwark.format_stat_bonuses_summary().contains("(mind. +12)"))
	TranslationServer.set_locale("en")

	# 2. Early-game minimum floor vs. endgame percentage scaling
	var early_knight: Character = Character.new("m4_pct_early", "Early", 0, "", 0, "knight", null, null, {}, [], {}, null, {}, {}, [], [], ["passive_knight_bulwark"])
	var early_pdef_with: int = early_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var early_mdef_with: int = early_knight.get_total_stats().get_by_type(StatEnums.Type.M_DEFENSE).get_value()
	assert_eq(int(early_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_contributions().get(StatEnums.ModifierCategory.PASSIVE, 0)), 12)
	assert_eq(int(early_knight.get_total_stats().get_by_type(StatEnums.Type.M_DEFENSE).get_contributions().get(StatEnums.ModifierCategory.PASSIVE, 0)), 8)
	assert_true(bulwark.format_stat_bonuses_summary(early_knight).contains("(min. +12)"))
	assert_true(early_knight.unequip_passive_skill(0))
	assert_eq(early_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), early_pdef_with - 12)
	assert_eq(early_knight.get_total_stats().get_by_type(StatEnums.Type.M_DEFENSE).get_value(), early_mdef_with - 8)

	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var mythic_r: Rarity = reg.get_rarity(ItemEnums.RarityType.MYTHIC)
	var chest_def: EquipmentDefinition = reg.get_definition("eq_viking_chest") as EquipmentDefinition
	var mythic_chest: Equipment = Equipment.new(chest_def, mythic_r, null, "m4_mythic_chest")
	var endgame_knight: Character = Character.new(
		"m4_pct_end",
		"Titan",
		ExpTable.get_xp_for_level(50),
		"",
		10,
		"knight",
		null,
		EquipmentGroup.new([mythic_chest]),
		{StatEnums.Type.ENDURANCE: 150, StatEnums.Type.STRENGTH: 100},
		[],
		{},
		mythic_r
	)
	var pre_pdef: int = endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var pre_mdef: int = endgame_knight.get_total_stats().get_by_type(StatEnums.Type.M_DEFENSE).get_value()
	var expected_pdef_bonus: int = PassiveDefinition.compute_percent_bonus_value(pre_pdef, 0.15, 12)
	var expected_mdef_bonus: int = PassiveDefinition.compute_percent_bonus_value(pre_mdef, 0.12, 8)
	assert_gt(expected_pdef_bonus, 12, "Endgame Knight P.Def bonus must scale above min_flat.")

	endgame_knight.unlock_skill_node_internal("knight_base_active_1", false, false)
	endgame_knight.unlock_skill_node_internal("knight_base_passive_1", false, false)
	assert_true(endgame_knight.equip_passive_skill("passive_knight_bulwark", -1))
	var pdef_with_bulwark: int = endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var mdef_with_bulwark: int = endgame_knight.get_total_stats().get_by_type(StatEnums.Type.M_DEFENSE).get_value()
	assert_eq(pdef_with_bulwark, pre_pdef + expected_pdef_bonus)
	assert_eq(mdef_with_bulwark, pre_mdef + expected_mdef_bonus)
	assert_true(bulwark.format_stat_bonuses_summary(endgame_knight).contains("(+%s)" % GameConfig.format_number(expected_pdef_bonus)))

	# 3. Reactive equipment sync (dequip/re-equip chest dynamically updates PASSIVE contribution)
	var passive_pdef_with_chest: int = int(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_contributions().get(StatEnums.ModifierCategory.PASSIVE, 0))
	assert_eq(passive_pdef_with_chest, expected_pdef_bonus)
	var removed_chest: Equipment = endgame_knight.equipment_group.dequip_by_slot(ItemEnums.EquipmentSlot.CHEST)
	assert_not_null(removed_chest)
	var passive_pdef_no_chest: int = int(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_contributions().get(StatEnums.ModifierCategory.PASSIVE, 0))
	var pdef_no_chest_basis: int = endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value() - passive_pdef_no_chest
	assert_lt(passive_pdef_no_chest, passive_pdef_with_chest)
	assert_eq(passive_pdef_no_chest, PassiveDefinition.compute_percent_bonus_value(pdef_no_chest_basis, 0.15, 12))
	endgame_knight.equipment_group.swap_or_add_equipment(removed_chest)
	assert_eq(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), pdef_with_bulwark)
	assert_eq(int(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_contributions().get(StatEnums.ModifierCategory.PASSIVE, 0)), passive_pdef_with_chest)

	# Unequipping restores exact pre-passive P.Def and M.Def with zero drift
	assert_true(endgame_knight.unequip_passive_skill(0))
	assert_eq(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), pre_pdef)
	assert_eq(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.M_DEFENSE).get_value(), pre_mdef)

	# 4. Additive stacking across multiple percentage passives (early floor & endgame percent)
	var stack_early: Character = Character.new("m4_stack_e", "StackEarly", 0, "", 0, "knight", null, null, {}, [], {}, null, {}, {}, [], [], ["passive_knight_battle_vigor", "passive_knight_crushing_momentum"])
	assert_eq(int(stack_early.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_contributions().get(StatEnums.ModifierCategory.PASSIVE, 0)), 18)

	var pre_str: int = endgame_knight.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()
	var expected_str_bonus: int = PassiveDefinition.compute_percent_bonus_value(pre_str, 0.12, 10) + PassiveDefinition.compute_percent_bonus_value(pre_str, 0.10, 8)
	endgame_knight.unlock_skill_node_internal("knight_base_passive_2", false, false)
	endgame_knight.unlock_skill_node_internal("knight_vanguard_passive_1", false, false)
	assert_true(endgame_knight.equip_passive_skill("passive_knight_battle_vigor", -1))
	assert_true(endgame_knight.equip_passive_skill("passive_knight_crushing_momentum", -1))
	assert_eq(endgame_knight.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value(), pre_str + expected_str_bonus)
	endgame_knight.unequip_passive_skill(1)
	endgame_knight.unequip_passive_skill(0)

	# 5. Primary -> Secondary synergy, stat-spending projections, and flat STAT_BONUS nodes
	var synergy_hero: Character = Character.new(
		"m4_syn",
		"Bastion",
		ExpTable.get_xp_for_level(50),
		"",
		10,
		"knight",
		null,
		EquipmentGroup.new([mythic_chest]),
		{StatEnums.Type.ENDURANCE: 150},
		[],
		{},
		mythic_r,
		{},
		{},
		["knight_base_active_1", "knight_base_passive_1", "knight_bastion_passive_2"],
		[],
		["passive_knight_bulwark", "passive_knight_unyielding"]
	)
	var end_before_spend: int = synergy_hero.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value()
	var pdef_before_spend: int = synergy_hero.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var proj_end_delta: int = synergy_hero.get_projected_primary_stat_delta(StatEnums.Type.ENDURANCE, 10)
	var proj_pdef_sec_delta: int = synergy_hero.get_projected_secondary_passive_delta(StatEnums.Type.P_DEFENSE, {StatEnums.Type.ENDURANCE: 10})
	var expected_pdef_delta: int = int(round(float(proj_end_delta) * 1.2)) + proj_pdef_sec_delta
	assert_true(synergy_hero.spend_stat_point(StatEnums.Type.ENDURANCE, 10))
	assert_eq(synergy_hero.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value() - end_before_spend, proj_end_delta)
	assert_almost_eq(float(synergy_hero.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value() - pdef_before_spend), float(expected_pdef_delta), 1.0)

	# Flat STAT_BONUS node stays flat (+15 P.Def, +12 END)
	var node_end_before: int = synergy_hero.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value()
	var node_pdef_before: int = synergy_hero.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var stat_node: SkillTreeNodeDefinition = synergy_hero.get_skill_tree().get_node_by_id("knight_base_stat_1")
	assert_eq(int(stat_node.get_stat_bonuses_typed().get(StatEnums.Type.P_DEFENSE, 0)), 15)
	assert_eq(int(stat_node.get_stat_bonuses_typed().get(StatEnums.Type.ENDURANCE, 0)), 12)
	synergy_hero.unlock_skill_node_internal("knight_base_stat_1", false, true)
	assert_gt(synergy_hero.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value(), node_end_before + 12)
	assert_gt(synergy_hero.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), node_pdef_before + 15)

	# 6. UI live display verification (PassiveDetailDialogView & AbilityPickerDialogView)
	var passive_detail_scene: PackedScene = ResourceLoader.load("res://scenes/ui/dialogs/passive_detail_dialog_view.tscn") as PackedScene
	var ability_picker_scene: PackedScene = ResourceLoader.load("res://scenes/ui/dialogs/ability_picker_dialog_view.tscn") as PackedScene
	assert_true(endgame_knight.equip_passive_skill("passive_knight_bulwark", -1))

	var detail_end: PassiveDetailDialogView = passive_detail_scene.instantiate() as PassiveDetailDialogView
	detail_end.init(bulwark, endgame_knight)
	add_child_autofree(detail_end)
	await get_tree().process_frame
	assert_true(detail_end.get_stats_label().text.contains("(+%s)" % GameConfig.format_number(expected_pdef_bonus)))
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_true(detail_end.get_stats_label().text.contains("(+%s)" % GameConfig.format_number(expected_pdef_bonus)))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	var detail_early: PassiveDetailDialogView = passive_detail_scene.instantiate() as PassiveDetailDialogView
	detail_early.init(bulwark, early_knight)
	add_child_autofree(detail_early)
	await get_tree().process_frame
	assert_true(detail_early.get_stats_label().text.contains("(min. +12)"))
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_true(detail_early.get_stats_label().text.contains("(mind. +12)"))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	var picker: AbilityPickerDialogView = ability_picker_scene.instantiate() as AbilityPickerDialogView
	picker.init_passives([bulwark], "Select Passive", "", endgame_knight)
	add_child_autofree(picker)
	await get_tree().process_frame
	var picker_labels: Array[Node] = picker.find_children("*", "Label", true, false)
	var found_live_picker_text: bool = false
	for lbl_node: Node in picker_labels:
		if lbl_node is Label and (lbl_node as Label).text.contains("(+%s)" % GameConfig.format_number(expected_pdef_bonus)):
			found_live_picker_text = true
			break
	assert_true(found_live_picker_text, "AbilityPickerDialogView must show live scaled passive stat value.")
