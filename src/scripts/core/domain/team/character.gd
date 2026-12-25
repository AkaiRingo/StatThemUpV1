class_name Character
extends RefCounted

## Hero domain entity holding identity, appearance, job/class stats, equipment, and progression.

signal visuals_changed()
signal changed()

const DEFAULT_SPRITE_PATH: String = "res://assets/sprites/hero_knight.png"
const RARITY_EXEMPT_BASE_STATS: Array[StatEnums.Type] = [
	StatEnums.Type.INITIATIVE,
	StatEnums.Type.CRIT_DAMAGE,
	StatEnums.Type.ATTACK_SPEED,
	StatEnums.Type.BLOCK_CHANCE,
]

var id: String = ""
var display_name: String = ""
var sprite_path: String = DEFAULT_SPRITE_PATH
var base_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
var job: Job = null
var rarity: Rarity = null
var base_stats: StatGroup = null
var appearance: CharacterAppearance = null
var equipment_group: EquipmentGroup = null
var progression: ProgressionComponent = null

var _total_stats: StatGroup = null
var _buff_stats: StatGroup = null
var _rarity_stats: StatGroup = null
var _spent_stats: Dictionary = {}
var _skill_order: Array[String] = []
var _stat_rolls: Dictionary = {}
var _skill_experience: Dictionary = {}
var _skill_runes: Dictionary = {}


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_experience: int = 0,
	p_sprite_path: String = DEFAULT_SPRITE_PATH,
	p_available_stat_points: int = -1,
	p_base_class_id: String = "",
	p_appearance: CharacterAppearance = null,
	p_equipment_group: EquipmentGroup = null,
	p_spent_stats: Dictionary = {},
	p_skill_order: Array[String] = [],
	p_stat_rolls: Dictionary = {},
	p_rarity: Variant = null,
	p_skill_experience: Dictionary = {},
	p_skill_runes: Dictionary = {}
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	display_name = p_display_name
	sprite_path = p_sprite_path if not p_sprite_path.is_empty() else DEFAULT_SPRITE_PATH
	if not p_base_class_id.is_empty():
		base_class_id = ClassVisualProfile.normalize_class_id(p_base_class_id)
	else:
		base_class_id = ClassVisualProfile.infer_class_from_legacy_sprite(sprite_path)
	if p_rarity is Rarity:
		rarity = p_rarity as Rarity
	elif p_rarity is int:
		rarity = Rarity.get_default(int(p_rarity) as ItemEnums.RarityType)
	else:
		rarity = Rarity.get_default(ItemEnums.RarityType.COMMON)
	job = Job.new(JobDefinition.get_for_class_id(base_class_id))
	base_stats = _create_default_base_stats()
	appearance = p_appearance if p_appearance != null else CharacterAppearance.new()
	equipment_group = p_equipment_group if p_equipment_group != null else EquipmentGroup.new()
	progression = ProgressionComponent.new(p_experience, p_available_stat_points)

	for raw_roll_key: Variant in p_stat_rolls.keys():
		var r_type: StatEnums.Type = int(raw_roll_key) as StatEnums.Type
		var r_offset: int = int(p_stat_rolls[raw_roll_key])
		if r_offset != 0 and StatEnums.get_category(r_type) == StatEnums.Category.PRIMARY:
			var roll_target: Stat = base_stats.get_by_type(r_type)
			if roll_target != null:
				_stat_rolls[r_type] = r_offset
				if r_offset > 0:
					roll_target.add(r_offset, StatEnums.ModifierCategory.BASE)
				else:
					var sub_amt: int = mini(absi(r_offset), maxi(0, roll_target.get_value() - 1))
					if sub_amt > 0:
						roll_target.subtract(sub_amt, StatEnums.ModifierCategory.BASE)

	for raw_key: Variant in p_spent_stats.keys():
		var s_type: StatEnums.Type = int(raw_key) as StatEnums.Type
		var amt: int = maxi(0, int(p_spent_stats[raw_key]))
		if amt > 0 and StatEnums.get_category(s_type) == StatEnums.Category.PRIMARY:
			_spent_stats[s_type] = amt
			var stat_obj: Stat = base_stats.get_by_type(s_type)
			if stat_obj != null:
				stat_obj.add(amt, StatEnums.ModifierCategory.STAT_SPENDING)

	_rarity_stats = StatGroup.new(StatEnums.ModifierCategory.RARITY)
	_sync_rarity_stats()
	_set_skill_order_internal(p_skill_order)
	for raw_skill_key: Variant in p_skill_experience.keys():
		var sid: String = str(raw_skill_key).strip_edges()
		var clamped_skill_exp: int = SkillProgression.clamp_experience(int(p_skill_experience[raw_skill_key]))
		if not sid.is_empty() and clamped_skill_exp > 0:
			_skill_experience[sid] = clamped_skill_exp
	for raw_rune_skill_key: Variant in p_skill_runes.keys():
		var r_sid: String = str(raw_rune_skill_key).strip_edges()
		if r_sid.is_empty():
			continue
		var raw_slots: Variant = p_skill_runes[raw_rune_skill_key]
		if not (raw_slots is Dictionary):
			continue
		var clean_slots: Dictionary = {}
		for raw_slot_idx: Variant in (raw_slots as Dictionary).keys():
			var s_idx: int = int(raw_slot_idx)
			if s_idx < 0 or s_idx >= SkillProgression.MAX_RUNE_SLOTS:
				continue
			var raw_entry: Variant = (raw_slots as Dictionary)[raw_slot_idx]
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry as Dictionary
			var r_def_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
			var r_def: RuneDefinition = entry.get("definition", null) as RuneDefinition
			if r_def_id.is_empty() and r_def != null:
				r_def_id = r_def.id
			if r_def_id.is_empty():
				continue
			var r_type: ItemEnums.RarityType = int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
			clean_slots[s_idx] = {
				"rune_definition_id": r_def_id,
				"rarity_type": r_type,
				"definition": r_def,
			}
		if not clean_slots.is_empty():
			_skill_runes[r_sid] = clean_slots
	_connect_visual_signals()
	_connect_progression_signals()


