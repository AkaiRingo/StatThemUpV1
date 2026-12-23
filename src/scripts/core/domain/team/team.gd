class_name Team
extends RefCounted

## Player roster managing recruited characters and up to 6 active formation heroes with free 2D coordinates.

signal changed()
signal buffs_changed()

const MIN_ACTIVE_CHARACTERS: int = 1
const MAX_ACTIVE_CHARACTERS: int = 6
const MIN_SPAWN_SPACING: float = 0.14
const DEFAULT_FORMATION_POSITIONS: Array[Vector2] = [
	Vector2(0.84, 0.50), # Frontline center
	Vector2(0.56, 0.24), # Midline top
	Vector2(0.56, 0.76), # Midline bottom
	Vector2(0.22, 0.50), # Backline center
	Vector2(0.84, 0.20), # Frontline top
	Vector2(0.22, 0.80), # Backline bottom
]

var id: String = ""
var _members: Array[Member] = []
var _active_buffs: Array[TeamBuff] = []
var _buff_stats: StatGroup = StatGroup.new(StatEnums.ModifierCategory.BUFF)

var active_buffs: Array[TeamBuff]:
	get:
		return _active_buffs.duplicate()

var members: Array[Member]:
	get:
		return _members.duplicate()

var active_members: Array[Member]:
	get:
		var result: Array[Member] = []
		for member: Member in _members:
			if member != null and member.is_active:
				result.append(member)
		return result

var active_member_count: int:
	get:
		var count: int = 0
		for member: Member in _members:
			if member != null and member.is_active:
				count += 1
		return count


static func clamp_formation_position(pos: Vector2) -> Vector2:
	return Vector2(clampf(pos.x, 0.0, 1.0), clampf(pos.y, 0.0, 1.0))


static func get_default_formation_position(slot_index: int) -> Vector2:
	return DEFAULT_FORMATION_POSITIONS[clampi(slot_index, 0, DEFAULT_FORMATION_POSITIONS.size() - 1)]


