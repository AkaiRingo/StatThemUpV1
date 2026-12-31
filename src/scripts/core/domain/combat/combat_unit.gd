class_name CombatUnit
extends RefCounted

## Live battle participant wrapping either an active Team Member or a scaled EnemyDefinition.

enum BattleSide {
	LEFT = 0,
	RIGHT = 1,
}

const BASIC_ATTACK_SOURCE_ID: String = "basic_attack"
const DEFAULT_ENEMY_FORMATION_POSITIONS: Array[Vector2] = [
	Vector2(0.16, 0.50), # Frontline center
	Vector2(0.44, 0.24), # Midline top
	Vector2(0.44, 0.76), # Midline bottom
	Vector2(0.78, 0.50), # Backline center
	Vector2(0.16, 0.20), # Frontline top
	Vector2(0.78, 0.80), # Backline bottom
]

var uid: String = ""
var display_name: String = ""
var is_hero: bool = true
var battle_side: BattleSide = BattleSide.LEFT
var slot_index: int = 0
var level: int = 1
var formation_position: Vector2 = Vector2(0.5, 0.5)
var character: Character = null
var team: Team = null
var enemy_def: EnemyDefinition = null
var fallback_archetype_class_id: String = ""
var fallback_visual_tint: Color = Color.WHITE
var base_stats: StatGroup = null
var max_hp: int = 1
var current_hp: int = 1
var max_mana: int = 1
var current_mana: int = 0
var action_gauge: float = 0.0
var skills: Array[SkillDefinition] = []
var skill_cooldowns: Array[int] = []
var passives: Array[PassiveDefinition] = []
var passive_triggers_used: Dictionary = {}
var status_effects: Array[StatusEffectInstance] = []
var reserved_skill_slot: int = -1
var reserved_is_manual: bool = false
var is_boss: bool = false
var is_overflow_boosted: bool = false
var overflow_enemies: int = 0
var overflow_stat_multiplier: float = 1.0
var damage_done: int = 0
var healing_done: int = 0
var damage_taken: int = 0
var cleared_stage_buff_bonus: float = 0.0
var global_stat_flat: Dictionary = {}
var global_stat_pct: Dictionary = {}
var ability_breakdown: Dictionary = {}


static func from_member(member: Member, p_slot_idx: int) -> CombatUnit:
	var unit: CombatUnit = CombatUnit.new()
	unit.is_hero = true
	unit.battle_side = BattleSide.LEFT
	unit.slot_index = maxi(0, p_slot_idx)
	var ch: Character = member.character if member != null else null
	unit.character = ch
	unit.level = ch.progression.level if ch != null and ch.progression != null else 1
	unit.uid = ch.id if ch != null and not ch.id.is_empty() else "hero_%d" % unit.slot_index
	unit.display_name = ch.display_name if ch != null else "Hero"
	if member != null and member.has_formation_position():
		unit.formation_position = member.formation_position
	else:
		unit.formation_position = Team.get_default_formation_position(unit.slot_index)

	var stats: StatGroup = ch.get_total_stats() if ch != null else StatGroup.new(StatEnums.ModifierCategory.BASE)
	unit.base_stats = stats
	var hp_stat: Stat = stats.get_by_type(StatEnums.Type.MAX_HEALTH)
	var mana_stat: Stat = stats.get_by_type(StatEnums.Type.MAX_MANA)
	unit.max_hp = maxi(1, hp_stat.get_value() if hp_stat != null else 100)
	unit.current_hp = unit.max_hp
	unit.max_mana = maxi(1, mana_stat.get_value() if mana_stat != null else 50)
	unit.current_mana = clampi(int(floor(float(unit.max_mana) * 0.5)), 0, unit.max_mana)
	unit.skills = ch.get_skills() if ch != null else []
	unit.skill_cooldowns.resize(unit.skills.size())
	unit.skill_cooldowns.fill(0)
	unit.passives = ch.get_equipped_passives() if ch != null else []
	unit.passive_triggers_used.clear()
	return unit


