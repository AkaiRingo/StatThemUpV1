class_name CombatBalancingAggregator
extends RefCounted

## Streaming Monte-Carlo battle aggregator collecting win/timeout rates, turn/duration percentiles,
## per-unit DPS/HPS/breakdown, death causes, resource/shield/passive/periodic/hit efficiency,
## outlier replay candidates, A/B comparison deltas, and Markdown formatting.

var _runs: int = 0
var _victories: int = 0
var _defeats: int = 0
var _timeouts: int = 0
var _turns_samples: Array[float] = []
var _elapsed_samples: Array[float] = []
var _total_elapsed_sum: float = 0.0
var _hero_survivor_sum: int = 0
var _enemy_survivor_sum: int = 0

var _hero_stats: Dictionary = {}
var _enemy_stats: Dictionary = {}
var _death_causes: Dictionary = {}
var _passive_triggers: Dictionary = {}
var _status_to_heroes: Dictionary = {}
var _status_to_enemies: Dictionary = {}

var _hero_basic_attacks: int = 0
var _hero_skill_casts: int = 0
var _hero_mana_starved_turns: int = 0
var _hero_stun_skips: int = 0
var _enemy_stun_skips: int = 0

var _hero_shield_granted: int = 0
var _hero_shield_absorbed: int = 0
var _enemy_shield_granted: int = 0
var _enemy_shield_absorbed: int = 0

var _hero_dot_damage: int = 0
var _enemy_dot_damage: int = 0
var _hero_hot_healing: int = 0
var _enemy_hot_healing: int = 0

var _hit_stats_heroes: Dictionary = _empty_hit_stats()
var _hit_stats_enemies: Dictionary = _empty_hit_stats()

var _outliers: Dictionary = {}

var _current_run_index: int = -1
var _current_seed: int = 0
var _run_unit_info: Dictionary = {}
var _run_hero_death_turns: Dictionary = {}
var _run_max_hero_single_hit: int = 0
var _run_max_hero_single_hit_meta: Dictionary = {}


static func _empty_hit_stats() -> Dictionary:
	return {
		"targeted_hits": 0,
		"crits": 0,
		"dodges": 0,
		"blocks": 0,
	}


func begin_run(run_index: int, seed_value: int, engine: CombatEngine) -> void:
	_current_run_index = run_index
	_current_seed = seed_value
	_run_unit_info.clear()
	_run_hero_death_turns.clear()
	_run_max_hero_single_hit = 0
	_run_max_hero_single_hit_meta.clear()
	if engine == null:
		return

	for h_unit: CombatUnit in engine.heroes:
		if h_unit == null:
			continue
		var cls_id: String = CombatVisualProfile.get_unit_class_id(h_unit)
		_run_unit_info[h_unit.uid] = {
			"uid": h_unit.uid,
			"name": h_unit.display_name,
			"class_id": cls_id,
			"level": h_unit.level,
			"slot_index": h_unit.slot_index,
			"is_hero": true,
		}
		if not _hero_stats.has(h_unit.uid):
			_hero_stats[h_unit.uid] = {
				"uid": h_unit.uid,
				"name": h_unit.display_name,
				"class_id": cls_id,
				"level": h_unit.level,
				"slot_index": h_unit.slot_index,
				"runs": 0,
				"survivals": 0,
				"death_turn_sum": 0,
				"deaths": 0,
				"damage_done": 0,
				"healing_done": 0,
				"damage_taken": 0,
				"abilities": {},
			}

	for e_unit: CombatUnit in engine.enemies:
		if e_unit == null:
			continue
		var e_key: String = e_unit.enemy_def.id if e_unit.enemy_def != null else e_unit.uid
		var e_cls: String = CombatVisualProfile.get_unit_class_id(e_unit)
		_run_unit_info[e_unit.uid] = {
			"uid": e_unit.uid,
			"key": e_key,
			"name": e_unit.display_name,
			"class_id": e_cls,
			"level": e_unit.level,
			"slot_index": e_unit.slot_index,
			"is_hero": false,
		}
		if not _enemy_stats.has(e_key):
			_enemy_stats[e_key] = {
				"key": e_key,
				"name": e_unit.display_name,
				"class_id": e_cls,
				"level": e_unit.level,
				"is_boss": e_unit.is_boss,
				"runs": 0,
				"survivals": 0,
				"damage_done": 0,
				"healing_done": 0,
				"damage_taken": 0,
				"abilities": {},
			}


