class_name StatGroup
extends RefCounted

## Collection of Stat instances covering all StatEnums.Type values with group aggregation.

var _category: StatEnums.ModifierCategory = StatEnums.ModifierCategory.BASE
var values: Dictionary = {}


func _init(
	p_category: StatEnums.ModifierCategory = StatEnums.ModifierCategory.BASE,
	p_initial_stats: Dictionary = {}
) -> void:
	_category = p_category
	for stat_type: StatEnums.Type in StatEnums.all_types():
		values[stat_type] = Stat.new(stat_type, 0, _category)

	for raw_type: Variant in p_initial_stats.keys():
		var stat_type: StatEnums.Type = int(raw_type) as StatEnums.Type
		if not values.has(stat_type):
			continue
		var raw_val: Variant = p_initial_stats[raw_type]
		var amount: int = (raw_val as Stat).get_value() if raw_val is Stat else int(raw_val)
		(values[stat_type] as Stat).add(amount, _category)


func get_by_type(stat_type: StatEnums.Type) -> Stat:
	return values.get(stat_type, null) as Stat


func get_by_category(category: StatEnums.Category) -> Array[Stat]:
	var out: Array[Stat] = []
	for stat_type: StatEnums.Type in StatEnums.all_types():
		if StatEnums.get_category(stat_type) == category:
			out.append(values[stat_type] as Stat)
	return out


func get_all_stats() -> Array[Stat]:
	var out: Array[Stat] = []
	for stat_type: StatEnums.Type in StatEnums.all_types():
		out.append(values[stat_type] as Stat)
	return out


func reset() -> void:
	for stat: Stat in values.values():
		stat.clear_bindings()
		stat.set_value(0, _category)
		stat.clear_contributions()


func add_stat_group(other: StatGroup, category: StatEnums.ModifierCategory) -> void:
	if other == null:
		return
	for stat_type: StatEnums.Type in other.values.keys():
		var src_stat: Stat = other.values[stat_type] as Stat
		var dst_stat: Stat = values.get(stat_type, null) as Stat
		if src_stat != null and dst_stat != null:
			dst_stat.add(src_stat.get_value(), category)
			dst_stat.bind(src_stat)


func remove_stat_group(other: StatGroup, category: StatEnums.ModifierCategory) -> void:
	if other == null:
		return
	for stat_type: StatEnums.Type in other.values.keys():
		var src_stat: Stat = other.values[stat_type] as Stat
		var dst_stat: Stat = values.get(stat_type, null) as Stat
		if src_stat != null and dst_stat != null:
			dst_stat.unbind(src_stat)
			dst_stat.subtract(src_stat.get_value(), category)


func clone_group() -> StatGroup:
	return StatGroup.new(_category, values)