func get_rarity() -> Rarity:
	if rarity == null:
		rarity = Rarity.get_default(ItemEnums.RarityType.COMMON)
	return rarity


func get_rarity_type() -> ItemEnums.RarityType:
	return rarity.rarity_type if rarity != null else ItemEnums.RarityType.COMMON


func get_projected_primary_stat_delta(stat_type: StatEnums.Type, pending_points: int) -> int:
	if pending_points <= 0:
		return 0
	var base_stat: Stat = base_stats.get_by_type(stat_type) if base_stats != null else null
	var base_val: int = base_stat.get_value() if base_stat != null else 0
	var job_stats: StatGroup = job.get_total_stats() if job != null else null
	var job_stat: Stat = job_stats.get_by_type(stat_type) if job_stats != null else null
	var job_val: int = job_stat.get_value() if job_stat != null else 0
	var base_and_job: int = base_val + job_val
	return pending_points + (
		_compute_stat_rarity_delta(stat_type, base_and_job + pending_points)
		- _compute_stat_rarity_delta(stat_type, base_and_job)
	)


func set_appearance(new_appearance: CharacterAppearance) -> void:
	_disconnect_appearance_signal()
	appearance = new_appearance if new_appearance != null else CharacterAppearance.new()
	_connect_appearance_signal()
	visuals_changed.emit()
	changed.emit()


func set_equipment_group(new_group: EquipmentGroup) -> void:
	_disconnect_equipment_signal()
	equipment_group = new_group if new_group != null else EquipmentGroup.new()
	_connect_equipment_signal()
	if _total_stats != null:
		_initialize_total_stats()
	visuals_changed.emit()
	changed.emit()


func set_buff_stats(new_buff_stats: StatGroup) -> void:
	if _buff_stats == new_buff_stats:
		return
	if _total_stats != null:
		if _buff_stats != null:
			_total_stats.remove_stat_group(_buff_stats, StatEnums.ModifierCategory.BUFF)
		_buff_stats = new_buff_stats
		if _buff_stats != null:
			_total_stats.add_stat_group(_buff_stats, StatEnums.ModifierCategory.BUFF)
	else:
		_buff_stats = new_buff_stats


func get_total_stats() -> StatGroup:
	if _total_stats != null:
		return _total_stats
	_total_stats = StatGroup.new(StatEnums.ModifierCategory.GENERIC)
	_initialize_total_stats()
	return _total_stats


func get_default_skills() -> Array[SkillDefinition]:
	if job != null:
		return job.get_skills()
	return SkillDefinition.get_skills_for_class(base_class_id)


