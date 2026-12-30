class_name CombatBalancingSimulator
extends RefCounted

## UI-free headless Monte-Carlo combat simulator driving CombatEngine directly with
## realistic action-duration timer estimation, custom party/preset/save_db loading,
## streaming metric aggregation, and targeted outlier CombatReplayRecord JSON export.

const DEFAULT_STARTER_TEAM_PATH: String = "res://data/starter_team.tres"
const DEFAULT_PRE_TURN_DELAY_SEC: float = 0.18
const DEFAULT_POST_ACTION_DELAY_SEC: float = 0.12
const DEFAULT_STATUS_TICK_DURATION_SEC: float = 0.36
const DEFAULT_OUTLIER_RULES: Array[String] = [
	"first_defeat",
	"timeout",
	"earliest_hero_death",
	"biggest_crit_spike",
	"slowest_victory",
	"fastest_victory",
]

const RARITY_NAME_MAP: Dictionary = {
	"common": ItemEnums.RarityType.COMMON,
	"uncommon": ItemEnums.RarityType.UNCOMMON,
	"rare": ItemEnums.RarityType.RARE,
	"epic": ItemEnums.RarityType.EPIC,
	"legendary": ItemEnums.RarityType.LEGENDARY,
	"mythic": ItemEnums.RarityType.MYTHIC,
}


static func estimate_event_duration(event: CombatActionEvent, engine: CombatEngine) -> float:
	if event == null:
		return 0.0
	match event.kind:
		CombatActionEvent.Kind.PASSIVE_TRIGGER, CombatActionEvent.Kind.BATTLE_ENDED:
			return 0.0
		CombatActionEvent.Kind.DOT_TICK, CombatActionEvent.Kind.HOT_TICK, CombatActionEvent.Kind.STUN_SKIP:
			return DEFAULT_STATUS_TICK_DURATION_SEC
		CombatActionEvent.Kind.BASIC_ATTACK, CombatActionEvent.Kind.SKILL_CAST:
			var actor: CombatUnit = engine.get_unit_by_uid(event.actor_uid) if engine != null else null
			var spec: Dictionary = (
				CombatVisualProfile.get_basic_attack_spec(actor)
				if event.kind == CombatActionEvent.Kind.BASIC_ATTACK
				else CombatVisualProfile.get_skill_spec(event.skill_id, actor)
			)
			var delivery: CombatVisualProfile.DeliveryMode = int(spec.get("delivery", CombatVisualProfile.DeliveryMode.TARGET_VFX)) as CombatVisualProfile.DeliveryMode
			match delivery:
				CombatVisualProfile.DeliveryMode.MELEE_LEAP, CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE:
					var strike_sec: float = (0.08 + 0.09 * float(maxi(0, event.hit_count - 1))) if event.hit_count > 1 else 0.11
					return 0.10 + 0.18 + strike_sec + 0.17 + DEFAULT_POST_ACTION_DELAY_SEC
				CombatVisualProfile.DeliveryMode.PROJECTILE:
					var p_dur: float = float(spec.get("projectile_duration", 0.34))
					var p_spd: float = maxf(0.1, float(spec.get("projectile_speed_mult", 1.0)))
					var extra_bolts: float = float(clampi(event.hit_count, 1, 3) - 1) * 0.075
					return 0.10 + (p_dur / p_spd) + extra_bolts + DEFAULT_POST_ACTION_DELAY_SEC
				CombatVisualProfile.DeliveryMode.PROJECTILE_VOLLEY:
					var v_dur: float = float(spec.get("projectile_duration", 0.34))
					var v_spd: float = maxf(0.1, float(spec.get("projectile_speed_mult", 1.0)))
					var stagger: float = float(maxi(0, event.targets.size() - 1)) * 0.05
					return 0.10 + (v_dur / v_spd) + stagger + DEFAULT_POST_ACTION_DELAY_SEC
				_:
					return 0.10 + 0.30 + DEFAULT_POST_ACTION_DELAY_SEC
	return 0.0


