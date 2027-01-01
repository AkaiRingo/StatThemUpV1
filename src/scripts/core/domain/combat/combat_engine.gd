class_name CombatEngine
extends RefCounted

## Turn-based action-gauge combat simulator supporting Initiative speed, ATTACK_SPEED
## basic-attack multi-hits, triple Mana regen, TargetPreference/Taunt AI, and Reserved skill queuing.

signal state_changed()
signal action_resolved(event: CombatActionEvent)
signal battle_finished(result: CombatResult)

const ACTION_GAUGE_THRESHOLD: float = 1000.0
const TURN_BASE_MANA_REGEN: int = 10
const BASIC_ATTACK_MANA_GAIN: int = 12
const BASIC_MULTI_HIT_BONUS_MANA: int = 4
const ON_HIT_MANA_GAIN: int = 6
const MAX_BASIC_HITS: int = 4
const FOLLOWUP_HIT_MULTIPLIER: float = 0.65
const MAX_TURNS: int = 200

var encounter: StageEncounter = null
var heroes: Array[CombatUnit] = []
var enemies: Array[CombatUnit] = []
var auto_battle: bool = true
var turn_number: int = 0
var outcome: CombatResult.Outcome = CombatResult.Outcome.ONGOING
var rng: RandomNumberGenerator = null
var cleared_stage_buff_bonus: float = 0.0
var battle_time_limit: float = 60.0
var elapsed_battle_seconds: float = 0.0
var timed_out: bool = false
var _team: Team = null
var _pending_passive_events: Array[CombatActionEvent] = []


func setup(
	members: Array[Member],
	p_encounter: StageEncounter,
	p_rng: RandomNumberGenerator = null,
	p_cleared_stage_buff_bonus: float = 0.0,
	p_battle_time_limit: float = -1.0,
	p_team: Team = null,
	p_modifiers: GlobalModifiers = null
) -> void:
	encounter = p_encounter
	_team = p_team
	_pending_passive_events.clear()
	turn_number = 0
	outcome = CombatResult.Outcome.ONGOING
	var resolved_stage_buff: float = maxf(0.0, p_cleared_stage_buff_bonus)
	if resolved_stage_buff <= 0.0 and p_modifiers != null:
		resolved_stage_buff = maxf(0.0, p_modifiers.active_stage_buff_pct)
	cleared_stage_buff_bonus = resolved_stage_buff
	battle_time_limit = p_battle_time_limit if p_battle_time_limit > 0.0 else GameConfiguration.get_battle_timer_seconds()
	elapsed_battle_seconds = 0.0
	timed_out = false
	if p_rng != null:
		rng = p_rng
	else:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	heroes.clear()
	var h_idx: int = 0
	for m: Member in members:
		if m == null or m.character == null:
			continue
		var h_unit: CombatUnit = CombatUnit.from_member(m, h_idx)
		h_unit.team = _team
		if p_modifiers != null and p_modifiers.has_any_hero_stat_modifiers():
			h_unit.apply_global_stat_modifiers(p_modifiers)
		h_unit.cleared_stage_buff_bonus = cleared_stage_buff_bonus
		if cleared_stage_buff_bonus > 0.0:
			var stage_buff_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("stage_buff")
			if stage_buff_def != null:
				var pct_int: int = int(round(cleared_stage_buff_bonus * 100.0))
				var buff_inst: StatusEffectInstance = h_unit.apply_status(stage_buff_def, -1, pct_int, "stage_buff", "")
				if buff_inst != null:
					buff_inst.stat_percent_overrides = StatusEffectDefinition.build_stage_buff_percent_overrides(cleared_stage_buff_bonus)
		heroes.append(h_unit)
		h_idx += 1

	enemies.clear()
	if encounter != null:
		var occupied_enemy_positions: Array[Vector2] = []
		if not encounter.enemy_spawns.is_empty():
			for pre_spec: EnemySpawnSpec in encounter.enemy_spawns:
				if pre_spec != null and pre_spec.has_formation_override:
					occupied_enemy_positions.append(pre_spec.formation_pos_override)
			var e_slot: int = 0
			for spec: EnemySpawnSpec in encounter.enemy_spawns:
				if spec == null:
					continue
				var resolved_def: EnemyDefinition = spec.resolve_enemy_def()
				if resolved_def == null:
					continue
				var e_unit: CombatUnit = CombatUnit.from_enemy(
					resolved_def,
					encounter.map_tier,
					encounter.stage_number,
					e_slot,
					encounter.recommended_level,
					spec,
					encounter.stage_scale_multiplier,
					encounter.stage_effective_scale,
					encounter.boss_scale_multiplier,
					encounter.scale_base,
					encounter.scale_step,
					encounter.prestige_stat_multiplier,
					encounter.overflow_enemies,
					encounter.overflow_stat_multiplier,
					occupied_enemy_positions
				)
				enemies.append(e_unit)
				if not spec.has_formation_override:
					occupied_enemy_positions.append(e_unit.formation_position)
				e_slot += 1
		else:
			for e_idx: int in range(encounter.enemies.size()):
				var enemy_def: EnemyDefinition = encounter.enemies[e_idx]
				if enemy_def != null:
					var e_unit: CombatUnit = CombatUnit.from_enemy(
						enemy_def,
						encounter.map_tier,
						encounter.stage_number,
						e_idx,
						encounter.recommended_level,
						null,
						encounter.stage_scale_multiplier,
						encounter.stage_effective_scale,
						encounter.boss_scale_multiplier,
						encounter.scale_base,
						encounter.scale_step,
						encounter.prestige_stat_multiplier,
						encounter.overflow_enemies,
						encounter.overflow_stat_multiplier,
						occupied_enemy_positions
					)
					enemies.append(e_unit)
					occupied_enemy_positions.append(e_unit.formation_position)

	_apply_battle_start_passives()
	update_auto_reservations()
	state_changed.emit()


func set_auto_battle(enabled: bool) -> void:
	if auto_battle == enabled:
		return
	auto_battle = enabled
	update_auto_reservations()
	state_changed.emit()


func request_reserve_skill(character: Character, slot_index: int) -> bool:
	if character == null or outcome != CombatResult.Outcome.ONGOING:
		return false
	for unit: CombatUnit in heroes:
		if unit.character == character:
			var is_set: bool = unit.set_manual_reserve(slot_index)
			update_auto_reservations()
			state_changed.emit()
			return is_set
	return false


func get_hero_unit_for_character(character: Character) -> CombatUnit:
	if character == null:
		return null
	for unit: CombatUnit in heroes:
		if unit.character == character:
			return unit
	return null


func get_unit_by_uid(unit_uid: String) -> CombatUnit:
	if unit_uid.is_empty():
		return null
	for unit: CombatUnit in heroes:
		if unit != null and unit.uid == unit_uid:
			return unit
	for unit: CombatUnit in enemies:
		if unit != null and unit.uid == unit_uid:
			return unit
	return null


func update_auto_reservations() -> void:
	for unit: CombatUnit in heroes:
		if unit == null or not unit.is_alive():
			continue
		if unit.reserved_is_manual:
			continue
		if not auto_battle:
			unit.set_auto_reserve(-1)
			continue
		unit.set_auto_reserve(_choose_auto_hero_skill_slot(unit))


