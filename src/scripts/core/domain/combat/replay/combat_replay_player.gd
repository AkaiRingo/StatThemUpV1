class_name CombatReplayPlayer
extends RefCounted

## Strict read-only playback controller for event-sourced CombatReplayRecord documents.
## Constructs detached snapshot CombatUnits & proxy Characters without touching live game state.

signal state_changed()
signal action_resolved(event: CombatActionEvent)
signal playback_finished()
signal cursor_changed(event_index: int, total_events: int, turn_number: int, total_turns: int)

var record: CombatReplayRecord = null
var heroes: Array[CombatUnit] = []
var enemies: Array[CombatUnit] = []
var turn_number: int = 0
var elapsed_seconds: float = 0.0
var battle_time_limit: float = 60.0
var cursor: int = -1

var _units_by_uid: Dictionary = {}
var _setup_by_uid: Dictionary = {}
var _cleared_stage_buff_bonus: float = 0.0
var _detached_team: Team = null
var _total_turns: int = 0


func load_record(p_record: CombatReplayRecord, p_registry: ItemRegistry = null) -> bool:
	record = null
	heroes.clear()
	enemies.clear()
	_units_by_uid.clear()
	_setup_by_uid.clear()
	_detached_team = null
	turn_number = 0
	elapsed_seconds = 0.0
	cursor = -1
	_total_turns = 0

	if p_record == null or not p_record.is_schema_supported():
		return false

	record = p_record
	var setup_dict: Dictionary = record.setup
	battle_time_limit = maxf(1.0, float(setup_dict.get("battle_time_limit", GameConfiguration.get_battle_timer_seconds())))
	_cleared_stage_buff_bonus = maxf(0.0, float(setup_dict.get("cleared_stage_buff_bonus", 0.0)))

	var detached_buffs: Array[TeamBuff] = []
	var raw_buffs: Variant = setup_dict.get("team_buffs", [])
	if raw_buffs is Array:
		for b_var: Variant in raw_buffs as Array:
			if b_var is Dictionary:
				var buff_obj: TeamBuff = TeamBuff.from_dict(b_var as Dictionary)
				if buff_obj != null and not buff_obj.is_expired():
					detached_buffs.append(buff_obj)
	if not detached_buffs.is_empty():
		_detached_team = Team.new([], "replay_team_snapshot", detached_buffs)

	var raw_side_a: Variant = setup_dict.get("side_a", [])
	if raw_side_a is Array:
		for snap_var: Variant in raw_side_a as Array:
			if snap_var is Dictionary:
				var snap_a: Dictionary = snap_var as Dictionary
				var unit_a: CombatUnit = _build_unit_from_snapshot(snap_a, CombatUnit.BattleSide.LEFT, p_registry)
				if unit_a != null:
					heroes.append(unit_a)
					_units_by_uid[unit_a.uid] = unit_a
					_setup_by_uid[unit_a.uid] = snap_a.duplicate(true)

	var raw_side_b: Variant = setup_dict.get("side_b", [])
	if raw_side_b is Array:
		for snap_var: Variant in raw_side_b as Array:
			if snap_var is Dictionary:
				var snap_b: Dictionary = snap_var as Dictionary
				var unit_b: CombatUnit = _build_unit_from_snapshot(snap_b, CombatUnit.BattleSide.RIGHT, p_registry)
				if unit_b != null:
					enemies.append(unit_b)
					_units_by_uid[unit_b.uid] = unit_b
					_setup_by_uid[unit_b.uid] = snap_b.duplicate(true)

	_total_turns = record.turns_taken
	for ev: CombatActionEvent in record.events:
		if ev != null and ev.turn_number > _total_turns:
			_total_turns = ev.turn_number

	reset_to_start()
	return true


func reset_to_start() -> void:
	cursor = -1
	turn_number = 0
	elapsed_seconds = 0.0
	_restore_initial_unit_states()
	state_changed.emit()
	cursor_changed.emit(cursor, get_event_count(), turn_number, _total_turns)


