class_name Member
extends RefCounted

## Team roster entry pairing a Character with active squad membership, slot index, and free 2D formation coordinates.

signal changed()
signal active_state_changed(is_active: bool)
signal formation_position_changed(new_position: Vector2)

const UNSET_FORMATION_POSITION: Vector2 = Vector2(-1.0, -1.0)

var character: Character = null
var _position: int = -1
var _is_active: bool = false
var _formation_position: Vector2 = UNSET_FORMATION_POSITION

var position: int:
	get:
		return _position
	set(value):
		if _position == value:
			return
		_position = value
		changed.emit()

var is_active: bool:
	get:
		return _is_active
	set(value):
		if _is_active == value:
			return
		_is_active = value
		changed.emit()
		active_state_changed.emit(value)

var formation_position: Vector2:
	get:
		return _formation_position
	set(value):
		var normalized: Vector2 = (
			UNSET_FORMATION_POSITION
			if (value.x < 0.0 or value.y < 0.0)
			else Team.clamp_formation_position(value)
		)
		if _formation_position.is_equal_approx(normalized):
			return
		_formation_position = normalized
		changed.emit()
		formation_position_changed.emit(_formation_position)


func _init(
	p_character: Character = null,
	p_is_active: bool = false,
	p_position: int = -1,
	p_formation_position: Vector2 = UNSET_FORMATION_POSITION
) -> void:
	character = p_character
	_is_active = p_is_active
	_position = p_position if p_is_active else -1
	if p_formation_position.x >= 0.0 and p_formation_position.y >= 0.0:
		_formation_position = Team.clamp_formation_position(p_formation_position)
	elif p_is_active:
		_formation_position = Team.get_default_formation_position(p_position)


func has_formation_position() -> bool:
	return _formation_position.x >= 0.0 and _formation_position.y >= 0.0