func calculate_basic_attack_hits(attack_speed: int) -> int:
	var spd: int = maxi(0, attack_speed)
	var guaranteed: int = 1 + int(floor(float(spd) / 100.0))
	if guaranteed >= MAX_BASIC_HITS:
		return MAX_BASIC_HITS
	var remainder: int = posmod(spd, 100)
	var extra: int = 0
	if remainder > 0 and rng != null:
		var chance: float = float(remainder) / 100.0
		if rng.randf() < chance:
			extra = 1
	return clampi(guaranteed + extra, 1, MAX_BASIC_HITS)


func select_single_target(actor: CombatUnit, candidates: Array[CombatUnit]) -> CombatUnit:
	var alive: Array[CombatUnit] = _alive_units(candidates)
	if alive.is_empty():
		return null

	for c: CombatUnit in alive:
		if c.has_taunt():
			return c

	if not actor.is_hero and actor.enemy_def != null:
		match actor.enemy_def.target_preference:
			CombatEnums.TargetPreference.FRONT_FIRST:
				var front: CombatUnit = alive[0]
				for c: CombatUnit in alive:
					if c.formation_position.x > front.formation_position.x:
						front = c
				return front
			CombatEnums.TargetPreference.BACKLINE_FIRST:
				var back: CombatUnit = alive[0]
				for c: CombatUnit in alive:
					if c.formation_position.x < back.formation_position.x:
						back = c
				return back
			CombatEnums.TargetPreference.LOWEST_HP:
				var lowest: CombatUnit = alive[0]
				for c: CombatUnit in alive:
					var ratio_c: float = c.get_hp_ratio()
					var ratio_low: float = lowest.get_hp_ratio()
					if ratio_c < ratio_low or (is_equal_approx(ratio_c, ratio_low) and c.current_hp < lowest.current_hp):
						lowest = c
				return lowest
			CombatEnums.TargetPreference.HIGHEST_DAMAGE:
				var best_dmg: CombatUnit = alive[0]
				var best_val: int = _max_offense_stat(best_dmg)
				for c: CombatUnit in alive:
					var v: int = _max_offense_stat(c)
					if v > best_val:
						best_val = v
						best_dmg = c
				return best_dmg
			CombatEnums.TargetPreference.HIGHEST_INITIATIVE:
				var fastest: CombatUnit = alive[0]
				var fast_init: int = fastest.get_effective_initiative()
				for c: CombatUnit in alive:
					var ci: int = c.get_effective_initiative()
					if ci > fast_init:
						fast_init = ci
						fastest = c
				return fastest
			CombatEnums.TargetPreference.RANDOM:
				if rng != null:
					return alive[rng.randi_range(0, alive.size() - 1)]
				return alive[0]

	return alive[0]


func step_turn() -> CombatActionEvent:
	if outcome != CombatResult.Outcome.ONGOING:
		return null

	if _check_battle_end() != CombatResult.Outcome.ONGOING:
		return null

	var actor: CombatUnit = _advance_gauge_and_pick_actor()
	if actor == null:
		return null

	turn_number += 1
	actor.tick_cooldowns()
	var regen_stat: int = actor.get_effective_stat(StatEnums.Type.MANA_REGENERATION)
	actor.gain_mana(TURN_BASE_MANA_REGEN + regen_stat)

	var periodic_event: CombatActionEvent = _process_turn_start_statuses(actor)
	if not actor.is_alive():
		actor.tick_status_durations()
		_tick_team_buffs()
		var res_after_dot: CombatResult.Outcome = _check_battle_end()
		update_auto_reservations()
		if periodic_event != null:
			action_resolved.emit(periodic_event)
		state_changed.emit()
		if res_after_dot != CombatResult.Outcome.ONGOING:
			_emit_battle_finished(res_after_dot)
		return periodic_event

	if actor.is_stunned():
		actor.tick_status_durations()
		_tick_team_buffs()
		var actor_log_name: String = actor.get_battle_log_name()
		var stun_evt: CombatActionEvent = CombatActionEvent.new({
			"kind": CombatActionEvent.Kind.STUN_SKIP,
			"turn_number": turn_number,
			"elapsed_seconds": elapsed_battle_seconds,
			"actor_uid": actor.uid,
			"actor_name": actor_log_name,
			"source_uid": actor.uid,
			"source_id": "status:stun",
			"status_id": "stun",
			"hit_count": 0,
			"targets": [{"uid": actor.uid, "name": actor_log_name, "damage": 0, "shield_absorbed": 0, "shield_granted": 0, "heal": 0, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "cleansed": 0, "killed": false}],
			"summary": "%s (%s)" % [actor_log_name, TranslationServer.translate("BATTLE_STUNNED")],
		})
		var res_stun: CombatResult.Outcome = _check_battle_end()
		update_auto_reservations()
		action_resolved.emit(stun_evt)
		state_changed.emit()
		if res_stun != CombatResult.Outcome.ONGOING:
			_emit_battle_finished(res_stun)
		return stun_evt

	var action_evt: CombatActionEvent = null
	if actor.is_hero:
		var chosen_slot: int = _resolve_hero_action_slot(actor)
		if chosen_slot >= 0 and actor.can_use_skill(chosen_slot):
			var chosen_skill: SkillDefinition = actor.skills[chosen_slot]
			actor.clear_reservation()
			action_evt = _execute_skill_cast(actor, chosen_slot, chosen_skill)
		else:
			action_evt = _execute_basic_attack(actor)
	else:
		var enemy_slot: int = _choose_enemy_skill_slot(actor)
		if enemy_slot >= 0 and actor.can_use_skill(enemy_slot):
			action_evt = _execute_skill_cast(actor, enemy_slot, actor.skills[enemy_slot])
		else:
			action_evt = _execute_basic_attack(actor)

	actor.tick_status_durations()
	_tick_team_buffs()
	var end_outcome: CombatResult.Outcome = _check_battle_end()
	update_auto_reservations()
	if action_evt != null:
		action_resolved.emit(action_evt)
	_flush_pending_passive_events()
	state_changed.emit()
	if end_outcome != CombatResult.Outcome.ONGOING:
		_emit_battle_finished(end_outcome)
	return action_evt


func sync_hero_stats_from_team(reset_to_initial: bool = false) -> void:
	for h_unit: CombatUnit in heroes:
		if h_unit != null:
			h_unit.sync_vitals_from_stats(reset_to_initial)


func _tick_team_buffs() -> void:
	if _team == null or not _team.has_active_buffs():
		return
	var expired: Array[TeamBuff] = _team.tick_buffs(1)
	if not expired.is_empty():
		sync_hero_stats_from_team(false)


func run_to_completion(max_steps: int = MAX_TURNS) -> CombatResult:
	var steps: int = 0
	while outcome == CombatResult.Outcome.ONGOING and steps < max_steps:
		if step_turn() == null:
			break
		steps += 1
	if outcome == CombatResult.Outcome.ONGOING:
		outcome = CombatResult.Outcome.DEFEAT
		_emit_battle_finished(outcome)
	return build_result()