func step_next_event(emit_action: bool = true) -> CombatActionEvent:
	if record == null:
		return null
	var next_idx: int = cursor + 1
	if next_idx >= record.events.size():
		return null

	cursor = next_idx
	var ev: CombatActionEvent = record.events[cursor]
	if ev != null:
		_accumulate_event_metrics(ev)
		_apply_post_units(ev.post_units)
		turn_number = maxi(turn_number, ev.turn_number)
		elapsed_seconds = maxf(elapsed_seconds, ev.elapsed_seconds)
		if emit_action:
			action_resolved.emit(ev)
	state_changed.emit()
	cursor_changed.emit(cursor, get_event_count(), turn_number, _total_turns)
	if is_at_end():
		playback_finished.emit()
	return ev


func seek_to_event(target_index: int) -> void:
	if record == null:
		return
	var clamped: int = clampi(target_index, -1, record.events.size() - 1)
	cursor = clamped
	_restore_initial_unit_states()

	if clamped < 0:
		turn_number = 0
		elapsed_seconds = 0.0
	else:
		for i: int in range(clamped + 1):
			var ev: CombatActionEvent = record.events[i]
			if ev != null:
				_accumulate_event_metrics(ev)
		var target_ev: CombatActionEvent = record.events[clamped]
		if target_ev != null:
			_apply_post_units(target_ev.post_units)
			turn_number = target_ev.turn_number
			elapsed_seconds = target_ev.elapsed_seconds

	state_changed.emit()
	cursor_changed.emit(cursor, get_event_count(), turn_number, _total_turns)


func step_forward_turn() -> void:
	if record == null or record.events.is_empty():
		return
	if is_at_end():
		return
	var target_turn: int = turn_number + 1
	var target_idx: int = -1
	for i: int in range(cursor + 1, record.events.size()):
		var ev: CombatActionEvent = record.events[i]
		if ev == null:
			continue
		if ev.turn_number == target_turn:
			target_idx = i
		elif ev.turn_number > target_turn:
			if target_idx < 0:
				target_idx = i
			break
	if target_idx < 0:
		target_idx = record.events.size() - 1
	seek_to_event(target_idx)


func get_next_turn_end_index() -> int:
	if record == null or record.events.is_empty() or is_at_end():
		return cursor
	var start_idx: int = cursor + 1
	var first_ev: CombatActionEvent = record.events[start_idx]
	var target_turn: int = first_ev.turn_number if first_ev != null else (turn_number + 1)
	var end_idx: int = start_idx
	for i: int in range(start_idx + 1, record.events.size()):
		var ev: CombatActionEvent = record.events[i]
		if ev == null:
			continue
		if ev.turn_number <= target_turn:
			end_idx = i
		else:
			break
	return end_idx


func step_backward_turn() -> void:
	if record == null or cursor < 0:
		return
	var target_turn: int = turn_number - 1
	if target_turn <= 0:
		seek_to_event(-1)
		return
	var target_idx: int = -1
	for i: int in range(cursor - 1, -1, -1):
		var ev: CombatActionEvent = record.events[i]
		if ev != null and ev.turn_number <= target_turn:
			target_idx = i
			break
	seek_to_event(target_idx)


func get_event_count() -> int:
	return record.events.size() if record != null else 0


func get_total_turns() -> int:
	return _total_turns


func is_at_end() -> bool:
	if record == null:
		return true
	return cursor >= record.events.size() - 1


func get_unit_by_uid(uid: String) -> CombatUnit:
	return _units_by_uid.get(uid, null) as CombatUnit


func get_all_events() -> Array[CombatActionEvent]:
	if record == null:
		return []
	return record.events.duplicate()


func _restore_initial_unit_states() -> void:
	for uid_key: Variant in _units_by_uid.keys():
		var uid: String = str(uid_key)
		var unit: CombatUnit = _units_by_uid[uid_key] as CombatUnit
		var snap: Dictionary = _setup_by_uid.get(uid, {}) as Dictionary
		if unit == null or snap.is_empty():
			continue
		unit.reset_combat_metrics()
		unit.max_hp = maxi(1, int(snap.get("max_hp", unit.max_hp)))
		unit.current_hp = clampi(int(snap.get("start_hp", unit.max_hp)), 0, unit.max_hp)
		unit.max_mana = maxi(1, int(snap.get("max_mana", unit.max_mana)))
		unit.current_mana = clampi(int(snap.get("start_mana", 0)), 0, unit.max_mana)
		unit.action_gauge = 0.0
		unit.reserved_skill_slot = -1
		unit.reserved_is_manual = false
		unit.skill_cooldowns.resize(unit.skills.size())
		unit.skill_cooldowns.fill(0)
		unit.status_effects = _deserialize_statuses(snap.get("initial_statuses", []))


