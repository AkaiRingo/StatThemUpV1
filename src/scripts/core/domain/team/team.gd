class_name Team
extends RefCounted

## Player roster managing recruited characters and up to 7 active formation slots.

signal changed()

const MIN_ACTIVE_CHARACTERS: int = 1
const MAX_ACTIVE_CHARACTERS: int = 7

var id: String = ""
var _members: Array[Member] = []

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


func _init(p_members: Array[Member] = [], p_id: String = "") -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	for member: Member in p_members:
		if member != null and member.character != null:
			_members.append(member)
			_connect_character_signals(member.character)


func add_character(character: Character) -> Member:
	if character == null:
		return null
	for existing: Member in _members:
		if existing != null and existing.character != null and existing.character.id == character.id:
			return null
	var member: Member = Member.new(character, false, -1)
	_members.append(member)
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
			_disconnect_character_signals(member.character)
			_members.remove_at(idx)
			removed = true
	if removed:
		changed.emit()
	return removed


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
	# Assign position before setting is_active so active_state_changed listeners see valid slot data.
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
	if character != null and not character.visuals_changed.is_connected(_on_character_visuals_changed):
		character.visuals_changed.connect(_on_character_visuals_changed)


func _disconnect_character_signals(character: Character) -> void:
	if character != null and character.visuals_changed.is_connected(_on_character_visuals_changed):
		character.visuals_changed.disconnect(_on_character_visuals_changed)


func _on_character_visuals_changed() -> void:
	changed.emit()