func execute_debug_basic_attack(actor: CombatUnit) -> CombatActionEvent:
	if actor == null or not actor.is_alive():
		return null
	outcome = CombatResult.Outcome.ONGOING
	turn_number += 1
	var evt: CombatActionEvent = _execute_basic_attack(actor)
	if evt != null:
		action_resolved.emit(evt)
	_flush_pending_passive_events()
	state_changed.emit()
	return evt


func execute_debug_skill(actor: CombatUnit, skill: SkillDefinition, ignore_cost: bool = true) -> CombatActionEvent:
	if actor == null or not actor.is_alive() or skill == null:
		return null
	var eff_mana: int = int(actor.get_resolved_skill(skill).get("mana_cost", skill.mana_cost))
	if not ignore_cost and actor.current_mana < eff_mana:
		return null
	outcome = CombatResult.Outcome.ONGOING
	turn_number += 1
	var evt: CombatActionEvent = null
	if ignore_cost:
		var prev_mana: int = actor.current_mana
		actor.current_mana = maxi(actor.current_mana, eff_mana)
		evt = _execute_skill_cast(actor, -1, skill)
		actor.current_mana = prev_mana
	else:
		evt = _execute_skill_cast(actor, -1, skill)
	if evt != null:
		action_resolved.emit(evt)
	_flush_pending_passive_events()
	state_changed.emit()
	return evt


func tick_debug_statuses(unit: CombatUnit) -> CombatActionEvent:
	if unit == null or not unit.is_alive():
		return null
	var evt: CombatActionEvent = _process_turn_start_statuses(unit)
	unit.tick_status_durations()
	state_changed.emit()
	return evt


func has_cleared_stage_buff() -> bool:
	return cleared_stage_buff_bonus > 0.0


func get_remaining_battle_seconds() -> float:
	return maxf(0.0, battle_time_limit - elapsed_battle_seconds)


func advance_battle_time(scaled_delta: float) -> bool:
	if outcome != CombatResult.Outcome.ONGOING or scaled_delta <= 0.0:
		return false
	elapsed_battle_seconds += scaled_delta
	if battle_time_limit > 0.0 and elapsed_battle_seconds >= battle_time_limit:
		elapsed_battle_seconds = battle_time_limit
		timed_out = true
		outcome = CombatResult.Outcome.DEFEAT
		state_changed.emit()
		_emit_battle_finished(CombatResult.Outcome.DEFEAT)
		return true
	return false


func build_result() -> CombatResult:
	return CombatResult.new({
		"outcome": outcome,
		"map_id": encounter.map_id if encounter != null else "",
		"stage_number": encounter.stage_number if encounter != null else 1,
		"prestige_level": encounter.prestige_level if encounter != null else 0,
		"turns_taken": turn_number,
		"exp_awarded": encounter.exp_reward if outcome == CombatResult.Outcome.VICTORY and encounter != null else 0,
		"aurum_awarded": encounter.aurum_reward if outcome == CombatResult.Outcome.VICTORY and encounter != null else 0,
		"timed_out": timed_out,
		"elapsed_seconds": elapsed_battle_seconds,
	})


func _advance_gauge_and_pick_actor() -> CombatUnit:
	var all_alive: Array[CombatUnit] = []
	for u: CombatUnit in heroes:
		if u != null and u.is_alive():
			all_alive.append(u)
	for u: CombatUnit in enemies:
		if u != null and u.is_alive():
			all_alive.append(u)
	if all_alive.is_empty():
		return null

	var min_dt: float = INF
	var already_ready: bool = false
	for u: CombatUnit in all_alive:
		if u.action_gauge >= ACTION_GAUGE_THRESHOLD:
			already_ready = true
			break
		var rate: float = maxf(1.0, u.get_effective_action_gauge_rate())
		var dt: float = (ACTION_GAUGE_THRESHOLD - u.action_gauge) / rate
		if dt < min_dt:
			min_dt = dt

	if not already_ready and min_dt < INF and min_dt > 0.0:
		for u: CombatUnit in all_alive:
			var rate: float = maxf(1.0, u.get_effective_action_gauge_rate())
			u.action_gauge += rate * min_dt

	var best: CombatUnit = all_alive[0]
	for u: CombatUnit in all_alive:
		if _compare_turn_priority(u, best):
			best = u

	best.action_gauge = maxf(0.0, best.action_gauge - ACTION_GAUGE_THRESHOLD)
	return best


func _compare_turn_priority(a: CombatUnit, b: CombatUnit) -> bool:
	if absf(a.action_gauge - b.action_gauge) > 0.001:
		return a.action_gauge > b.action_gauge
	var init_a: int = a.get_effective_initiative()
	var init_b: int = b.get_effective_initiative()
	if init_a != init_b:
		return init_a > init_b
	if a.is_hero != b.is_hero:
		return a.is_hero
	return a.slot_index < b.slot_index