func _apply_post_units(post_units: Dictionary) -> void:
	if post_units.is_empty():
		return
	for raw_uid: Variant in post_units.keys():
		var uid: String = str(raw_uid)
		var unit: CombatUnit = _units_by_uid.get(uid, null) as CombatUnit
		var raw_state: Variant = post_units[raw_uid]
		if unit == null or not (raw_state is Dictionary):
			continue
		var st: Dictionary = raw_state as Dictionary
		unit.max_hp = maxi(1, int(st.get("max_hp", unit.max_hp)))
		unit.current_hp = clampi(int(st.get("hp", unit.current_hp)), 0, unit.max_hp)
		unit.max_mana = maxi(1, int(st.get("max_mana", unit.max_mana)))
		unit.current_mana = clampi(int(st.get("mana", unit.current_mana)), 0, unit.max_mana)
		unit.action_gauge = maxf(0.0, float(st.get("gauge", unit.action_gauge)))
		unit.reserved_skill_slot = int(st.get("reserved_slot", -1))
		unit.reserved_is_manual = false
		var raw_cds: Variant = st.get("cooldowns", [])
		if raw_cds is Array:
			var cd_arr: Array = raw_cds as Array
			unit.skill_cooldowns.resize(unit.skills.size())
			for i: int in range(unit.skills.size()):
				unit.skill_cooldowns[i] = maxi(0, int(cd_arr[i])) if i < cd_arr.size() else 0
		unit.status_effects = _deserialize_statuses(st.get("statuses", []))


func _accumulate_event_metrics(event: CombatActionEvent) -> void:
	if event == null:
		return
	var actor: CombatUnit = get_unit_by_uid(event.actor_uid)
	var src_uid: String = event.source_uid if not event.source_uid.is_empty() else event.actor_uid
	var src_unit: CombatUnit = get_unit_by_uid(src_uid)
	var src_key: String = event.source_id
	if src_key.is_empty():
		if event.kind == CombatActionEvent.Kind.BASIC_ATTACK:
			src_key = CombatUnit.BASIC_ATTACK_SOURCE_ID
		elif event.kind == CombatActionEvent.Kind.SKILL_CAST:
			src_key = event.skill_id
		elif event.kind == CombatActionEvent.Kind.PASSIVE_TRIGGER:
			src_key = event.passive_id
		elif not event.status_id.is_empty():
			src_key = "status:%s" % event.status_id

	match event.kind:
		CombatActionEvent.Kind.BASIC_ATTACK, CombatActionEvent.Kind.SKILL_CAST:
			if actor != null:
				actor.record_ability_cast(src_key)
			for tgt_dict: Dictionary in event.targets:
				var tgt_unit: CombatUnit = get_unit_by_uid(str(tgt_dict.get("uid", "")))
				var dmg_total: int = maxi(0, int(tgt_dict.get("damage", 0))) + maxi(0, int(tgt_dict.get("shield_absorbed", 0)))
				var heal_amt: int = maxi(0, int(tgt_dict.get("heal", 0)))
				if dmg_total > 0:
					if src_unit != null:
						src_unit.record_damage_done(dmg_total, src_key)
					if tgt_unit != null:
						tgt_unit.record_damage_taken(dmg_total)
				if heal_amt > 0 and src_unit != null:
					src_unit.record_healing_done(heal_amt, src_key)

		CombatActionEvent.Kind.DOT_TICK:
			for tgt_dict: Dictionary in event.targets:
				var tgt_unit: CombatUnit = get_unit_by_uid(str(tgt_dict.get("uid", "")))
				var dmg_total: int = maxi(0, int(tgt_dict.get("damage", 0))) + maxi(0, int(tgt_dict.get("shield_absorbed", 0)))
				if dmg_total > 0:
					if tgt_unit != null:
						tgt_unit.record_damage_taken(dmg_total)
					if src_unit != null:
						src_unit.record_damage_done(dmg_total, src_key)

		CombatActionEvent.Kind.HOT_TICK:
			for tgt_dict: Dictionary in event.targets:
				var tgt_unit: CombatUnit = get_unit_by_uid(str(tgt_dict.get("uid", "")))
				var heal_amt: int = maxi(0, int(tgt_dict.get("heal", 0)))
				if heal_amt > 0:
					if src_unit != null:
						src_unit.record_healing_done(heal_amt, src_key)
					elif tgt_unit != null:
						tgt_unit.record_healing_done(heal_amt, src_key)

		CombatActionEvent.Kind.PASSIVE_TRIGGER:
			for tgt_dict: Dictionary in event.targets:
				var heal_amt: int = maxi(0, int(tgt_dict.get("heal", 0)))
				if heal_amt > 0 and src_unit != null:
					src_unit.record_healing_done(heal_amt, src_key)