static func parse_stages(scenario: Dictionary, map_def: MapDefinition) -> Array[int]:
	var max_stage: int = maxi(1, map_def.get_effective_stage_count()) if map_def != null else 30
	var raw_list: Array[int] = []

	if scenario.has("stages") and scenario["stages"] is Array:
		for v: Variant in scenario["stages"] as Array:
			raw_list.append(clampi(int(v), 1, max_stage))
	elif scenario.has("stages_spec") and not str(scenario["stages_spec"]).strip_edges().is_empty():
		var spec_str: String = str(scenario["stages_spec"]).strip_edges()
		for part: String in spec_str.split(",", false):
			var token: String = part.strip_edges()
			if token.contains("-"):
				var step_val: int = 1
				var range_part: String = token
				if token.contains(":"):
					var step_split: PackedStringArray = token.split(":", false)
					range_part = step_split[0].strip_edges()
					if step_split.size() >= 2:
						step_val = maxi(1, int(step_split[1].strip_edges()))
				var bounds: PackedStringArray = range_part.split("-", false)
				if bounds.size() >= 2:
					var lo: int = clampi(int(bounds[0].strip_edges()), 1, max_stage)
					var hi: int = clampi(int(bounds[1].strip_edges()), 1, max_stage)
					if lo <= hi:
						var s: int = lo
						while s <= hi:
							raw_list.append(s)
							s += step_val
			elif token.is_valid_int():
				raw_list.append(clampi(int(token), 1, max_stage))
	elif scenario.has("stage_from") or scenario.has("stage_to"):
		var lo_s: int = clampi(int(scenario.get("stage_from", 1)), 1, max_stage)
		var hi_s: int = clampi(int(scenario.get("stage_to", lo_s)), 1, max_stage)
		var st_step: int = maxi(1, int(scenario.get("stage_step", 1)))
		var cur_s: int = lo_s
		while cur_s <= hi_s:
			raw_list.append(cur_s)
			cur_s += st_step
	else:
		raw_list.append(clampi(int(scenario.get("stage_number", 1)), 1, max_stage))

	var deduped: Array[int] = []
	var seen: Dictionary = {}
	for stage_num: int in raw_list:
		if not seen.has(stage_num):
			seen[stage_num] = true
			deduped.append(stage_num)
	if deduped.is_empty():
		deduped.append(1)
	return deduped


static func parse_prestiges(scenario: Dictionary) -> Array[int]:
	var max_p: int = GameConfiguration.get_max_prestige_level()
	var raw_list: Array[int] = []

	if scenario.has("prestiges") and scenario["prestiges"] is Array:
		for v: Variant in scenario["prestiges"] as Array:
			raw_list.append(clampi(int(v), 0, max_p))
	elif scenario.has("prestige_spec") and not str(scenario["prestige_spec"]).strip_edges().is_empty():
		var spec_str: String = str(scenario["prestige_spec"]).strip_edges()
		for part: String in spec_str.split(",", false):
			var token: String = part.strip_edges()
			if token.contains("-"):
				var step_val: int = 1
				var range_part: String = token
				if token.contains(":"):
					var step_split: PackedStringArray = token.split(":", false)
					range_part = step_split[0].strip_edges()
					if step_split.size() >= 2:
						step_val = maxi(1, int(step_split[1].strip_edges()))
				var bounds: PackedStringArray = range_part.split("-", false)
				if bounds.size() >= 2:
					var lo: int = clampi(int(bounds[0].strip_edges()), 0, max_p)
					var hi: int = clampi(int(bounds[1].strip_edges()), 0, max_p)
					if lo <= hi:
						var p_val: int = lo
						while p_val <= hi:
							raw_list.append(p_val)
							p_val += step_val
			elif token.is_valid_int():
				raw_list.append(clampi(int(token), 0, max_p))
	elif scenario.has("prestige_from") or scenario.has("prestige_to"):
		var lo_p: int = clampi(int(scenario.get("prestige_from", 0)), 0, max_p)
		var hi_p: int = clampi(int(scenario.get("prestige_to", lo_p)), 0, max_p)
		var p_step: int = maxi(1, int(scenario.get("prestige_step", 1)))
		var cur_p: int = lo_p
		while cur_p <= hi_p:
			raw_list.append(cur_p)
			cur_p += p_step
	elif scenario.has("prestige_level"):
		raw_list.append(clampi(int(scenario.get("prestige_level", 0)), 0, max_p))
	elif scenario.has("prestige"):
		raw_list.append(clampi(int(scenario.get("prestige", 0)), 0, max_p))
	else:
		raw_list.append(0)

	var deduped: Array[int] = []
	var seen: Dictionary = {}
	for p_item: int in raw_list:
		if not seen.has(p_item):
			seen[p_item] = true
			deduped.append(p_item)
	if deduped.is_empty():
		deduped.append(0)
	return deduped