func _process_turn_start_statuses(actor: CombatUnit) -> CombatActionEvent:
	var last_event: CombatActionEvent = null
	var statuses_copy: Array[StatusEffectInstance] = actor.status_effects.duplicate()
	for inst: StatusEffectInstance in statuses_copy:
		if inst == null or inst.is_expired() or inst.definition == null:
			continue
		if (
			inst.definition.kind == CombatEnums.StatusKind.BURN
			or inst.definition.kind == CombatEnums.StatusKind.POISON
			or inst.definition.kind == CombatEnums.StatusKind.SPORE_POISON
		):
			var dot_dmg_type: CombatEnums.DamageType = CombatEnums.DamageType.FIRE if inst.definition.kind == CombatEnums.StatusKind.BURN else CombatEnums.DamageType.POISON
			var dot_src_key: String = inst.source_skill_id if not inst.source_skill_id.is_empty() else ("status:%s" % inst.definition.id)
			var dmg: int = maxi(1, inst.potency * inst.stacks)
			var dmg_res: Dictionary = actor.apply_damage(dmg)
			var dot_hp: int = int(dmg_res.get("hp_damage", 0))
			var dot_shield: int = int(dmg_res.get("shield_absorbed", 0))
			var dot_total: int = dot_hp + dot_shield
			var killed: bool = bool(dmg_res.get("killed", false))
			if dot_total > 0:
				actor.record_damage_taken(dot_total)
				var dot_src: CombatUnit = get_unit_by_uid(inst.source_id)
				if dot_src != null:
					dot_src.record_damage_done(dot_total, dot_src_key)
				var dot_actor_name: String = actor.get_battle_log_name()
				var dot_evt: CombatActionEvent = CombatActionEvent.new({
					"kind": CombatActionEvent.Kind.DOT_TICK,
					"turn_number": turn_number,
					"elapsed_seconds": elapsed_battle_seconds,
					"actor_uid": actor.uid,
					"actor_name": dot_actor_name,
					"source_uid": inst.source_id,
					"source_id": dot_src_key,
					"skill_id": inst.source_skill_id,
					"status_id": inst.definition.id,
					"status_stacks": inst.stacks,
					"hit_count": 1,
					"targets": [{"uid": actor.uid, "name": dot_actor_name, "damage": dot_hp, "shield_absorbed": dot_shield, "shield_granted": 0, "heal": 0, "damage_type": int(dot_dmg_type), "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "cleansed": 0, "killed": killed}],
					"summary": _format_dot_summary(dot_actor_name, inst, dot_hp, dot_shield, killed),
				})
				last_event = dot_evt
				if actor.is_alive():
					action_resolved.emit(dot_evt)
			if killed:
				break
		elif inst.definition.kind == CombatEnums.StatusKind.REGEN and actor.is_alive():
			var hot_src_key: String = inst.source_skill_id if not inst.source_skill_id.is_empty() else ("status:%s" % inst.definition.id)
			var heal_amt: int = inst.potency if inst.potency > 0 else maxi(1, int(round(float(actor.max_hp) * 0.08)))
			var hot_healed: int = actor.apply_heal(heal_amt)
			if hot_healed > 0:
				var hot_src: CombatUnit = get_unit_by_uid(inst.source_id)
				if hot_src != null:
					hot_src.record_healing_done(hot_healed, hot_src_key)
				else:
					actor.record_healing_done(hot_healed, hot_src_key)
				var hot_actor_name: String = actor.get_battle_log_name()
				var hot_evt: CombatActionEvent = CombatActionEvent.new({
					"kind": CombatActionEvent.Kind.HOT_TICK,
					"turn_number": turn_number,
					"elapsed_seconds": elapsed_battle_seconds,
					"actor_uid": actor.uid,
					"actor_name": hot_actor_name,
					"source_uid": inst.source_id if not inst.source_id.is_empty() else actor.uid,
					"source_id": hot_src_key,
					"skill_id": inst.source_skill_id,
					"status_id": inst.definition.id,
					"status_stacks": inst.stacks,
					"hit_count": 1,
					"targets": [{"uid": actor.uid, "name": hot_actor_name, "damage": 0, "shield_absorbed": 0, "shield_granted": 0, "heal": hot_healed, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "cleansed": 0, "killed": false}],
					"summary": _format_hot_summary(hot_actor_name, inst, hot_healed),
				})
				last_event = hot_evt
				action_resolved.emit(hot_evt)

	return last_event


func _format_dot_summary(
	actor_name: String,
	inst: StatusEffectInstance,
	_hp_damage: int,
	_shield_absorbed: int,
	killed: bool
) -> String:
	var effect_name: String = inst.definition.get_localized_name() if inst.definition != null else ""
	if inst.stacks > 1:
		effect_name = "%s x%d" % [effect_name, inst.stacks]
	var text: String = TranslationServer.translate("BATTLE_LOG_DOT_FMT") % [actor_name, effect_name]
	if killed:
		text += " (%s)" % TranslationServer.translate("BATTLE_DEFEATED_TAG")
	return text


func _format_hot_summary(actor_name: String, inst: StatusEffectInstance, healed_amount: int) -> String:
	var effect_name: String = inst.definition.get_localized_name() if inst.definition != null else ""
	if inst.stacks > 1:
		effect_name = "%s x%d" % [effect_name, inst.stacks]
	return TranslationServer.translate("BATTLE_LOG_HOT_FMT") % [actor_name, effect_name, healed_amount]


func _resolve_hero_action_slot(unit: CombatUnit) -> int:
	if unit.reserved_is_manual:
		if unit.can_use_skill(unit.reserved_skill_slot):
			return unit.reserved_skill_slot
		return -1
	if not auto_battle:
		return -1
	var auto_slot: int = _choose_auto_hero_skill_slot(unit)
	if auto_slot >= 0 and unit.can_use_skill(auto_slot):
		return auto_slot
	return -1


func _choose_auto_hero_skill_slot(unit: CombatUnit) -> int:
	if unit == null or not unit.is_alive() or unit.skills.is_empty():
		return -1

	for idx: int in range(unit.skills.size()):
		if unit.get_skill_cooldown(idx) == 0:
			var sk: SkillDefinition = unit.skills[idx]
			if sk != null and unit.get_effective_skill_mana_cost(idx) <= unit.max_mana:
				return idx
	return -1


func _choose_enemy_skill_slot(unit: CombatUnit) -> int:
	if unit == null or unit.skills.is_empty():
		return -1
	for idx: int in range(unit.skills.size() - 1, -1, -1):
		if unit.can_use_skill(idx):
			return idx
	return -1


func _execute_basic_attack(actor: CombatUnit) -> CombatActionEvent:
	var opponents: Array[CombatUnit] = enemies if actor.is_hero else heroes
	var target: CombatUnit = select_single_target(actor, opponents)
	if target == null:
		return null

	var hits: int = calculate_basic_attack_hits(actor.get_effective_attack_speed())
	var use_magic: bool = actor.get_effective_stat(StatEnums.Type.M_DAMAGE) > actor.get_effective_stat(StatEnums.Type.P_DAMAGE)
	var scaling_stat: StatEnums.Type = StatEnums.Type.M_DAMAGE if use_magic else StatEnums.Type.P_DAMAGE
	var dmg_type: CombatEnums.DamageType = CombatEnums.DamageType.MAGICAL if use_magic else CombatEnums.DamageType.PHYSICAL

	var total_hp_damage: int = 0
	var total_shield_absorbed: int = 0
	var any_crit: bool = false
	var any_blocked: bool = false
	var all_dodged: bool = true
	var killed: bool = false
	var landed_hits: int = 0

	actor.record_ability_cast(CombatUnit.BASIC_ATTACK_SOURCE_ID)
	for hit_idx: int in range(hits):
		if not target.is_alive():
			break
		var mult: float = 1.0 if hit_idx == 0 else FOLLOWUP_HIT_MULTIPLIER
		var strike: Dictionary = _resolve_damage_hit(actor, target, dmg_type, scaling_stat, mult, 0, 0, CombatUnit.BASIC_ATTACK_SOURCE_ID)
		if not bool(strike["is_dodged"]):
			all_dodged = false
			landed_hits += 1
			total_hp_damage += int(strike["hp_damage"])
			total_shield_absorbed += int(strike["shield_absorbed"])
			any_crit = any_crit or bool(strike["is_crit"])
			any_blocked = any_blocked or bool(strike["is_blocked"])
			if bool(strike["killed"]):
				killed = true
				break

	var mana_gained: int = BASIC_ATTACK_MANA_GAIN + maxi(0, hits - 1) * BASIC_MULTI_HIT_BONUS_MANA
	actor.gain_mana(mana_gained)
	if actor.is_alive():
		actor.gain_mana(actor.get_passive_action_bonus_mana())
		if any_crit:
			actor.gain_mana(actor.get_passive_crit_bonus_mana())
	if landed_hits > 0 and target.is_alive():
		target.gain_mana(ON_HIT_MANA_GAIN)

	var actor_log_name: String = actor.get_battle_log_name()
	var target_log_name: String = target.get_battle_log_name()
	var summary_text: String = "%s: %s" % [actor_log_name, TranslationServer.translate("BATTLE_AUTO_ATTACK")]

	return CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"turn_number": turn_number,
		"elapsed_seconds": elapsed_battle_seconds,
		"actor_uid": actor.uid,
		"actor_name": actor_log_name,
		"source_uid": actor.uid,
		"source_id": CombatUnit.BASIC_ATTACK_SOURCE_ID,
		"hit_count": hits,
		"targets": [{
			"uid": target.uid,
			"name": target_log_name,
			"damage": total_hp_damage,
			"shield_absorbed": total_shield_absorbed,
			"shield_granted": 0,
			"heal": 0,
			"damage_type": int(dmg_type),
			"is_crit": any_crit,
			"is_dodged": all_dodged,
			"is_blocked": any_blocked,
			"statuses_applied": [],
			"cleansed": 0,
			"killed": killed,
		}],
		"summary": summary_text,
	})


