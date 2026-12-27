extends GutTest

## Unit & integration tests for Milestone 1: Skill EXP & Level Progression (Lv. 1-10),
## diminishing returns, offline AFK skill EXP, combat/description scaling, SQLite v11->v12 migration,
## and UI updates across CharacterDetailView, SkillDetailView, and BattleOutcomeDialogView.

const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const SKILL_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")
const BATTLE_OUTCOME_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const TEST_DB: String = "user://test_skill_progression_m1.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func test_skill_progression_thresholds_slots_diminishing_returns_and_config_overrides() -> void:
	var expected_thresholds: Array[int] = [0, 500, 1000, 1800, 3000, 4500, 6500, 9000, 12500, 17000]
	assert_eq(SkillProgression.MAX_LEVEL, 10)
	assert_eq(SkillProgression.MAX_RUNE_SLOTS, 3)
	assert_eq(SkillProgression.get_max_experience(), 17000)

	for lvl: int in range(1, 11):
		var threshold: int = expected_thresholds[lvl - 1]
		assert_eq(SkillProgression.get_xp_for_level(lvl), threshold)
		assert_eq(SkillProgression.get_level_for_xp(threshold), lvl)
		if lvl > 1:
			assert_eq(SkillProgression.get_level_for_xp(threshold - 1), lvl - 1)

	assert_eq(SkillProgression.clamp_experience(-50), 0)
	assert_eq(SkillProgression.clamp_experience(99999), 17000)
	assert_eq(SkillProgression.get_level_for_xp(99999), 10)

	# Rune slot unlock levels: Lv 1->0, Lv 2..4->1, Lv 5..7->2, Lv 8..10->3
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(1), 0)
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(2), 1)
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(4), 1)
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(5), 2)
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(7), 2)
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(8), 3)
	assert_eq(SkillProgression.get_unlocked_rune_slot_count(10), 3)
	assert_false(SkillProgression.is_rune_slot_unlocked(1, 0))
	assert_true(SkillProgression.is_rune_slot_unlocked(2, 0))
	assert_false(SkillProgression.is_rune_slot_unlocked(4, 1))
	assert_true(SkillProgression.is_rune_slot_unlocked(5, 1))
	assert_false(SkillProgression.is_rune_slot_unlocked(7, 2))
	assert_true(SkillProgression.is_rune_slot_unlocked(8, 2))
	assert_eq(SkillProgression.get_rune_slot_unlock_level(0), 2)
	assert_eq(SkillProgression.get_rune_slot_unlock_level(1), 5)
	assert_eq(SkillProgression.get_rune_slot_unlock_level(2), 8)

	# No brake upward: low-level hero fighting high-level stage gets full 100 EXP
	assert_eq(SkillProgression.compute_victory_skill_exp(1, 30), 100)
	assert_eq(SkillProgression.compute_victory_skill_exp(10, 10), 100)
	assert_eq(SkillProgression.compute_victory_skill_exp(13, 10), 100)

	# Diminishing returns downward: floor(100 * 0.85^(diff - 3)), minimum 1
	assert_eq(SkillProgression.compute_victory_skill_exp(15, 10), 72)
	assert_eq(SkillProgression.compute_victory_skill_exp(20, 10), 32)
	assert_eq(SkillProgression.compute_victory_skill_exp(25, 10), 14)
	assert_eq(SkillProgression.compute_victory_skill_exp(30, 10), 6)
	assert_eq(SkillProgression.compute_victory_skill_exp(40, 10), 1)
	assert_eq(SkillProgression.compute_victory_skill_exp(60, 10), 1)

	# Offline AFK scaling uses offline_exp_multiplier (0.25 default, floor 1)
	assert_eq(SkillProgression.compute_offline_skill_exp_per_victory(10, 10), 25)
	assert_eq(SkillProgression.compute_offline_skill_exp_per_victory(60, 10), 1)
	assert_eq(SkillProgression.compute_offline_skill_exp_per_victory(10, 10, 0.0), 0)

	# GameConfiguration overrides take effect cleanly
	var custom_cfg: GameConfiguration = GameConfiguration.new()
	custom_cfg.enemy_catalog = ResourceLoader.load(EnemyDefinition.DEFAULT_CATALOG_PATH) as EnemyCatalog
	custom_cfg.map_catalog = ResourceLoader.load(MapDefinition.DEFAULT_CATALOG_PATH) as MapCatalog
	custom_cfg.skill_base_exp_per_victory = 200
	custom_cfg.skill_exp_grace_levels = 5
	custom_cfg.skill_exp_decay_factor = 0.50
	custom_cfg.skill_min_exp_per_victory = 5
	custom_cfg.skill_scaling_bonus_per_level = 0.10
	custom_cfg.offline_exp_multiplier = 0.50
	GameConfiguration.set_active(custom_cfg)

	assert_eq(SkillProgression.compute_victory_skill_exp(15, 10), 200)
	assert_eq(SkillProgression.compute_victory_skill_exp(16, 10), 100)
	assert_eq(SkillProgression.compute_victory_skill_exp(40, 10), 5)
	assert_eq(SkillProgression.compute_offline_skill_exp_per_victory(15, 10), 100)
	assert_almost_eq(SkillProgression.get_scaling_multiplier_for_level(5), 1.40, 0.0001)
	assert_eq(SkillProgression.get_scaling_bonus_percent(5), 40)


