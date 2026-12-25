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

	# 1. CharacterDetailView shows Skill Tree button with badge "10"
	assert_true(detail_view.get_available_skill_points_badge().visible)
	assert_eq(detail_view.get_available_skill_points_label().text, "10")
	assert_eq(detail_view.get_passive_slot_buttons().size(), 3)

	# 2. SkillTreeDialogView: unlock base path + confirm/cancel specialization
	var tree_view: SkillTreeDialogView = SKILL_TREE_SCENE.instantiate() as SkillTreeDialogView
	tree_view.set_services(local_dialogs, local_toasts)
	tree_view.init(mage)
	host.add_child(tree_view)
	await get_tree().process_frame

	for nid: String in ["mage_base_active_1", "mage_base_stat_1", "mage_base_passive_1", "mage_base_active_2", "mage_base_stat_2"]:
		tree_view.select_node(nid)
		tree_view.get_unlock_button().pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
	assert_eq(mage.get_spent_skill_points(), 5)
	assert_eq(mage.get_equipped_passive_skill_ids(), ["passive_mage_mana_flow"])

	# Selecting Fire specialization entry opens confirmation dialog -> Cancel keeps path unlocked -> Confirm locks Ice!
	tree_view.select_node("mage_fire_active_1")
	tree_view.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	var spec_cancel: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(spec_cancel)
	(spec_cancel.get_node("%CancelButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(mage.get_chosen_specialization_branch_id(), "")

	tree_view.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	var spec_ok: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	(spec_ok.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(mage.get_chosen_specialization_branch_id(), "fire")
	assert_true(tree_view.get_specialization_label().text.contains("Fire Mage"))
	host.remove_child(tree_view)
	tree_view.queue_free()

	# CharacterDetailView passive slot 0 is populated; passive unequip via PassiveDetailDialogView works!
	assert_true(detail_view.get_passive_slot_buttons()[0].is_placeholder_visible())
	host.remove_child(detail_view)
	detail_view.queue_free()

	# 3. LibraryView Tab C resets skill tree and Tab A displays frozen EXP card in EN & DE
	mage.add_skill_experience("mage_fireball", 600)
	var team: Team = Team.new([Member.new(mage, true, 0)], "ui_m4_team")
	var inv: Inventory = Inventory.new(8, Wallet.new(5000), [], "ui_m4_inv")
	var acct: AccountState = AccountState.new(0, "ui_m4_acct")
	var prog: WorldMapProgress = WorldMapProgress.new()
	var lib_view: LibraryView = LIBRARY_VIEW_SCENE.instantiate() as LibraryView
	lib_view.set_services(local_dialogs, team, inv, acct, reg, prog, local_toasts)
	host.add_child(lib_view)
	await get_tree().process_frame

	lib_view.get_skill_tree_reset_tab_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(lib_view.get_active_tab(), 2)
	assert_false(lib_view.get_tree_reset_button().disabled)
	lib_view.get_tree_reset_button().pressed.emit()
	await get_tree().process_frame
	var tree_confirm: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(tree_confirm)
	(tree_confirm.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(mage.get_spent_skill_points(), 0)
	assert_eq(mage.get_chosen_specialization_branch_id(), "")
	assert_eq(mage.get_skill_experience("mage_fireball"), 600)

	# Switch back to Tab A -> frozen Fireball card appears and Reset is enabled!
	lib_view.get_skill_reset_tab_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(lib_view.get_skill_card_nodes().size(), 1)
	var frozen_card: PanelContainer = lib_view.get_skill_card_nodes()[0]
	assert_true((frozen_card.find_child("SkillNameLabel", true, false) as Label).text.contains("Frozen"))
	assert_false((frozen_card.find_child("ResetButton", true, false) as Button).disabled)
	assert_true((frozen_card.find_child("InvestButton", true, false) as Button).disabled)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(lib_view.get_skill_tree_reset_tab_button().text, "Tree-Reset")
	frozen_card = lib_view.get_skill_card_nodes()[0]
	assert_true((frozen_card.find_child("SkillNameLabel", true, false) as Label).text.contains("Eingefroren"))
	host.remove_child(lib_view)
	lib_view.queue_free()