func _init(
	p_members: Array[Member] = [],
	p_id: String = "",
	p_active_buffs: Array[TeamBuff] = []
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	_buff_stats = StatGroup.new(StatEnums.ModifierCategory.BUFF)
	for buff: TeamBuff in p_active_buffs:
		if buff == null or buff.is_expired() or buff.id.is_empty():
			continue
		var existing: TeamBuff = get_buff(buff.id)
		if existing != null:
			existing.refresh_from(buff)
		else:
			_active_buffs.append(buff)
	_sync_buff_stats()
	for member: Member in p_members:
		if member != null and member.character != null:
			_members.append(member)
			member.character.set_buff_stats(_buff_stats)
			_connect_character_signals(member.character)
	_normalize_initial_active_members()


func add_character(character: Character) -> Member:
	if character == null:
		return null
	for existing: Member in _members:
		if existing != null and existing.character != null and existing.character.id == character.id:
			return null
	var member: Member = Member.new(character, false, -1)
	_members.append(member)
	character.set_buff_stats(_buff_stats)
	_connect_character_signals(character)
	changed.emit()
	return member


func remove_character(character: Character) -> bool:
	if character == null:
		return false
	var removed: bool = false
	for idx: int in range(_members.size() - 1, -1, -1):
		var member: Member = _members[idx]
		if member != null and member.character != null and member.character.id == character.id:
			member.character.set_buff_stats(null)
			_disconnect_character_signals(member.character)
			_members.remove_at(idx)
			removed = true
	if removed:
		changed.emit()
	return removed


func apply_buff(buff: TeamBuff) -> TeamBuff:
	if buff == null or buff.is_expired() or buff.id.is_empty():
		return null
	var existing: TeamBuff = get_buff(buff.id)
	var result: TeamBuff = buff
	if existing != null:
		existing.refresh_from(buff)
		result = existing
	else:
		_active_buffs.append(buff)
	_sync_buff_stats()
	buffs_changed.emit()
	return result


func tick_buffs(turns: int = 1) -> Array[TeamBuff]:
	var expired: Array[TeamBuff] = []
	if turns <= 0 or _active_buffs.is_empty():
		return expired
	var ticked_any: bool = false
	var kept: Array[TeamBuff] = []
	for buff: TeamBuff in _active_buffs:
		if buff == null:
			continue
		if buff.tick(turns):
			ticked_any = true
		if buff.is_expired():
			expired.append(buff)
		else:
			kept.append(buff)
	_active_buffs = kept
	if not expired.is_empty():
		_sync_buff_stats()
	if ticked_any:
		buffs_changed.emit()
	return expired


func clear_buffs() -> void:
	if _active_buffs.is_empty():
		return
	_active_buffs.clear()
	_sync_buff_stats()
	buffs_changed.emit()


func has_active_buffs() -> bool:
	for buff: TeamBuff in _active_buffs:
		if buff != null and not buff.is_expired():
			return true
	return false


func has_buff(buff_id: String) -> bool:
	return get_buff(buff_id) != null


func get_buff(buff_id: String) -> TeamBuff:
	if buff_id.is_empty():
		return null
	for buff: TeamBuff in _active_buffs:
		if buff != null and not buff.is_expired() and buff.id == buff_id:
			return buff
	return null


func get_buff_stats() -> StatGroup:
	return _buff_stats


func get_active_buff_ui_dicts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for buff: TeamBuff in _active_buffs:
		if buff != null and not buff.is_expired():
			out.append(buff.to_ui_dict())
	return out


func _sync_buff_stats() -> void:
	if _buff_stats == null:
		_buff_stats = StatGroup.new(StatEnums.ModifierCategory.BUFF)
	var desired: Dictionary = {}
	for buff: TeamBuff in _active_buffs:
		if buff == null or buff.is_expired():
			continue
		for raw_key: Variant in buff.stat_bonuses.keys():
			var stat_type: StatEnums.Type = int(raw_key) as StatEnums.Type
			var amount: int = int(buff.stat_bonuses[raw_key])
			if amount > 0:
				desired[stat_type] = int(desired.get(stat_type, 0)) + amount
	for stat_type: StatEnums.Type in StatEnums.all_types():
		var target_stat: Stat = _buff_stats.get_by_type(stat_type)
		if target_stat == null:
			continue
		var target_val: int = int(desired.get(stat_type, 0))
		var cur_val: int = target_stat.get_value()
		if target_val > cur_val:
			target_stat.add(target_val - cur_val, StatEnums.ModifierCategory.BUFF)
		elif target_val < cur_val:
			target_stat.subtract(cur_val - target_val, StatEnums.ModifierCategory.BUFF)


func toggle_member(member: Member) -> MemberToggleResult:
	if member == null:
		return MemberToggleResult.unchanged()
	if member.is_active:
		if deactivate_member(member):
			return MemberToggleResult.deactivated()
		return MemberToggleResult.unchanged()
	var activated_pos: int = try_activate_member(member)
	if activated_pos >= 0:
		return MemberToggleResult.activated(activated_pos)
	return MemberToggleResult.unchanged()


func try_activate_member(member: Member) -> int:
	var target: Member = _find_member(member)
	if target == null or target.is_active or active_member_count >= MAX_ACTIVE_CHARACTERS:
		return -1
	var next_pos: int = _get_next_free_member_position()
	if next_pos < 0:
		return -1
	# Assign formation coordinates and slot index before activating so listeners see consistent state.
	target.formation_position = _pick_open_formation_position(target.formation_position, next_pos)
	target.position = next_pos
	target.is_active = true
	changed.emit()
	return next_pos


func deactivate_member(member: Member) -> bool:
	var target: Member = _find_member(member)
	if target == null or not _can_deactivate_member(target):
		return false
	target.position = -1
	target.is_active = false
	changed.emit()
	return true


func set_member_formation_position(member: Member, new_pos: Vector2) -> bool:
	var target: Member = _find_member(member)
	if target == null:
		return false
	var clamped: Vector2 = clamp_formation_position(new_pos)
	if target.formation_position.is_equal_approx(clamped):
		return true
	target.formation_position = clamped
	changed.emit()
	return true


func set_member_formation_position_by_id(character_id: String, new_pos: Vector2) -> bool:
	if character_id.is_empty():
		return false
	for entry: Member in _members:
		if entry != null and entry.character != null and entry.character.id == character_id:
			return set_member_formation_position(entry, new_pos)
	return false


func _normalize_initial_active_members() -> void:
	var active_entries: Array[Member] = []
	for entry: Member in _members:
		if entry != null and entry.is_active:
			active_entries.append(entry)

	if active_entries.size() > MAX_ACTIVE_CHARACTERS:
		var order_indices: Dictionary = {}
		for i: int in range(active_entries.size()):
			order_indices[active_entries[i]] = i
		var sorted_active: Array[Member] = active_entries.duplicate()
		sorted_active.sort_custom(
			func(a: Member, b: Member) -> bool:
				var a_valid: bool = a.position >= 0
				var b_valid: bool = b.position >= 0
				if a_valid != b_valid:
					return a_valid
				if a_valid and a.position != b.position:
					return a.position < b.position
				return int(order_indices.get(a, 0)) < int(order_indices.get(b, 0))
		)
		for idx: int in range(MAX_ACTIVE_CHARACTERS, sorted_active.size()):
			var overflow: Member = sorted_active[idx]
			overflow._position = -1
			overflow._is_active = false

	for entry: Member in _members:
		if entry != null and entry.is_active:
			if entry.position < 0 or entry.position >= MAX_ACTIVE_CHARACTERS:
				var fallback_slot: int = _get_next_free_member_position()
				if fallback_slot >= 0:
					entry._position = fallback_slot
			if not entry.has_formation_position():
				entry._formation_position = _pick_open_formation_position(Member.UNSET_FORMATION_POSITION, entry.position)


func _pick_open_formation_position(preferred: Vector2, fallback_slot: int) -> Vector2:
	var occupied: Array[Vector2] = []
	for entry: Member in _members:
		if entry != null and entry.is_active and entry.has_formation_position():
			occupied.append(entry.formation_position)

	if preferred.x >= 0.0 and preferred.y >= 0.0:
		var clamped_pref: Vector2 = clamp_formation_position(preferred)
		if occupied.is_empty() or _min_distance_to_points(clamped_pref, occupied) >= MIN_SPAWN_SPACING:
			return clamped_pref

	var best_candidate: Vector2 = get_default_formation_position(fallback_slot)
	var best_min_dist: float = -1.0
	for offset: int in range(DEFAULT_FORMATION_POSITIONS.size()):
		var idx: int = posmod(maxi(0, fallback_slot) + offset, DEFAULT_FORMATION_POSITIONS.size())
		var candidate: Vector2 = DEFAULT_FORMATION_POSITIONS[idx]
		var min_dist: float = _min_distance_to_points(candidate, occupied) if not occupied.is_empty() else INF
		if min_dist >= MIN_SPAWN_SPACING:
			return candidate
		if min_dist > best_min_dist:
			best_min_dist = min_dist
			best_candidate = candidate
	return best_candidate


func _min_distance_to_points(point: Vector2, points: Array[Vector2]) -> float:
	if points.is_empty():
		return INF
	var min_dist: float = INF
	for other: Vector2 in points:
		min_dist = minf(min_dist, point.distance_to(other))
	return min_dist


func _find_member(member: Member) -> Member:
	if member == null or member.character == null:
		return null
	for entry: Member in _members:
		if entry != null and entry.character != null and entry.character.id == member.character.id:
			return entry
	return null


func _can_deactivate_member(member: Member) -> bool:
	return member.is_active and active_member_count > MIN_ACTIVE_CHARACTERS


func _get_next_free_member_position() -> int:
	for pos: int in range(MAX_ACTIVE_CHARACTERS):
		var occupied: bool = false
		for entry: Member in _members:
			if entry != null and entry.is_active and entry.position == pos:
				occupied = true
				break
		if not occupied:
			return pos
	return -1


func _connect_character_signals(character: Character) -> void:
	if character != null and not character.changed.is_connected(_on_character_changed):
		character.changed.connect(_on_character_changed)


func _disconnect_character_signals(character: Character) -> void:
	if character != null and character.changed.is_connected(_on_character_changed):
		character.changed.disconnect(_on_character_changed)


func _on_character_changed() -> void:
	changed.emit()
