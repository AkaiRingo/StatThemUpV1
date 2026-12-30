class_name CombatReplayRecorder
extends RefCounted

## Listens to CombatEngine signals, freezes symmetric setup snapshots, and records every
## CombatActionEvent with post_units state snapshots into a CombatReplayRecord.

signal replay_finalized(record: CombatReplayRecord)

var _engine: CombatEngine = null
var _team_ref: Team = null
var _battle_mode: String = CombatReplayRecord.MODE_PVE_STAGE
var _setup: Dictionary = {}
var _events: Array[CombatActionEvent] = []
var _seq: int = 0
var _finalized_record: CombatReplayRecord = null
var _is_recording: bool = false


func attach(
	engine: CombatEngine,
	battle_mode: String = CombatReplayRecord.MODE_PVE_STAGE,
	team_ref: Team = null
) -> void:
	detach()
	_events.clear()
	_seq = 0
	_finalized_record = null
	_setup = {}
	if engine == null:
		return

	_engine = engine
	_team_ref = team_ref
	_battle_mode = battle_mode if not battle_mode.is_empty() else CombatReplayRecord.MODE_PVE_STAGE
	_setup = _capture_setup(engine, team_ref)
	_is_recording = true

	if not _engine.action_resolved.is_connected(_on_action_resolved):
		_engine.action_resolved.connect(_on_action_resolved)
	if not _engine.battle_finished.is_connected(_on_battle_finished):
		_engine.battle_finished.connect(_on_battle_finished)


func detach() -> void:
	if _engine != null:
		if _engine.action_resolved.is_connected(_on_action_resolved):
			_engine.action_resolved.disconnect(_on_action_resolved)
		if _engine.battle_finished.is_connected(_on_battle_finished):
			_engine.battle_finished.disconnect(_on_battle_finished)
	_engine = null
	_team_ref = null
	_is_recording = false


func discard() -> void:
	detach()
	_setup = {}
	_events.clear()
	_seq = 0
	_finalized_record = null


func is_recording() -> bool:
	return _is_recording


func get_recorded_event_count() -> int:
	return _events.size()


func get_finalized_record() -> CombatReplayRecord:
	return _finalized_record


func finalize(result: CombatResult = null) -> CombatReplayRecord:
	if _finalized_record != null:
		return _finalized_record
	if _engine == null and _setup.is_empty():
		return null

	var resolved_outcome: int = int(result.outcome) if result != null else (int(_engine.outcome) if _engine != null else int(CombatResult.Outcome.ONGOING))
	var resolved_timed_out: bool = result.timed_out if result != null else (_engine.timed_out if _engine != null else false)
	var resolved_turns: int = result.turns_taken if result != null else (_engine.turn_number if _engine != null else 0)
	var resolved_elapsed: float = result.elapsed_seconds if result != null else (_engine.elapsed_battle_seconds if _engine != null else 0.0)
	var map_id: String = str(_setup.get("map_id", ""))
	var stage_number: int = maxi(1, int(_setup.get("stage_number", 1)))
	var prestige_level: int = maxi(0, int(_setup.get("prestige_level", 0)))
	var is_boss_stage: bool = bool(_setup.get("is_boss_stage", false))

	var alive_a: int = 0
	var total_a: int = 0
	var dmg_a: int = 0
	var alive_b: int = 0
	var total_b: int = 0
	var dmg_b: int = 0
	if _engine != null:
		total_a = _engine.heroes.size()
		for hu: CombatUnit in _engine.heroes:
			if hu != null:
				if hu.is_alive():
					alive_a += 1
				dmg_a += hu.damage_done
		total_b = _engine.enemies.size()
		for eu: CombatUnit in _engine.enemies:
			if eu != null:
				if eu.is_alive():
					alive_b += 1
				dmg_b += eu.damage_done

	var side_b_label: String = "Stage %d" % stage_number
	if not map_id.is_empty():
		var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
		if map_def != null:
			side_b_label = "%s %s" % [map_def.id, PrestigeScaling.format_stage_code(map_def.tier, stage_number, prestige_level)]

	var events_copy: Array[CombatActionEvent] = []
	for ev: CombatActionEvent in _events:
		if ev != null:
			events_copy.append(CombatActionEvent.from_dict(ev.to_dict()))

	var record: CombatReplayRecord = CombatReplayRecord.new({
		"replay_id": "rpl_%s" % GameConfig.generate_id(),
		"schema_version": GameConfiguration.get_replay_schema_version(),
		"battle_mode": _battle_mode,
		"created_at_utc": int(Time.get_unix_time_from_system()),
		"map_id": map_id,
		"stage_number": stage_number,
		"prestige_level": prestige_level,
		"is_boss_stage": is_boss_stage,
		"outcome": resolved_outcome,
		"timed_out": resolved_timed_out,
		"turns_taken": resolved_turns,
		"elapsed_seconds": resolved_elapsed,
		"side_a_label": "Party",
		"side_b_label": side_b_label,
		"is_pinned": false,
		"summary": {
			"alive_a": alive_a,
			"total_a": total_a,
			"alive_b": alive_b,
			"total_b": total_b,
			"total_damage_a": dmg_a,
			"total_damage_b": dmg_b,
		},
		"setup": _setup.duplicate(true),
		"events": events_copy,
	})
	_finalized_record = record
	detach()
	replay_finalized.emit(record)
	return record