func test_victory_defeat_dead_hero_and_afk_skill_exp_settlement() -> void:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var hero_alive: Character = Character.new(
		"sk_alive", "Mona", 0, "", 0, "knight", null, null, {}, [], {}, null, {}, {},
		[], ["knight_shield_bash", "knight_iron_bastion", "knight_valiant_cleave"]
	)
	var hero_ko: Character = Character.new(
		"sk_ko", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)
	var hero_reserve: Character = Character.new(
		"sk_res", "Felix", 0, "", 0, "ranger", null, null, {}, [], {}, null, {}, {},
		[], ["ranger_piercing_shot", "ranger_venom_volley", "ranger_wind_stride"]
	)
	var team: Team = Team.new([
		Member.new(hero_alive, true, 0),
		Member.new(hero_ko, true, 1),
		Member.new(hero_reserve, false, -1),
	])
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var progress: WorldMapProgress = WorldMapProgress.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9001

	var enc1: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)
	var battle_res: CombatResult = CombatRewardService.settle_victory(enc1, team, inv, registry, progress, rng, 5)
	assert_eq(battle_res.outcome, CombatResult.Outcome.VICTORY)
	assert_true(battle_res.skill_exp_gains.has("sk_alive"))
	assert_true(battle_res.skill_exp_gains.has("sk_ko"))
	assert_false(battle_res.skill_exp_gains.has("sk_res"))

	# All 3 equipped active skills of every active hero receive full 100 EXP (even unused/KO)
	for sk: SkillDefinition in hero_alive.get_skills():
		assert_eq(hero_alive.get_skill_experience(sk.id), 100)
	for sk: SkillDefinition in hero_ko.get_skills():
		assert_eq(hero_ko.get_skill_experience(sk.id), 100)
	for sk: SkillDefinition in hero_reserve.get_skills():
		assert_eq(hero_reserve.get_skill_experience(sk.id), 0)

	# Simulate KO unit during actual combat -> victory still grants full skill EXP to KO hero
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc1, rng)
	engine.heroes[1].apply_damage(99999)
	assert_false(engine.heroes[1].is_alive())
	var ko_after_win: CombatResult = CombatRewardService.settle_victory(enc1, team, inv, registry, progress, rng, 4)
	assert_eq(int((ko_after_win.skill_exp_gains["sk_ko"] as Dictionary)["skill_exp_per_skill"]), 100)
	for sk: SkillDefinition in hero_ko.get_skills():
		assert_eq(hero_ko.get_skill_experience(sk.id), 200)

	# Defeat awards 0 skill EXP (no CombatRewardService settlement)
	var solo_weak: Member = Member.new(Character.new("sk_lose", "Novice", 0, "", 0, "mage"), true, 0)
	var boss_enc: StageEncounter = MapDefinition.get_by_id("map_stone_mountains").build_encounter(30)
	var lose_engine: CombatEngine = CombatEngine.new()
	lose_engine.setup([solo_weak], boss_enc, rng)
	var lose_res: CombatResult = lose_engine.run_to_completion(200)
	assert_eq(lose_res.outcome, CombatResult.Outcome.DEFEAT)
	assert_true(lose_res.skill_exp_gains.is_empty())
	for sk: SkillDefinition in solo_weak.character.get_skills():
		assert_eq(solo_weak.character.get_skill_experience(sk.id), 0)

	# AFK Claim grants victories * offline_skill_exp (2 * 25 = 50)
	var afk: AfkState = AfkState.new()
	var t0: int = 1_700_000_000
	progress.mark_stage_cleared("map_whispering_woods", 1)
	assert_true(afk.begin_offline_session("map_whispering_woods", 1, t0))
	assert_eq(afk.end_offline_session(t0 + 7200), 7200)
	var claim_res: AfkClaimResult = AfkService.claim_rewards(afk, team, inv, registry, t0 + 7200, rng, progress)
	assert_eq(claim_res.victories_claimed, 2)
	assert_true(claim_res.skill_exp_gains.has("sk_alive"))
	assert_eq(int((claim_res.skill_exp_gains["sk_alive"] as Dictionary)["skill_exp_per_skill"]), 50)
	for sk: SkillDefinition in hero_alive.get_skills():
		assert_eq(hero_alive.get_skill_experience(sk.id), 250)
	for sk: SkillDefinition in hero_reserve.get_skills():
		assert_eq(hero_reserve.get_skill_experience(sk.id), 0)