static func build_team_from_spec(scenario: Dictionary, registry: ItemRegistry) -> Team:
	var resolved_reg: ItemRegistry = registry if registry != null else ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	if scenario.has("heroes") and scenario["heroes"] is Array and not (scenario["heroes"] as Array).is_empty():
		var members: Array[Member] = []
		var raw_heroes: Array = scenario["heroes"] as Array
		for idx: int in range(raw_heroes.size()):
			var h_var: Variant = raw_heroes[idx]
			if not (h_var is Dictionary):
				continue
			var m: Member = _build_member_from_dict(h_var as Dictionary, idx, resolved_reg)
			if m != null:
				members.append(m)
		return Team.new(members, "sim_custom_team")

	var preset: String = str(scenario.get("team_preset", "starter")).strip_edges().to_lower()
	if preset == "save_db":
		var db_path: String = str(scenario.get("save_db_path", DatabaseService.DEFAULT_DB_PATH)).strip_edges()
		if db_path.is_empty():
			db_path = DatabaseService.DEFAULT_DB_PATH
		var db: DatabaseService = DatabaseService.new(db_path)
		if db.open():
			var loaded: Team = TeamRepository.load_team(db, TeamRepository.PLAYER_TEAM_ID, resolved_reg)
			db.close()
			if loaded != null:
				_apply_team_overrides(loaded, scenario, resolved_reg)
				return loaded
		return Team.new([], "sim_empty_save_team")

	var starter_cfg: StarterTeamConfig = ResourceLoader.load(DEFAULT_STARTER_TEAM_PATH) as StarterTeamConfig
	var starter_team: Team = starter_cfg.create_team("sim_starter_team", resolved_reg) if starter_cfg != null else Team.new([], "sim_empty_team")
	_apply_team_overrides(starter_team, scenario, resolved_reg)
	return starter_team


