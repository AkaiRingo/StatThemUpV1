extends GutTest

## Unit tests for CombatUnit, CombatEngine (Action Gauge, ATTACK_SPEED multi-hit,
## Mana regen, Reserved skills, TargetPreference + Taunt, Status ticks), and CombatRewardService.


func test_action_gauge_initiative_order_with_haste_and_slow() -> void:
	var knight: Member = Member.new(Character.new("k1", "Mona", 100, "", 0, "knight"), true, 0)
	var ranger: Member = Member.new(Character.new("r1", "Felix", 100, "", 0, "ranger"), true, 1)
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 101
	var engine: CombatEngine = CombatEngine.new()
	engine.auto_battle = false
	engine.setup([knight, ranger], enc, rng)

	# Ranger Init 22 > Knight Init 15 > Goblin Init 11 -> Ranger acts first
	var first_evt: CombatActionEvent = engine.step_turn()
	assert_not_null(first_evt)
	assert_eq(first_evt.actor_name, "Felix")
	assert_eq(engine.heroes[1].action_gauge, 0.0)
	assert_gt(engine.heroes[0].action_gauge, 600.0)

	# Apply Haste (+30% Init) to Knight: 15 -> 20
	var haste_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("haste")
	engine.heroes[0].apply_status(haste_def, 3, 0, "test")
	assert_eq(engine.heroes[0].get_effective_initiative(), 20)

	# Apply Slow (-30% Init) to Ranger: 22 -> 15
	var slow_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("slow")
	engine.heroes[1].apply_status(slow_def, 3, 0, "test")
	assert_eq(engine.heroes[1].get_effective_initiative(), 15)


func test_attack_speed_basic_attack_multi_hit_and_triple_mana_regen() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 202
	var engine: CombatEngine = CombatEngine.new()
	engine.rng = rng

	assert_eq(engine.calculate_basic_attack_hits(0), 1)
	assert_eq(engine.calculate_basic_attack_hits(100), 2)
	assert_eq(engine.calculate_basic_attack_hits(200), 3)
	assert_eq(engine.calculate_basic_attack_hits(500), CombatEngine.MAX_BASIC_HITS)

	# Set up duel with high attack speed & zero mana start so mana sources are isolated
	var ranger_char: Character = Character.new("r_fast", "Vex", 100, "", 0, "ranger")
	var atk_spd_stat: Stat = ranger_char.get_total_stats().get_by_type(StatEnums.Type.ATTACK_SPEED)
	atk_spd_stat.add(190, StatEnums.ModifierCategory.EQUIPMENT) # Total = 200 -> 3 hits guaranteed
	var hero_m: Member = Member.new(ranger_char, true, 0)

	var enc: StageEncounter = StageEncounter.new({
		"map_id": "test_map",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [EnemyDefinition.get_by_id("skeleton_guard")],
		"recommended_level": 1,
		"exp_reward": 50,
		"aurum_reward": 20,
		"drop_table": StageDropTable.create_for_tier(1),
	})
	engine.auto_battle = false
	engine.setup([hero_m], enc, rng)

	var hero_unit: CombatUnit = engine.heroes[0]
	var enemy_unit: CombatUnit = engine.enemies[0]
	hero_unit.current_mana = 0
	enemy_unit.current_mana = 0
	hero_unit.action_gauge = 999.0
	enemy_unit.action_gauge = 0.0

	var evt: CombatActionEvent = engine.step_turn()
	assert_not_null(evt)
	assert_eq(evt.kind, CombatActionEvent.Kind.BASIC_ATTACK)
	assert_eq(evt.hit_count, 3)

	assert_eq(hero_unit.get_effective_stat(StatEnums.Type.MANA_REGENERATION), 1)
	# Actor mana = Turn Regen (10 base + 1 from Wisdom*0.2) + Basic Attack (12) + 2 extra hits * 4 (8) = 31
	assert_eq(hero_unit.current_mana, 31)
	# Target received damage -> On-Hit Mana Gain (+6)
	if enemy_unit.is_alive():
		assert_eq(enemy_unit.current_mana, CombatEngine.ON_HIT_MANA_GAIN)


