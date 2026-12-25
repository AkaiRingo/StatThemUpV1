extends GutTest

## Unit & integration tests for CombatBalancingAggregator, CombatBalancingSimulator,
## CombatReplayRecord JSON file export/import, outlier viewer compatibility, and A/B diffing.

const BATTLE_REPLAY_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_replay_dialog_view.tscn")
const OUTLIER_DIR: String = "user://test_balancing_outliers"


func before_each() -> void:
	_clean_outlier_dir()
	GameConfiguration.reset_active()
	Dialogs.close_all()
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	GameConfiguration.reset_active()
	_clean_outlier_dir()
	await get_tree().process_frame


func _clean_outlier_dir() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(OUTLIER_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da: DirAccess = DirAccess.open(abs_dir)
	if da != null:
		da.list_dir_begin()
		var fname: String = da.get_next()
		while not fname.is_empty():
			if not da.current_is_dir():
				DirAccess.remove_absolute(abs_dir.path_join(fname))
			fname = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _make_rich_party_scenario() -> Dictionary:
	return {
		"name": "rich_test_party",
		"map_id": "map_whispering_woods",
		"runs": 12,
		"base_seed": 2026,
		"heroes": [
			{
				"id": "bh_k1",
				"name": "Mona",
				"class_id": "knight",
				"level": 10,
				"rarity_type": "rare",
				"formation_pos": [0.84, 0.50],
				"equipment_ids": ["eq_viking_helm", "eq_viking_chest", "eq_viking_sword", "eq_viking_shield"],
				"equipment_rarity_type": "uncommon",
				"equipped_skills": ["knight_shield_bash", "knight_iron_bastion"],
				"equipped_passives": ["passive_knight_unyielding"],
				"skill_levels": {"knight_shield_bash": 3, "knight_iron_bastion": 2},
				"skill_runes": {"knight_shield_bash": {"0": {"rune_definition_id": "rune_bulwark", "rarity_type": "uncommon"}}},
				"spent_stats": {"ENDURANCE": 10, "STRENGTH": 6},
			},
			{
				"id": "bh_m1",
				"name": "Aria",
				"class_id": "mage",
				"level": 10,
				"rarity_type": 3,
				"formation_pos": [0.22, 0.30],
				"equipment_ids": ["eq_mage_helm", "eq_mage_chest"],
				"equipped_skills": ["mage_fireball", "mage_frost_nova"],
				"skill_levels": {"mage_fireball": 3},
				"spent_stats": {"INTELLIGENCE": 12},
			},
			{
				"id": "bh_c1",
				"name": "Clara",
				"class_id": "cleric",
				"level": 10,
				"rarity_type": "rare",
				"formation_pos": [0.22, 0.70],
				"equipment_ids": ["eq_priest_helm", "eq_priest_chest"],
				"equipped_skills": ["cleric_holy_mend", "cleric_radiant_aegis"],
				"equipped_passives": ["passive_cleric_miracle_rescue"],
				"spent_stats": {"WISDOM": 10},
			},
		],
	}


func test_deterministic_repeatability_with_identical_seeds() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var scenario: Dictionary = _make_rich_party_scenario()

	var report_a: Dictionary = CombatBalancingSimulator.run_scenario_stage(scenario, map_def, 10, reg)
	var report_b: Dictionary = CombatBalancingSimulator.run_scenario_stage(scenario, map_def, 10, reg)

	assert_eq(int(report_a["runs"]), 12)
	assert_eq(float(report_a["win_rate"]), float(report_b["win_rate"]))
	assert_eq(report_a["turns"], report_b["turns"])
	assert_eq(report_a["elapsed_seconds"], report_b["elapsed_seconds"])
	assert_eq(report_a["heroes"], report_b["heroes"])
	assert_eq(report_a["death_causes"], report_b["death_causes"])
	assert_eq(report_a["hit_stats"], report_b["hit_stats"])
	assert_eq(report_a["shields"], report_b["shields"])


func test_headless_timer_estimation_triggers_timeout_when_tight_and_skips_when_disabled() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")

	var tight_scenario: Dictionary = {
		"name": "tight_timer",
		"team_preset": "starter",
		"runs": 5,
		"base_seed": 77,
		"battle_time_limit": 2.0,
		"simulate_battle_timer": true,
	}
	var tight_report: Dictionary = CombatBalancingSimulator.run_scenario_stage(tight_scenario, map_def, 10, reg)
	assert_eq(int(tight_report["timeouts"]), 5)
	assert_almost_eq(float(tight_report["timeout_rate"]), 1.0, 0.001)
	assert_almost_eq(float(tight_report["win_rate"]), 0.0, 0.001)
	assert_true((tight_report["outliers"] as Dictionary).has("timeout"))

	var no_timer_scenario: Dictionary = tight_scenario.duplicate(true)
	no_timer_scenario["simulate_battle_timer"] = false
	var no_timer_report: Dictionary = CombatBalancingSimulator.run_scenario_stage(no_timer_scenario, map_def, 10, reg)
	assert_eq(int(no_timer_report["timeouts"]), 0)
	assert_almost_eq(float(no_timer_report["timeout_rate"]), 0.0, 0.001)


func test_custom_hero_builder_applies_level_rarity_gear_skills_runes_passives_and_spent_stats() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var team: Team = CombatBalancingSimulator.build_team_from_spec(_make_rich_party_scenario(), reg)
	assert_eq(team.active_members.size(), 3)

	var mona: Character = team.active_members[0].character
	assert_not_null(mona)
	assert_eq(mona.progression.level, 10)
	assert_eq(mona.get_rarity_type(), ItemEnums.RarityType.RARE)
	assert_not_null(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))
	assert_not_null(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.MAIN_HAND))
	assert_eq(mona.get_skill_level("knight_shield_bash"), 3)
	assert_eq(mona.get_skill_level("knight_iron_bastion"), 2)
	assert_eq(str(mona.get_socketed_rune("knight_shield_bash", 0).get("rune_definition_id", "")), "rune_bulwark")
	assert_eq(mona.get_equipped_passives().size(), 1)
	assert_eq(mona.get_equipped_passives()[0].id, "passive_knight_unyielding")
	var spent_map: Dictionary = mona.get_spent_stats()
	assert_eq(int(spent_map.get(StatEnums.Type.ENDURANCE, 0)), 10)
	assert_eq(int(spent_map.get(StatEnums.Type.STRENGTH, 0)), 6)

	var stages: Array[int] = CombatBalancingSimulator.parse_stages({"stages_spec": "1, 5, 10-16:3, 10"}, MapDefinition.get_by_id("map_whispering_woods"))
	assert_eq(stages, [1, 5, 10, 13, 16])