func test_skill_level_scaling_in_combat_engine_and_description_formatter() -> void:
	var fireball: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var holy_mend: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	var iron_bastion: SkillDefinition = SkillDefinition.get_by_id("knight_iron_bastion")
	assert_not_null(fireball)
	assert_not_null(holy_mend)
	assert_not_null(iron_bastion)

	var enc: StageEncounter = StageEncounter.new({
		"map_id": "scale_test",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [EnemyDefinition.get_by_id("obsidian_sentinel")],
		"recommended_level": 1,
	})

	var fb_damages: Array[int] = []
	var mend_heals: Array[int] = []
	var bastion_shields: Array[int] = []
	var exp_levels: Array[int] = [0, 3000, 17000] # Lv 1 (1.0x), Lv 5 (1.20x), Lv 10 (1.45x)

	for sk_exp: int in exp_levels:
		var mage: Character = Character.new("m_sc", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": sk_exp})
		var cleric: Character = Character.new("c_sc", "Clara", 0, "", 0, "cleric", null, null, {}, [], {}, null, {"cleric_holy_mend": sk_exp})
		var knight: Character = Character.new("k_sc", "Mona", 0, "", 0, "knight", null, null, {}, [], {}, null, {"knight_iron_bastion": sk_exp})
		mage.get_total_stats().get_by_type(StatEnums.Type.CRIT_CHANCE).subtract(999, StatEnums.ModifierCategory.BUFF)

		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 1234
		var engine: CombatEngine = CombatEngine.new()
		engine.setup([Member.new(mage, true, 0), Member.new(cleric, true, 1), Member.new(knight, true, 2)], enc, rng)
		var mage_u: CombatUnit = engine.heroes[0]
		var cleric_u: CombatUnit = engine.heroes[1]
		var knight_u: CombatUnit = engine.heroes[2]
		var enemy_u: CombatUnit = engine.enemies[0]
		mage_u.current_hp = 10
		cleric_u.current_hp = cleric_u.max_hp
		knight_u.current_hp = knight_u.max_hp
		enemy_u.max_hp = 50000
		enemy_u.current_hp = 50000
		enemy_u.base_stats.get_by_type(StatEnums.Type.EVASION).subtract(999, StatEnums.ModifierCategory.BUFF)

		var fb_evt: CombatActionEvent = engine.execute_debug_skill(mage_u, fireball, true)
		var heal_evt: CombatActionEvent = engine.execute_debug_skill(cleric_u, holy_mend, true)
		engine.execute_debug_skill(knight_u, iron_bastion, true)
		fb_damages.append(int(fb_evt.targets[0]["damage"]) + int(fb_evt.targets[0]["shield_absorbed"]))
		mend_heals.append(int(heal_evt.targets[0]["heal"]))
		bastion_shields.append(knight_u.get_total_shield())

	assert_lt(fb_damages[0], fb_damages[1])
	assert_lt(fb_damages[1], fb_damages[2])
	assert_lt(mend_heals[0], mend_heals[1])
	assert_lt(mend_heals[1], mend_heals[2])
	assert_lt(bastion_shields[0], bastion_shields[1])
	assert_lt(bastion_shields[1], bastion_shields[2])

	# Formatter updates live in EN & DE and enemy skills stay at Lv 1 (1.0x)
	var prev_locale: String = TranslationServer.get_locale()
	var mage_lv10: Character = Character.new("m_fmt", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 17000})
	var m_dmg: int = mage_lv10.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var expected_lv10_val: int = maxi(1, roundi(float(m_dmg) * 1.50 * 1.45))
	var expected_lv10_pct: int = roundi(1.50 * 1.45 * 100.0)
	TranslationServer.set_locale("en")
	assert_true(fireball.get_localized_description(mage_lv10).contains("%d Fire damage (%d%% M.Dmg)" % [expected_lv10_val, expected_lv10_pct]))
	TranslationServer.set_locale("de")
	assert_true(fireball.get_localized_description(mage_lv10).contains("%d Feuer-Schaden (%d%% M.Sch)" % [expected_lv10_val, expected_lv10_pct]))
	TranslationServer.set_locale(prev_locale)

	var enemy_unit: CombatUnit = CombatUnit.from_enemy(EnemyDefinition.get_by_id("goblin_raider"), 1, 1, 0)
	assert_eq(enemy_unit.get_skill_level("enemy_brutal_cleave"), 1)