static func run_single_battle(
	team: Team,
	encounter: StageEncounter,
	seed_value: int,
	options: Dictionary = {},
	aggregator: CombatBalancingAggregator = null,
	run_index: int = 0
) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value

	var cleared_buff: float = maxf(0.0, float(options.get("cleared_stage_buff_bonus", 0.0)))
	var time_limit: float = float(options.get("battle_time_limit", GameConfiguration.get_battle_timer_seconds()))
	var simulate_timer: bool = bool(options.get("simulate_battle_timer", true))
	var record_replay: bool = bool(options.get("record_replay", false))
	var auto_battle: bool = bool(options.get("auto_battle", true))
	var max_turns: int = maxi(1, int(options.get("max_turns", CombatEngine.MAX_TURNS)))

	var engine: CombatEngine = CombatEngine.new()
	engine.auto_battle = auto_battle
	var members: Array[Member] = []
	if team != null:
		members = team.active_members
	engine.setup(members, encounter, rng, cleared_buff, time_limit, team)

	var recorder: CombatReplayRecorder = null
	if record_replay:
		recorder = CombatReplayRecorder.new()
		recorder.attach(engine, CombatReplayRecord.MODE_BALANCING_SIM, team)

	var turn_duration_holder: Array[float] = [0.0]
	var action_cb: Callable = func(ev: CombatActionEvent) -> void:
		if aggregator != null:
			aggregator.on_action_resolved(ev, engine)
		turn_duration_holder[0] += estimate_event_duration(ev, engine)
	engine.action_resolved.connect(action_cb)

	if aggregator != null:
		aggregator.begin_run(run_index, seed_value, engine)

	if simulate_timer and time_limit > 0.0:
		engine.advance_battle_time(DEFAULT_PRE_TURN_DELAY_SEC)

	var steps: int = 0
	while engine.outcome == CombatResult.Outcome.ONGOING and steps < max_turns:
		turn_duration_holder[0] = 0.0
		var evt: CombatActionEvent = engine.step_turn()
		steps += 1
		if evt == null:
			break
		if simulate_timer and engine.outcome == CombatResult.Outcome.ONGOING and turn_duration_holder[0] > 0.0:
			engine.advance_battle_time(turn_duration_holder[0])

	if engine.outcome == CombatResult.Outcome.ONGOING:
		engine.run_to_completion(0)

	var result: CombatResult = engine.build_result()
	if engine.action_resolved.is_connected(action_cb):
		engine.action_resolved.disconnect(action_cb)

	var replay_rec: CombatReplayRecord = null
	if recorder != null:
		replay_rec = recorder.get_finalized_record()
		if replay_rec == null:
			replay_rec = recorder.finalize(result)
		if replay_rec != null:
			var scen_name: String = str(options.get("scenario_name", "balancing_sim"))
			var stage_code: String = PrestigeScaling.format_stage_code(
				encounter.map_tier if encounter != null else 1,
				encounter.stage_number if encounter != null else 1,
				encounter.prestige_level if encounter != null else 0
			)
			replay_rec.side_a_label = scen_name
			replay_rec.side_b_label = "%s %s (seed %d)" % [
				encounter.map_id if encounter != null else "",
				stage_code,
				seed_value,
			]

	if aggregator != null:
		aggregator.end_run(result, engine)

	return {
		"result": result,
		"replay_record": replay_rec,
		"seed": seed_value,
	}