func test_manual_and_auto_reserved_skill_behavior() -> void:
	var mona: Character = Character.new(
		"k1", "Mona", 100, "", 0, "knight", null, null, {}, [], {}, null, {}, {},
		[], ["knight_shield_bash", "knight_iron_bastion", "knight_valiant_cleave"]
	)
	var member: Member = Member.new(mona, true, 0)
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 303
	var engine: CombatEngine = CombatEngine.new()
	engine.setup([member], enc, rng)

	# Auto battle defaults to true and picks an automatic reserve slot
	assert_true(engine.auto_battle)
	var hero_unit: CombatUnit = engine.heroes[0]
	assert_true(hero_unit.reserved_skill_slot >= 0)
	assert_false(hero_unit.reserved_is_manual)

	# Turning off auto clears auto reservation
	engine.set_auto_battle(false)
	assert_eq(hero_unit.reserved_skill_slot, -1)

	# Manually queue slot 2 (cost 35) while current_mana = 5 (< 35)
	hero_unit.current_mana = 5
	hero_unit.action_gauge = 999.0
	assert_true(engine.request_reserve_skill(mona, 2))
	assert_eq(hero_unit.reserved_skill_slot, 2)
	assert_true(hero_unit.reserved_is_manual)

	# Turn 1: mana rises (5 + 10 = 15 < 35) -> executes basic attack (+12 => 27), keeps manual reserve!
	var evt1: CombatActionEvent = engine.step_turn()
	assert_eq(evt1.kind, CombatActionEvent.Kind.BASIC_ATTACK)
	assert_eq(hero_unit.reserved_skill_slot, 2)
	assert_true(hero_unit.reserved_is_manual)

	# Force Mona's next turn -> turn regen (27 + 10 = 37 >= 35) -> casts reserved skill 2 & clears reservation!
	hero_unit.action_gauge = 999.0
	var evt2: CombatActionEvent = engine.step_turn()
	assert_eq(evt2.kind, CombatActionEvent.Kind.SKILL_CAST)
	assert_eq(evt2.skill_id, "knight_valiant_cleave")
	assert_eq(hero_unit.reserved_skill_slot, -1)
	assert_false(hero_unit.reserved_is_manual)
	assert_eq(hero_unit.get_skill_cooldown(2), hero_unit.skills[2].cooldown_turns)

	# Re-reserving then pressing same slot toggles manual reserve off
	assert_true(engine.request_reserve_skill(mona, 0))
	assert_false(engine.request_reserve_skill(mona, 0))
	assert_eq(hero_unit.reserved_skill_slot, -1)


func test_target_preference_modes_and_taunt_override() -> void:
	var front_m: Member = Member.new(Character.new("hf", "FrontKnight", 100, "", 0, "knight"), true, 0)
	front_m.formation_position = Vector2(0.86, 0.5)
	var mid_m: Member = Member.new(Character.new("hm", "FastRanger", 100, "", 0, "ranger"), true, 1)
	mid_m.formation_position = Vector2(0.55, 0.3)
	var back_m: Member = Member.new(Character.new("hb", "HighMage", 100, "", 0, "mage"), true, 2)
	back_m.formation_position = Vector2(0.20, 0.7)

	var enc: StageEncounter = StageEncounter.new({
		"map_id": "pref_map",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [
			EnemyDefinition.get_by_id("goblin_raider"),
			EnemyDefinition.get_by_id("forest_archer"),
			EnemyDefinition.get_by_id("swamp_shaman"),
			EnemyDefinition.get_by_id("ash_pyromancer"),
			EnemyDefinition.get_by_id("frost_stalker"),
		],
	})

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 404
	var engine: CombatEngine = CombatEngine.new()
	engine.setup([front_m, mid_m, back_m], enc, rng)

	var hero_front: CombatUnit = engine.heroes[0]
	var hero_mid: CombatUnit = engine.heroes[1]
	var hero_back: CombatUnit = engine.heroes[2]
	hero_mid.apply_damage(50) # Give mid_m lowest HP%

	assert_eq(engine.select_single_target(engine.enemies[0], engine.heroes), hero_front, "FRONT_FIRST")
	assert_eq(engine.select_single_target(engine.enemies[1], engine.heroes), hero_back, "BACKLINE_FIRST")
	assert_eq(engine.select_single_target(engine.enemies[2], engine.heroes), hero_mid, "LOWEST_HP")
	assert_eq(engine.select_single_target(engine.enemies[3], engine.heroes), hero_back, "HIGHEST_DAMAGE (Mage)")
	assert_eq(engine.select_single_target(engine.enemies[4], engine.heroes), hero_mid, "HIGHEST_INITIATIVE (Ranger)")

	# Taunt overrides every single-target preference mode
	var taunt_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("taunt")
	hero_front.apply_status(taunt_def, 2, 0, hero_front.uid)
	for enemy_u: CombatUnit in engine.enemies:
		assert_eq(engine.select_single_target(enemy_u, engine.heroes), hero_front, "Taunt must force focus onto tank.")