func test_deep_event_log_metrics_death_causes_mana_shields_passives_periodic_and_hits() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var scenario: Dictionary = _make_rich_party_scenario()
	scenario["runs"] = 10
	var report: Dictionary = CombatBalancingSimulator.run_scenario_stage(scenario, map_def, 10, reg)

	assert_gt((report["death_causes"] as Array).size(), 0)
	assert_gt(int((report["hit_stats"]["heroes"] as Dictionary)["targeted_hits"]), 0)
	assert_gt(int((report["hit_stats"]["enemies"] as Dictionary)["targeted_hits"]), 0)
	assert_gt(int((report["shields"] as Dictionary)["hero_granted"]), 0)
	assert_gte(int((report["shields"] as Dictionary)["hero_absorbed"]), 0)
	assert_gt(int((report["resource_efficiency"] as Dictionary)["hero_skill_casts"]), 0)

	# Direct aggregator verification for passive trigger, mana starvation, DoT/HoT, and stun skips
	var engine: CombatEngine = CombatEngine.new()
	var team: Team = CombatBalancingSimulator.build_team_from_spec(_make_rich_party_scenario(), reg)
	var enc: StageEncounter = map_def.build_encounter(1)
	engine.setup(team.active_members, enc, null, 0.0, 60.0, team)
	var agg: CombatBalancingAggregator = CombatBalancingAggregator.new()
	agg.begin_run(0, 123, engine)

	var h_unit: CombatUnit = engine.heroes[0]
	var e_unit: CombatUnit = engine.enemies[0]
	h_unit.current_mana = CombatEngine.BASIC_ATTACK_MANA_GAIN
	agg.on_action_resolved(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"turn_number": 1,
		"actor_uid": h_unit.uid,
		"source_uid": h_unit.uid,
		"source_id": CombatUnit.BASIC_ATTACK_SOURCE_ID,
		"hit_count": 1,
		"targets": [{"uid": e_unit.uid, "damage": 20, "shield_absorbed": 0, "shield_granted": 0, "heal": 0, "is_crit": true, "is_dodged": false, "is_blocked": false, "statuses_applied": ["stun"], "killed": false}],
	}), engine)
	agg.on_action_resolved(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.STUN_SKIP,
		"turn_number": 2,
		"actor_uid": e_unit.uid,
		"source_uid": e_unit.uid,
		"source_id": "status:stun",
		"status_id": "stun",
		"targets": [],
	}), engine)
	agg.on_action_resolved(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.DOT_TICK,
		"turn_number": 3,
		"actor_uid": e_unit.uid,
		"source_uid": h_unit.uid,
		"source_id": "mage_fireball",
		"status_id": "burn",
		"targets": [{"uid": e_unit.uid, "damage": 15, "shield_absorbed": 0, "shield_granted": 0, "heal": 0, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "killed": true}],
	}), engine)
	agg.on_action_resolved(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.HOT_TICK,
		"turn_number": 4,
		"actor_uid": h_unit.uid,
		"source_uid": h_unit.uid,
		"source_id": "cleric_radiant_aegis",
		"status_id": "regen",
		"targets": [{"uid": h_unit.uid, "damage": 0, "shield_absorbed": 0, "shield_granted": 0, "heal": 12, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "killed": false}],
	}), engine)
	agg.on_action_resolved(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.PASSIVE_TRIGGER,
		"turn_number": 4,
		"actor_uid": h_unit.uid,
		"source_uid": h_unit.uid,
		"source_id": "passive_knight_unyielding",
		"passive_id": "passive_knight_unyielding",
		"targets": [{"uid": h_unit.uid, "damage": 0, "shield_absorbed": 0, "shield_granted": 0, "heal": 55, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "killed": false}],
	}), engine)
	agg.end_run(CombatResult.new({"outcome": CombatResult.Outcome.VICTORY, "turns_taken": 4, "elapsed_seconds": 5.0}), engine)

	var direct_summary: Dictionary = agg.build_summary({"scenario_name": "direct"})
	assert_eq(int((direct_summary["resource_efficiency"] as Dictionary)["hero_mana_starved_turns"]), 1)
	assert_eq(int((direct_summary["resource_efficiency"] as Dictionary)["enemy_stun_skips"]), 1)
	assert_eq(int((direct_summary["periodic_effects"] as Dictionary)["hero_dot_damage"]), 15)
	assert_eq(int((direct_summary["periodic_effects"] as Dictionary)["hero_hot_healing"]), 12)
	assert_eq((direct_summary["passive_triggers"] as Array).size(), 1)
	assert_eq(int(((direct_summary["passive_triggers"] as Array)[0] as Dictionary)["total_heal"]), 55)