func on_action_resolved(event: CombatActionEvent, engine: CombatEngine) -> void:
	if event == null or engine == null:
		return
	if event.kind == CombatActionEvent.Kind.BATTLE_ENDED:
		return

	var actor_info: Dictionary = _resolve_unit_info(event.actor_uid, engine)
	var actor_is_hero: bool = bool(actor_info.get("is_hero", false))
	var source_uid: String = event.source_uid if not event.source_uid.is_empty() else event.actor_uid
	var source_info: Dictionary = _resolve_unit_info(source_uid, engine)
	var source_is_hero: bool = bool(source_info.get("is_hero", actor_is_hero))
	var source_id: String = _resolve_source_id(event)

	match event.kind:
		CombatActionEvent.Kind.BASIC_ATTACK:
			if actor_is_hero:
				_hero_basic_attacks += 1
				var actor_unit: CombatUnit = engine.get_unit_by_uid(event.actor_uid)
				if actor_unit != null and _was_hero_mana_starved(actor_unit, event.hit_count):
					_hero_mana_starved_turns += 1
		CombatActionEvent.Kind.SKILL_CAST:
			if actor_is_hero:
				_hero_skill_casts += 1
		CombatActionEvent.Kind.STUN_SKIP:
			if actor_is_hero:
				_hero_stun_skips += 1
			else:
				_enemy_stun_skips += 1
		CombatActionEvent.Kind.PASSIVE_TRIGGER:
			var p_id: String = event.passive_id if not event.passive_id.is_empty() else source_id
			if not p_id.is_empty():
				if not _passive_triggers.has(p_id):
					_passive_triggers[p_id] = {"passive_id": p_id, "count": 0, "total_heal": 0}
				var p_entry: Dictionary = _passive_triggers[p_id] as Dictionary
				p_entry["count"] = int(p_entry["count"]) + 1
				for tgt_p: Dictionary in event.targets:
					p_entry["total_heal"] = int(p_entry["total_heal"]) + maxi(0, int(tgt_p.get("heal", 0)))

	for t_info: Dictionary in event.targets:
		var t_uid: String = str(t_info.get("uid", ""))
		var target_info: Dictionary = _resolve_unit_info(t_uid, engine)
		var target_is_hero: bool = bool(target_info.get("is_hero", false))
		var dmg_hp: int = maxi(0, int(t_info.get("damage", 0)))
		var sh_abs: int = maxi(0, int(t_info.get("shield_absorbed", 0)))
		var sh_grant: int = maxi(0, int(t_info.get("shield_granted", 0)))
		var heal_amt: int = maxi(0, int(t_info.get("heal", 0)))
		var total_dmg: int = dmg_hp + sh_abs
		var is_crit: bool = bool(t_info.get("is_crit", false))
		var is_dodged: bool = bool(t_info.get("is_dodged", false))
		var is_blocked: bool = bool(t_info.get("is_blocked", false))
		var killed: bool = bool(t_info.get("killed", false))

		if event.kind == CombatActionEvent.Kind.BASIC_ATTACK or event.kind == CombatActionEvent.Kind.SKILL_CAST:
			if total_dmg > 0 or is_dodged or is_blocked:
				var hs: Dictionary = _hit_stats_heroes if source_is_hero else _hit_stats_enemies
				hs["targeted_hits"] = int(hs["targeted_hits"]) + 1
				if is_crit:
					hs["crits"] = int(hs["crits"]) + 1
				if is_dodged:
					hs["dodges"] = int(hs["dodges"]) + 1
				if is_blocked:
					hs["blocks"] = int(hs["blocks"]) + 1

		if sh_grant > 0:
			if target_is_hero:
				_hero_shield_granted += sh_grant
			else:
				_enemy_shield_granted += sh_grant
		if sh_abs > 0:
			if target_is_hero:
				_hero_shield_absorbed += sh_abs
			else:
				_enemy_shield_absorbed += sh_abs

		if event.kind == CombatActionEvent.Kind.DOT_TICK and total_dmg > 0:
			if source_is_hero:
				_hero_dot_damage += total_dmg
			else:
				_enemy_dot_damage += total_dmg
		elif event.kind == CombatActionEvent.Kind.HOT_TICK and heal_amt > 0:
			if source_is_hero:
				_hero_hot_healing += heal_amt
			else:
				_enemy_hot_healing += heal_amt

		var raw_statuses: Variant = t_info.get("statuses_applied", [])
		if raw_statuses is Array:
			var status_map: Dictionary = _status_to_heroes if target_is_hero else _status_to_enemies
			for st_var: Variant in raw_statuses as Array:
				var st_id: String = str(st_var)
				if not st_id.is_empty():
					status_map[st_id] = int(status_map.get(st_id, 0)) + 1

		if target_is_hero and total_dmg > _run_max_hero_single_hit:
			_run_max_hero_single_hit = total_dmg
			_run_max_hero_single_hit_meta = {
				"damage": total_dmg,
				"is_crit": is_crit,
				"turn_number": event.turn_number,
				"source_id": source_id,
				"killer_name": str(source_info.get("name", event.actor_name)),
				"victim_name": str(target_info.get("name", t_uid)),
			}

		if killed:
			var victim_side: String = "hero" if target_is_hero else "enemy"
			var victim_name: String = str(target_info.get("name", t_uid))
			var killer_name: String = str(source_info.get("name", event.actor_name))
			var cause_key: String = "%s|%s|%s|%s|%d" % [
				victim_side,
				victim_name,
				killer_name,
				source_id,
				1 if is_crit else 0,
			]
			if not _death_causes.has(cause_key):
				_death_causes[cause_key] = {
					"victim_side": victim_side,
					"victim_uid": t_uid,
					"victim_name": victim_name,
					"killer_uid": source_uid,
					"killer_name": killer_name,
					"source_id": source_id,
					"kind": int(event.kind),
					"is_crit": is_crit,
					"count": 0,
					"turn_sum": 0,
					"min_turn": event.turn_number,
					"max_turn": event.turn_number,
				}
			var dc: Dictionary = _death_causes[cause_key] as Dictionary
			dc["count"] = int(dc["count"]) + 1
			dc["turn_sum"] = int(dc["turn_sum"]) + event.turn_number
			dc["min_turn"] = mini(int(dc["min_turn"]), event.turn_number)
			dc["max_turn"] = maxi(int(dc["max_turn"]), event.turn_number)

			if target_is_hero and not _run_hero_death_turns.has(t_uid):
				_run_hero_death_turns[t_uid] = event.turn_number
				_consider_earliest_hero_death(event.turn_number, victim_name, killer_name, source_id)