func test_sqlite_v11_to_v12_migration_autosave_roundtrip_and_reset() -> void:
	# 1. Verify v11 -> v12 upgrade creates character_skill_progress
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(11), "Opening DB at v11 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 11)
	var pre_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'character_skill_progress';"
	)
	assert_eq(pre_tables.size(), 0)
	db.close()

	assert_true(db.open(12), "Upgrading DB to v12 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 12)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 12)
	var v12_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'character_skill_progress';"
	)
	assert_eq(v12_tables.size(), 1)
	db.close()

	# 2. Verify GameStateService auto-saves skill EXP keyed by (character_id, skill_id), reloads & resets cleanly
	DatabaseService.remove_database_files(TEST_DB)
	var starter: StarterTeamConfig = ResourceLoader.load("res://data/starter_team.tres") as StarterTeamConfig
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, null, "m1_inv", null, "m1_team", starter)
	add_child_autofree(gs_a)

	var hero_a: Character = gs_a.get_team().members[0].character
	var sk_id: String = hero_a.get_skills()[0].id
	hero_a.add_skill_experience(sk_id, 1250)
	assert_eq(hero_a.get_skill_experience(sk_id), 1250)
	assert_eq(hero_a.get_skill_level(sk_id), 3)
	assert_false(gs_a.is_team_dirty(), "Adding skill EXP must auto-save via Character.changed -> Team.changed.")

	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, null, "m1_inv", null, "m1_team", starter)
	add_child_autofree(gs_b)

	var hero_b: Character = gs_b.get_team().members[0].character
	assert_eq(hero_b.get_skill_experience(sk_id), 1250)
	assert_eq(hero_b.get_skill_level(sk_id), 3)

	assert_true(gs_b.reset_game_state())
	var hero_after_reset: Character = gs_b.get_team().members[0].character
	assert_eq(hero_after_reset.get_skill_experience(sk_id), 0)
	assert_eq(hero_after_reset.get_skill_level(sk_id), 1)