func test_status_ticks_shield_cleanse_victory_defeat_and_reward_settlement() -> void:
	var m0: Member = Member.new(Character.new("v0", "Mona", 2500, "", -1, "knight"), true, 0)
	var m1: Member = Member.new(Character.new("v1", "Aria", 2500, "", -1, "mage"), true, 1)
	var m2: Member = Member.new(Character.new("v2", "Felix", 2500, "", -1, "ranger"), true, 2)
	var m3: Member = Member.new(Character.new("v3", "Clara", 2500, "", -1, "cleric"), true, 3)

	var team: Team = Team.new([m0, m1, m2, m3])
	var map1: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var enc1: StageEncounter = map1.build_encounter(1)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 505
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team.active_members, enc1, rng)

	# Verify Stun skip & Shield absorption directly
	var test_hero: CombatUnit = engine.heroes[0]
	test_hero.apply_status(StatusEffectDefinition.get_by_id("shield"), 2, 40, test_hero.uid)
	assert_eq(test_hero.get_total_shield(), 40)
	var dmg_info: Dictionary = test_hero.apply_damage(25)
	assert_eq(dmg_info["shield_absorbed"], 25)
	assert_eq(dmg_info["hp_damage"], 0)
	assert_eq(test_hero.get_total_shield(), 15)

	test_hero.apply_status(StatusEffectDefinition.get_by_id("stun"), 1, 0, "e")
	test_hero.apply_status(StatusEffectDefinition.get_by_id("burn"), 2, 22, "e")
	test_hero.action_gauge = 999.0
	var stun_evt: CombatActionEvent = engine.step_turn()
	assert_eq(stun_evt.kind, CombatActionEvent.Kind.STUN_SKIP)
	assert_eq(test_hero.get_total_shield(), 0)
	assert_lt(test_hero.current_hp, test_hero.max_hp, "Burn DoT should break remaining shield and reduce HP.")
	assert_eq(test_hero.cleanse_debuffs(2), 1)

	# Complete battle -> victory for Lv.5-ish team against Stage 1-1
	var res: CombatResult = engine.run_to_completion(150)
	assert_eq(res.outcome, CombatResult.Outcome.VICTORY)
	assert_gt(res.turns_taken, 0)

	# Reward settlement awards EXP, Aurum, drops, and clears stage
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var inv: Inventory = Inventory.new(20, Wallet.new(0))
	var progress: WorldMapProgress = WorldMapProgress.new()
	var exp_before: int = m0.character.progression.experience

	var settled: CombatResult = CombatRewardService.settle_victory(enc1, team, inv, registry, progress, rng, res.turns_taken)
	assert_true(progress.is_stage_cleared("map_whispering_woods", 1))
	assert_true(settled.was_first_clear)
	assert_eq(settled.aurum_awarded, enc1.aurum_reward + settled.first_clear_aurum_awarded)
	assert_eq(m0.character.progression.experience, exp_before + enc1.exp_reward)
	assert_eq(inv.wallet.aurum, settled.aurum_awarded)
	assert_false(settled.granted_stacks.is_empty())
	assert_false(inv.stacks.is_empty())

	# Overwhelming boss vs single Lv.1 hero -> Defeat
	var solo_lvl1: Member = Member.new(Character.new("weak", "Novice", 0, "", 0, "mage"), true, 0)
	var boss_enc: StageEncounter = MapDefinition.get_by_id("map_stone_mountains").build_encounter(30)
	var lose_engine: CombatEngine = CombatEngine.new()
	lose_engine.setup([solo_lvl1], boss_enc, rng)
	var lose_res: CombatResult = lose_engine.run_to_completion(200)
	assert_eq(lose_res.outcome, CombatResult.Outcome.DEFEAT)


func test_combat_unit_damage_healing_and_taken_metrics_and_conservation() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1337
	var team_heroes: Array[Member] = [
		Member.new(Character.new("cm0", "Mona", 1200, "", -1, "knight"), true, 0),
		Member.new(Character.new("cm1", "Aria", 1200, "", -1, "mage"), true, 1),
		Member.new(Character.new("cm2", "Felix", 1200, "", -1, "ranger"), true, 2),
		Member.new(Character.new("cm3", "Clara", 1200, "", -1, "cleric", null, null, {}, [], {}, null, {}, {}, [], ["cleric_holy_mend", "cleric_radiant_aegis"]), true, 3),
	]
	var boss_enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(10)
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team_heroes, boss_enc, rng)

	var res: CombatResult = engine.run_to_completion(120)
	assert_gt(res.turns_taken, 0)

	var total_hero_dmg: int = 0
	var total_hero_heal: int = 0
	var total_hero_taken: int = 0
	for h: CombatUnit in engine.heroes:
		assert_true(h.damage_done >= 0)
		assert_true(h.healing_done >= 0)
		assert_true(h.damage_taken >= 0)
		total_hero_dmg += h.damage_done
		total_hero_heal += h.healing_done
		total_hero_taken += h.damage_taken

	var total_enemy_dmg: int = 0
	var total_enemy_taken: int = 0
	for e: CombatUnit in engine.enemies:
		assert_true(e.damage_done >= 0)
		assert_true(e.damage_taken >= 0)
		total_enemy_dmg += e.damage_done
		total_enemy_taken += e.damage_taken

	assert_gt(total_hero_dmg, 0)
	assert_gt(total_enemy_dmg, 0)
	assert_gt(total_hero_heal, 0)
	assert_eq(total_hero_dmg, total_enemy_taken, "Sum of hero damage done must match enemy damage taken.")
	assert_eq(total_enemy_dmg, total_hero_taken, "Sum of enemy damage done must match hero damage taken.")

	engine.heroes[0].reset_combat_metrics()
	assert_eq(engine.heroes[0].damage_done, 0)
	assert_eq(engine.heroes[0].healing_done, 0)
	assert_eq(engine.heroes[0].damage_taken, 0)