func get_skills() -> Array[SkillDefinition]:
	var defaults: Array[SkillDefinition] = get_default_skills()
	if _skill_order.is_empty():
		return defaults
	var by_id: Dictionary = {}
	for sk: SkillDefinition in defaults:
		if sk != null and not sk.id.is_empty():
			by_id[sk.id] = sk
	var ordered: Array[SkillDefinition] = []
	var seen: Dictionary = {}
	for skill_id: String in _skill_order:
		if by_id.has(skill_id) and not seen.has(skill_id):
			ordered.append(by_id[skill_id] as SkillDefinition)
			seen[skill_id] = true
	for sk: SkillDefinition in defaults:
		if sk != null and not sk.id.is_empty() and not seen.has(sk.id):
			ordered.append(sk)
			seen[sk.id] = true
	return ordered


func get_skill_order() -> Array[String]:
	return _skill_order.duplicate()


func get_skill_experience(skill_id: String) -> int:
	var sid: String = skill_id.strip_edges()
	if sid.is_empty():
		return 0
	return SkillProgression.clamp_experience(int(_skill_experience.get(sid, 0)))


func get_skill_level(skill_id: String) -> int:
	return SkillProgression.get_level_for_xp(get_skill_experience(skill_id))


func get_skill_progress_info(skill_id: String) -> Dictionary:
	return SkillProgression.get_progress_info(get_skill_experience(skill_id))


func get_all_skill_experience() -> Dictionary:
	return _skill_experience.duplicate()


func set_skill_experience(skill_id: String, new_exp: int, emit_change: bool = true) -> Dictionary:
	var sid: String = skill_id.strip_edges()
	if sid.is_empty():
		return {
			"skill_id": "",
			"exp_before": 0,
			"exp_after": 0,
			"exp_gained": 0,
			"level_before": 1,
			"level_after": 1,
			"unlocked_slots_before": 0,
			"unlocked_slots_after": 0,
		}
	var exp_before: int = get_skill_experience(sid)
	var exp_after: int = SkillProgression.clamp_experience(new_exp)
	var lvl_before: int = SkillProgression.get_level_for_xp(exp_before)
	var lvl_after: int = SkillProgression.get_level_for_xp(exp_after)
	var slots_before: int = SkillProgression.get_unlocked_rune_slot_count(lvl_before)
	var slots_after: int = SkillProgression.get_unlocked_rune_slot_count(lvl_after)
	if exp_after > 0:
		_skill_experience[sid] = exp_after
	else:
		_skill_experience.erase(sid)
	if emit_change and exp_after != exp_before:
		changed.emit()
	return {
		"skill_id": sid,
		"exp_before": exp_before,
		"exp_after": exp_after,
		"exp_gained": maxi(0, exp_after - exp_before),
		"level_before": lvl_before,
		"level_after": lvl_after,
		"unlocked_slots_before": slots_before,
		"unlocked_slots_after": slots_after,
	}


func add_skill_experience(skill_id: String, amount: int, emit_change: bool = true) -> Dictionary:
	var current_exp: int = get_skill_experience(skill_id)
	if amount <= 0:
		return set_skill_experience(skill_id, current_exp, false)
	return set_skill_experience(skill_id, current_exp + amount, emit_change)


func add_experience_to_equipped_skills(amount: int) -> Array[Dictionary]:
	var deltas: Array[Dictionary] = []
	var any_changed: bool = false
	for sk: SkillDefinition in get_skills():
		if sk == null or sk.id.is_empty():
			continue
		var delta: Dictionary = add_skill_experience(sk.id, amount, false)
		if int(delta["exp_after"]) != int(delta["exp_before"]):
			any_changed = true
		deltas.append(delta)
	if any_changed:
		changed.emit()
	return deltas


func get_socketed_runes(skill_id: String) -> Dictionary:
	var sid: String = skill_id.strip_edges()
	if sid.is_empty() or not _skill_runes.has(sid):
		return {}
	var out: Dictionary = {}
	var raw_slots: Dictionary = _skill_runes[sid] as Dictionary
	for raw_slot: Variant in raw_slots.keys():
		var entry: Dictionary = raw_slots[raw_slot] as Dictionary
		out[int(raw_slot)] = {
			"rune_definition_id": str(entry.get("rune_definition_id", "")),
			"rarity_type": int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType,
			"definition": entry.get("definition", null) as RuneDefinition,
		}
	return out


func get_socketed_rune(skill_id: String, slot_index: int) -> Dictionary:
	var slots: Dictionary = get_socketed_runes(skill_id)
	if not slots.has(slot_index):
		return {}
	return slots[slot_index] as Dictionary