func _execute_skill_cast(
	actor: CombatUnit,
	slot_idx: int,
	skill: SkillDefinition
) -> CombatActionEvent:
	var resolved: Dictionary = actor.get_resolved_skill(skill)
	var eff_mana_cost: int = int(resolved.get("mana_cost", skill.mana_cost))
	var eff_cooldown: int = int(resolved.get("cooldown_turns", skill.cooldown_turns))
	var resolved_effects: Array[SkillEffectData] = []
	var raw_fx: Variant = resolved.get("effects", [])
	if raw_fx is Array:
		for item: Variant in raw_fx as Array:
			if item is SkillEffectData:
				resolved_effects.append(item as SkillEffectData)
	var extra_status_effects: Array[SkillEffectData] = []
	var raw_extra_st: Variant = resolved.get("extra_status_effects", [])
	if raw_extra_st is Array:
		for item: Variant in raw_extra_st as Array:
			if item is SkillEffectData:
				extra_status_effects.append(item as SkillEffectData)
	var extra_cleanse_without_base: int = int(resolved.get("extra_cleanse_without_base", 0))
	var lifesteal_ratio: float = float(resolved.get("lifesteal_ratio", 0.0))
	var splash_damage_ratio: float = float(resolved.get("splash_damage_ratio", 0.0))

	actor.spend_mana(eff_mana_cost)
	actor.set_skill_cooldown(slot_idx, eff_cooldown)
	actor.record_ability_cast(skill.id)

	var resolved_targets: Array[CombatUnit] = _resolve_skill_targets(actor, skill.target_type)
	var is_single_target_skill: bool = (skill.target_type == CombatEnums.TargetType.SINGLE_ENEMY)
	var target_records: Array[Dictionary] = []
	var total_dealt_damage: int = 0
	var any_skill_crit: bool = false

	for tgt: CombatUnit in resolved_targets:
		var t_dmg: int = 0
		var t_shield_abs: int = 0
		var t_shield_granted: int = 0
		var t_heal: int = 0
		var t_dmg_type: CombatEnums.DamageType = CombatEnums.DamageType.PHYSICAL
		var t_crit: bool = false
		var t_dodged: bool = false
		var t_blocked: bool = false
		var t_killed: bool = false
		var t_statuses: Array[String] = []
		var t_cleansed: int = 0
		var last_hit_damage: int = 0

		for fx: SkillEffectData in resolved_effects:
			if fx == null:
				continue
			match fx.kind:
				CombatEnums.SkillEffectKind.DAMAGE:
					if not tgt.is_alive():
						continue
					t_dmg_type = fx.damage_type
					var strike: Dictionary = _resolve_damage_hit(
						actor,
						tgt,
						fx.damage_type,
						fx.scaling_stat,
						fx.multiplier,
						fx.flat_value,
						fx.bonus_crit_chance,
						skill.id,
						is_single_target_skill
					)
					if bool(strike["is_dodged"]):
						t_dodged = true
					else:
						t_dmg += int(strike["hp_damage"])
						t_shield_abs += int(strike["shield_absorbed"])
						last_hit_damage = int(strike["raw_post_mitigation"])
						t_crit = t_crit or bool(strike["is_crit"])
						any_skill_crit = any_skill_crit or bool(strike["is_crit"])
						t_blocked = t_blocked or bool(strike["is_blocked"])
						if bool(strike["killed"]):
							t_killed = true
						elif tgt.is_alive():
							tgt.gain_mana(ON_HIT_MANA_GAIN)
				CombatEnums.SkillEffectKind.HEAL:
					if not tgt.is_alive():
						continue
					var actor_stat: int = actor.get_effective_stat(fx.scaling_stat)
					var base_heal_amt: int = maxi(
						1,
						int(round(float(actor_stat) * fx.multiplier))
						+ fx.flat_value
						+ int(round(float(tgt.max_hp) * fx.target_max_hp_ratio))
					)
					var heal_amt: int = maxi(1, int(round(float(base_heal_amt) * actor.get_passive_heal_multiplier())))
					var healed_amt: int = tgt.apply_heal(heal_amt)
					t_heal += healed_amt
					if actor != null and healed_amt > 0:
						actor.record_healing_done(healed_amt, skill.id)
				CombatEnums.SkillEffectKind.APPLY_STATUS:
					if not tgt.is_alive():
						continue
					if fx.status_chance < 1.0 and rng != null and rng.randf() > fx.status_chance:
						continue
					var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(fx.status_id)
					if st_def != null:
						var potency: int = _compute_status_potency(actor, tgt, st_def, last_hit_damage)
						tgt.apply_status(st_def, fx.status_duration, potency, actor.uid, skill.id)
						t_statuses.append(st_def.id)
				CombatEnums.SkillEffectKind.SHIELD:
					if not tgt.is_alive():
						continue
					var sh_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("shield")
					if sh_def != null:
						var base_val: int = actor.max_hp if fx.scaling_stat == StatEnums.Type.MAX_HEALTH else actor.get_effective_stat(fx.scaling_stat)
						var raw_sh_pot: int = maxi(1, int(round(float(base_val) * fx.multiplier)) + fx.flat_value)
						var sh_pot: int = maxi(1, int(round(float(raw_sh_pot) * actor.get_passive_shield_multiplier())))
						tgt.apply_status(sh_def, fx.status_duration, sh_pot, actor.uid, skill.id)
						t_shield_granted += sh_pot
						t_statuses.append(sh_def.id)
				CombatEnums.SkillEffectKind.CLEANSE:
					if tgt.is_alive():
						t_cleansed += tgt.cleanse_debuffs(fx.cleanse_count)

		if extra_cleanse_without_base > 0 and tgt.is_alive():
			t_cleansed += tgt.cleanse_debuffs(extra_cleanse_without_base)

		for extra_fx: SkillEffectData in extra_status_effects:
			if extra_fx == null or not tgt.is_alive():
				continue
			if extra_fx.status_chance < 1.0 and rng != null and rng.randf() > extra_fx.status_chance:
				continue
			var extra_st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(extra_fx.status_id)
			if extra_st_def != null:
				var extra_pot: int = _compute_status_potency(actor, tgt, extra_st_def, last_hit_damage)
				tgt.apply_status(extra_st_def, extra_fx.status_duration, extra_pot, actor.uid, skill.id)
				t_statuses.append(extra_st_def.id)

		total_dealt_damage += t_dmg + t_shield_abs
		target_records.append({
			"uid": tgt.uid,
			"name": tgt.get_battle_log_name(),
			"damage": t_dmg,
			"shield_absorbed": t_shield_abs,
			"shield_granted": t_shield_granted,
			"heal": t_heal,
			"damage_type": int(t_dmg_type),
			"is_crit": t_crit,
			"is_dodged": t_dodged and t_dmg == 0 and t_shield_abs == 0,
			"is_blocked": t_blocked,
			"statuses_applied": t_statuses,
			"cleansed": t_cleansed,
			"killed": t_killed,
		})

	if splash_damage_ratio > 0.0:
		var foes: Array[CombatUnit] = enemies if actor.is_hero else heroes
		var splash_candidates: Array[CombatUnit] = []
		for foe: CombatUnit in _alive_units(foes):
			if not resolved_targets.has(foe):
				splash_candidates.append(foe)
		if not splash_candidates.is_empty():
			var splash_pick_idx: int = rng.randi_range(0, splash_candidates.size() - 1) if rng != null else 0
			var splash_tgt: CombatUnit = splash_candidates[splash_pick_idx]
			var s_dmg: int = 0
			var s_shield_abs: int = 0
			var s_dmg_type: CombatEnums.DamageType = CombatEnums.DamageType.PHYSICAL
			var s_crit: bool = false
			var s_dodged: bool = false
			var s_blocked: bool = false
			var s_killed: bool = false
			var s_statuses: Array[String] = []
			var s_last_hit: int = 0
			for fx: SkillEffectData in resolved_effects:
				if fx == null or fx.kind != CombatEnums.SkillEffectKind.DAMAGE or not splash_tgt.is_alive():
					continue
				s_dmg_type = fx.damage_type
				var s_mult: float = fx.multiplier * splash_damage_ratio
				var s_flat: int = roundi(float(fx.flat_value) * splash_damage_ratio) if fx.flat_value > 0 else 0
				var s_strike: Dictionary = _resolve_damage_hit(
					actor,
					splash_tgt,
					fx.damage_type,
					fx.scaling_stat,
					s_mult,
					s_flat,
					fx.bonus_crit_chance,
					skill.id
				)
				if bool(s_strike["is_dodged"]):
					s_dodged = true
				else:
					s_dmg += int(s_strike["hp_damage"])
					s_shield_abs += int(s_strike["shield_absorbed"])
					s_last_hit = int(s_strike["raw_post_mitigation"])
					s_crit = s_crit or bool(s_strike["is_crit"])
					any_skill_crit = any_skill_crit or bool(s_strike["is_crit"])
					s_blocked = s_blocked or bool(s_strike["is_blocked"])
					if bool(s_strike["killed"]):
						s_killed = true
					elif splash_tgt.is_alive():
						splash_tgt.gain_mana(ON_HIT_MANA_GAIN)
			for extra_fx: SkillEffectData in extra_status_effects:
				if extra_fx == null or not splash_tgt.is_alive():
					continue
				if extra_fx.status_chance < 1.0 and rng != null and rng.randf() > extra_fx.status_chance:
					continue
				var s_st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(extra_fx.status_id)
				if s_st_def != null:
					var s_pot: int = _compute_status_potency(actor, splash_tgt, s_st_def, s_last_hit)
					splash_tgt.apply_status(s_st_def, extra_fx.status_duration, s_pot, actor.uid, skill.id)
					s_statuses.append(s_st_def.id)
			total_dealt_damage += s_dmg + s_shield_abs
			target_records.append({
				"uid": splash_tgt.uid,
				"name": splash_tgt.get_battle_log_name(),
				"damage": s_dmg,
				"shield_absorbed": s_shield_abs,
				"shield_granted": 0,
				"heal": 0,
				"damage_type": int(s_dmg_type),
				"is_crit": s_crit,
				"is_dodged": s_dodged and s_dmg == 0 and s_shield_abs == 0,
				"is_blocked": s_blocked,
				"statuses_applied": s_statuses,
				"cleansed": 0,
				"killed": s_killed,
			})

	if lifesteal_ratio > 0.0 and total_dealt_damage > 0 and actor.is_alive():
		var steal_amt: int = maxi(1, roundi(float(total_dealt_damage) * lifesteal_ratio))
		var steal_healed: int = actor.apply_heal(steal_amt)
		if steal_healed > 0:
			actor.record_healing_done(steal_healed, skill.id)
			var updated_actor_record: bool = false
			for rec: Dictionary in target_records:
				if str(rec.get("uid", "")) == actor.uid:
					rec["heal"] = int(rec.get("heal", 0)) + steal_healed
					updated_actor_record = true
					break
			if not updated_actor_record:
				target_records.append({
					"uid": actor.uid,
					"name": actor.get_battle_log_name(),
					"damage": 0,
					"shield_absorbed": 0,
					"shield_granted": 0,
					"heal": steal_healed,
					"damage_type": int(CombatEnums.DamageType.PHYSICAL),
					"is_crit": false,
					"is_dodged": false,
					"is_blocked": false,
					"statuses_applied": [],
					"cleansed": 0,
					"killed": false,
				})

	if actor.is_alive():
		actor.gain_mana(actor.get_passive_action_bonus_mana())
		if any_skill_crit:
			actor.gain_mana(actor.get_passive_crit_bonus_mana())

	var skill_label: String = skill.get_localized_name()
	var actor_skill_name: String = actor.get_battle_log_name()
	return CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"turn_number": turn_number,
		"elapsed_seconds": elapsed_battle_seconds,
		"actor_uid": actor.uid,
		"actor_name": actor_skill_name,
		"source_uid": actor.uid,
		"source_id": skill.id,
		"skill_id": skill.id,
		"skill_name": skill_label,
		"hit_count": 1,
		"targets": target_records,
		"summary": "%s: %s" % [actor_skill_name, skill_label],
	})