static func run_scenario_stage(
	scenario: Dictionary,
	map_def: MapDefinition,
	stage_number: int,
	registry: ItemRegistry = null,
	prestige_level: int = -1
) -> Dictionary:
	var resolved_reg: ItemRegistry = registry if registry != null else ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var team: Team = build_team_from_spec(scenario, resolved_reg)
	var eff_prestige: int = (
		PrestigeScaling.clamp_prestige(prestige_level)
		if prestige_level >= 0
		else PrestigeScaling.clamp_prestige(int(scenario.get("prestige_level", scenario.get("prestige", 0))))
	)
	var encounter: StageEncounter = map_def.build_encounter(stage_number, eff_prestige)
	var runs: int = maxi(1, int(scenario.get("runs", 30)))
	var base_seed: int = int(scenario.get("base_seed", 1000))
	var scenario_name: String = str(scenario.get("name", "default"))
	var scenario_key: String = "%s|%s|%d" % [scenario_name, map_def.id, stage_number]
	if eff_prestige > 0:
		scenario_key += "|P%d" % eff_prestige

	var options: Dictionary = {
		"scenario_name": scenario_name,
		"cleared_stage_buff_bonus": float(scenario.get("cleared_stage_buff_bonus", 0.0)),
		"battle_time_limit": float(scenario.get("battle_time_limit", GameConfiguration.get_battle_timer_seconds())),
		"simulate_battle_timer": bool(scenario.get("simulate_battle_timer", true)),
		"auto_battle": bool(scenario.get("auto_battle", true)),
		"max_turns": int(scenario.get("max_turns", CombatEngine.MAX_TURNS)),
		"record_replay": false,
	}

	var aggregator: CombatBalancingAggregator = CombatBalancingAggregator.new()
	for i: int in range(runs):
		run_single_battle(team, encounter, base_seed + i, options, aggregator, i)

	var summary: Dictionary = aggregator.build_summary({
		"scenario_name": scenario_name,
		"scenario_key": scenario_key,
		"map_id": map_def.id,
		"stage_number": stage_number,
		"prestige_level": eff_prestige,
		"enemy_count": encounter.enemies.size(),
		"overflow_enemies": encounter.overflow_enemies,
		"overflow_stat_multiplier": snappedf(encounter.overflow_stat_multiplier, 0.0001),
		"is_boss_stage": encounter.is_boss_stage,
		"base_seed": base_seed,
	})

	var export_cfg: Variant = scenario.get("export_outliers", null)
	if export_cfg is Dictionary:
		var exp_dict: Dictionary = export_cfg as Dictionary
		var out_dir: String = str(exp_dict.get("output_dir", "")).strip_edges()
		if not out_dir.is_empty():
			var max_replays: int = maxi(0, int(exp_dict.get("max_replays", 5)))
			var rules: Array[String] = []
			var raw_rules: Variant = exp_dict.get("rules", [])
			if raw_rules is Array and not (raw_rules as Array).is_empty():
				for r_var: Variant in raw_rules as Array:
					rules.append(str(r_var))
			else:
				rules = DEFAULT_OUTLIER_RULES.duplicate()

			var candidates: Dictionary = aggregator.get_outlier_candidates()
			var used_seeds: Dictionary = {}
			var exported_list: Array[Dictionary] = []
			var replay_opts: Dictionary = options.duplicate()
			replay_opts["record_replay"] = true
			for rule_name: String in rules:
				if exported_list.size() >= max_replays:
					break
				if not candidates.has(rule_name):
					continue
				var cand: Dictionary = candidates[rule_name] as Dictionary
				var cand_seed: int = int(cand.get("seed", 0))
				if used_seeds.has(cand_seed):
					continue
				used_seeds[cand_seed] = true
				var res_dict: Dictionary = run_single_battle(team, encounter, cand_seed, replay_opts, null, int(cand.get("run_index", 0)))
				var rec: CombatReplayRecord = res_dict.get("replay_record", null) as CombatReplayRecord
				if rec == null:
					continue
				var safe_name: String = scenario_name.replace(" ", "_").replace("/", "_")
				var p_suffix: String = ("_p%d" % eff_prestige) if eff_prestige > 0 else ""
				var file_name: String = "%s_%s_s%d%s_%s_seed%d.json" % [safe_name, map_def.id, stage_number, p_suffix, rule_name, cand_seed]
				var full_path: String = out_dir.path_join(file_name)
				if rec.save_to_json_file(full_path, false):
					exported_list.append({
						"rule": rule_name,
						"seed": cand_seed,
						"path": full_path,
						"replay_id": rec.replay_id,
						"note": str(cand.get("note", "")),
					})
			summary["exported_replays"] = exported_list

	return summary


static func run_matrix(config: Dictionary, registry: ItemRegistry = null) -> Dictionary:
	var resolved_reg: ItemRegistry = registry if registry != null else ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var defaults: Dictionary = config.get("defaults", {}) as Dictionary if config.get("defaults", null) is Dictionary else {}
	var raw_scenarios: Variant = config.get("scenarios", [])
	var scenario_list: Array = raw_scenarios as Array if raw_scenarios is Array else []
	var results: Array[Dictionary] = []

	for raw_s: Variant in scenario_list:
		if not (raw_s is Dictionary):
			continue
		var merged: Dictionary = defaults.duplicate(true)
		var s_dict: Dictionary = raw_s as Dictionary
		for k: Variant in s_dict.keys():
			merged[k] = s_dict[k]

		var map_id: String = str(merged.get("map_id", "map_whispering_woods"))
		var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
		if map_def == null:
			map_def = MapDefinition.get_first_map()
		if map_def == null:
			continue

		var stages: Array[int] = parse_stages(merged, map_def)
		var prestiges: Array[int] = parse_prestiges(merged)
		for stage_num: int in stages:
			if not map_def.is_battle_stage(stage_num):
				continue
			for p_lvl: int in prestiges:
				results.append(run_scenario_stage(merged, map_def, stage_num, resolved_reg, p_lvl))

	return {
		"meta": {
			"schema_version": CombatReplayRecord.SCHEMA_VERSION,
			"generated_at_utc": int(Time.get_unix_time_from_system()),
			"scenario_count": results.size(),
		},
		"scenarios": results,
	}