static func from_enemy(
	enemy: EnemyDefinition,
	map_tier: int,
	stage_number: int,
	p_slot_idx: int,
	p_level: int = -1,
	spawn_spec: EnemySpawnSpec = null,
	stage_scale_multiplier: float = 1.0,
	stage_effective_scale: float = -1.0,
	boss_scale_multiplier: float = 1.35,
	scale_base: float = 1.0,
	scale_step: float = 0.10,
	prestige_stat_multiplier: float = 1.0,
	p_overflow_enemies: int = 0,
	p_overflow_stat_multiplier: float = 1.0,
	occupied_positions: Array[Vector2] = []
) -> CombatUnit:
	var resolved_enemy: EnemyDefinition = enemy
	if resolved_enemy == null and spawn_spec != null:
		resolved_enemy = spawn_spec.resolve_enemy_def()

	var unit: CombatUnit = CombatUnit.new()
	unit.is_hero = false
	unit.battle_side = BattleSide.RIGHT
	unit.slot_index = maxi(0, p_slot_idx)
	unit.enemy_def = resolved_enemy

	var boss_override_int: int = -1
	if spawn_spec != null and spawn_spec.has_is_boss_override:
		boss_override_int = 1 if spawn_spec.is_boss_override else 0
		unit.is_boss = spawn_spec.is_boss_override
	else:
		unit.is_boss = resolved_enemy != null and resolved_enemy.is_boss

	var eff_level_override: int = spawn_spec.level_override if (spawn_spec != null and spawn_spec.level_override > 0) else p_level
	unit.level = maxi(1, eff_level_override) if eff_level_override > 0 else maxi(1, (maxi(1, map_tier) - 1) * 15 + int(ceil(float(maxi(1, stage_number)) * 0.5)) + (1 if unit.is_boss else 0))
	unit.uid = "%s_%d" % [resolved_enemy.id if resolved_enemy != null else "enemy", unit.slot_index]
	unit.display_name = resolved_enemy.get_localized_name() if resolved_enemy != null else "Enemy"
	if spawn_spec != null and spawn_spec.has_formation_override:
		unit.formation_position = spawn_spec.formation_pos_override
	else:
		unit.formation_position = _compute_enemy_formation_pos(resolved_enemy, unit.slot_index, occupied_positions)

	var eff_scale: float = -1.0
	var total_mult: float = 1.0
	if spawn_spec != null and spawn_spec.effective_scale > 0.0:
		eff_scale = spawn_spec.effective_scale
		total_mult = 1.0
	elif stage_effective_scale > 0.0:
		eff_scale = stage_effective_scale
		total_mult = spawn_spec.scale_mult if spawn_spec != null else 1.0
	else:
		eff_scale = -1.0
		total_mult = maxf(0.01, stage_scale_multiplier) * (spawn_spec.scale_mult if spawn_spec != null else 1.0)

	var safe_prestige_mult: float = maxf(0.01, prestige_stat_multiplier)
	if eff_scale > 0.0:
		eff_scale *= safe_prestige_mult
	else:
		total_mult *= safe_prestige_mult

	unit.overflow_enemies = maxi(0, p_overflow_enemies)
	unit.overflow_stat_multiplier = maxf(1.0, p_overflow_stat_multiplier)
	unit.is_overflow_boosted = (unit.overflow_enemies > 0 and unit.overflow_stat_multiplier > 1.0001)

	var stats: StatGroup = resolved_enemy.build_scaled_stats(
		map_tier,
		stage_number,
		total_mult,
		eff_scale,
		boss_scale_multiplier,
		scale_base,
		scale_step,
		boss_override_int
	) if resolved_enemy != null else StatGroup.new(StatEnums.ModifierCategory.BASE)
	unit.base_stats = stats
	var hp_stat: Stat = stats.get_by_type(StatEnums.Type.MAX_HEALTH)
	var mana_stat: Stat = stats.get_by_type(StatEnums.Type.MAX_MANA)
	unit.max_hp = maxi(1, hp_stat.get_value() if hp_stat != null else 80)
	unit.current_hp = unit.max_hp
	unit.max_mana = maxi(1, mana_stat.get_value() if mana_stat != null else 60)
	unit.current_mana = clampi(int(floor(float(unit.max_mana) * 0.45)), 0, unit.max_mana)
	unit.skills = resolved_enemy.get_skills() if resolved_enemy != null else []
	unit.skill_cooldowns.resize(unit.skills.size())
	unit.skill_cooldowns.fill(0)
	unit.passives.clear()
	unit.passive_triggers_used.clear()
	return unit


func get_battlefield_label() -> String:
	if is_hero:
		return display_name
	return "#%d" % (slot_index + 1)


func get_battle_log_name() -> String:
	if is_hero:
		return display_name
	if display_name.is_empty():
		return "#%d" % (slot_index + 1)
	return "#%d %s" % [slot_index + 1, display_name]


func has_overflow_boost() -> bool:
	return (not is_hero) and is_overflow_boosted and overflow_enemies > 0 and overflow_stat_multiplier > 1.0001


