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


func setup(
	members: Array[Member],
	p_encounter: StageEncounter,
	p_rng: RandomNumberGenerator = null,
	p_cleared_stage_buff_bonus: float = 0.0,
	p_battle_time_limit: float = -1.0,
	p_team: Team = null
) -> void:
	encounter = p_encounter
	_team = p_team
	turn_number = 0
	outcome = CombatResult.Outcome.ONGOING
	cleared_stage_buff_bonus = maxf(0.0, p_cleared_stage_buff_bonus)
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
		for e_idx: int in range(encounter.enemies.size()):
			var enemy_def: EnemyDefinition = encounter.enemies[e_idx]
			if enemy_def != null:
				enemies.append(CombatUnit.from_enemy(enemy_def, encounter.map_tier, encounter.stage_number, e_idx, encounter.recommended_level))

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
		var stun_evt: CombatActionEvent = CombatActionEvent.new({
			"kind": CombatActionEvent.Kind.STUN_SKIP,
			"turn_number": turn_number,
			"actor_uid": actor.uid,
			"actor_name": actor.display_name,
			"status_id": "stun",
			"hit_count": 0,
			"targets": [{"uid": actor.uid, "name": actor.display_name, "damage": 0, "heal": 0, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "cleansed": 0, "killed": false}],
			"summary": "%s (%s)" % [actor.display_name, TranslationServer.translate("BATTLE_STUNNED")],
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
	state_changed.emit()
	return evt


func execute_debug_skill(actor: CombatUnit, skill: SkillDefinition, ignore_cost: bool = true) -> CombatActionEvent:
	if actor == null or not actor.is_alive() or skill == null:
		return null
	if not ignore_cost and actor.current_mana < skill.mana_cost:
		return null
	outcome = CombatResult.Outcome.ONGOING
	turn_number += 1
	var evt: CombatActionEvent = null
	if ignore_cost:
		var prev_mana: int = actor.current_mana
		actor.current_mana = maxi(actor.current_mana, skill.mana_cost)
		evt = _execute_skill_cast(actor, -1, skill)
		actor.current_mana = prev_mana
	else:
		evt = _execute_skill_cast(actor, -1, skill)
	if evt != null:
		action_resolved.emit(evt)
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
		if inst.definition.kind == CombatEnums.StatusKind.BURN or inst.definition.kind == CombatEnums.StatusKind.POISON:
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
				var dot_evt: CombatActionEvent = CombatActionEvent.new({
					"kind": CombatActionEvent.Kind.DOT_TICK,
					"turn_number": turn_number,
					"actor_uid": actor.uid,
					"actor_name": actor.display_name,
					"skill_id": inst.source_skill_id,
					"status_id": inst.definition.id,
					"status_stacks": inst.stacks,
					"hit_count": 1,
					"targets": [{"uid": actor.uid, "name": actor.display_name, "damage": dot_hp, "shield_absorbed": dot_shield, "heal": 0, "damage_type": int(dot_dmg_type), "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "cleansed": 0, "killed": killed}],
					"summary": _format_dot_summary(actor.display_name, inst, dot_hp, dot_shield, killed),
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
				var hot_evt: CombatActionEvent = CombatActionEvent.new({
					"kind": CombatActionEvent.Kind.HOT_TICK,
					"turn_number": turn_number,
					"actor_uid": actor.uid,
					"actor_name": actor.display_name,
					"skill_id": inst.source_skill_id,
					"status_id": inst.definition.id,
					"status_stacks": inst.stacks,
					"hit_count": 1,
					"targets": [{"uid": actor.uid, "name": actor.display_name, "damage": 0, "shield_absorbed": 0, "heal": hot_healed, "is_crit": false, "is_dodged": false, "is_blocked": false, "statuses_applied": [], "cleansed": 0, "killed": false}],
					"summary": _format_hot_summary(actor.display_name, inst, hot_healed),
				})
				last_event = hot_evt
				action_resolved.emit(hot_evt)

	return last_event


func _format_dot_summary(
	actor_name: String,
	inst: StatusEffectInstance,
	hp_damage: int,
	shield_absorbed: int,
	killed: bool
) -> String:
	var effect_name: String = inst.definition.get_localized_name() if inst.definition != null else ""
	if inst.stacks > 1:
		effect_name = "%s x%d" % [effect_name, inst.stacks]
	var text: String = ""
	if shield_absorbed > 0 and hp_damage > 0:
		text = TranslationServer.translate("BATTLE_LOG_DOT_SHIELD_PARTIAL_FMT") % [actor_name, effect_name, hp_damage, shield_absorbed]
	elif shield_absorbed > 0:
		text = TranslationServer.translate("BATTLE_LOG_DOT_SHIELD_ONLY_FMT") % [actor_name, effect_name, shield_absorbed]
	else:
		text = TranslationServer.translate("BATTLE_LOG_DOT_FMT") % [actor_name, effect_name, hp_damage]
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
			if sk != null and sk.mana_cost <= unit.max_mana:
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
	if landed_hits > 0 and target.is_alive():
		target.gain_mana(ON_HIT_MANA_GAIN)

	var summary_text: String = "%s -> %s" % [actor.display_name, target.display_name]
	if all_dodged:
		summary_text += " (%s)" % TranslationServer.translate("BATTLE_DODGE")
	else:
		summary_text += " -%d" % (total_hp_damage + total_shield_absorbed)
		if hits > 1:
			summary_text += " (%s)" % (TranslationServer.translate("BATTLE_MULTI_HIT_FMT") % hits)
		elif any_crit:
			summary_text += "!"

	return CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"turn_number": turn_number,
		"actor_uid": actor.uid,
		"actor_name": actor.display_name,
		"hit_count": hits,
		"targets": [{
			"uid": target.uid,
			"name": target.display_name,
			"damage": total_hp_damage,
			"shield_absorbed": total_shield_absorbed,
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
	actor.spend_mana(skill.mana_cost)
	actor.set_skill_cooldown(slot_idx, skill.cooldown_turns)
	actor.record_ability_cast(skill.id)

	var skill_level: int = actor.get_skill_level(skill.id)
	var resolved_targets: Array[CombatUnit] = _resolve_skill_targets(actor, skill.target_type)
	var target_records: Array[Dictionary] = []

	for tgt: CombatUnit in resolved_targets:
		var t_dmg: int = 0
		var t_shield_abs: int = 0
		var t_heal: int = 0
		var t_dmg_type: CombatEnums.DamageType = CombatEnums.DamageType.PHYSICAL
		var t_crit: bool = false
		var t_dodged: bool = false
		var t_blocked: bool = false
		var t_killed: bool = false
		var t_statuses: Array[String] = []
		var t_cleansed: int = 0
		var last_hit_damage: int = 0

		for fx: SkillEffectData in skill.effects:
			if fx == null:
				continue
			match fx.kind:
				CombatEnums.SkillEffectKind.DAMAGE:
					if not tgt.is_alive():
						continue
					t_dmg_type = fx.damage_type
					var eff_dmg_mult: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
					var eff_dmg_flat: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
					var strike: Dictionary = _resolve_damage_hit(
						actor,
						tgt,
						fx.damage_type,
						fx.scaling_stat,
						eff_dmg_mult,
						eff_dmg_flat,
						fx.bonus_crit_chance,
						skill.id
					)
					if bool(strike["is_dodged"]):
						t_dodged = true
					else:
						t_dmg += int(strike["hp_damage"])
						t_shield_abs += int(strike["shield_absorbed"])
						last_hit_damage = int(strike["raw_post_mitigation"])
						t_crit = t_crit or bool(strike["is_crit"])
						t_blocked = t_blocked or bool(strike["is_blocked"])
						if bool(strike["killed"]):
							t_killed = true
						elif tgt.is_alive():
							tgt.gain_mana(ON_HIT_MANA_GAIN)
				CombatEnums.SkillEffectKind.HEAL:
					if not tgt.is_alive():
						continue
					var actor_stat: int = actor.get_effective_stat(fx.scaling_stat)
					var eff_heal_mult: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
					var eff_heal_flat: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
					var heal_amt: int = maxi(
						1,
						int(round(float(actor_stat) * eff_heal_mult))
						+ eff_heal_flat
						+ int(round(float(tgt.max_hp) * fx.target_max_hp_ratio))
					)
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
						var eff_sh_mult: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
						var eff_sh_flat: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
						var sh_pot: int = maxi(1, int(round(float(base_val) * eff_sh_mult)) + eff_sh_flat)
						tgt.apply_status(sh_def, fx.status_duration, sh_pot, actor.uid, skill.id)
						t_statuses.append(sh_def.id)
				CombatEnums.SkillEffectKind.CLEANSE:
					if tgt.is_alive():
						t_cleansed += tgt.cleanse_debuffs(fx.cleanse_count)

		target_records.append({
			"uid": tgt.uid,
			"name": tgt.display_name,
			"damage": t_dmg,
			"shield_absorbed": t_shield_abs,
			"heal": t_heal,
			"damage_type": int(t_dmg_type),
			"is_crit": t_crit,
			"is_dodged": t_dodged and t_dmg == 0 and t_shield_abs == 0,
			"is_blocked": t_blocked,
			"statuses_applied": t_statuses,
			"cleansed": t_cleansed,
			"killed": t_killed,
		})

	var skill_label: String = skill.get_localized_name()
	return CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"turn_number": turn_number,
		"actor_uid": actor.uid,
		"actor_name": actor.display_name,
		"skill_id": skill.id,
		"skill_name": skill_label,
		"hit_count": 1,
		"targets": target_records,
		"summary": "%s: %s" % [actor.display_name, skill_label],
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
	source_id: String = ""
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
	if block_prob > 0.0 and rng != null and rng.randf() < block_prob:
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
	if st_def.kind == CombatEnums.StatusKind.BURN or st_def.kind == CombatEnums.StatusKind.POISON:
		if last_hit_damage > 0:
			return maxi(4, int(round(float(last_hit_damage) * 0.30)))
		var dot_stat: int = actor.get_effective_stat(
			StatEnums.Type.M_DAMAGE if st_def.dot_damage_type == CombatEnums.DamageType.FIRE else StatEnums.Type.P_DAMAGE
		)
		return maxi(4, int(round(float(dot_stat) * 0.35)))
	return 0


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