func test_battle_timer_timeout_defeat_and_cleared_stage_farm_buff() -> void:
	var m0: Member = Member.new(Character.new("fb0", "Mona", 400, "", 0, "knight"), true, 0)
	var m1: Member = Member.new(Character.new("fb1", "Aria", 400, "", 0, "mage"), true, 1)
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)

	var base_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	base_rng.seed = 777
	var base_engine: CombatEngine = CombatEngine.new()
	base_engine.setup([m0, m1], enc, base_rng, 0.0, 60.0)
	assert_false(base_engine.has_cleared_stage_buff())
	var h0_base: CombatUnit = base_engine.heroes[0]
	var h1_base: CombatUnit = base_engine.heroes[1]
	var e0_base: CombatUnit = base_engine.enemies[0]
	assert_false(h0_base.has_status("stage_buff"))

	var base_p_dmg: int = h0_base.get_effective_stat(StatEnums.Type.P_DAMAGE)
	var base_m_dmg: int = h1_base.get_effective_stat(StatEnums.Type.M_DAMAGE)
	var base_p_def: int = h0_base.get_effective_stat(StatEnums.Type.P_DEFENSE)
	var base_m_def: int = h1_base.get_effective_stat(StatEnums.Type.M_DEFENSE)
	var base_init: int = h0_base.get_effective_stat(StatEnums.Type.INITIATIVE)
	var base_hp: int = h0_base.get_effective_stat(StatEnums.Type.MAX_HEALTH)
	var enemy_base_p_dmg: int = e0_base.get_effective_stat(StatEnums.Type.P_DAMAGE)

	var buff_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	buff_rng.seed = 777
	var buff_engine: CombatEngine = CombatEngine.new()
	buff_engine.setup([m0, m1], enc, buff_rng, 0.10, 60.0)
	assert_true(buff_engine.has_cleared_stage_buff())
	var h0_buff: CombatUnit = buff_engine.heroes[0]
	var h1_buff: CombatUnit = buff_engine.heroes[1]
	var e0_buff: CombatUnit = buff_engine.enemies[0]
	assert_true(h0_buff.has_status("stage_buff"))
	assert_true(h1_buff.has_status("stage_buff"))
	assert_false(e0_buff.has_status("stage_buff"))

	assert_eq(h0_buff.get_effective_stat(StatEnums.Type.P_DAMAGE), int(round(float(base_p_dmg) * 1.10)))
	assert_eq(h1_buff.get_effective_stat(StatEnums.Type.M_DAMAGE), int(round(float(base_m_dmg) * 1.10)))
	assert_eq(h0_buff.get_effective_stat(StatEnums.Type.P_DEFENSE), int(round(float(base_p_def) * 1.10)))
	assert_eq(h1_buff.get_effective_stat(StatEnums.Type.M_DEFENSE), int(round(float(base_m_def) * 1.10)))
	assert_eq(h0_buff.get_effective_stat(StatEnums.Type.INITIATIVE), base_init)
	assert_eq(h0_buff.get_effective_stat(StatEnums.Type.MAX_HEALTH), base_hp)
	assert_eq(e0_buff.get_effective_stat(StatEnums.Type.P_DAMAGE), enemy_base_p_dmg)

	h0_buff.tick_status_durations()
	assert_true(h0_buff.has_status("stage_buff"))
	assert_eq(h0_buff.cleanse_debuffs(5), 0)
	assert_true(h0_buff.has_status("stage_buff"))

	var finished_results: Array[CombatResult] = []
	buff_engine.battle_finished.connect(func(res: CombatResult) -> void:
		finished_results.append(res)
	)
	assert_almost_eq(buff_engine.get_remaining_battle_seconds(), 60.0, 0.001)
	assert_false(buff_engine.advance_battle_time(25.0))
	assert_almost_eq(buff_engine.get_remaining_battle_seconds(), 35.0, 0.001)
	assert_true(buff_engine.advance_battle_time(40.0))
	assert_eq(buff_engine.outcome, CombatResult.Outcome.DEFEAT)
	assert_true(buff_engine.timed_out)
	assert_almost_eq(buff_engine.elapsed_battle_seconds, 60.0, 0.001)
	assert_almost_eq(buff_engine.get_remaining_battle_seconds(), 0.0, 0.001)
	assert_eq(finished_results.size(), 1)
	assert_eq(finished_results[0].outcome, CombatResult.Outcome.DEFEAT)
	assert_true(finished_results[0].timed_out)
	assert_almost_eq(finished_results[0].elapsed_seconds, 60.0, 0.001)