func end_run(result: CombatResult, engine: CombatEngine) -> void:
	if result == null or engine == null:
		return
	_runs += 1
	var is_victory: bool = (result.outcome == CombatResult.Outcome.VICTORY)
	if is_victory:
		_victories += 1
	else:
		_defeats += 1
	if result.timed_out:
		_timeouts += 1

	var turns_f: float = float(result.turns_taken)
	var elapsed_f: float = maxf(0.0, result.elapsed_seconds)
	_turns_samples.append(turns_f)
	_elapsed_samples.append(elapsed_f)
	_total_elapsed_sum += elapsed_f

	var surviving_heroes: int = 0
	for h_unit: CombatUnit in engine.heroes:
		if h_unit == null:
			continue
		if h_unit.is_alive():
			surviving_heroes += 1
		if _hero_stats.has(h_unit.uid):
			var hs: Dictionary = _hero_stats[h_unit.uid] as Dictionary
			hs["runs"] = int(hs["runs"]) + 1
			if h_unit.is_alive():
				hs["survivals"] = int(hs["survivals"]) + 1
			else:
				hs["deaths"] = int(hs["deaths"]) + 1
				hs["death_turn_sum"] = int(hs["death_turn_sum"]) + int(_run_hero_death_turns.get(h_unit.uid, result.turns_taken))
			hs["damage_done"] = int(hs["damage_done"]) + h_unit.damage_done
			hs["healing_done"] = int(hs["healing_done"]) + h_unit.healing_done
			hs["damage_taken"] = int(hs["damage_taken"]) + h_unit.damage_taken
			_merge_ability_breakdown(hs["abilities"] as Dictionary, h_unit.ability_breakdown)
	_hero_survivor_sum += surviving_heroes

	var surviving_enemies: int = 0
	for e_unit: CombatUnit in engine.enemies:
		if e_unit == null:
			continue
		if e_unit.is_alive():
			surviving_enemies += 1
		var e_key: String = e_unit.enemy_def.id if e_unit.enemy_def != null else e_unit.uid
		if _enemy_stats.has(e_key):
			var es: Dictionary = _enemy_stats[e_key] as Dictionary
			es["runs"] = int(es["runs"]) + 1
			if e_unit.is_alive():
				es["survivals"] = int(es["survivals"]) + 1
			es["damage_done"] = int(es["damage_done"]) + e_unit.damage_done
			es["healing_done"] = int(es["healing_done"]) + e_unit.healing_done
			es["damage_taken"] = int(es["damage_taken"]) + e_unit.damage_taken
			_merge_ability_breakdown(es["abilities"] as Dictionary, e_unit.ability_breakdown)
	_enemy_survivor_sum += surviving_enemies

	_update_run_outliers(result)


func get_outlier_candidates() -> Dictionary:
	return _outliers.duplicate(true)