static func get_default_enemy_formation_position(slot_index: int) -> Vector2:
	return DEFAULT_ENEMY_FORMATION_POSITIONS[posmod(slot_index, DEFAULT_ENEMY_FORMATION_POSITIONS.size())]


static func _compute_enemy_formation_pos(
	enemy: EnemyDefinition,
	idx: int,
	occupied: Array[Vector2] = []
) -> Vector2:
	if occupied.is_empty():
		return get_default_enemy_formation_position(idx)

	var order: Array[int] = [0, 4, 1, 2, 3, 5]
	if enemy != null:
		match enemy.formation_role:
			"mid":
				order = [1, 2, 0, 3, 4, 5]
			"back":
				order = [3, 5, 1, 2, 0, 4]

	var best_candidate: Vector2 = get_default_enemy_formation_position(order[posmod(idx, order.size())])
	var best_min_dist: float = -1.0
	for slot_i: int in order:
		var candidate: Vector2 = DEFAULT_ENEMY_FORMATION_POSITIONS[slot_i]
		var min_dist: float = INF
		for other: Vector2 in occupied:
			min_dist = minf(min_dist, candidate.distance_to(other))
		if min_dist >= Team.MIN_SPAWN_SPACING:
			return candidate
		if min_dist > best_min_dist:
			best_min_dist = min_dist
			best_candidate = candidate
	return best_candidate


func is_alive() -> bool:
	return current_hp > 0


func get_hp_ratio() -> float:
	if max_hp <= 0:
		return 0.0
	return clampf(float(current_hp) / float(max_hp), 0.0, 1.0)


func apply_global_stat_modifiers(mods: GlobalModifiers) -> void:
	global_stat_flat.clear()
	global_stat_pct.clear()
	if mods == null:
		return
	global_stat_flat = mods.hero_stat_flat.duplicate()
	global_stat_pct = mods.hero_stat_pct.duplicate()
	sync_vitals_from_stats(true)


func _compute_base_plus_global_vital(stat_type: StatEnums.Type, fallback: int) -> int:
	var stat_obj: Stat = base_stats.get_by_type(stat_type) if base_stats != null else null
	var base_val: int = stat_obj.get_value() if stat_obj != null else fallback
	var pct_delta: float = float(global_stat_pct.get(stat_type, 0.0))
	var flat_delta: int = int(global_stat_flat.get(stat_type, 0))
	if is_zero_approx(pct_delta) and flat_delta == 0:
		return maxi(1, base_val)
	return maxi(1, int(round(float(base_val) * (1.0 + pct_delta))) + flat_delta)


func sync_vitals_from_stats(reset_to_initial: bool = false) -> void:
	var new_max_hp: int = _compute_base_plus_global_vital(StatEnums.Type.MAX_HEALTH, max_hp)
	var new_max_mana: int = _compute_base_plus_global_vital(StatEnums.Type.MAX_MANA, max_mana)
	if reset_to_initial:
		max_hp = new_max_hp
		current_hp = max_hp
		max_mana = new_max_mana
		current_mana = clampi(int(floor(float(max_mana) * 0.5)), 0, max_mana)
		return
	var hp_delta: int = new_max_hp - max_hp
	max_hp = new_max_hp
	if is_alive():
		if hp_delta > 0:
			current_hp = mini(max_hp, current_hp + hp_delta)
		else:
			current_hp = mini(current_hp, max_hp)
	max_mana = new_max_mana
	current_mana = clampi(current_mana, 0, max_mana)


func get_effective_stat(stat_type: StatEnums.Type) -> int:
	var base_stat: Stat = base_stats.get_by_type(stat_type) if base_stats != null else null
	var base_val: int = base_stat.get_value() if base_stat != null else 0
	var pct_delta: float = float(global_stat_pct.get(stat_type, 0.0))
	var flat_delta: int = int(global_stat_flat.get(stat_type, 0))
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired():
			pct_delta += inst.get_effective_stat_percent_delta(stat_type)
			flat_delta += inst.get_effective_stat_flat_delta(stat_type)
	var computed: int = int(round(float(base_val) * (1.0 + pct_delta))) + flat_delta
	if stat_type == StatEnums.Type.INITIATIVE or stat_type == StatEnums.Type.MAX_HEALTH:
		return maxi(1, computed)
	return maxi(0, computed)


func get_effective_initiative() -> int:
	return get_effective_stat(StatEnums.Type.INITIATIVE)


