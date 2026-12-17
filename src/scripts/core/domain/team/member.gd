class_name Member
extends RefCounted

## Team roster entry pairing a Character with active squad membership and formation slot.

signal changed()
signal active_state_changed(is_active: bool)

var character: Character = null
var _position: int = -1
var _is_active: bool = false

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


func _init(p_character: Character = null, p_is_active: bool = false, p_position: int = -1) -> void:
	character = p_character
	_is_active = p_is_active
	_position = p_position if p_is_active else -1