func build_summary(scenario_meta: Dictionary = {}) -> Dictionary:
	var runs_f: float = float(maxi(1, _runs))
	var elapsed_denom: float = maxf(1.0, _total_elapsed_sum)

	var heroes_out: Array[Dictionary] = _finalize_unit_stats(_hero_stats, elapsed_denom, true)
	var enemies_out: Array[Dictionary] = _finalize_unit_stats(_enemy_stats, elapsed_denom, false)

	var death_list: Array[Dictionary] = []
	for raw_dc: Variant in _death_causes.values():
		var dc: Dictionary = (raw_dc as Dictionary).duplicate(true)
		var cnt: int = maxi(1, int(dc.get("count", 1)))
		dc["avg_turn"] = snappedf(float(dc.get("turn_sum", 0)) / float(cnt), 0.1)
		dc.erase("turn_sum")
		death_list.append(dc)
	death_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a["count"])
		var cb: int = int(b["count"])
		if ca != cb:
			return ca > cb
		return str(a["victim_name"]) < str(b["victim_name"])
	)

	var passive_list: Array[Dictionary] = []
	for raw_p: Variant in _passive_triggers.values():
		var p_d: Dictionary = (raw_p as Dictionary).duplicate(true)
		p_d["triggers_per_run"] = snappedf(float(p_d["count"]) / runs_f, 0.01)
		passive_list.append(p_d)
	passive_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["count"]) > int(b["count"])
	)

	var hero_total_actions: int = _hero_basic_attacks + _hero_skill_casts
	var hero_total_dmg: int = 0
	var hero_total_heal: int = 0
	for h_entry: Dictionary in heroes_out:
		hero_total_dmg += int(h_entry["total_damage_done"])
		hero_total_heal += int(h_entry["total_healing_done"])
	var enemy_total_dmg: int = 0
	var enemy_total_heal: int = 0
	for e_entry: Dictionary in enemies_out:
		enemy_total_dmg += int(e_entry["total_damage_done"])
		enemy_total_heal += int(e_entry["total_healing_done"])

	var summary: Dictionary = {
		"scenario_name": str(scenario_meta.get("scenario_name", "default")),
		"scenario_key": str(scenario_meta.get("scenario_key", "default")),
		"map_id": str(scenario_meta.get("map_id", "")),
		"stage_number": int(scenario_meta.get("stage_number", 1)),
		"prestige_level": int(scenario_meta.get("prestige_level", 0)),
		"enemy_count": int(scenario_meta.get("enemy_count", 0)),
		"overflow_enemies": int(scenario_meta.get("overflow_enemies", 0)),
		"overflow_stat_multiplier": float(scenario_meta.get("overflow_stat_multiplier", 1.0)),
		"is_boss_stage": bool(scenario_meta.get("is_boss_stage", false)),
		"runs": _runs,
		"base_seed": int(scenario_meta.get("base_seed", 0)),
		"victories": _victories,
		"defeats": _defeats,
		"timeouts": _timeouts,
		"win_rate": snappedf(float(_victories) / runs_f, 0.0001) if _runs > 0 else 0.0,
		"timeout_rate": snappedf(float(_timeouts) / runs_f, 0.0001) if _runs > 0 else 0.0,
		"avg_surviving_heroes": snappedf(float(_hero_survivor_sum) / runs_f, 0.01) if _runs > 0 else 0.0,
		"avg_surviving_enemies": snappedf(float(_enemy_survivor_sum) / runs_f, 0.01) if _runs > 0 else 0.0,
		"turns": _compute_percentiles(_turns_samples),
		"elapsed_seconds": _compute_percentiles(_elapsed_samples),
		"heroes": heroes_out,
		"enemies": enemies_out,
		"death_causes": death_list,
		"resource_efficiency": {
			"hero_basic_attacks": _hero_basic_attacks,
			"hero_skill_casts": _hero_skill_casts,
			"hero_mana_starved_turns": _hero_mana_starved_turns,
			"mana_starved_basic_rate": snappedf(float(_hero_mana_starved_turns) / float(maxi(1, _hero_basic_attacks)), 0.0001) if _hero_basic_attacks > 0 else 0.0,
			"skill_cast_share": snappedf(float(_hero_skill_casts) / float(maxi(1, hero_total_actions)), 0.0001) if hero_total_actions > 0 else 0.0,
			"hero_stun_skips": _hero_stun_skips,
			"enemy_stun_skips": _enemy_stun_skips,
		},
		"shields": {
			"hero_granted": _hero_shield_granted,
			"hero_absorbed": _hero_shield_absorbed,
			"hero_efficiency": snappedf(float(_hero_shield_absorbed) / float(maxi(1, _hero_shield_granted)), 0.0001) if _hero_shield_granted > 0 else 0.0,
			"enemy_granted": _enemy_shield_granted,
			"enemy_absorbed": _enemy_shield_absorbed,
			"enemy_efficiency": snappedf(float(_enemy_shield_absorbed) / float(maxi(1, _enemy_shield_granted)), 0.0001) if _enemy_shield_granted > 0 else 0.0,
		},
		"passive_triggers": passive_list,
		"periodic_effects": {
			"hero_dot_damage": _hero_dot_damage,
			"hero_dot_share": snappedf(float(_hero_dot_damage) / float(maxi(1, hero_total_dmg)), 0.0001) if hero_total_dmg > 0 else 0.0,
			"enemy_dot_damage": _enemy_dot_damage,
			"enemy_dot_share": snappedf(float(_enemy_dot_damage) / float(maxi(1, enemy_total_dmg)), 0.0001) if enemy_total_dmg > 0 else 0.0,
			"hero_hot_healing": _hero_hot_healing,
			"hero_hot_share": snappedf(float(_hero_hot_healing) / float(maxi(1, hero_total_heal)), 0.0001) if hero_total_heal > 0 else 0.0,
			"enemy_hot_healing": _enemy_hot_healing,
			"enemy_hot_share": snappedf(float(_enemy_hot_healing) / float(maxi(1, enemy_total_heal)), 0.0001) if enemy_total_heal > 0 else 0.0,
		},
		"hit_stats": {
			"heroes": _finalize_hit_stats(_hit_stats_heroes),
			"enemies": _finalize_hit_stats(_hit_stats_enemies),
		},
		"status_applications": {
			"to_heroes": _status_to_heroes.duplicate(true),
			"to_enemies": _status_to_enemies.duplicate(true),
		},
		"outliers": _outliers.duplicate(true),
		"exported_replays": [],
	}
	return summary


static func compare_reports(baseline: Dictionary, candidate: Dictionary) -> Dictionary:
	var base_map: Dictionary = {}
	var raw_base: Variant = baseline.get("scenarios", [])
	if raw_base is Array:
		for s_var: Variant in raw_base as Array:
			if s_var is Dictionary:
				var s_dict: Dictionary = s_var as Dictionary
				base_map[str(s_dict.get("scenario_key", ""))] = s_dict

	var entries: Array[Dictionary] = []
	var raw_cand: Variant = candidate.get("scenarios", [])
	if raw_cand is Array:
		for s_var: Variant in raw_cand as Array:
			if not (s_var is Dictionary):
				continue
			var cand_s: Dictionary = s_var as Dictionary
			var key: String = str(cand_s.get("scenario_key", ""))
			if not base_map.has(key):
				continue
			var base_s: Dictionary = base_map[key] as Dictionary
			var base_turns: Dictionary = base_s.get("turns", {}) as Dictionary
			var cand_turns: Dictionary = cand_s.get("turns", {}) as Dictionary
			var base_elapsed: Dictionary = base_s.get("elapsed_seconds", {}) as Dictionary
			var cand_elapsed: Dictionary = cand_s.get("elapsed_seconds", {}) as Dictionary

			var base_heroes_map: Dictionary = {}
			var raw_bh: Variant = base_s.get("heroes", [])
			if raw_bh is Array:
				for h_var: Variant in raw_bh as Array:
					if h_var is Dictionary:
						var hd: Dictionary = h_var as Dictionary
						base_heroes_map[str(hd.get("uid", ""))] = hd

			var hero_deltas: Array[Dictionary] = []
			var raw_ch: Variant = cand_s.get("heroes", [])
			if raw_ch is Array:
				for h_var: Variant in raw_ch as Array:
					if not (h_var is Dictionary):
						continue
					var chd: Dictionary = h_var as Dictionary
					var h_uid: String = str(chd.get("uid", ""))
					if not base_heroes_map.has(h_uid):
						continue
					var bhd: Dictionary = base_heroes_map[h_uid] as Dictionary
					hero_deltas.append({
						"uid": h_uid,
						"name": str(chd.get("name", h_uid)),
						"avg_dps_delta": snappedf(float(chd.get("avg_dps", 0.0)) - float(bhd.get("avg_dps", 0.0)), 0.01),
						"survival_rate_delta": snappedf(float(chd.get("survival_rate", 0.0)) - float(bhd.get("survival_rate", 0.0)), 0.0001),
					})

			entries.append({
				"scenario_key": key,
				"scenario_name": str(cand_s.get("scenario_name", key)),
				"map_id": str(cand_s.get("map_id", "")),
				"stage_number": int(cand_s.get("stage_number", 1)),
				"prestige_level": int(cand_s.get("prestige_level", 0)),
				"enemy_count": int(cand_s.get("enemy_count", 0)),
				"overflow_enemies": int(cand_s.get("overflow_enemies", 0)),
				"overflow_stat_multiplier": float(cand_s.get("overflow_stat_multiplier", 1.0)),
				"win_rate_delta": snappedf(float(cand_s.get("win_rate", 0.0)) - float(base_s.get("win_rate", 0.0)), 0.0001),
				"timeout_rate_delta": snappedf(float(cand_s.get("timeout_rate", 0.0)) - float(base_s.get("timeout_rate", 0.0)), 0.0001),
				"median_turns_delta": snappedf(float(cand_turns.get("median", 0.0)) - float(base_turns.get("median", 0.0)), 0.01),
				"mean_elapsed_delta": snappedf(float(cand_elapsed.get("mean", 0.0)) - float(base_elapsed.get("mean", 0.0)), 0.01),
				"hero_deltas": hero_deltas,
			})

	return {
		"baseline_generated_at_utc": int((baseline.get("meta", {}) as Dictionary).get("generated_at_utc", 0)),
		"candidate_generated_at_utc": int((candidate.get("meta", {}) as Dictionary).get("generated_at_utc", 0)),
		"scenarios": entries,
	}