func _build_unit_from_snapshot(
	snap: Dictionary,
	side: CombatUnit.BattleSide,
	registry: ItemRegistry
) -> CombatUnit:
	var unit: CombatUnit = CombatUnit.new()
	unit.uid = str(snap.get("uid", ""))
	if unit.uid.is_empty():
		return null
	unit.display_name = str(snap.get("display_name", unit.uid))
	unit.battle_side = side
	var unit_kind: String = str(snap.get("unit_kind", "hero" if side == CombatUnit.BattleSide.LEFT else "enemy"))
	unit.is_hero = (unit_kind == "hero")
	unit.slot_index = maxi(0, int(snap.get("slot_index", 0)))
	unit.level = maxi(1, int(snap.get("level", 1)))
	unit.is_boss = bool(snap.get("is_boss", false))
	unit.overflow_enemies = maxi(0, int(snap.get("overflow_enemies", 0)))
	unit.overflow_stat_multiplier = maxf(1.0, float(snap.get("overflow_stat_multiplier", 1.0)))
	unit.is_overflow_boosted = bool(snap.get("is_overflow_boosted", unit.overflow_enemies > 0 and unit.overflow_stat_multiplier > 1.0001))
	var raw_pos: Variant = snap.get("formation_pos", [0.5, 0.5])
	if raw_pos is Array and (raw_pos as Array).size() >= 2:
		var pos_arr: Array = raw_pos as Array
		unit.formation_position = Vector2(float(pos_arr[0]), float(pos_arr[1]))
	else:
		unit.formation_position = Team.get_default_formation_position(unit.slot_index)

	var stats_map: Dictionary = {}
	var raw_stats: Variant = snap.get("base_stats", {})
	if raw_stats is Dictionary:
		for raw_k: Variant in (raw_stats as Dictionary).keys():
			var k_str: String = str(raw_k)
			if k_str.is_valid_int():
				stats_map[int(k_str) as StatEnums.Type] = int((raw_stats as Dictionary)[raw_k])
	unit.base_stats = StatGroup.new(StatEnums.ModifierCategory.BASE, stats_map)
	unit.max_hp = maxi(1, int(snap.get("max_hp", 1)))
	unit.current_hp = clampi(int(snap.get("start_hp", unit.max_hp)), 0, unit.max_hp)
	unit.max_mana = maxi(1, int(snap.get("max_mana", 1)))
	unit.current_mana = clampi(int(snap.get("start_mana", 0)), 0, unit.max_mana)

	var skill_objs: Array[SkillDefinition] = []
	var raw_skills: Variant = snap.get("equipped_skill_ids", [])
	if raw_skills is Array:
		for sk_var: Variant in raw_skills as Array:
			var sk_def: SkillDefinition = SkillDefinition.get_by_id(str(sk_var))
			if sk_def != null:
				skill_objs.append(sk_def)
	unit.skills = skill_objs
	unit.skill_cooldowns.resize(unit.skills.size())
	unit.skill_cooldowns.fill(0)

	var passive_objs: Array[PassiveDefinition] = []
	var raw_passives: Variant = snap.get("equipped_passive_ids", [])
	if raw_passives is Array:
		for pv_var: Variant in raw_passives as Array:
			var pv_def: PassiveDefinition = PassiveDefinition.get_by_id(str(pv_var))
			if pv_def != null:
				passive_objs.append(pv_def)
	unit.passives = passive_objs

	if unit.is_hero:
		var cls_id: String = str(snap.get("base_class_id", ClassVisualProfile.DEFAULT_CLASS_ID))
		var r_type: int = int(snap.get("rarity_type", int(ItemEnums.RarityType.COMMON)))
		var app_dict: Dictionary = snap.get("appearance", {}) as Dictionary if snap.get("appearance", null) is Dictionary else {}
		var appearance: CharacterAppearance = CharacterAppearance.from_dict(app_dict)
		var eq_list: Array[Equipment] = []
		var raw_eq: Variant = snap.get("visible_equipment", {})
		if registry != null and raw_eq is Dictionary:
			var eq_dict: Dictionary = raw_eq as Dictionary
			for slot_key: Variant in eq_dict.keys():
				var def_id: String = str(eq_dict[slot_key]).strip_edges()
				if def_id.is_empty():
					continue
				var item_def: ItemDefinition = registry.get_definition(def_id)
				if item_def == null:
					continue
				var common_rar: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
				if common_rar == null:
					common_rar = Rarity.get_default(ItemEnums.RarityType.COMMON)
				if item_def is ArmorDefinition:
					eq_list.append(Armor.new(item_def as ArmorDefinition, common_rar, null, "rpl_%s_%s" % [unit.uid, def_id]))
				elif item_def is EquipmentDefinition:
					eq_list.append(Equipment.new(item_def as EquipmentDefinition, common_rar, null, "rpl_%s_%s" % [unit.uid, def_id]))
		var eq_group: EquipmentGroup = EquipmentGroup.new(eq_list)
		var equipped_active_ids: Array[String] = []
		var proxy_raw_actives: Variant = snap.get("equipped_skill_ids", [])
		if proxy_raw_actives is Array:
			for aid_var: Variant in proxy_raw_actives as Array:
				var aid: String = str(aid_var).strip_edges()
				if not aid.is_empty():
					equipped_active_ids.append(aid)
		var equipped_passive_ids: Array[String] = []
		var proxy_raw_passives: Variant = snap.get("equipped_passive_ids", [])
		if proxy_raw_passives is Array:
			for pid_var: Variant in proxy_raw_passives as Array:
				var pid: String = str(pid_var).strip_edges()
				if not pid.is_empty():
					equipped_passive_ids.append(pid)
		var empty_unlocked_nodes: Array[String] = []
		var approx_exp: int = ExpTable.get_xp_for_level(maxi(1, unit.level))
		var proxy_char: Character = Character.new(
			unit.uid,
			unit.display_name,
			approx_exp,
			"",
			0,
			cls_id,
			appearance,
			eq_group,
			{},
			equipped_active_ids,
			{},
			r_type,
			{},
			{},
			empty_unlocked_nodes,
			equipped_active_ids,
			equipped_passive_ids
		)
		unit.character = proxy_char
		unit.team = _detached_team if side == CombatUnit.BattleSide.LEFT else null
	else:
		var enemy_def_id: String = str(snap.get("enemy_def_id", ""))
		if not enemy_def_id.is_empty():
			unit.enemy_def = EnemyDefinition.get_by_id(enemy_def_id)
		unit.fallback_archetype_class_id = str(snap.get("archetype_class_id", ClassVisualProfile.DEFAULT_CLASS_ID))
		unit.fallback_visual_tint = Color.from_string(str(snap.get("visual_tint", "#ffffffff")), Color.WHITE)

	unit.status_effects = _deserialize_statuses(snap.get("initial_statuses", []))
	return unit


func _deserialize_statuses(raw_list: Variant) -> Array[StatusEffectInstance]:
	var out: Array[StatusEffectInstance] = []
	if not (raw_list is Array):
		return out
	for item_var: Variant in raw_list as Array:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var as Dictionary
		var st_id: String = str(item.get("id", ""))
		if st_id.is_empty():
			continue
		var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(st_id)
		if st_def == null:
			continue
		var turns: int = int(item.get("turns", st_def.default_duration))
		var potency: int = int(item.get("potency", 0))
		var stacks: int = int(item.get("stacks", 1))
		var src_uid: String = str(item.get("source_uid", ""))
		var src_skill_id: String = str(item.get("source_skill_id", ""))
		var inst: StatusEffectInstance = StatusEffectInstance.new(st_def, turns, potency, stacks, src_uid, src_skill_id)
		if st_def.id == "stage_buff" and _cleared_stage_buff_bonus > 0.0:
			inst.stat_percent_overrides = StatusEffectDefinition.build_stage_buff_percent_overrides(_cleared_stage_buff_bonus)
		out.append(inst)
	return out