func _on_action_resolved(event: CombatActionEvent) -> void:
	if not _is_recording or _engine == null or event == null:
		return
	var copy: CombatActionEvent = CombatActionEvent.from_dict(event.to_dict())
	copy.seq = _seq
	_seq += 1
	copy.elapsed_seconds = _engine.elapsed_battle_seconds
	copy.post_units = _capture_post_units(_engine)
	_events.append(copy)


func _on_battle_finished(result: CombatResult) -> void:
	if not _is_recording:
		return
	finalize(result)


static func _capture_setup(engine: CombatEngine, team_ref: Team) -> Dictionary:
	var enc: StageEncounter = engine.encounter
	var side_a: Array[Dictionary] = []
	for hu: CombatUnit in engine.heroes:
		if hu != null:
			side_a.append(_snapshot_unit(hu, "a"))
	var side_b: Array[Dictionary] = []
	for eu: CombatUnit in engine.enemies:
		if eu != null:
			side_b.append(_snapshot_unit(eu, "b"))

	var team_buffs: Array[Dictionary] = []
	if team_ref != null:
		for buff: TeamBuff in team_ref.active_buffs:
			if buff != null and not buff.is_expired():
				team_buffs.append(buff.to_dict())

	return {
		"map_id": enc.map_id if enc != null else "",
		"map_tier": enc.map_tier if enc != null else 1,
		"stage_number": enc.stage_number if enc != null else 1,
		"prestige_level": enc.prestige_level if enc != null else 0,
		"overflow_enemies": enc.overflow_enemies if enc != null else 0,
		"overflow_stat_multiplier": enc.overflow_stat_multiplier if enc != null else 1.0,
		"is_boss_stage": enc.is_boss_stage if enc != null else false,
		"battle_time_limit": engine.battle_time_limit,
		"cleared_stage_buff_bonus": engine.cleared_stage_buff_bonus,
		"team_buffs": team_buffs,
		"side_a": side_a,
		"side_b": side_b,
	}


