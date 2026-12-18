class_name Stat
extends RefCounted

## Mutable stat value with category-tracked contributions and reactive stat bindings.

signal value_changed(stat: Stat, delta: int, category: StatEnums.ModifierCategory)

const MAX_VALUE: int = 2147483647
const MIN_CONTRIBUTION: int = -2147483648

var type: StatEnums.Type = StatEnums.Type.STRENGTH
var _value: int = 0
var _contributions: Dictionary = {}
var _bindings: Dictionary = {}

var value: int:
	get:
		return _value


func _init(
	p_type: StatEnums.Type = StatEnums.Type.STRENGTH,
	p_value: int = 0,
	p_category: StatEnums.ModifierCategory = StatEnums.ModifierCategory.BASE
) -> void:
	type = p_type
	set_value(p_value, p_category)


func get_value() -> int:
	return _value


func get_contributions() -> Dictionary:
	return _contributions.duplicate()


func get_display_name_long() -> String:
	return StatEnums.get_long_name(type)


func get_display_name_short() -> String:
	return StatEnums.get_short_name(type)


func get_description() -> String:
	return StatEnums.get_description(type)


func get_category() -> StatEnums.Category:
	return StatEnums.get_category(type)


func format_value() -> String:
	return GameConfig.format_number(_value)


func add(amount: int, category: StatEnums.ModifierCategory) -> void:
	if amount <= 0:
		return
	var clamped_value: int = mini(MAX_VALUE, _value + amount)
	var actual_delta: int = clamped_value - _value
	if actual_delta == 0:
		return
	_update_contribution(category, actual_delta)
	_value = clamped_value
	value_changed.emit(self, actual_delta, category)


func subtract(amount: int, category: StatEnums.ModifierCategory) -> void:
	if amount <= 0:
		return
	var clamped_value: int = maxi(0, _value - amount)
	var actual_delta: int = clamped_value - _value
	if actual_delta == 0:
		return
	_update_contribution(category, actual_delta)
	_value = clamped_value
	value_changed.emit(self, actual_delta, category)


func multiply(factor: float, category: StatEnums.ModifierCategory) -> void:
	if factor <= 0.0:
		return
	var calculated: int = int(round(float(_value) * factor))
	var clamped_value: int = clampi(calculated, 0, MAX_VALUE)
	var delta: int = clamped_value - _value
	if delta == 0:
		return
	_update_contribution(category, delta)
	_value = clamped_value
	value_changed.emit(self, delta, category)


func set_value(
	new_value: int,
	category: StatEnums.ModifierCategory = StatEnums.ModifierCategory.BASE
) -> void:
	if new_value < 0:
		push_warning("Stat.set_value: value must be greater than or equal to 0.")
		new_value = 0
	var clamped_value: int = clampi(new_value, 0, MAX_VALUE)
	if clamped_value == _value:
		return
	var delta: int = clamped_value - _value
	clear_bindings()
	clear_contributions()
	if clamped_value > 0:
		_update_contribution(category, clamped_value)
	_value = clamped_value
	value_changed.emit(self, delta, category)


func bind(target: Stat, factor: float = 1.0) -> void:
	if target == null or target == self:
		return
	if factor <= 0.0:
		push_warning("Stat.bind: factor must be greater than 0.")
		return
	if _bindings.has(target):
		return
	var cb: Callable = _on_target_changed
	_bindings[target] = {"factor": factor, "callback": cb}
	if not target.value_changed.is_connected(cb):
		target.value_changed.connect(cb)


func unbind(target: Stat) -> void:
	if target == null or not _bindings.has(target):
		return
	var entry: Dictionary = _bindings[target] as Dictionary
	var cb: Callable = entry["callback"] as Callable
	if target.value_changed.is_connected(cb):
		target.value_changed.disconnect(cb)
	_bindings.erase(target)


func clear_bindings() -> void:
	for target: Stat in _bindings.keys():
		var entry: Dictionary = _bindings[target] as Dictionary
		var cb: Callable = entry["callback"] as Callable
		if target != null and target.value_changed.is_connected(cb):
			target.value_changed.disconnect(cb)
	_bindings.clear()


func clear_contributions() -> void:
	_contributions.clear()


func calculate_bound_delta(pending_deltas: Dictionary) -> int:
	var total_delta: int = 0
	for target_var: Variant in _bindings.keys():
		var target_stat: Stat = target_var as Stat
		if target_stat == null:
			continue
		var delta: int = int(pending_deltas.get(target_stat, 0))
		if delta == 0:
			continue
		var entry: Dictionary = _bindings[target_stat] as Dictionary
		var factor: float = float(entry.get("factor", 0.0))
		total_delta += int(round(float(delta) * factor))
	return total_delta


func _on_target_changed(target_stat: Stat, delta: int, category: StatEnums.ModifierCategory) -> void:
	if not _bindings.has(target_stat):
		return
	var entry: Dictionary = _bindings[target_stat] as Dictionary
	var factor: float = float(entry["factor"])
	var proposed_delta: int = int(round(float(delta) * factor))
	if proposed_delta == 0:
		return
	var clamped_value: int = clampi(_value + proposed_delta, 0, MAX_VALUE)
	var actual_delta: int = clamped_value - _value
	if actual_delta == 0:
		return
	_update_contribution(category, actual_delta)
	_value = clamped_value
	value_changed.emit(self, actual_delta, category)


func _update_contribution(category: StatEnums.ModifierCategory, delta: int) -> void:
	var current: int = int(_contributions.get(category, 0))
	var updated: int = clampi(current + delta, MIN_CONTRIBUTION, MAX_VALUE)
	if updated == 0:
		_contributions.erase(category)
	else:
		_contributions[category] = updated