static func _build_member_from_dict(data: Dictionary, idx: int, registry: ItemRegistry) -> Member:
	var char_id: String = str(data.get("id", "sim_hero_%d" % idx))
	var display_name: String = str(data.get("name", char_id))
	var class_id: String = str(data.get("class_id", ClassVisualProfile.DEFAULT_CLASS_ID))
	var exp_val: int = int(data.get("experience", 0))
	if data.has("level"):
		exp_val = ExpTable.get_xp_for_level(maxi(1, int(data["level"])))

	var rarity_type: ItemEnums.RarityType = _parse_rarity_type(data.get("rarity_type", int(ItemEnums.RarityType.COMMON)))
	var rarity_obj: Rarity = registry.get_rarity(rarity_type) if registry != null else null
	if rarity_obj == null:
		rarity_obj = Rarity.get_default(rarity_type)

	var eq_rarity_type: ItemEnums.RarityType = _parse_rarity_type(data.get("equipment_rarity_type", int(ItemEnums.RarityType.COMMON)))
	var eq_group: EquipmentGroup = EquipmentGroup.new()
	var raw_eq: Variant = data.get("equipment_ids", [])
	if raw_eq is Array and registry != null:
		for eq_id_var: Variant in raw_eq as Array:
			var def_id: String = str(eq_id_var).strip_edges()
			if def_id.is_empty():
				continue
			var item_obj: Item = registry.create_item_from_record("", def_id, eq_rarity_type)
			if item_obj is Equipment:
				eq_group.swap_or_add_equipment(item_obj as Equipment)

	var spent_stats: Dictionary = {}
	var raw_spent: Variant = data.get("spent_stats", {})
	if raw_spent is Dictionary:
		var sp_dict: Dictionary = raw_spent as Dictionary
		for raw_k: Variant in sp_dict.keys():
			var s_type: int = _parse_stat_type(raw_k)
			if s_type >= 0:
				spent_stats[s_type] = maxi(0, int(sp_dict[raw_k]))

	var stat_rolls: Dictionary = {}
	var raw_rolls: Variant = data.get("stat_rolls", {})
	if raw_rolls is Dictionary:
		var rl_dict: Dictionary = raw_rolls as Dictionary
		for raw_k: Variant in rl_dict.keys():
			var r_type: int = _parse_stat_type(raw_k)
			if r_type >= 0:
				stat_rolls[r_type] = int(rl_dict[raw_k])

	var unlocked_nodes: Array[String] = _to_string_array(data.get("unlocked_skill_nodes", []))
	var equipped_skills: Array[String] = _to_string_array(data.get("equipped_skills", []))
	var equipped_passives: Array[String] = _to_string_array(data.get("equipped_passives", []))

	var skill_exp: Dictionary = {}
	var raw_sk_exp: Variant = data.get("skill_experience", {})
	if raw_sk_exp is Dictionary:
		for raw_sid: Variant in (raw_sk_exp as Dictionary).keys():
			skill_exp[str(raw_sid)] = maxi(0, int((raw_sk_exp as Dictionary)[raw_sid]))
	var raw_sk_lvl: Variant = data.get("skill_levels", {})
	if raw_sk_lvl is Dictionary:
		for raw_sid: Variant in (raw_sk_lvl as Dictionary).keys():
			skill_exp[str(raw_sid)] = SkillProgression.get_xp_for_level(int((raw_sk_lvl as Dictionary)[raw_sid]))

	var skill_runes: Dictionary = {}
	var raw_runes: Variant = data.get("skill_runes", {})
	if raw_runes is Dictionary and registry != null:
		for raw_sid: Variant in (raw_runes as Dictionary).keys():
			var sid: String = str(raw_sid)
			var raw_slots: Variant = (raw_runes as Dictionary)[raw_sid]
			if not (raw_slots is Dictionary):
				continue
			var parsed_slots: Dictionary = {}
			for raw_slot: Variant in (raw_slots as Dictionary).keys():
				var s_idx: int = int(raw_slot)
				var raw_entry: Variant = (raw_slots as Dictionary)[raw_slot]
				if raw_entry is Dictionary:
					var ed: Dictionary = raw_entry as Dictionary
					var r_id: String = str(ed.get("rune_definition_id", ed.get("id", "")))
					var r_def: RuneDefinition = registry.get_definition(r_id) as RuneDefinition
					var r_typ: ItemEnums.RarityType = _parse_rarity_type(ed.get("rarity_type", int(ItemEnums.RarityType.COMMON)))
					if r_def != null:
						parsed_slots[s_idx] = {"rune_definition_id": r_id, "rarity_type": r_typ, "definition": r_def}
				elif raw_entry is String:
					var r_id_s: String = str(raw_entry)
					var r_def_s: RuneDefinition = registry.get_definition(r_id_s) as RuneDefinition
					if r_def_s != null:
						parsed_slots[s_idx] = {"rune_definition_id": r_id_s, "rarity_type": ItemEnums.RarityType.COMMON, "definition": r_def_s}
			if not parsed_slots.is_empty():
				skill_runes[sid] = parsed_slots

	var ch: Character = Character.new(
		char_id,
		display_name,
		exp_val,
		"",
		0,
		class_id,
		null,
		eq_group,
		spent_stats,
		[],
		stat_rolls,
		rarity_obj,
		skill_exp,
		skill_runes,
		unlocked_nodes,
		equipped_skills,
		equipped_passives
	)

	var form_pos: Vector2 = Team.get_default_formation_position(idx)
	var raw_pos: Variant = data.get("formation_pos", null)
	if raw_pos is Array and (raw_pos as Array).size() >= 2:
		var pa: Array = raw_pos as Array
		form_pos = Vector2(float(pa[0]), float(pa[1]))

	return Member.new(ch, true, idx, form_pos)