func test_hero_skill_damage_and_healing_breakdown_conservation() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2026
	var team_heroes: Array[Member] = [
		Member.new(Character.new("bd0", "Mona", 1200, "", -1, "knight"), true, 0),
		Member.new(Character.new("bd1", "Aria", 1200, "", -1, "mage"), true, 1),
		Member.new(Character.new("bd2", "Felix", 1200, "", -1, "ranger"), true, 2),
		Member.new(Character.new("bd3", "Clara", 1200, "", -1, "cleric"), true, 3),
	]
	var boss_enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(10)
	var engine: CombatEngine = CombatEngine.new()
	engine.setup(team_heroes, boss_enc, rng)

	for _t: int in range(30):
		if engine.outcome != CombatResult.Outcome.ONGOING:
			break
		engine.step_turn()

	for h: CombatUnit in engine.heroes:
		var dmg_sum: int = 0
		var dmg_entries: Array[Dictionary] = h.get_damage_breakdown_entries()
		for entry: Dictionary in dmg_entries:
			dmg_sum += int(entry["damage"])
		assert_eq(dmg_sum, h.damage_done, "Damage breakdown sum must match total damage_done for %s" % h.display_name)

		var heal_sum: int = 0
		var heal_entries: Array[Dictionary] = h.get_healing_breakdown_entries()
		for entry: Dictionary in heal_entries:
			heal_sum += int(entry["healing"])
		assert_eq(heal_sum, h.healing_done, "Healing breakdown sum must match total healing_done for %s" % h.display_name)

	# Verify DoT & HoT attribute back to their source skill IDs
	var dot_engine: CombatEngine = CombatEngine.new()
	var mage_m: Member = Member.new(Character.new("dot_m", "Aria", 1200, "", -1, "mage"), true, 0)
	var cleric_m: Member = Member.new(Character.new("dot_c", "Clara", 1200, "", -1, "cleric"), true, 1)
	dot_engine.setup([mage_m, cleric_m], MapDefinition.get_by_id("map_whispering_woods").build_encounter(10), rng)
	var mage_u: CombatUnit = dot_engine.heroes[0]
	var cleric_u: CombatUnit = dot_engine.heroes[1]
	var target_e: CombatUnit = dot_engine.enemies[0]
	mage_u.apply_damage(40)
	target_e.apply_status(StatusEffectDefinition.get_by_id("burn"), 2, 25, mage_u.uid, "mage_fireball")
	mage_u.apply_status(StatusEffectDefinition.get_by_id("regen"), 2, 30, cleric_u.uid, "cleric_radiant_aegis")
	dot_engine.tick_debug_statuses(target_e)
	dot_engine.tick_debug_statuses(mage_u)

	var found_fireball_dot: bool = false
	for d_entry: Dictionary in mage_u.get_damage_breakdown_entries():
		if str(d_entry["id"]) == "mage_fireball":
			found_fireball_dot = (int(d_entry["damage"]) == 25)
	assert_true(found_fireball_dot, "Burn DoT must attribute damage to mage_fireball.")

	var found_aegis_hot: bool = false
	for h_entry: Dictionary in cleric_u.get_healing_breakdown_entries():
		if str(h_entry["id"]) == "cleric_radiant_aegis":
			found_aegis_hot = (int(h_entry["healing"]) == 30)
	assert_true(found_aegis_hot, "Regen HoT must attribute healing to cleric_radiant_aegis.")


func test_auto_battle_follows_configured_skill_priority_order() -> void:
	var mage: Character = Character.new(
		"prio_mage", "Aria", 1200, "", 0, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)
	assert_true(mage.set_skill_order(["mage_arcane_meteor", "mage_frost_nova", "mage_fireball"]))
	var member: Member = Member.new(mage, true, 0)
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(5)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 777
	var engine: CombatEngine = CombatEngine.new()
	engine.setup([member], enc, rng)
	var hero_unit: CombatUnit = engine.heroes[0]
	assert_eq(hero_unit.skills[0].id, "mage_arcane_meteor")
	assert_eq(hero_unit.skills[1].id, "mage_frost_nova")
	assert_eq(hero_unit.skills[2].id, "mage_fireball")
	assert_eq(hero_unit.reserved_skill_slot, 0)

	# Full mana -> casts priority slot 0 first, then moves to priority slot 1 while slot 0 is on cooldown
	hero_unit.current_mana = hero_unit.max_mana
	hero_unit.action_gauge = 999.0
	var evt1: CombatActionEvent = engine.step_turn()
	assert_eq(evt1.kind, CombatActionEvent.Kind.SKILL_CAST)
	assert_eq(evt1.skill_id, "mage_arcane_meteor")
	assert_eq(hero_unit.reserved_skill_slot, 1)

	hero_unit.current_mana = hero_unit.max_mana
	hero_unit.action_gauge = 999.0
	var evt2: CombatActionEvent = engine.step_turn()
	assert_eq(evt2.kind, CombatActionEvent.Kind.SKILL_CAST)
	assert_eq(evt2.skill_id, "mage_frost_nova")
	assert_eq(hero_unit.reserved_skill_slot, 2)


