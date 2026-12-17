class_name EquipmentGroup
extends RefCounted

## Manages a Character's equipped gear per EquipmentSlot, aggregated stats, and live signals.

signal equipment_added(equipment: Equipment)
signal equipment_removed(equipment: Equipment)
signal changed()

var _equipment: Array[Equipment] = []
var _total_stats: StatGroup = null

var equipment: Array[Equipment]:
	get:
		return _equipment.duplicate()


func _init(p_equipments: Array[Equipment] = []) -> void:
	for eq: Equipment in p_equipments:
		if eq == null or not (eq.definition is EquipmentDefinition):
			continue
		var slot: ItemEnums.EquipmentSlot = _get_slot(eq)
		var existing: Equipment = get_by_slot(slot)
		if existing != null:
			_equipment.erase(existing)
		_equipment.append(eq)


func get_by_slot(slot: ItemEnums.EquipmentSlot) -> Equipment:
	for eq: Equipment in _equipment:
		if eq != null and eq.definition is EquipmentDefinition and _get_slot(eq) == slot:
			return eq
	return null


func dequip_by_slot(slot: ItemEnums.EquipmentSlot) -> Equipment:
	var target: Equipment = get_by_slot(slot)
	if target == null:
		return null
	_internal_remove_equipment(target)
	equipment_removed.emit(target)
	changed.emit()
	return target


func swap_or_add_equipment(eq: Equipment) -> Equipment:
	if eq == null or not (eq.definition is EquipmentDefinition):
		return null
	var slot: ItemEnums.EquipmentSlot = _get_slot(eq)
	var existing: Equipment = get_by_slot(slot)
	if existing != null:
		_internal_remove_equipment(existing)
	_equipment.append(eq)
	if _total_stats != null:
		_total_stats.add_stat_group(eq.get_total_stats(), StatEnums.ModifierCategory.EQUIPMENT)
	if existing != null:
		equipment_removed.emit(existing)
	equipment_added.emit(eq)
	changed.emit()
	return existing


func add_or_swap_many(equipments: Array[Equipment]) -> void:
	for eq: Equipment in equipments:
		swap_or_add_equipment(eq)


func get_total_stats() -> StatGroup:
	if _total_stats != null:
		return _total_stats
	_total_stats = StatGroup.new(StatEnums.ModifierCategory.EQUIPMENT)
	_total_stats.reset()
	for eq: Equipment in _equipment:
		if eq != null:
			_total_stats.add_stat_group(eq.get_total_stats(), StatEnums.ModifierCategory.EQUIPMENT)
	return _total_stats


func _internal_remove_equipment(eq: Equipment) -> void:
	_equipment.erase(eq)
	if _total_stats != null:
		_total_stats.remove_stat_group(eq.get_total_stats(), StatEnums.ModifierCategory.EQUIPMENT)


static func _get_slot(eq: Equipment) -> ItemEnums.EquipmentSlot:
	return (eq.definition as EquipmentDefinition).slot