func get_socketed_rune_count(skill_id: String) -> int:
	return get_socketed_runes(skill_id).size()


func get_all_skill_runes() -> Dictionary:
	var out: Dictionary = {}
	for raw_sid: Variant in _skill_runes.keys():
		var sid: String = str(raw_sid)
		var copy_slots: Dictionary = get_socketed_runes(sid)
		if not copy_slots.is_empty():
			out[sid] = copy_slots
	return out


func can_socket_rune(skill_id: String, slot_index: int, rune_def: RuneDefinition) -> DomainResult:
	var sid: String = skill_id.strip_edges()
	var skill: SkillDefinition = SkillDefinition.get_by_id(sid)
	if skill == null or rune_def == null:
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))
	if not SkillProgression.is_rune_slot_unlocked(get_skill_level(sid), slot_index):
		return DomainResult.fail(SkillModifierResolver.ERROR_SLOT_LOCKED, str(TranslationServer.translate("SKILL_RUNE_SLOT_LOCKED_FMT")) % SkillProgression.get_rune_slot_unlock_level(slot_index))
	return SkillModifierResolver.can_socket_rune(skill, rune_def, get_socketed_runes(sid), slot_index)


func set_socketed_rune(
	skill_id: String,
	slot_index: int,
	rune_def: RuneDefinition,
	rarity_type: ItemEnums.RarityType,
	emit_change: bool = true
) -> DomainResult:
	var check: DomainResult = can_socket_rune(skill_id, slot_index, rune_def)
	if check.is_failure():
		return check
	var sid: String = skill_id.strip_edges()
	if not _skill_runes.has(sid):
		_skill_runes[sid] = {}
	var slots: Dictionary = _skill_runes[sid] as Dictionary
	slots[slot_index] = {
		"rune_definition_id": rune_def.id,
		"rarity_type": rarity_type,
		"definition": rune_def,
	}
	if emit_change:
		changed.emit()
	return DomainResult.ok(true)


func remove_socketed_rune(skill_id: String, slot_index: int, emit_change: bool = true) -> Dictionary:
	var sid: String = skill_id.strip_edges()
	if sid.is_empty() or not _skill_runes.has(sid):
		return {}
	var slots: Dictionary = _skill_runes[sid] as Dictionary
	if not slots.has(slot_index):
		return {}
	var removed: Dictionary = (slots[slot_index] as Dictionary).duplicate()
	slots.erase(slot_index)
	if slots.is_empty():
		_skill_runes.erase(sid)
	if emit_change:
		changed.emit()
	return removed


func has_custom_skill_order() -> bool:
	return not _skill_order.is_empty()


func set_skill_order(order: Array[String]) -> bool:
	if order.is_empty():
		if _skill_order.is_empty():
			return false
		_skill_order.clear()
		changed.emit()
		return true
	var normalized: Array[String] = _normalize_skill_order(order)
	var default_ids: Array[String] = _get_skill_ids(get_default_skills())
	var current_ids: Array[String] = _get_skill_ids(get_skills())
	var matches_default: bool = (normalized == default_ids)
	if normalized == current_ids and (_skill_order.is_empty() == matches_default):
		return false
	if matches_default:
		_skill_order.clear()
	else:
		_skill_order = normalized
	changed.emit()
	return true


func swap_skills(index_a: int, index_b: int) -> bool:
	var ids: Array[String] = _get_skill_ids(get_skills())
	if index_a < 0 or index_a >= ids.size() or index_b < 0 or index_b >= ids.size() or index_a == index_b:
		return false
	var tmp: String = ids[index_a]
	ids[index_a] = ids[index_b]
	ids[index_b] = tmp
	return set_skill_order(ids)


func move_skill(from_index: int, to_index: int) -> bool:
	var ids: Array[String] = _get_skill_ids(get_skills())
	if from_index < 0 or from_index >= ids.size() or to_index < 0 or to_index >= ids.size() or from_index == to_index:
		return false
	var moved_id: String = ids[from_index]
	ids.remove_at(from_index)
	ids.insert(to_index, moved_id)
	return set_skill_order(ids)


func _set_skill_order_internal(order: Array[String]) -> void:
	if order.is_empty():
		_skill_order.clear()
		return
	var normalized: Array[String] = _normalize_skill_order(order)
	var default_ids: Array[String] = _get_skill_ids(get_default_skills())
	if normalized == default_ids:
		_skill_order.clear()
	else:
		_skill_order = normalized