func test_combat_rating_formula_and_stage_estimation() -> void:
	# Equal or higher resistance clamps effective rating to 0 (0% crit without skill bonus)
	assert_almost_eq(CombatRatingFormula.calculate_crit_chance(20, 20, 1, 0), 0.0, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_crit_chance(10, 50, 1, 0), 0.0, 0.0001)
	# Skill bonus crit adds directly even when rating is matched by resistance
	assert_almost_eq(CombatRatingFormula.calculate_crit_chance(10, 50, 1, 20), 0.20, 0.0001)

	# Diminishing returns: at effective_rating == K, chance is exactly 50%
	var k_lv1: float = CombatRatingFormula.get_crit_k_for_level(1)
	assert_almost_eq(CombatRatingFormula.calculate_crit_chance(int(round(k_lv1)), 0, 1, 0), 0.50, 0.001)
	# Higher defender level lowers percentage for identical rating
	var k_lv10: float = CombatRatingFormula.get_crit_k_for_level(10)
	assert_gt(k_lv10, k_lv1)
	assert_lt(
		CombatRatingFormula.calculate_crit_chance(80, 0, 10, 0),
		CombatRatingFormula.calculate_crit_chance(80, 0, 1, 0)
	)
	# Caps at MAX_CRIT_PROB
	assert_almost_eq(CombatRatingFormula.calculate_crit_chance(10000, 0, 1, 50), CombatRatingFormula.MAX_CRIT_PROB, 0.0001)
	# Crit Damage multiplier clamps to [1.2, max_crit_damage_percent / 100.0]
	assert_almost_eq(CombatRatingFormula.calculate_crit_damage_multiplier(100), 1.2, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_crit_damage_multiplier(150), 1.5, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_crit_damage_multiplier(225), 2.25, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_crit_damage_multiplier(500), 3.0, 0.0001)

	# AIM offsets Evasion directly before diminishing returns dodge curve
	assert_almost_eq(CombatRatingFormula.calculate_dodge_chance(40, 40, 1), 0.0, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_hit_chance(40, 40, 1), 1.0, 0.0001)
	var dodge_k_lv1: float = CombatRatingFormula.get_dodge_k_for_level(1)
	assert_almost_eq(CombatRatingFormula.calculate_dodge_chance(int(round(dodge_k_lv1)), 0, 1), 0.45, 0.001)
	assert_almost_eq(CombatRatingFormula.calculate_hit_chance(0, 1000, 1), 1.0 - CombatRatingFormula.MAX_DODGE_PROB, 0.0001)

	# Stage estimation averages enemies in the encounter
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(10)
	var summary: Dictionary = CombatRatingFormula.estimate_stage_rating_summary(
		StatEnums.Type.CRIT_CHANCE,
		100,
		1,
		enc
	)
	assert_false(summary.is_empty())
	assert_eq(str(summary["stage_label"]), "1-10")
	assert_gt(float(summary["chance_pct"]), 0.0)
	assert_lt(float(summary["chance_pct"]), 95.0)
	assert_true(CombatRatingFormula.estimate_stage_rating_summary(StatEnums.Type.STRENGTH, 10, 1, enc).is_empty())

	# Initiative diminishing returns curve & stage estimate
	assert_almost_eq(CombatRatingFormula.calculate_initiative_speed_multiplier(0), 1.0, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_action_gauge_rate(0), 100.0, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_initiative_speed_multiplier(80), 1.5, 0.0001)
	assert_almost_eq(CombatRatingFormula.calculate_action_gauge_rate(80), 150.0, 0.0001)
	var rate_15: float = CombatRatingFormula.calculate_action_gauge_rate(15)
	var rate_45: float = CombatRatingFormula.calculate_action_gauge_rate(45)
	assert_gt(rate_45, rate_15)
	assert_lt(rate_45 / rate_15, 1.25)
	var extreme_mult: float = CombatRatingFormula.calculate_initiative_speed_multiplier(100000)
	assert_lt(extreme_mult, 2.0)
	assert_gt(extreme_mult, 1.99)
	assert_true(CombatRatingFormula.is_rating_stat(StatEnums.Type.INITIATIVE))
	var init_summary: Dictionary = CombatRatingFormula.estimate_stage_rating_summary(
		StatEnums.Type.INITIATIVE,
		45,
		1,
		enc
	)
	assert_false(init_summary.is_empty())
	assert_eq(str(init_summary["stage_label"]), "1-10")
	assert_gt(float(init_summary["turn_ratio"]), 0.0)
	assert_gt(float(init_summary["speed_multiplier"]), 1.0)
	assert_false(str(init_summary["text"]).is_empty())


func test_initiative_diminishing_returns_caps_turn_ratio_in_battle() -> void:
	var hero_char: Character = Character.new("init_h", "Flash", 100, "", 0, "knight")
	hero_char.get_total_stats().get_by_type(StatEnums.Type.INITIATIVE).add(100, StatEnums.ModifierCategory.EQUIPMENT)
	var hero_m: Member = Member.new(hero_char, true, 0)
	var enc: StageEncounter = StageEncounter.new({
		"map_id": "init_cap_test",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [EnemyDefinition.get_by_id("goblin_raider")],
	})

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 808
	var engine: CombatEngine = CombatEngine.new()
	engine.auto_battle = false
	engine.setup([hero_m], enc, rng)

	var hero_u: CombatUnit = engine.heroes[0]
	var enemy_u: CombatUnit = engine.enemies[0]
	hero_u.max_hp = 50000
	hero_u.current_hp = 50000
	enemy_u.max_hp = 50000
	enemy_u.current_hp = 50000
	assert_eq(hero_u.get_effective_initiative(), 115)
	assert_eq(enemy_u.get_effective_initiative(), 11)

	var hero_turns: int = 0
	var enemy_turns: int = 0
	for step_idx: int in range(30):
		var evt: CombatActionEvent = engine.step_turn()
		assert_not_null(evt)
		if step_idx == 0:
			assert_eq(evt.actor_uid, hero_u.uid, "Higher Initiative hero must act first.")
		if evt.actor_uid == hero_u.uid:
			hero_turns += 1
		elif evt.actor_uid == enemy_u.uid:
			enemy_turns += 1

	assert_gt(enemy_turns, 0)
	assert_gt(hero_turns, enemy_turns)
	assert_lt(float(hero_turns) / float(enemy_turns), 1.8)