func _resolve_skill_targets(actor: CombatUnit, target_type: CombatEnums.TargetType) -> Array[CombatUnit]:
	var allies: Array[CombatUnit] = heroes if actor.is_hero else enemies
	var foes: Array[CombatUnit] = enemies if actor.is_hero else heroes
	var out: Array[CombatUnit] = []
	match target_type:
		CombatEnums.TargetType.SELF:
			if actor.is_alive():
				out.append(actor)
		CombatEnums.TargetType.ALL_ALLIES:
			out = _alive_units(allies)
		CombatEnums.TargetType.LOWEST_HP_ALLY:
			var alive_allies: Array[CombatUnit] = _alive_units(allies)
			if not alive_allies.is_empty():
				var weakest: CombatUnit = alive_allies[0]
				for a: CombatUnit in alive_allies:
					if a.get_hp_ratio() < weakest.get_hp_ratio():
						weakest = a
				out.append(weakest)
		CombatEnums.TargetType.SINGLE_ALLY:
			var first_ally: Array[CombatUnit] = _alive_units(allies)
			if not first_ally.is_empty():
				out.append(first_ally[0])
		CombatEnums.TargetType.ALL_ENEMIES:
			out = _alive_units(foes)
		_:
			var single_foe: CombatUnit = select_single_target(actor, foes)
			if single_foe != null:
				out.append(single_foe)
	return out