func test_skill_detail_character_detail_and_battle_outcome_ui_m1() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1800.0)
	host.size = Vector2(1040.0, 1800.0)
	add_child_autofree(host)

	# 1. CharacterDetailView skill level badges update live
	var aria: Character = Character.new(
		"ui_aria", "Aria", 100, "", 0, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)
	var char_detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	char_detail.set_services(local_dialogs)
	char_detail.init(aria)
	host.add_child(char_detail)
	await get_tree().process_frame

	assert_eq(char_detail.get_skill_level_label(0).text, "Lv.1")
	aria.add_skill_experience("mage_fireball", 600)
	await get_tree().process_frame
	assert_eq(char_detail.get_skill_level_label(0).text, "Lv.2")
	host.remove_child(char_detail)
	char_detail.queue_free()

	# 2. SkillDetailView shows level, EXP bar, scaling bonus, and 3 rune slots (EN & DE); hides for enemy skill
	var fb: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var unlocked_acct: AccountState = AccountState.new(0, "m1_ui_acct")
	unlocked_acct.unlock_all_library_nodes()
	var skill_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
	skill_view.set_services(local_dialogs, null, null, null, unlocked_acct)
	skill_view.init(fb, aria)
	host.add_child(skill_view)
	await get_tree().process_frame

	assert_true(skill_view.get_skill_level_label().visible)
	assert_eq(skill_view.get_skill_level_label().text, "Lv.2")
	assert_true((skill_view.get_node("%SkillProgressSection") as Control).visible)
	assert_true((skill_view.get_node("%RuneSlotsSection") as Control).visible)
	assert_null(skill_view.get_node_or_null("%SkillScalingBonusLabel"))
	var rune_nodes: Array[PanelContainer] = skill_view.get_rune_slot_nodes()
	assert_eq(rune_nodes.size(), 3)
	assert_eq((rune_nodes[0].get_node("SlotLabel") as Label).text, "Empty")
	assert_eq((rune_nodes[1].get_node("SlotLabel") as Label).text, "Lv. 5")
	assert_eq((rune_nodes[2].get_node("SlotLabel") as Label).text, "Lv. 8")
	assert_almost_eq(skill_view.get_skill_exp_bar().value, 100.0, 0.1)
	assert_almost_eq(skill_view.get_skill_exp_bar().max_value, 500.0, 0.1)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((rune_nodes[0].get_node("SlotLabel") as Label).text, "Frei")
	assert_true((skill_view.get_node("%RuneSlotsHeaderLabel") as Label).text.contains("Runen-Slots (1/3)"))
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Dynamic scaling labels: heal, shield, hybrid, and pure buff hidden
	var heal_sk: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	var shield_sk: SkillDefinition = SkillDefinition.get_by_id("knight_iron_bastion")
	var buff_sk: SkillDefinition = SkillDefinition.get_by_id("ranger_wind_stride")
	var hybrid_sk: SkillDefinition = SkillDefinition.new({
		"id": "test_hybrid",
		"effects": [
			SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.0),
			SkillEffectData.shield(StatEnums.Type.MAX_HEALTH, 0.2, 2),
		],
	})
	assert_eq(SkillProgression.format_scaling_bonus_label(heal_sk, 5), "+5% Healing")
	assert_eq(SkillProgression.format_scaling_bonus_label(shield_sk, 5), "+5% Shield")
	assert_eq(SkillProgression.format_scaling_bonus_label(hybrid_sk, 15), "+15% Damage & Shield")
	assert_eq(SkillProgression.format_scaling_bonus_label(buff_sk, 5), "")
	TranslationServer.set_locale("de")
	assert_eq(SkillProgression.format_scaling_bonus_label(heal_sk, 5), "+5% Heilung")
	assert_eq(SkillProgression.format_scaling_bonus_label(shield_sk, 5), "+5% Schild")
	assert_eq(SkillProgression.format_scaling_bonus_label(hybrid_sk, 15), "+15% Schaden & Schild")
	TranslationServer.set_locale("en")

	var ranger: Character = Character.new("ui_m1_ranger", "Robin", 0, "", 0, "ranger", null, null, {}, [], {}, null, {"ranger_wind_stride": 600})
	skill_view.init(buff_sk, ranger)
	await get_tree().process_frame
	assert_null(skill_view.get_node_or_null("%SkillScalingBonusLabel"))

	# Enemy skill (owner == null) hides progress & rune slots
	var enemy_sk: SkillDefinition = SkillDefinition.get_by_id("enemy_brutal_cleave")
	skill_view.init(enemy_sk, null)
	await get_tree().process_frame
	assert_false(skill_view.get_skill_level_label().visible)
	assert_false((skill_view.get_node("%SkillProgressSection") as Control).visible)
	assert_false((skill_view.get_node("%RuneSlotsSection") as Control).visible)
	host.remove_child(skill_view)
	skill_view.queue_free()

	# 3. BattleOutcomeDialogView with 6 heroes & skill EXP / level-up / +Slot stays within bounds (EN & DE)
	var participants: Array[Dictionary] = []
	for i: int in range(6):
		var h: Character = Character.new("bo_h_%d" % i, "Hero%d" % i, 120, "", -1, "mage")
		participants.append({
			"character": h,
			"level_before": 1,
			"level_after": 2,
			"exp_before": 0,
			"exp_after": 120,
			"exp_gained": 120,
			"skill_exp_gained": 100,
			"skill_deltas": [{
				"skill_id": "mage_fireball",
				"level_before": 1,
				"level_after": 2,
				"unlocked_slots_before": 0,
				"unlocked_slots_after": 1,
			}],
		})
	var stacks: Array[ItemStack] = []
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var apple_item: Item = registry.create_item_from_record("bo_apple", "mat_apple", ItemEnums.RarityType.COMMON, {})
	if apple_item != null:
		stacks.append(ItemStack.new(apple_item, 3))
	var win_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 10,
		"exp_awarded": 120,
		"aurum_awarded": 250,
		"granted_stacks": stacks,
	})
	var outcome_view: BattleOutcomeDialogView = BATTLE_OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(win_res, participants, local_dialogs)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(outcome_view.get_hero_row_count(), 6)
	var row0: PanelContainer = outcome_view.get_hero_rows()[0]
	assert_eq((row0.find_child("SkillExpGainedLabel", true, false) as Label).text, "+100 Skill EXP")
	assert_eq((row0.find_child("SkillLevelUpLabel", true, false) as Label).text, "Fireball Lv. 2 (+Slot)")
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	row0 = outcome_view.get_hero_rows()[0]
	assert_eq((row0.find_child("SkillExpGainedLabel", true, false) as Label).text, "+100 Skill-EP")
	assert_eq((row0.find_child("SkillLevelUpLabel", true, false) as Label).text, "Feuerball Lv. 2 (+Slot)")
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	host.remove_child(outcome_view)
	outcome_view.queue_free()