func _normalize_skill_order(order: Array[String]) -> Array[String]:
	var default_ids: Array[String] = _get_skill_ids(get_default_skills())
	var valid: Dictionary = {}
	for sid: String in default_ids:
		valid[sid] = true
	var out: Array[String] = []
	var seen: Dictionary = {}
	for sid: String in order:
		if valid.has(sid) and not seen.has(sid):
			out.append(sid)
			seen[sid] = true
	for sid: String in default_ids:
		if not seen.has(sid):
			out.append(sid)
			seen[sid] = true
	return out


func _get_skill_ids(skills: Array[SkillDefinition]) -> Array[String]:
	var ids: Array[String] = []
	for sk: SkillDefinition in skills:
		if sk != null and not sk.id.is_empty():
			ids.append(sk.id)
	return ids


func spend_stat_point(stat_type: StatEnums.Type, amount: int = 1) -> bool:
	if amount <= 0 or StatEnums.get_category(stat_type) != StatEnums.Category.PRIMARY:
		return false
	var target_stat: Stat = base_stats.get_by_type(stat_type)
	if target_stat == null:
		return false
	if not progression.try_spend_stat_point(amount):
		return false
	target_stat.add(amount, StatEnums.ModifierCategory.STAT_SPENDING)
	_spent_stats[stat_type] = int(_spent_stats.get(stat_type, 0)) + amount
	_sync_rarity_stats()
	changed.emit()
	return true


func get_spent_stats() -> Dictionary:
	return _spent_stats.duplicate()


func get_stat_rolls() -> Dictionary:
	return _stat_rolls.duplicate()


func get_stat_roll_total() -> int:
	var total: int = 0
	for val_var: Variant in _stat_rolls.values():
		total += int(val_var)
	return total


func has_stat_rolls() -> bool:
	return not _stat_rolls.is_empty()


static func create_rolled(
	p_base_class_id: String,
	p_display_name: String,
	rng: RandomNumberGenerator = null,
	p_experience: int = 0,
	p_appearance: CharacterAppearance = null,
	p_rarity: Variant = null
) -> Character:
	var normalized_class: String = ClassVisualProfile.normalize_class_id(p_base_class_id)
	var rolled_stats: Dictionary = StatRollService.roll_character_stat_rolls(normalized_class, rng)
	var chosen_appearance: CharacterAppearance = p_appearance if p_appearance != null else StatRollService.roll_random_appearance(rng)
	return Character.new(
		"",
		p_display_name,
		p_experience,
		DEFAULT_SPRITE_PATH,
		-1,
		normalized_class,
		chosen_appearance,
		null,
		{},
		[],
		rolled_stats,
		p_rarity
	)


func get_sprite_texture() -> Texture2D:
	if not sprite_path.is_empty() and ResourceLoader.exists(sprite_path):
		return ResourceLoader.load(sprite_path) as Texture2D
	if ResourceLoader.exists(DEFAULT_SPRITE_PATH):
		return ResourceLoader.load(DEFAULT_SPRITE_PATH) as Texture2D
	return null


func _create_default_base_stats() -> StatGroup:
	return StatGroup.new(StatEnums.ModifierCategory.BASE, {
		StatEnums.Type.MAX_HEALTH: 50,
		StatEnums.Type.MAX_MANA: 50,
		StatEnums.Type.P_DAMAGE: 5,
		StatEnums.Type.P_DEFENSE: 3,
		StatEnums.Type.M_DEFENSE: 3,
		StatEnums.Type.STRENGTH: 5,
		StatEnums.Type.ENDURANCE: 5,
		StatEnums.Type.INTELLIGENCE: 5,
		StatEnums.Type.WISDOM: 5,
		StatEnums.Type.DEXTERITY: 5,
		StatEnums.Type.CRIT_CHANCE: 5,
		StatEnums.Type.CRIT_DAMAGE: 150,
		StatEnums.Type.ATTACK_SPEED: 10,
		StatEnums.Type.INITIATIVE: 10,
	})