static func _snapshot_unit(unit: CombatUnit, side_str: String) -> Dictionary:
	var base_stats_dict: Dictionary = {}
	if unit.base_stats != null:
		for s_type: StatEnums.Type in StatEnums.all_types():
			var s_obj: Stat = unit.base_stats.get_by_type(s_type)
			if s_obj != null:
				base_stats_dict[str(int(s_type))] = s_obj.get_value()

	var skill_ids: Array[String] = []
	for sk: SkillDefinition in unit.skills:
		if sk != null and not sk.id.is_empty():
			skill_ids.append(sk.id)

	var passive_ids: Array[String] = []
	for pv: PassiveDefinition in unit.passives:
		if pv != null and not pv.id.is_empty():
			passive_ids.append(pv.id)

	var is_hero_kind: bool = (unit.character != null or unit.is_hero)
	var snap: Dictionary = {
		"uid": unit.uid,
		"side": side_str,
		"unit_kind": "hero" if is_hero_kind else "enemy",
		"slot_index": unit.slot_index,
		"display_name": unit.display_name,
		"level": unit.level,
		"is_boss": unit.is_boss,
		"is_overflow_boosted": unit.is_overflow_boosted,
		"overflow_enemies": unit.overflow_enemies,
		"overflow_stat_multiplier": unit.overflow_stat_multiplier,
		"formation_pos": [unit.formation_position.x, unit.formation_position.y],
		"max_hp": unit.max_hp,
		"start_hp": unit.current_hp,
		"max_mana": unit.max_mana,
		"start_mana": unit.current_mana,
		"base_stats": base_stats_dict,
		"equipped_skill_ids": skill_ids,
		"equipped_passive_ids": passive_ids,
		"initial_statuses": _capture_statuses(unit),
	}

	if is_hero_kind and unit.character != null:
		var ch: Character = unit.character
		snap["base_class_id"] = ch.base_class_id
		snap["rarity_type"] = int(ch.get_rarity_type())
		snap["appearance"] = ch.appearance.to_dict() if ch.appearance != null else CharacterAppearance.new().to_dict()
		var vis_eq: Dictionary = {}
		if ch.equipment_group != null:
			for slot: ItemEnums.EquipmentSlot in CharacterRigData.VISIBLE_SLOTS:
				var eq: Equipment = ch.equipment_group.get_by_slot(slot)
				if eq != null and eq.definition != null and not eq.definition.id.is_empty():
					vis_eq[str(int(slot))] = eq.definition.id
		snap["visible_equipment"] = vis_eq
	elif unit.enemy_def != null:
		snap["enemy_def_id"] = unit.enemy_def.id
		snap["archetype_class_id"] = unit.enemy_def.archetype_class_id
		snap["visual_tint"] = unit.enemy_def.visual_tint.to_html(true)
	else:
		snap["enemy_def_id"] = ""
		snap["archetype_class_id"] = unit.fallback_archetype_class_id if not unit.fallback_archetype_class_id.is_empty() else ClassVisualProfile.DEFAULT_CLASS_ID
		snap["visual_tint"] = unit.fallback_visual_tint.to_html(true)

	return snap


static func _capture_post_units(engine: CombatEngine) -> Dictionary:
	var out: Dictionary = {}
	for hu: CombatUnit in engine.heroes:
		if hu != null:
			out[hu.uid] = _capture_unit_runtime(hu)
	for eu: CombatUnit in engine.enemies:
		if eu != null:
			out[eu.uid] = _capture_unit_runtime(eu)
	return out


static func _capture_unit_runtime(unit: CombatUnit) -> Dictionary:
	var cds: Array[int] = []
	for cd: int in unit.skill_cooldowns:
		cds.append(cd)
	return {
		"hp": unit.current_hp,
		"max_hp": unit.max_hp,
		"mana": unit.current_mana,
		"max_mana": unit.max_mana,
		"gauge": unit.action_gauge,
		"alive": unit.is_alive(),
		"cooldowns": cds,
		"reserved_slot": unit.reserved_skill_slot,
		"statuses": _capture_statuses(unit),
	}


static func _capture_statuses(unit: CombatUnit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for inst: StatusEffectInstance in unit.status_effects:
		if inst == null or inst.is_expired() or inst.definition == null:
			continue
		out.append({
			"id": inst.definition.id,
			"turns": inst.remaining_turns,
			"stacks": inst.stacks,
			"potency": inst.potency,
			"source_uid": inst.source_id,
			"source_skill_id": inst.source_skill_id,
		})
	return out