static func _apply_team_overrides(team: Team, scenario: Dictionary, registry: ItemRegistry) -> void:
	if team == null:
		return
	var has_level: bool = scenario.has("level_override")
	var has_rarity: bool = scenario.has("rarity_override")
	if not has_level and not has_rarity:
		return
	var target_exp: int = ExpTable.get_xp_for_level(maxi(1, int(scenario.get("level_override", 1)))) if has_level else 0
	var target_rarity: Rarity = null
	if has_rarity:
		var r_type: ItemEnums.RarityType = _parse_rarity_type(scenario.get("rarity_override", int(ItemEnums.RarityType.COMMON)))
		target_rarity = registry.get_rarity(r_type) if registry != null else Rarity.get_default(r_type)
		if target_rarity == null:
			target_rarity = Rarity.get_default(r_type)
	for m: Member in team.active_members:
		if m == null or m.character == null:
			continue
		if has_level and m.character.progression != null:
			var delta_exp: int = target_exp - m.character.progression.experience
			if delta_exp > 0:
				m.character.progression.add_experience(delta_exp)
			elif delta_exp < 0:
				m.character.progression = ProgressionComponent.new(target_exp, 0)
		if has_rarity and target_rarity != null:
			m.character.rarity = target_rarity


static func _parse_rarity_type(raw_val: Variant) -> ItemEnums.RarityType:
	if raw_val is String:
		var key: String = str(raw_val).strip_edges().to_lower()
		if RARITY_NAME_MAP.has(key):
			return int(RARITY_NAME_MAP[key]) as ItemEnums.RarityType
		if key.is_valid_int():
			return clampi(int(key), int(ItemEnums.RarityType.COMMON), int(ItemEnums.RarityType.MYTHIC)) as ItemEnums.RarityType
	return clampi(int(raw_val), int(ItemEnums.RarityType.COMMON), int(ItemEnums.RarityType.MYTHIC)) as ItemEnums.RarityType


static func _parse_stat_type(raw_key: Variant) -> int:
	var s: String = str(raw_key).strip_edges()
	if s.is_valid_int():
		return int(s)
	var upper: String = s.to_upper()
	if StatEnums.Type.has(upper):
		return int(StatEnums.Type[upper])
	return -1


static func _to_string_array(raw_val: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw_val is Array:
		for item: Variant in raw_val as Array:
			var s: String = str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out