func test_dot_and_hot_events_emit_status_metadata_and_localized_summaries() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	var hero_m: Member = Member.new(Character.new("dh0", "Kristina", 1200, "", -1, "knight"), true, 0)
	var enc: StageEncounter = StageEncounter.new({
		"map_id": "dot_log_test",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [EnemyDefinition.get_by_id("forest_archer")],
	})
	var engine: CombatEngine = CombatEngine.new()
	engine.setup([hero_m], enc, rng)
	var hero_u: CombatUnit = engine.heroes[0]
	var enemy_u: CombatUnit = engine.enemies[0]
	var emitted: Array[CombatActionEvent] = []
	engine.action_resolved.connect(func(ev: CombatActionEvent) -> void:
		emitted.append(ev)
	)

	var poison_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("poison")
	var burn_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("burn")
	var regen_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("regen")
	var shield_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("shield")

	# Poison x2 on Briar Archer -> EN & DE summaries
	TranslationServer.set_locale("en")
	enemy_u.display_name = "Briar Archer"
	enemy_u.apply_status(poison_def, 3, 14, hero_u.uid, "ranger_venom_volley")
	enemy_u.apply_status(poison_def, 3, 14, hero_u.uid, "ranger_venom_volley")
	emitted.clear()
	engine.tick_debug_statuses(enemy_u)
	assert_eq(emitted.size(), 1)
	assert_eq(emitted[0].kind, CombatActionEvent.Kind.DOT_TICK)
	assert_eq(emitted[0].status_id, "poison")
	assert_eq(emitted[0].status_stacks, 2)
	assert_eq(emitted[0].actor_name, "#1 Briar Archer")
	assert_eq(emitted[0].summary, "#1 Briar Archer: Poison x2 Tick")

	TranslationServer.set_locale("de")
	enemy_u.display_name = "Dornen-Schütze"
	emitted.clear()
	engine.tick_debug_statuses(enemy_u)
	assert_eq(emitted.size(), 1)
	assert_eq(emitted[0].actor_name, "#1 Dornen-Schütze")
	assert_eq(emitted[0].summary, "#1 Dornen-Schütze: Gift x2 Tick")

	# Burn with partial shield, Burn with full shield, and Regen HoT each emit separately
	TranslationServer.set_locale("en")
	hero_u.current_hp = maxi(1, hero_u.max_hp - 100)
	hero_u.apply_status(shield_def, 2, 10, hero_u.uid, "knight_iron_bastion")
	hero_u.apply_status(burn_def, 2, 25, enemy_u.uid, "mage_fireball")
	hero_u.apply_status(regen_def, 2, 30, hero_u.uid, "cleric_radiant_aegis")
	emitted.clear()
	engine.tick_debug_statuses(hero_u)
	assert_eq(emitted.size(), 2)
	assert_eq(emitted[0].kind, CombatActionEvent.Kind.DOT_TICK)
	assert_eq(emitted[0].status_id, "burn")
	assert_eq(emitted[0].status_stacks, 1)
	assert_eq(emitted[0].summary, "Kristina: Burn Tick")
	assert_eq(emitted[1].kind, CombatActionEvent.Kind.HOT_TICK)
	assert_eq(emitted[1].status_id, "regen")
	assert_eq(emitted[1].summary, "Kristina: Regeneration +30 HP")

	# Full shield absorption on Burn tick
	hero_u.status_effects.clear()
	hero_u.apply_status(shield_def, 2, 50, hero_u.uid, "knight_iron_bastion")
	hero_u.apply_status(burn_def, 2, 18, enemy_u.uid, "mage_fireball")
	emitted.clear()
	engine.tick_debug_statuses(hero_u)
	assert_eq(emitted.size(), 1)
	assert_eq(emitted[0].status_id, "burn")
	assert_eq(emitted[0].summary, "Kristina: Burn Tick")

	TranslationServer.set_locale(prev_locale)