func _compute_stat_rarity_delta(stat_type: StatEnums.Type, raw_value: int) -> int:
	if rarity == null or raw_value <= 0 or RARITY_EXEMPT_BASE_STATS.has(stat_type):
		return 0
	var tmp: Stat = Stat.new(stat_type, raw_value, StatEnums.ModifierCategory.BASE)
	tmp.multiply(rarity.default_modifier_value, StatEnums.ModifierCategory.RARITY)
	for mod: RarityStatModifier in rarity.rarity_stat_modifiers:
		if mod != null and mod.stat_type == stat_type:
			tmp.multiply(mod.value, StatEnums.ModifierCategory.RARITY)
	return maxi(0, tmp.get_value() - raw_value)


func _sync_rarity_stats() -> void:
	if _rarity_stats == null:
		_rarity_stats = StatGroup.new(StatEnums.ModifierCategory.RARITY)
	var combined_vals: Dictionary = {}
	var job_stats: StatGroup = job.get_total_stats() if job != null else null
	for stat_type: StatEnums.Type in StatEnums.all_types():
		if RARITY_EXEMPT_BASE_STATS.has(stat_type):
			continue
		var base_stat: Stat = base_stats.get_by_type(stat_type) if base_stats != null else null
		var job_stat: Stat = job_stats.get_by_type(stat_type) if job_stats != null else null
		var sum_val: int = (base_stat.get_value() if base_stat != null else 0) + (job_stat.get_value() if job_stat != null else 0)
		if sum_val > 0:
			combined_vals[stat_type] = sum_val
	var temp_group: StatGroup = StatGroup.new(StatEnums.ModifierCategory.BASE, combined_vals)
	if rarity != null:
		rarity.apply_to_stat_group(temp_group)
	for stat_type: StatEnums.Type in StatEnums.all_types():
		var target_stat: Stat = _rarity_stats.get_by_type(stat_type)
		if target_stat == null:
			continue
		var scaled_stat: Stat = temp_group.get_by_type(stat_type)
		var raw_val: int = int(combined_vals.get(stat_type, 0))
		var target_val: int = maxi(0, (scaled_stat.get_value() if scaled_stat != null else 0) - raw_val)
		var cur_val: int = target_stat.get_value()
		if target_val > cur_val:
			target_stat.add(target_val - cur_val, StatEnums.ModifierCategory.RARITY)
		elif target_val < cur_val:
			target_stat.subtract(cur_val - target_val, StatEnums.ModifierCategory.RARITY)


func _initialize_total_stats() -> void:
	if _total_stats == null:
		return
	_total_stats.reset()
	_sync_rarity_stats()
	if job != null and job.definition != null and job.definition.scaling != null:
		job.definition.scaling.register_bindings(_total_stats)
	_total_stats.add_stat_group(base_stats, StatEnums.ModifierCategory.BASE)
	if job != null:
		_total_stats.add_stat_group(job.get_total_stats(), StatEnums.ModifierCategory.JOB)
	if _rarity_stats != null:
		_total_stats.add_stat_group(_rarity_stats, StatEnums.ModifierCategory.RARITY)
	if equipment_group != null:
		_total_stats.add_stat_group(equipment_group.get_total_stats(), StatEnums.ModifierCategory.EQUIPMENT)
	if _buff_stats != null:
		_total_stats.add_stat_group(_buff_stats, StatEnums.ModifierCategory.BUFF)


func _connect_visual_signals() -> void:
	_connect_appearance_signal()
	_connect_equipment_signal()


func _connect_appearance_signal() -> void:
	if appearance != null and not appearance.changed.is_connected(_on_visuals_source_changed):
		appearance.changed.connect(_on_visuals_source_changed)


func _disconnect_appearance_signal() -> void:
	if appearance != null and appearance.changed.is_connected(_on_visuals_source_changed):
		appearance.changed.disconnect(_on_visuals_source_changed)


func _connect_equipment_signal() -> void:
	if equipment_group != null and not equipment_group.changed.is_connected(_on_visuals_source_changed):
		equipment_group.changed.connect(_on_visuals_source_changed)


func _disconnect_equipment_signal() -> void:
	if equipment_group != null and equipment_group.changed.is_connected(_on_visuals_source_changed):
		equipment_group.changed.disconnect(_on_visuals_source_changed)


func _connect_progression_signals() -> void:
	if progression != null:
		if not progression.exp_changed.is_connected(_on_progression_changed):
			progression.exp_changed.connect(_on_progression_changed)
		if not progression.stat_points_changed.is_connected(_on_progression_changed):
			progression.stat_points_changed.connect(_on_progression_changed)


func _on_visuals_source_changed() -> void:
	visuals_changed.emit()
	changed.emit()


func _on_progression_changed() -> void:
	changed.emit()