func get_effective_action_gauge_rate() -> float:
	return CombatRatingFormula.calculate_action_gauge_rate(get_effective_initiative())


func get_effective_attack_speed() -> int:
	return get_effective_stat(StatEnums.Type.ATTACK_SPEED)


func has_taunt() -> bool:
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired() and inst.definition != null and inst.definition.forces_taunt:
			return true
	return false


func is_stunned() -> bool:
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired() and inst.definition != null and inst.definition.prevents_action:
			return true
	return false


func get_total_shield() -> int:
	var total: int = 0
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired() and inst.definition != null and inst.definition.kind == CombatEnums.StatusKind.SHIELD:
			total += maxi(0, inst.potency)
	return total


func apply_damage(raw_amount: int) -> Dictionary:
	if not is_alive() or raw_amount <= 0:
		return {"shield_absorbed": 0, "hp_damage": 0, "killed": false}

	var remaining: int = raw_amount
	var absorbed: int = 0
	for inst: StatusEffectInstance in status_effects:
		if inst == null or inst.is_expired() or inst.definition == null:
			continue
		if inst.definition.kind == CombatEnums.StatusKind.SHIELD:
			var before: int = remaining
			remaining = inst.absorb_shield(remaining)
			absorbed += (before - remaining)
			if remaining <= 0:
				break

	_prune_expired_statuses()
	var actual_hp: int = mini(current_hp, remaining)
	current_hp -= actual_hp
	var killed: bool = (current_hp <= 0)
	if killed:
		current_hp = 0
		action_gauge = 0.0
		clear_reservation()
	return {
		"shield_absorbed": absorbed,
		"hp_damage": actual_hp,
		"killed": killed,
	}


func apply_heal(amount: int) -> int:
	if not is_alive() or amount <= 0:
		return 0
	var healed: int = mini(max_hp - current_hp, amount)
	current_hp += healed
	return healed


func gain_mana(amount: int) -> int:
	if not is_alive() or amount <= 0:
		return 0
	var gained: int = mini(max_mana - current_mana, amount)
	current_mana += gained
	return gained


func _ensure_ability_bucket(source_id: String) -> Dictionary:
	var key: String = source_id if not source_id.is_empty() else BASIC_ATTACK_SOURCE_ID
	if not ability_breakdown.has(key):
		ability_breakdown[key] = {
			"id": key,
			"damage": 0,
			"healing": 0,
			"uses": 0,
			"hits": 0,
		}
	return ability_breakdown[key] as Dictionary


func record_ability_cast(source_id: String) -> void:
	var bucket: Dictionary = _ensure_ability_bucket(source_id)
	bucket["uses"] = int(bucket["uses"]) + 1


func record_damage_done(amount: int, source_id: String = "") -> void:
	var safe_amt: int = maxi(0, amount)
	damage_done += safe_amt
	if safe_amt > 0:
		var bucket: Dictionary = _ensure_ability_bucket(source_id)
		bucket["damage"] = int(bucket["damage"]) + safe_amt
		bucket["hits"] = int(bucket["hits"]) + 1


func record_healing_done(amount: int, source_id: String = "") -> void:
	var safe_amt: int = maxi(0, amount)
	healing_done += safe_amt
	if safe_amt > 0:
		var bucket: Dictionary = _ensure_ability_bucket(source_id)
		bucket["healing"] = int(bucket["healing"]) + safe_amt
		bucket["hits"] = int(bucket["hits"]) + 1


func record_damage_taken(amount: int) -> void:
	damage_taken += maxi(0, amount)