func test_spore_poison_deals_heavy_hp_scaled_dot_and_is_cleansed_by_holy_mend() -> void:
	var knight_char: Character = Character.new("k_spore", "Bram", 100, "", 0, "knight")
	var cleric_char: Character = Character.new(
		"c_spore", "Kira", 100, "", 0, "cleric", null, null, {}, [], {}, null, {}, {},
		[], ["cleric_holy_mend"]
	)
	var knight_m: Member = Member.new(knight_char, true, 0)
	var cleric_m: Member = Member.new(cleric_char, true, 1)

	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(21)
	assert_eq(enc.enemies[0].id, "mushroom")

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 404
	var engine: CombatEngine = CombatEngine.new()
	engine.auto_battle = false
	engine.setup([knight_m, cleric_m], enc, rng)

	var emitted: Array[CombatActionEvent] = []
	engine.action_resolved.connect(func(ev: CombatActionEvent) -> void:
		emitted.append(ev)
	)

	var knight_u: CombatUnit = engine.heroes[0]
	var cleric_u: CombatUnit = engine.heroes[1]
	var mush_u: CombatUnit = engine.enemies[0]
	var toxin_skill: SkillDefinition = SkillDefinition.get_by_id("enemy_spore_toxin")
	var mend_skill: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	assert_not_null(toxin_skill)
	assert_not_null(mend_skill)

	# Prevent death during stacked DoT verification
	knight_u.max_hp = 1000
	knight_u.current_hp = 1000

	var cast1: CombatActionEvent = engine.execute_debug_skill(mush_u, toxin_skill, true)
	assert_not_null(cast1)
	assert_true(knight_u.has_status("spore_poison"))

	var spore_inst: StatusEffectInstance = null
	for inst: StatusEffectInstance in knight_u.status_effects:
		if inst != null and inst.definition != null and inst.definition.id == "spore_poison":
			spore_inst = inst
			break
	assert_not_null(spore_inst)
	assert_eq(spore_inst.remaining_turns, 4)
	assert_eq(spore_inst.stacks, 1)
	var mush_m: int = mush_u.get_effective_stat(StatEnums.Type.M_DAMAGE)
	var expected_potency: int = maxi(10, int(round(float(knight_u.max_hp) * 0.12 + float(mush_m) * 0.55)))
	assert_eq(spore_inst.potency, expected_potency)

	# Tick 1 stack and verify purple spore color
	emitted.clear()
	engine.tick_debug_statuses(knight_u)
	assert_eq(emitted.size(), 1)
	assert_eq(emitted[0].kind, CombatActionEvent.Kind.DOT_TICK)
	assert_eq(emitted[0].status_id, "spore_poison")
	assert_eq(CombatLogFormatter.get_event_color(emitted[0]), CombatLogFormatter.COLOR_SPORE_POISON)
	assert_eq(int(emitted[0].targets[0].get("damage", 0)), expected_potency)

	# Stack a second application, then verify cleric_holy_mend removes all stacks at once
	var cast2: CombatActionEvent = engine.execute_debug_skill(mush_u, toxin_skill, true)
	assert_not_null(cast2)
	assert_eq(spore_inst.stacks, 2)
	knight_u.current_hp = mini(knight_u.current_hp, int(floor(float(knight_u.max_hp) * 0.5)))

	var mend_evt: CombatActionEvent = engine.execute_debug_skill(cleric_u, mend_skill, true)
	assert_not_null(mend_evt)
	assert_false(knight_u.has_status("spore_poison"))


func test_razor_weed_true_damage_ignores_defense_and_block_and_dandelion_heals_with_regen() -> void:
	var knight_char: Character = Character.new("k_weed", "Bram", 100, "", 0, "knight")
	knight_char.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).add(500, StatEnums.ModifierCategory.EQUIPMENT)
	knight_char.get_total_stats().get_by_type(StatEnums.Type.BLOCK_CHANCE).add(100, StatEnums.ModifierCategory.EQUIPMENT)
	knight_char.get_total_stats().get_by_type(StatEnums.Type.CRIT_RESISTANCE).add(1000, StatEnums.ModifierCategory.EQUIPMENT)
	knight_char.get_total_stats().get_by_type(StatEnums.Type.EVASION).add(-100, StatEnums.ModifierCategory.EQUIPMENT)
	var knight_m: Member = Member.new(knight_char, true, 0)

	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(32)
	assert_eq(enc.enemies[0].id, "razor_weed")
	assert_eq(enc.enemies[2].id, "dandelion_healer")

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 909
	var engine: CombatEngine = CombatEngine.new()
	engine.auto_battle = false
	engine.setup([knight_m], enc, rng)

	var knight_u: CombatUnit = engine.heroes[0]
	var weed_u: CombatUnit = engine.enemies[0]
	var weed2_u: CombatUnit = engine.enemies[1]
	var dand_u: CombatUnit = engine.enemies[2]
	var paper_cut: SkillDefinition = SkillDefinition.get_by_id("enemy_paper_cut")
	var pollen_patch: SkillDefinition = SkillDefinition.get_by_id("enemy_pollen_patch")
	var soothing_breeze: SkillDefinition = SkillDefinition.get_by_id("enemy_soothing_breeze")
	assert_not_null(paper_cut)
	assert_not_null(pollen_patch)
	assert_not_null(soothing_breeze)

	knight_u.max_hp = 5000
	knight_u.current_hp = 5000
	var expected_true_dmg: int = maxi(1, int(round(float(weed_u.get_effective_stat(StatEnums.Type.P_DAMAGE)) * 0.78)))
	for i: int in range(5):
		var cut_evt: CombatActionEvent = engine.execute_debug_skill(weed_u, paper_cut, true)
		assert_not_null(cut_evt)
		var tgt_rec: Dictionary = cut_evt.targets[0]
		assert_false(bool(tgt_rec.get("is_blocked", false)), "TRUE damage must bypass Block.")
		assert_false(bool(tgt_rec.get("is_crit", false)))
		assert_eq(int(tgt_rec.get("damage", 0)), expected_true_dmg, "TRUE damage must ignore P_DEFENSE.")

	# Dandelion heals lowest-HP ally and applies regen AoE
	weed_u.current_hp = maxi(1, weed_u.max_hp - 120)
	var hp_before: int = weed_u.current_hp
	var heal_evt: CombatActionEvent = engine.execute_debug_skill(dand_u, pollen_patch, true)
	assert_not_null(heal_evt)
	assert_gt(weed_u.current_hp, hp_before)

	var breeze_evt: CombatActionEvent = engine.execute_debug_skill(dand_u, soothing_breeze, true)
	assert_not_null(breeze_evt)
	for ally: CombatUnit in [weed_u, weed2_u, dand_u]:
		assert_true(ally.has_status("regen"))
		for inst: StatusEffectInstance in ally.status_effects:
			if inst != null and inst.definition != null and inst.definition.id == "regen":
				assert_eq(inst.remaining_turns, 2)