static func format_report_markdown(report: Dictionary, comparison: Dictionary = {}) -> String:
	var lines: Array[String] = []
	lines.append("# Headless Balancing Report")
	lines.append("")

	var raw_scenarios: Variant = report.get("scenarios", [])
	var scenarios: Array = raw_scenarios as Array if raw_scenarios is Array else []
	if scenarios.is_empty():
		lines.append("_No scenarios executed._")
		return "\n".join(lines)

	lines.append("## Scenario Overview")
	lines.append("")
	lines.append("| Scenario | Stage | Runs | Win% | Timeout% | Turns (min/med/p90/max) | Time (med/mean) | Mana Starved% | Shield Eff% |")
	lines.append("| :--- | :--- | ---: | ---: | ---: | :---: | :---: | ---: | ---: |")
	for s_var: Variant in scenarios:
		if not (s_var is Dictionary):
			continue
		var s: Dictionary = s_var as Dictionary
		var turns: Dictionary = s.get("turns", {}) as Dictionary
		var elapsed: Dictionary = s.get("elapsed_seconds", {}) as Dictionary
		var res_eff: Dictionary = s.get("resource_efficiency", {}) as Dictionary
		var sh: Dictionary = s.get("shields", {}) as Dictionary
		var p_lvl: int = int(s.get("prestige_level", 0))
		var ov_cnt: int = int(s.get("overflow_enemies", 0))
		var ov_mult: float = float(s.get("overflow_stat_multiplier", 1.0))
		var p_tag: String = ("-P%d" % p_lvl) if p_lvl > 0 else ""
		var ov_tag: String = (" (ov+%d x%.2f)" % [ov_cnt, ov_mult]) if ov_cnt > 0 else ""
		var stage_tag: String = "%s #%d%s%s%s" % [str(s.get("map_id", "")), int(s.get("stage_number", 1)), p_tag, ov_tag, " [BOSS]" if bool(s.get("is_boss_stage", false)) else ""]
		lines.append("| %s | %s | %d | %.1f%% | %.1f%% | %.0f / %.1f / %.1f / %.0f | %.1fs / %.1fs | %.1f%% | %.1f%% |" % [
			str(s.get("scenario_name", "")),
			stage_tag,
			int(s.get("runs", 0)),
			float(s.get("win_rate", 0.0)) * 100.0,
			float(s.get("timeout_rate", 0.0)) * 100.0,
			float(turns.get("min", 0.0)),
			float(turns.get("median", 0.0)),
			float(turns.get("p90", 0.0)),
			float(turns.get("max", 0.0)),
			float(elapsed.get("median", 0.0)),
			float(elapsed.get("mean", 0.0)),
			float(res_eff.get("mana_starved_basic_rate", 0.0)) * 100.0,
			float(sh.get("hero_efficiency", 0.0)) * 100.0,
		])

	lines.append("")
	for s_var: Variant in scenarios:
		if not (s_var is Dictionary):
			continue
		var s: Dictionary = s_var as Dictionary
		var p_lvl_h: int = int(s.get("prestige_level", 0))
		var ov_cnt_h: int = int(s.get("overflow_enemies", 0))
		var ov_mult_h: float = float(s.get("overflow_stat_multiplier", 1.0))
		var p_tag_h: String = ("-P%d" % p_lvl_h) if p_lvl_h > 0 else ""
		var ov_tag_h: String = (" (overflow +%d, x%.2f)" % [ov_cnt_h, ov_mult_h]) if ov_cnt_h > 0 else ""
		lines.append("### %s · %s #%d%s%s" % [str(s.get("scenario_name", "")), str(s.get("map_id", "")), int(s.get("stage_number", 1)), p_tag_h, ov_tag_h])
		lines.append("")

		var raw_heroes: Variant = s.get("heroes", [])
		if raw_heroes is Array and not (raw_heroes as Array).is_empty():
			lines.append("| Hero | Class | Surv% | Avg DPS | Avg HPS | Avg Taken | Avg Death Turn |")
			lines.append("| :--- | :--- | ---: | ---: | ---: | ---: | ---: |")
			for h_var: Variant in raw_heroes as Array:
				var h: Dictionary = h_var as Dictionary
				lines.append("| %s | %s | %.1f%% | %.1f | %.1f | %.1f | %.1f |" % [
					str(h.get("name", "")),
					str(h.get("class_id", "")),
					float(h.get("survival_rate", 0.0)) * 100.0,
					float(h.get("avg_dps", 0.0)),
					float(h.get("avg_hps", 0.0)),
					float(h.get("avg_damage_taken", 0.0)),
					float(h.get("avg_death_turn", 0.0)),
				])
			lines.append("")

		var hit_heroes: Dictionary = (s.get("hit_stats", {}) as Dictionary).get("heroes", {}) as Dictionary
		var hit_enemies: Dictionary = (s.get("hit_stats", {}) as Dictionary).get("enemies", {}) as Dictionary
		var periodic: Dictionary = s.get("periodic_effects", {}) as Dictionary
		var res_eff: Dictionary = s.get("resource_efficiency", {}) as Dictionary
		lines.append("- **Hit Rates (Heroes -> Enemies):** Crit `%.1f%%`, Dodge `%.1f%%`, Block `%.1f%%` | **Enemies -> Heroes:** Crit `%.1f%%`, Dodge `%.1f%%`, Block `%.1f%%`" % [
			float(hit_heroes.get("crit_rate", 0.0)) * 100.0,
			float(hit_heroes.get("dodge_rate", 0.0)) * 100.0,
			float(hit_heroes.get("block_rate", 0.0)) * 100.0,
			float(hit_enemies.get("crit_rate", 0.0)) * 100.0,
			float(hit_enemies.get("dodge_rate", 0.0)) * 100.0,
			float(hit_enemies.get("block_rate", 0.0)) * 100.0,
		])
		lines.append("- **Periodic & Control:** Hero DoT Share `%.1f%%`, Hero HoT Share `%.1f%%`, Hero Stun Skips `%d`, Enemy Stun Skips `%d`" % [
			float(periodic.get("hero_dot_share", 0.0)) * 100.0,
			float(periodic.get("hero_hot_share", 0.0)) * 100.0,
			int(res_eff.get("hero_stun_skips", 0)),
			int(res_eff.get("enemy_stun_skips", 0)),
		])

		var raw_deaths: Variant = s.get("death_causes", [])
		if raw_deaths is Array and not (raw_deaths as Array).is_empty():
			var top_count: int = mini(5, (raw_deaths as Array).size())
			var death_parts: Array[String] = []
			for i: int in range(top_count):
				var dc: Dictionary = (raw_deaths as Array)[i] as Dictionary
				if str(dc.get("victim_side", "")) == "hero":
					death_parts.append("%s by %s (%s%s) x%d (avg T%.1f)" % [
						str(dc.get("victim_name", "")),
						str(dc.get("killer_name", "")),
						str(dc.get("source_id", "")),
						" CRIT" if bool(dc.get("is_crit", false)) else "",
						int(dc.get("count", 0)),
						float(dc.get("avg_turn", 0.0)),
					])
			if not death_parts.is_empty():
				lines.append("- **Top Hero Death Causes:** " + "; ".join(death_parts))

		var raw_exported: Variant = s.get("exported_replays", [])
		if raw_exported is Array and not (raw_exported as Array).is_empty():
			var exp_parts: Array[String] = []
			for ex_var: Variant in raw_exported as Array:
				var ex: Dictionary = ex_var as Dictionary
				exp_parts.append("%s (seed %d) -> `%s`" % [str(ex.get("rule", "")), int(ex.get("seed", 0)), str(ex.get("path", ""))])
			lines.append("- **Exported Outliers:** " + ", ".join(exp_parts))
		lines.append("")

	var raw_comp: Variant = comparison.get("scenarios", [])
	if raw_comp is Array and not (raw_comp as Array).is_empty():
		lines.append("## A/B Comparison vs Baseline")
		lines.append("")
		lines.append("| Scenario | Stage | Win% Δ | Timeout% Δ | Median Turns Δ | Mean Time Δ |")
		lines.append("| :--- | :--- | ---: | ---: | ---: | ---: |")
		for c_var: Variant in raw_comp as Array:
			var c: Dictionary = c_var as Dictionary
			var c_p_lvl: int = int(c.get("prestige_level", 0))
			var c_p_tag: String = ("-P%d" % c_p_lvl) if c_p_lvl > 0 else ""
			lines.append("| %s | %s #%d%s | %+.1f%% | %+.1f%% | %+.1f | %+.1fs |" % [
				str(c.get("scenario_name", "")),
				str(c.get("map_id", "")),
				int(c.get("stage_number", 1)),
				c_p_tag,
				float(c.get("win_rate_delta", 0.0)) * 100.0,
				float(c.get("timeout_rate_delta", 0.0)) * 100.0,
				float(c.get("median_turns_delta", 0.0)),
				float(c.get("mean_elapsed_delta", 0.0)),
			])
		lines.append("")

	return "\n".join(lines)