func get_damage_breakdown_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_bucket: Variant in ability_breakdown.values():
		var bucket: Dictionary = raw_bucket as Dictionary
		var dmg: int = int(bucket.get("damage", 0))
		if dmg <= 0:
			continue
		var pct: int = int(round(float(dmg) * 100.0 / float(damage_done))) if damage_done > 0 else 0
		out.append({
			"id": str(bucket.get("id", "")),
			"damage": dmg,
			"percent": pct,
			"uses": int(bucket.get("uses", 0)),
			"hits": int(bucket.get("hits", 0)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: int = int(a["damage"])
		var db: int = int(b["damage"])
		if da != db:
			return da > db
		return str(a["id"]) < str(b["id"])
	)
	return out


func get_healing_breakdown_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_bucket: Variant in ability_breakdown.values():
		var bucket: Dictionary = raw_bucket as Dictionary
		var heal: int = int(bucket.get("healing", 0))
		if heal <= 0:
			continue
		var pct: int = int(round(float(heal) * 100.0 / float(healing_done))) if healing_done > 0 else 0
		out.append({
			"id": str(bucket.get("id", "")),
			"healing": heal,
			"percent": pct,
			"uses": int(bucket.get("uses", 0)),
			"hits": int(bucket.get("hits", 0)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ha: int = int(a["healing"])
		var hb: int = int(b["healing"])
		if ha != hb:
			return ha > hb
		return str(a["id"]) < str(b["id"])
	)
	return out


func reset_combat_metrics() -> void:
	damage_done = 0
	healing_done = 0
	damage_taken = 0
	ability_breakdown.clear()


func spend_mana(amount: int) -> bool:
	if amount < 0 or current_mana < amount:
		return false
	current_mana -= amount
	return true


func get_skill_cooldown(slot_idx: int) -> int:
	if slot_idx < 0 or slot_idx >= skill_cooldowns.size():
		return 0
	return skill_cooldowns[slot_idx]


func get_skill_level(skill_id: String) -> int:
	if not is_hero or character == null or skill_id.is_empty():
		return 1
	return character.get_skill_level(skill_id)


func get_resolved_skill(skill: SkillDefinition) -> Dictionary:
	return SkillModifierResolver.resolve_skill(skill, character if is_hero else null)


func get_effective_skill_mana_cost(slot_idx: int) -> int:
	if slot_idx < 0 or slot_idx >= skills.size() or skills[slot_idx] == null:
		return 0
	var resolved: Dictionary = get_resolved_skill(skills[slot_idx])
	return int(resolved.get("mana_cost", skills[slot_idx].mana_cost))


func get_effective_skill_cooldown(slot_idx: int) -> int:
	if slot_idx < 0 or slot_idx >= skills.size() or skills[slot_idx] == null:
		return 0
	var resolved: Dictionary = get_resolved_skill(skills[slot_idx])
	return int(resolved.get("cooldown_turns", skills[slot_idx].cooldown_turns))


func set_skill_cooldown(slot_idx: int, turns: int) -> void:
	if slot_idx < 0 or slot_idx >= skill_cooldowns.size():
		return
	skill_cooldowns[slot_idx] = maxi(0, turns)


func can_use_skill(slot_idx: int) -> bool:
	if not is_alive() or slot_idx < 0 or slot_idx >= skills.size():
		return false
	var skill: SkillDefinition = skills[slot_idx]
	if skill == null:
		return false
	if get_skill_cooldown(slot_idx) > 0:
		return false
	return current_mana >= get_effective_skill_mana_cost(slot_idx)


func set_manual_reserve(slot_idx: int) -> bool:
	if not is_alive() or slot_idx < 0 or slot_idx >= skills.size():
		return false
	if reserved_is_manual and reserved_skill_slot == slot_idx:
		reserved_skill_slot = -1
		reserved_is_manual = false
		return false
	reserved_skill_slot = slot_idx
	reserved_is_manual = true
	return true


func set_auto_reserve(slot_idx: int) -> void:
	if reserved_is_manual:
		return
	if slot_idx < 0 or slot_idx >= skills.size() or not is_alive():
		reserved_skill_slot = -1
	else:
		reserved_skill_slot = slot_idx


func clear_reservation() -> void:
	reserved_skill_slot = -1
	reserved_is_manual = false


func tick_cooldowns() -> void:
	for i: int in range(skill_cooldowns.size()):
		if skill_cooldowns[i] > 0:
			skill_cooldowns[i] -= 1


func has_status(effect_id: String) -> bool:
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired() and inst.definition != null and inst.definition.id == effect_id:
			return true
	return false


func apply_status(
	def: StatusEffectDefinition,
	duration: int = -1,
	potency: int = 0,
	source_uid: String = "",
	source_skill_id: String = ""
) -> StatusEffectInstance:
	if def == null or not is_alive():
		return null
	var eff_duration: int = -1 if def.is_permanent else (maxi(1, duration) if duration > 0 else def.default_duration)
	for existing: StatusEffectInstance in status_effects:
		if existing != null and not existing.is_expired() and existing.definition != null and existing.definition.id == def.id:
			existing.refresh_or_stack(eff_duration, potency, source_skill_id)
			return existing

	var inst: StatusEffectInstance = StatusEffectInstance.new(def, eff_duration, potency, 1, source_uid, source_skill_id)
	status_effects.append(inst)
	return inst


func cleanse_debuffs(count: int = 1) -> int:
	if count <= 0:
		return 0
	var removed: int = 0
	var kept: Array[StatusEffectInstance] = []
	for inst: StatusEffectInstance in status_effects:
		if inst != null and inst.is_debuff() and not inst.is_expired() and removed < count:
			removed += 1
			continue
		if inst != null and not inst.is_expired():
			kept.append(inst)
	status_effects = kept
	return removed


func tick_status_durations() -> void:
	for inst: StatusEffectInstance in status_effects:
		if inst != null:
			inst.tick_duration()
	_prune_expired_statuses()


func _prune_expired_statuses() -> void:
	var kept: Array[StatusEffectInstance] = []
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired():
			kept.append(inst)
	status_effects = kept


func get_status_ui_dicts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_hero and team != null:
		for buff_dict: Dictionary in team.get_active_buff_ui_dicts():
			out.append(buff_dict)
	for inst: StatusEffectInstance in status_effects:
		if inst != null and not inst.is_expired():
			out.append(inst.to_ui_dict())
	return out


func get_skill_slot_dicts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var alive: bool = is_alive()
	for i: int in range(skills.size()):
		var skill: SkillDefinition = skills[i]
		if skill == null:
			out.append({})
			continue
		var cd: int = get_skill_cooldown(i)
		var is_reserved: bool = alive and (reserved_skill_slot == i)
		out.append(skill.to_card_slot_dict(cd, is_reserved, not alive))
	return out


func get_passive_damage_multiplier(
	damage_type: CombatEnums.DamageType,
	target: CombatUnit = null,
	is_single_target_skill: bool = false
) -> float:
	var bonus: float = 0.0
	var dmg_key: int = int(damage_type)
	var target_cc: bool = (target != null and (target.has_status("slow") or target.has_status("stun")))
	for p: PassiveDefinition in passives:
		if p == null or p.combat_effects.is_empty():
			continue
		var raw_by_type: Variant = p.combat_effects.get("damage_bonus_pct_by_type", null)
		if raw_by_type is Dictionary:
			var by_type: Dictionary = raw_by_type as Dictionary
			if by_type.has(dmg_key):
				bonus += float(by_type[dmg_key])
			elif by_type.has(str(dmg_key)):
				bonus += float(by_type[str(dmg_key)])
		if is_single_target_skill:
			bonus += float(p.combat_effects.get("single_target_damage_bonus_pct", 0.0))
		if target_cc:
			bonus += float(p.combat_effects.get("bonus_damage_vs_cc_pct", 0.0))
	return maxf(0.1, 1.0 + bonus)


func get_passive_heal_multiplier() -> float:
	var bonus: float = 0.0
	for p: PassiveDefinition in passives:
		if p != null and not p.combat_effects.is_empty():
			bonus += float(p.combat_effects.get("heal_bonus_pct", 0.0))
	return maxf(0.1, 1.0 + bonus)


func get_passive_shield_multiplier() -> float:
	var bonus: float = 0.0
	for p: PassiveDefinition in passives:
		if p != null and not p.combat_effects.is_empty():
			bonus += float(p.combat_effects.get("shield_bonus_pct", 0.0))
	return maxf(0.1, 1.0 + bonus)


func get_passive_dot_potency_multiplier(status_id: String) -> float:
	var bonus: float = 0.0
	for p: PassiveDefinition in passives:
		if p == null or p.combat_effects.is_empty():
			continue
		var raw_dots: Variant = p.combat_effects.get("dot_potency_bonus_pct_by_status", null)
		if raw_dots is Dictionary:
			var dots: Dictionary = raw_dots as Dictionary
			if dots.has(status_id):
				bonus += float(dots[status_id])
	return maxf(0.1, 1.0 + bonus)


func get_passive_action_bonus_mana() -> int:
	var total: int = 0
	for p: PassiveDefinition in passives:
		if p != null and not p.combat_effects.is_empty():
			total += maxi(0, int(p.combat_effects.get("on_action_bonus_mana", 0)))
	return total


func get_passive_crit_bonus_mana() -> int:
	var total: int = 0
	for p: PassiveDefinition in passives:
		if p != null and not p.combat_effects.is_empty():
			total += maxi(0, int(p.combat_effects.get("on_crit_bonus_mana", 0)))
	return total


func has_passive_trigger_used(passive_id: String) -> bool:
	return bool(passive_triggers_used.get(passive_id, false))


func mark_passive_trigger_used(passive_id: String) -> void:
	if not passive_id.is_empty():
		passive_triggers_used[passive_id] = true
