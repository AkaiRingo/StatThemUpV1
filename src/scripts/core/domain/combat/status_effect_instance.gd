class_name StatusEffectInstance
extends RefCounted

## Mutable runtime instance of a StatusEffectDefinition tracking remaining turns, stacks, potency, and UI serialization.

var definition: StatusEffectDefinition = null
var remaining_turns: int = 0
var stacks: int = 1
var potency: int = 0
var source_id: String = ""
var source_skill_id: String = ""
var stat_percent_overrides: Dictionary = {}


func _init(
	p_definition: StatusEffectDefinition = null,
	p_remaining_turns: int = -1,
	p_potency: int = 0,
	p_stacks: int = 1,
	p_source_id: String = "",
	p_source_skill_id: String = ""
) -> void:
	definition = p_definition
	var default_dur: int = definition.default_duration if definition != null else 1
	if is_permanent():
		remaining_turns = -1
	else:
		remaining_turns = maxi(1, p_remaining_turns) if p_remaining_turns >= 0 else default_dur
	var max_s: int = definition.max_stacks if definition != null else 1
	stacks = clampi(p_stacks, 1, max_s)
	potency = maxi(0, p_potency)
	source_id = p_source_id
	source_skill_id = p_source_skill_id


func is_permanent() -> bool:
	return definition != null and definition.is_permanent


func is_debuff() -> bool:
	return definition != null and definition.is_debuff


func is_expired() -> bool:
	if is_permanent():
		return false
	if remaining_turns <= 0:
		return true
	if definition != null and definition.kind == CombatEnums.StatusKind.SHIELD and potency <= 0:
		return true
	return false


func tick_duration() -> void:
	if is_permanent():
		return
	if remaining_turns > 0:
		remaining_turns -= 1


func refresh_or_stack(new_turns: int, new_potency: int = 0, new_source_skill_id: String = "") -> void:
	var clamped_turns: int = maxi(1, new_turns)
	var clamped_potency: int = maxi(0, new_potency)
	if is_permanent():
		remaining_turns = -1
		if clamped_potency >= potency and not new_source_skill_id.is_empty():
			source_skill_id = new_source_skill_id
		potency = maxi(potency, clamped_potency)
		return
	if definition == null:
		remaining_turns = maxi(remaining_turns, clamped_turns)
		if clamped_potency >= potency and not new_source_skill_id.is_empty():
			source_skill_id = new_source_skill_id
		potency = maxi(potency, clamped_potency)
		return

	match definition.stack_behavior:
		CombatEnums.StackBehavior.STACK_INTENSITY:
			stacks = mini(definition.max_stacks, stacks + 1)
			remaining_turns = maxi(remaining_turns, clamped_turns)
			if clamped_potency >= potency and not new_source_skill_id.is_empty():
				source_skill_id = new_source_skill_id
			potency = maxi(potency, clamped_potency)
		CombatEnums.StackBehavior.REPLACE_STRONGER:
			if clamped_potency >= potency:
				potency = clamped_potency
				remaining_turns = clamped_turns
				if not new_source_skill_id.is_empty():
					source_skill_id = new_source_skill_id
			else:
				remaining_turns = maxi(remaining_turns, clamped_turns)
		_:
			remaining_turns = maxi(remaining_turns, clamped_turns)
			if not new_source_skill_id.is_empty():
				source_skill_id = new_source_skill_id
			potency = maxi(potency, clamped_potency)


func absorb_shield(incoming_damage: int) -> int:
	if incoming_damage <= 0:
		return 0
	if definition == null or definition.kind != CombatEnums.StatusKind.SHIELD or potency <= 0 or is_expired():
		return incoming_damage
	var absorbed: int = mini(potency, incoming_damage)
	potency -= absorbed
	if potency <= 0:
		potency = 0
		remaining_turns = 0
	return incoming_damage - absorbed


func get_effective_stat_percent_delta(stat_type: StatEnums.Type) -> float:
	if definition == null or is_expired():
		return 0.0
	if not stat_percent_overrides.is_empty():
		return float(stat_percent_overrides.get(stat_type, 0.0)) * float(stacks)
	var per_stack: float = float(definition.stat_percent_modifiers.get(stat_type, 0.0))
	return per_stack * float(stacks)


func get_effective_stat_flat_delta(stat_type: StatEnums.Type) -> int:
	if definition == null or is_expired():
		return 0
	var per_stack: int = int(definition.stat_flat_modifiers.get(stat_type, 0))
	return per_stack * stacks


func to_ui_dict() -> Dictionary:
	return {
		"id": definition.id if definition != null else "",
		"name_key": definition.name_key if definition != null else "",
		"description_key": definition.description_key if definition != null else "",
		"is_debuff": is_debuff(),
		"is_permanent": is_permanent(),
		"icon_path": definition.icon_path if definition != null else "",
		"remaining_turns": remaining_turns,
		"stacks": stacks,
		"potency": potency,
		"source_skill_id": source_skill_id,
	}