func _finalize_unit_stats(stats_map: Dictionary, elapsed_denom: float, is_hero: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_entry: Variant in stats_map.values():
		var st: Dictionary = raw_entry as Dictionary
		var runs_cnt: int = maxi(1, int(st.get("runs", 0)))
		var dmg_done: int = int(st.get("damage_done", 0))
		var heal_done: int = int(st.get("healing_done", 0))
		var dmg_taken: int = int(st.get("damage_taken", 0))
		var item: Dictionary = {
			"uid" if is_hero else "key": str(st.get("uid" if is_hero else "key", "")),
			"name": str(st.get("name", "")),
			"class_id": str(st.get("class_id", "")),
			"level": int(st.get("level", 1)),
			"runs": int(st.get("runs", 0)),
			"survival_rate": snappedf(float(st.get("survivals", 0)) / float(runs_cnt), 0.0001),
			"total_damage_done": dmg_done,
			"total_healing_done": heal_done,
			"total_damage_taken": dmg_taken,
			"avg_damage_done": snappedf(float(dmg_done) / float(runs_cnt), 0.1),
			"avg_healing_done": snappedf(float(heal_done) / float(runs_cnt), 0.1),
			"avg_damage_taken": snappedf(float(dmg_taken) / float(runs_cnt), 0.1),
			"avg_dps": snappedf(float(dmg_done) / elapsed_denom, 0.01),
			"avg_hps": snappedf(float(heal_done) / elapsed_denom, 0.01),
			"abilities": _finalize_abilities(st.get("abilities", {}) as Dictionary, runs_cnt),
		}
		if is_hero:
			var deaths: int = int(st.get("deaths", 0))
			item["avg_death_turn"] = snappedf(float(st.get("death_turn_sum", 0)) / float(deaths), 0.1) if deaths > 0 else 0.0
			item["slot_index"] = int(st.get("slot_index", 0))
		else:
			item["is_boss"] = bool(st.get("is_boss", false))
		out.append(item)

	if is_hero:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["slot_index"]) < int(b["slot_index"])
		)
	else:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["total_damage_done"]) > int(b["total_damage_done"])
		)
	return out