func _resolve_damage_hit(
	actor: CombatUnit,
	target: CombatUnit,
	damage_type: CombatEnums.DamageType,
	scaling_stat: StatEnums.Type,
	multiplier: float,
	flat_value: int,
	bonus_crit_chance: int,
	source_id: String = "",
	is_single_target_skill: bool = false
) -> Dictionary:
	var evasion: int = target.get_effective_stat(StatEnums.Type.EVASION)
	var aim: int = actor.get_effective_stat(StatEnums.Type.AIM)
	var net_dodge_pct: float = CombatRatingFormula.calculate_dodge_chance(evasion, aim, actor.level)
	if net_dodge_pct > 0.0 and rng != null and rng.randf() < net_dodge_pct:
		return {
			"is_dodged": true,
			"is_crit": false,
			"is_blocked": false,
			"hp_damage": 0,
			"shield_absorbed": 0,
			"raw_post_mitigation": 0,
			"killed": false,
		}

	var raw_offense: float = float(actor.get_effective_stat(scaling_stat)) * multiplier + float(flat_value)
	var def_val: int = 0
	if damage_type == CombatEnums.DamageType.PHYSICAL:
		def_val = target.get_effective_stat(StatEnums.Type.P_DEFENSE)
	elif damage_type != CombatEnums.DamageType.TRUE:
		def_val = target.get_effective_stat(StatEnums.Type.M_DEFENSE)

	var mitigation: float = 100.0 / (100.0 + float(maxi(0, def_val)) * 2.0)
	var dmg_float: float = raw_offense * mitigation
	if actor != null:
		dmg_float *= actor.get_passive_damage_multiplier(damage_type, target, is_single_target_skill)

	var is_crit: bool = false
	var crit_rating: int = actor.get_effective_stat(StatEnums.Type.CRIT_CHANCE)
	var target_crit_res: int = target.get_effective_stat(StatEnums.Type.CRIT_RESISTANCE)
	var crit_prob: float = CombatRatingFormula.calculate_crit_chance(
		crit_rating,
		target_crit_res,
		target.level,
		bonus_crit_chance
	)
	if crit_prob > 0.0 and rng != null and rng.randf() < crit_prob:
		is_crit = true
		var crit_dmg_mult: float = CombatRatingFormula.calculate_crit_damage_multiplier(actor.get_effective_stat(StatEnums.Type.CRIT_DAMAGE))
		dmg_float *= crit_dmg_mult

	var is_blocked: bool = false
	var block_prob: float = clampf(float(target.get_effective_stat(StatEnums.Type.BLOCK_CHANCE)) / 100.0, 0.0, 0.60)
	if damage_type != CombatEnums.DamageType.TRUE and block_prob > 0.0 and rng != null and rng.randf() < block_prob:
		is_blocked = true
		dmg_float *= 0.55

	var final_raw: int = maxi(1, int(round(dmg_float)))
	var dmg_res: Dictionary = target.apply_damage(final_raw)
	var hp_dealt: int = int(dmg_res["hp_damage"])
	var shield_dealt: int = int(dmg_res["shield_absorbed"])
	var total_dealt: int = hp_dealt + shield_dealt
	if total_dealt > 0:
		if actor != null:
			actor.record_damage_done(total_dealt, source_id)
		target.record_damage_taken(total_dealt)
		if target.is_alive() and not bool(dmg_res["killed"]):
			_check_low_hp_passive_triggers(target)
	return {
		"is_dodged": false,
		"is_crit": is_crit,
		"is_blocked": is_blocked,
		"hp_damage": hp_dealt,
		"shield_absorbed": shield_dealt,
		"raw_post_mitigation": final_raw,
		"killed": bool(dmg_res["killed"]),
	}


func _compute_status_potency(
	actor: CombatUnit,
	target: CombatUnit,
	st_def: StatusEffectDefinition,
	last_hit_damage: int
) -> int:
	if st_def.kind == CombatEnums.StatusKind.REGEN:
		var actor_m: int = actor.get_effective_stat(StatEnums.Type.M_DAMAGE)
		return maxi(6, int(round(float(target.max_hp) * 0.08)) + int(round(float(actor_m) * 0.25)))
	if st_def.kind == CombatEnums.StatusKind.SPORE_POISON:
		var spore_mult: float = actor.get_passive_dot_potency_multiplier(st_def.id) if actor != null else 1.0
		var spore_actor_m: int = actor.get_effective_stat(StatEnums.Type.M_DAMAGE) if actor != null else 0
		return maxi(10, int(round((float(target.max_hp) * 0.12 + float(spore_actor_m) * 0.55) * spore_mult)))
	if st_def.kind == CombatEnums.StatusKind.BURN or st_def.kind == CombatEnums.StatusKind.POISON:
		var dot_mult: float = actor.get_passive_dot_potency_multiplier(st_def.id) if actor != null else 1.0
		if last_hit_damage > 0:
			return maxi(4, int(round(float(last_hit_damage) * 0.30 * dot_mult)))
		var dot_stat: int = actor.get_effective_stat(
			StatEnums.Type.M_DAMAGE if st_def.dot_damage_type == CombatEnums.DamageType.FIRE else StatEnums.Type.P_DAMAGE
		)
		return maxi(4, int(round(float(dot_stat) * 0.35 * dot_mult)))
	return 0


func _apply_battle_start_passives() -> void:
	var shield_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("shield")
	if shield_def == null:
		return
	for unit: CombatUnit in heroes:
		if unit == null or not unit.is_alive() or unit.passives.is_empty():
			continue
		var shield_mult: float = unit.get_passive_shield_multiplier()
		for p: PassiveDefinition in unit.passives:
			if p == null or p.combat_effects.is_empty():
				continue
			var dur: int = maxi(1, int(p.combat_effects.get("battle_start_shield_duration", 2)))
			var self_hp_ratio: float = float(p.combat_effects.get("battle_start_self_shield_hp_ratio", 0.0))
			if self_hp_ratio > 0.0:
				var self_hp_pot: int = maxi(1, int(round(float(unit.max_hp) * self_hp_ratio * shield_mult)))
				unit.apply_status(shield_def, dur, self_hp_pot, unit.uid, p.id)
			var self_mdmg_ratio: float = float(p.combat_effects.get("battle_start_self_shield_mdmg_ratio", 0.0))
			if self_mdmg_ratio > 0.0:
				var m_dmg: int = unit.get_effective_stat(StatEnums.Type.M_DAMAGE)
				var self_m_pot: int = maxi(1, int(round(float(m_dmg) * self_mdmg_ratio * shield_mult)))
				unit.apply_status(shield_def, dur, self_m_pot, unit.uid, p.id)
			var team_hp_ratio: float = float(p.combat_effects.get("battle_start_team_shield_hp_ratio", 0.0))
			if team_hp_ratio > 0.0:
				var team_pot: int = maxi(1, int(round(float(unit.max_hp) * team_hp_ratio * shield_mult)))
				for ally: CombatUnit in _alive_units(heroes):
					ally.apply_status(shield_def, dur, team_pot, unit.uid, p.id)