func test_skill_detail_next_level_value_preview_runes_config_and_localization() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1800.0)
	host.size = Vector2(1040.0, 1800.0)
	add_child_autofree(host)

	var fb: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var heal_sk: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	var shield_sk: SkillDefinition = SkillDefinition.get_by_id("knight_iron_bastion")
	var buff_sk: SkillDefinition = SkillDefinition.get_by_id("ranger_wind_stride")

	var mage: Character = Character.new("prev_mage", "Aria", 0, "", 0, "mage")
	var m_dmg: int = mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var v1_lv1: int = maxi(1, roundi(float(m_dmg) * 1.50 * 1.00))
	var v2_lv2: int = maxi(1, roundi(float(m_dmg) * 1.50 * 1.05))
	var v3_lv3: int = maxi(1, roundi(float(m_dmg) * 1.50 * 1.10))

	var skill_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
	skill_view.set_services(local_dialogs, null, null, reg)
	skill_view.init(fb, mage)
	host.add_child(skill_view)
	await get_tree().process_frame

	# 1. Lv. 1 Fireball shows next-level preview
	assert_null(skill_view.get_node_or_null("%SkillScalingBonusLabel"))
	var preview_lbl: Label = skill_view.get_skill_next_level_preview_label()
	assert_true(preview_lbl.visible)
	assert_eq(
		preview_lbl.text,
		"Next Lv. · Damage: %s -> %s (+5%%)" % [GameConfig.format_number(v1_lv1), GameConfig.format_number(v2_lv2)]
	)

	# 2. Level up to Lv. 2 updates preview live in EN & DE
	mage.add_skill_experience("mage_fireball", 600)
	await get_tree().process_frame
	assert_eq(
		preview_lbl.text,
		"Next Lv. · Damage: %s -> %s (+5%%)" % [GameConfig.format_number(v2_lv2), GameConfig.format_number(v3_lv3)]
	)
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(
		preview_lbl.text,
		"Nächstes Lv. · Schaden: %s -> %s (+5%%)" % [GameConfig.format_number(v2_lv2), GameConfig.format_number(v3_lv3)]
	)
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# 3. Socketed Might Rune updates current/next preview values and matches description text
	var might_def: RuneDefinition = reg.get_definition("rune_might") as RuneDefinition
	assert_true(mage.set_socketed_rune("mage_fireball", 0, might_def, ItemEnums.RarityType.RARE).is_success)
	await get_tree().process_frame
	var might_bonus: float = might_def.get_value_for_rarity(ItemEnums.RarityType.RARE)
	var rune_v2: int = maxi(1, roundi(float(m_dmg) * 1.50 * 1.05 * (1.0 + might_bonus)))
	var rune_v3: int = maxi(1, roundi(float(m_dmg) * 1.50 * 1.10 * (1.0 + might_bonus)))
	assert_eq(
		preview_lbl.text,
		"Next Lv. · Damage: %s -> %s (+5%%)" % [GameConfig.format_number(rune_v2), GameConfig.format_number(rune_v3)]
	)
	assert_true(fb.get_localized_description(mage).contains("%d Fire damage" % rune_v2))

	# 4. Heal & Shield labels localize cleanly in EN & DE
	var cleric: Character = Character.new("prev_cleric", "Clara", 0, "", 0, "cleric")
	var knight: Character = Character.new("prev_knight", "Mona", 0, "", 0, "knight")
	var heal_previews: Array[Dictionary] = SkillProgression.get_next_level_value_previews(heal_sk, cleric, reg)
	var shield_previews: Array[Dictionary] = SkillProgression.get_next_level_value_previews(shield_sk, knight, reg)
	assert_eq(heal_previews.size(), 1)
	assert_eq(shield_previews.size(), 1)
	assert_true(SkillProgression.format_next_level_preview_label(heal_sk, cleric, reg).begins_with("Next Lv. · Healing:"))
	assert_true(SkillProgression.format_next_level_preview_label(shield_sk, knight, reg).begins_with("Next Lv. · Shield:"))
	TranslationServer.set_locale("de")
	assert_true(SkillProgression.format_next_level_preview_label(heal_sk, cleric, reg).begins_with("Nächstes Lv. · Heilung:"))
	assert_true(SkillProgression.format_next_level_preview_label(shield_sk, knight, reg).begins_with("Nächstes Lv. · Schild:"))
	TranslationServer.set_locale("en")

	# 5. Pure buff hides preview
	var ranger: Character = Character.new("prev_ranger", "Robin", 0, "", 0, "ranger")
	skill_view.init(buff_sk, ranger)
	await get_tree().process_frame
	assert_false(preview_lbl.visible)

	# 6. Max level (Lv. 10) hides preview
	var mage_max: Character = Character.new("prev_max", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 17000})
	skill_view.init(fb, mage_max)
	await get_tree().process_frame
	assert_false(preview_lbl.visible)

	# 7. Custom GameConfiguration.skill_scaling_bonus_per_level = 0.10 reflects (+10%)
	var custom_cfg: GameConfiguration = GameConfiguration.new()
	custom_cfg.enemy_catalog = ResourceLoader.load(EnemyDefinition.DEFAULT_CATALOG_PATH) as EnemyCatalog
	custom_cfg.map_catalog = ResourceLoader.load(MapDefinition.DEFAULT_CATALOG_PATH) as MapCatalog
	custom_cfg.skill_scaling_bonus_per_level = 0.10
	GameConfiguration.set_active(custom_cfg)
	var mage_cfg: Character = Character.new("prev_cfg", "Aria", 0, "", 0, "mage")
	skill_view.init(fb, mage_cfg)
	await get_tree().process_frame
	assert_true(preview_lbl.visible)
	assert_true(preview_lbl.text.ends_with("(+10%)"))

	host.remove_child(skill_view)
	skill_view.queue_free()