func _finalize_abilities(raw_map: Dictionary, runs_cnt: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_bucket: Variant in raw_map.values():
		var b: Dictionary = raw_bucket as Dictionary
		out.append({
			"id": str(b.get("id", "")),
			"damage": int(b.get("damage", 0)),
			"healing": int(b.get("healing", 0)),
			"uses": int(b.get("uses", 0)),
			"hits": int(b.get("hits", 0)),
			"avg_damage_per_run": snappedf(float(b.get("damage", 0)) / float(maxi(1, runs_cnt)), 0.1),
			"avg_healing_per_run": snappedf(float(b.get("healing", 0)) / float(maxi(1, runs_cnt)), 0.1),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = int(a["damage"])
		var db: int = int(b["damage"])
		if da != db:
			return da > db
		return int(a["healing"]) > int(b["healing"])
	)
	return out


func _merge_ability_breakdown(dst: Dictionary, src: Dictionary) -> void:
	for raw_k: Variant in src.keys():
		var k: String = str(raw_k)
		var b: Dictionary = src[raw_k] as Dictionary
		if not dst.has(k):
			dst[k] = {"id": k, "damage": 0, "healing": 0, "uses": 0, "hits": 0}
		var target_b: Dictionary = dst[k] as Dictionary
		target_b["damage"] = int(target_b["damage"]) + int(b.get("damage", 0))
		target_b["healing"] = int(target_b["healing"]) + int(b.get("healing", 0))
		target_b["uses"] = int(target_b["uses"]) + int(b.get("uses", 0))
		target_b["hits"] = int(target_b["hits"]) + int(b.get("hits", 0))


func _finalize_hit_stats(raw: Dictionary) -> Dictionary:
	var hits: int = maxi(1, int(raw.get("targeted_hits", 0)))
	var has_hits: bool = int(raw.get("targeted_hits", 0)) > 0
	return {
		"targeted_hits": int(raw.get("targeted_hits", 0)),
		"crits": int(raw.get("crits", 0)),
		"dodges": int(raw.get("dodges", 0)),
		"blocks": int(raw.get("blocks", 0)),
		"crit_rate": snappedf(float(raw.get("crits", 0)) / float(hits), 0.0001) if has_hits else 0.0,
		"dodge_rate": snappedf(float(raw.get("dodges", 0)) / float(hits), 0.0001) if has_hits else 0.0,
		"block_rate": snappedf(float(raw.get("blocks", 0)) / float(hits), 0.0001) if has_hits else 0.0,
	}


func _compute_percentiles(samples: Array[float]) -> Dictionary:
	if samples.is_empty():
		return {"min": 0.0, "p10": 0.0, "median": 0.0, "mean": 0.0, "p90": 0.0, "max": 0.0}
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	var sum: float = 0.0
	for v: float in sorted:
		sum += v
	return {
		"min": snappedf(sorted[0], 0.01),
		"p10": snappedf(_pick_percentile(sorted, 0.10), 0.01),
		"median": snappedf(_pick_percentile(sorted, 0.50), 0.01),
		"mean": snappedf(sum / float(sorted.size()), 0.01),
		"p90": snappedf(_pick_percentile(sorted, 0.90), 0.01),
		"max": snappedf(sorted[sorted.size() - 1], 0.01),
	}


func _pick_percentile(sorted: Array[float], p: float) -> float:
	if sorted.size() == 1:
		return sorted[0]
	var pos: float = clampf(p, 0.0, 1.0) * float(sorted.size() - 1)
	var lo: int = int(floor(pos))
	var hi: int = int(ceil(pos))
	if lo == hi:
		return sorted[lo]
	return lerpf(sorted[lo], sorted[hi], pos - float(lo))


func _resolve_unit_info(uid: String, engine: CombatEngine) -> Dictionary:
	if _run_unit_info.has(uid):
		return _run_unit_info[uid] as Dictionary
	var unit: CombatUnit = engine.get_unit_by_uid(uid) if engine != null else null
	if unit != null:
		var info: Dictionary = {
			"uid": unit.uid,
			"name": unit.display_name,
			"class_id": CombatVisualProfile.get_unit_class_id(unit),
			"level": unit.level,
			"slot_index": unit.slot_index,
			"is_hero": unit.is_hero,
		}
		_run_unit_info[uid] = info
		return info
	return {"uid": uid, "name": uid, "is_hero": false}


func _resolve_source_id(event: CombatActionEvent) -> String:
	if not event.source_id.is_empty():
		return event.source_id
	if event.kind == CombatActionEvent.Kind.BASIC_ATTACK:
		return CombatUnit.BASIC_ATTACK_SOURCE_ID
	if event.kind == CombatActionEvent.Kind.SKILL_CAST:
		return event.skill_id
	if event.kind == CombatActionEvent.Kind.PASSIVE_TRIGGER:
		return event.passive_id
	if not event.status_id.is_empty():
		return "status:%s" % event.status_id
	return "unknown"


func _was_hero_mana_starved(actor: CombatUnit, hit_count: int) -> bool:
	var gained: int = CombatEngine.BASIC_ATTACK_MANA_GAIN + CombatEngine.BASIC_MULTI_HIT_BONUS_MANA * maxi(0, hit_count - 1)
	var pre_mana: int = maxi(0, actor.current_mana - gained)
	for slot_idx: int in range(actor.skills.size()):
		if actor.skills[slot_idx] == null:
			continue
		if actor.get_skill_cooldown(slot_idx) > 0:
			continue
		if pre_mana < actor.get_effective_skill_mana_cost(slot_idx):
			return true
	return false


func _consider_earliest_hero_death(turn_num: int, victim_name: String, killer_name: String, source_id: String) -> void:
	if not _outliers.has("earliest_hero_death") or turn_num < int((_outliers["earliest_hero_death"] as Dictionary)["turn_number"]):
		_outliers["earliest_hero_death"] = {
			"rule": "earliest_hero_death",
			"run_index": _current_run_index,
			"seed": _current_seed,
			"turn_number": turn_num,
			"note": "%s killed by %s (%s) on T%d" % [victim_name, killer_name, source_id, turn_num],
		}


func _update_run_outliers(result: CombatResult) -> void:
	var is_victory: bool = (result.outcome == CombatResult.Outcome.VICTORY)
	if not is_victory and not _outliers.has("first_defeat"):
		_outliers["first_defeat"] = {
			"rule": "first_defeat",
			"run_index": _current_run_index,
			"seed": _current_seed,
			"turns_taken": result.turns_taken,
			"elapsed_seconds": snappedf(result.elapsed_seconds, 0.01),
			"note": "Defeat on T%d (%.1fs)" % [result.turns_taken, result.elapsed_seconds],
		}
	if result.timed_out and not _outliers.has("timeout"):
		_outliers["timeout"] = {
			"rule": "timeout",
			"run_index": _current_run_index,
			"seed": _current_seed,
			"turns_taken": result.turns_taken,
			"elapsed_seconds": snappedf(result.elapsed_seconds, 0.01),
			"note": "Timeout on T%d (%.1fs)" % [result.turns_taken, result.elapsed_seconds],
		}
	if is_victory:
		if not _outliers.has("fastest_victory") or result.turns_taken < int((_outliers["fastest_victory"] as Dictionary)["turns_taken"]):
			_outliers["fastest_victory"] = {
				"rule": "fastest_victory",
				"run_index": _current_run_index,
				"seed": _current_seed,
				"turns_taken": result.turns_taken,
				"elapsed_seconds": snappedf(result.elapsed_seconds, 0.01),
				"note": "Fastest victory on T%d (%.1fs)" % [result.turns_taken, result.elapsed_seconds],
			}
		if not _outliers.has("slowest_victory") or result.turns_taken > int((_outliers["slowest_victory"] as Dictionary)["turns_taken"]):
			_outliers["slowest_victory"] = {
				"rule": "slowest_victory",
				"run_index": _current_run_index,
				"seed": _current_seed,
				"turns_taken": result.turns_taken,
				"elapsed_seconds": snappedf(result.elapsed_seconds, 0.01),
				"note": "Slowest victory on T%d (%.1fs)" % [result.turns_taken, result.elapsed_seconds],
			}
	if _run_max_hero_single_hit > 0:
		var prev_hit: int = int((_outliers["biggest_crit_spike"] as Dictionary).get("damage", 0)) if _outliers.has("biggest_crit_spike") else 0
		if _run_max_hero_single_hit > prev_hit:
			_outliers["biggest_crit_spike"] = {
				"rule": "biggest_crit_spike",
				"run_index": _current_run_index,
				"seed": _current_seed,
				"damage": _run_max_hero_single_hit,
				"turn_number": int(_run_max_hero_single_hit_meta.get("turn_number", 0)),
				"note": "%s hit %s for %d%s on T%d (%s)" % [
					str(_run_max_hero_single_hit_meta.get("killer_name", "")),
					str(_run_max_hero_single_hit_meta.get("victim_name", "")),
					_run_max_hero_single_hit,
					" CRIT" if bool(_run_max_hero_single_hit_meta.get("is_crit", false)) else "",
					int(_run_max_hero_single_hit_meta.get("turn_number", 0)),
					str(_run_max_hero_single_hit_meta.get("source_id", "")),
				],
			}
