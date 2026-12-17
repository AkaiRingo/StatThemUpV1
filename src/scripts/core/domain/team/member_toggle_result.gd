class_name MemberToggleResult
extends RefCounted

## Outcome value returned when toggling a Member in or out of the active squad.

var was_activated: bool = false
var was_deactivated: bool = false
var activated_position: int = -1


func _init(
	p_was_activated: bool = false,
	p_was_deactivated: bool = false,
	p_activated_position: int = -1
) -> void:
	was_activated = p_was_activated
	was_deactivated = p_was_deactivated
	activated_position = p_activated_position


func has_activated_position() -> bool:
	return activated_position >= 0


static func activated(pos: int) -> MemberToggleResult:
	return MemberToggleResult.new(true, false, pos)


static func deactivated() -> MemberToggleResult:
	return MemberToggleResult.new(false, true, -1)


static func unchanged() -> MemberToggleResult:
	return MemberToggleResult.new(false, false, -1)