func test_outlier_replay_json_export_roundtrip_and_viewer_load() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var map_def: MapDefinition = MapDefinition.get_by_id("map_whispering_woods")
	var scenario: Dictionary = _make_rich_party_scenario()
	scenario["runs"] = 6
	scenario["export_outliers"] = {
		"output_dir": OUTLIER_DIR,
		"max_replays": 3,
	}
	var summary: Dictionary = CombatBalancingSimulator.run_scenario_stage(scenario, map_def, 10, reg)
	var exported: Array = summary.get("exported_replays", []) as Array
	assert_gt(exported.size(), 0)
	assert_lte(exported.size(), 3)

	var first_path: String = str((exported[0] as Dictionary)["path"])
	var loaded_rec: CombatReplayRecord = CombatReplayRecord.load_from_json_file(first_path)
	assert_not_null(loaded_rec)
	assert_eq(loaded_rec.battle_mode, CombatReplayRecord.MODE_BALANCING_SIM)
	assert_gt(loaded_rec.events.size(), 0)

	var player: CombatReplayPlayer = CombatReplayPlayer.new()
	assert_true(player.load_record(loaded_rec, reg))
	assert_eq(player.heroes.size(), 3)

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var replay_view: BattleReplayDialogView = BATTLE_REPLAY_DIALOG_SCENE.instantiate() as BattleReplayDialogView
	replay_view.init(loaded_rec, reg, local_dialogs)
	local_dialogs.open(replay_view, false)
	await get_tree().process_frame
	assert_eq(replay_view.get_party_bar().get_visible_card_count(), 3)
	assert_gt(replay_view.get_log_panel().get_log_entry_count(), 0)
	local_dialogs.close_all()
	await get_tree().process_frame


func test_compare_reports_deltas_and_markdown_output() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var config_base: Dictionary = {
		"defaults": {"map_id": "map_whispering_woods", "stages": [10], "runs": 8, "base_seed": 500},
		"scenarios": [{"name": "cmp_test", "team_preset": "starter", "level_override": 1}],
	}
	var config_cand: Dictionary = {
		"defaults": {"map_id": "map_whispering_woods", "stages": [10], "runs": 8, "base_seed": 500},
		"scenarios": [{"name": "cmp_test", "team_preset": "starter", "level_override": 20}],
	}

	var report_base: Dictionary = CombatBalancingSimulator.run_matrix(config_base, reg)
	var report_cand: Dictionary = CombatBalancingSimulator.run_matrix(config_cand, reg)
	var self_diff: Dictionary = CombatBalancingAggregator.compare_reports(report_base, report_base)
	assert_eq((self_diff["scenarios"] as Array).size(), 1)
	assert_almost_eq(float(((self_diff["scenarios"] as Array)[0] as Dictionary)["win_rate_delta"]), 0.0, 0.0001)

	var diff: Dictionary = CombatBalancingAggregator.compare_reports(report_base, report_cand)
	var c0: Dictionary = (diff["scenarios"] as Array)[0] as Dictionary
	assert_gte(float(c0["win_rate_delta"]), 0.0)
	assert_lt(float(c0["median_turns_delta"]), 0.0)

	var md: String = CombatBalancingAggregator.format_report_markdown(report_cand, diff)
	assert_true(md.contains("# Headless Balancing Report"))
	assert_true(md.contains("A/B Comparison vs Baseline"))
	assert_true(md.contains("cmp_test"))