func _check_low_hp_passive_triggers(damaged_unit: CombatUnit) -> void:
	if damaged_unit == null or not damaged_unit.is_alive():
		return
	var hp_ratio: float = damaged_unit.get_hp_ratio()
	for p: PassiveDefinition in damaged_unit.passives:
		if p == null or p.combat_effects.is_empty() or damaged_unit.has_passive_trigger_used(p.id):
			continue
		var self_thresh: float = float(p.combat_effects.get("low_hp_self_rescue_threshold", 0.0))
		if self_thresh > 0.0 and hp_ratio <= self_thresh:
			damaged_unit.mark_passive_trigger_used(p.id)
			var self_healed: int = 0
			var self_statuses: Array[String] = []
			var heal_ratio: float = float(p.combat_effects.get("low_hp_self_rescue_heal_ratio", 0.0))
			if heal_ratio > 0.0:
				var heal_amt: int = maxi(1, int(round(float(damaged_unit.max_hp) * heal_ratio * damaged_unit.get_passive_heal_multiplier())))
				var healed: int = damaged_unit.apply_heal(heal_amt)
				if healed > 0:
					self_healed = healed
					damaged_unit.record_healing_done(healed, p.id)
			var rescue_st_id: String = str(p.combat_effects.get("low_hp_self_rescue_status", "")).strip_edges()
			if not rescue_st_id.is_empty():
				var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(rescue_st_id)
				if st_def != null:
					var st_dur: int = maxi(1, int(p.combat_effects.get("low_hp_self_rescue_duration", 2)))
					damaged_unit.apply_status(st_def, st_dur, 0, damaged_unit.uid, p.id)
					self_statuses.append(st_def.id)
			if self_healed > 0 or not self_statuses.is_empty():
				var damaged_log_name: String = damaged_unit.get_battle_log_name()
				var self_evt: CombatActionEvent = CombatActionEvent.new({
					"kind": CombatActionEvent.Kind.PASSIVE_TRIGGER,
					"turn_number": turn_number,
					"elapsed_seconds": elapsed_battle_seconds,
					"actor_uid": damaged_unit.uid,
					"actor_name": damaged_log_name,
					"source_uid": damaged_unit.uid,
					"source_id": p.id,
					"passive_id": p.id,
					"hit_count": 0,
					"targets": [{
						"uid": damaged_unit.uid,
						"name": damaged_log_name,
						"damage": 0,
						"shield_absorbed": 0,
						"shield_granted": 0,
						"heal": self_healed,
						"damage_type": int(CombatEnums.DamageType.TRUE),
						"is_crit": false,
						"is_dodged": false,
						"is_blocked": false,
						"statuses_applied": self_statuses,
						"cleansed": 0,
						"killed": false,
					}],
				})
				self_evt.summary = CombatLogFormatter.format_event_summary(self_evt)
				_pending_passive_events.append(self_evt)
			hp_ratio = damaged_unit.get_hp_ratio()

	var allies: Array[CombatUnit] = heroes if damaged_unit.is_hero else enemies
	for ally: CombatUnit in _alive_units(allies):
		for p: PassiveDefinition in ally.passives:
			if p == null or p.combat_effects.is_empty() or ally.has_passive_trigger_used(p.id):
				continue
			var ally_thresh: float = float(p.combat_effects.get("low_hp_ally_rescue_threshold", 0.0))
			if ally_thresh > 0.0 and hp_ratio <= ally_thresh:
				ally.mark_passive_trigger_used(p.id)
				var ally_healed_total: int = 0
				var ally_heal_ratio: float = float(p.combat_effects.get("low_hp_ally_rescue_heal_ratio", 0.0))
				if ally_heal_ratio > 0.0:
					var ally_heal_amt: int = maxi(1, int(round(float(damaged_unit.max_hp) * ally_heal_ratio * ally.get_passive_heal_multiplier())))
					var ally_healed: int = damaged_unit.apply_heal(ally_heal_amt)
					if ally_healed > 0:
						ally_healed_total = ally_healed
						ally.record_healing_done(ally_healed, p.id)
				if ally_healed_total > 0:
					var ally_evt: CombatActionEvent = CombatActionEvent.new({
						"kind": CombatActionEvent.Kind.PASSIVE_TRIGGER,
						"turn_number": turn_number,
						"elapsed_seconds": elapsed_battle_seconds,
						"actor_uid": ally.uid,
						"actor_name": ally.get_battle_log_name(),
						"source_uid": ally.uid,
						"source_id": p.id,
						"passive_id": p.id,
						"hit_count": 0,
						"targets": [{
							"uid": damaged_unit.uid,
							"name": damaged_unit.get_battle_log_name(),
							"damage": 0,
							"shield_absorbed": 0,
							"shield_granted": 0,
							"heal": ally_healed_total,
							"damage_type": int(CombatEnums.DamageType.TRUE),
							"is_crit": false,
							"is_dodged": false,
							"is_blocked": false,
							"statuses_applied": [],
							"cleansed": 0,
							"killed": false,
						}],
					})
					ally_evt.summary = CombatLogFormatter.format_event_summary(ally_evt)
					_pending_passive_events.append(ally_evt)
				hp_ratio = damaged_unit.get_hp_ratio()


func _flush_pending_passive_events() -> void:
	if _pending_passive_events.is_empty():
		return
	var batch: Array[CombatActionEvent] = _pending_passive_events.duplicate()
	_pending_passive_events.clear()
	for p_evt: CombatActionEvent in batch:
		if p_evt != null:
			action_resolved.emit(p_evt)


func _check_battle_end() -> CombatResult.Outcome:
	if _alive_units(enemies).is_empty():
		outcome = CombatResult.Outcome.VICTORY
		return outcome
	if _alive_units(heroes).is_empty() or turn_number >= MAX_TURNS:
		outcome = CombatResult.Outcome.DEFEAT
		return outcome
	outcome = CombatResult.Outcome.ONGOING
	return outcome


func _emit_battle_finished(final_outcome: CombatResult.Outcome) -> void:
	outcome = final_outcome
	_flush_pending_passive_events()
	var end_evt: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BATTLE_ENDED,
		"turn_number": turn_number,
		"elapsed_seconds": elapsed_battle_seconds,
		"outcome": int(final_outcome),
		"timed_out": timed_out,
		"hit_count": 0,
		"summary": "",
	})
	action_resolved.emit(end_evt)
	battle_finished.emit(build_result())


func _alive_units(list: Array[CombatUnit]) -> Array[CombatUnit]:
	var out: Array[CombatUnit] = []
	for u: CombatUnit in list:
		if u != null and u.is_alive():
			out.append(u)
	return out


func _max_offense_stat(unit: CombatUnit) -> int:
	return maxi(
		unit.get_effective_stat(StatEnums.Type.P_DAMAGE),
		unit.get_effective_stat(StatEnums.Type.M_DAMAGE)
	)
