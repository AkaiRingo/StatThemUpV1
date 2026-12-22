class_name StatGroupView
extends GridContainer

## Two-column GridContainer populating one StatView per Stat in a StatGroup.

const STAT_VIEW_SCENE: PackedScene = preload("res://scenes/ui/components/stat_view.tscn")

var _stat_group: StatGroup = null
var _is_hidden_on_zero_value: bool = false
var _use_long_name: bool = false
var _compare_stat_group: StatGroup = null
var _dialogs_override: DialogService = null


func init(
	stat_group: StatGroup,
	is_hidden_on_zero_value: bool = false,
	use_long_name: bool = false,
	compare_stat_group: StatGroup = null
) -> void:
	_stat_group = stat_group
	_is_hidden_on_zero_value = is_hidden_on_zero_value
	_use_long_name = use_long_name
	_compare_stat_group = compare_stat_group
	_apply_data()


func init_data(data: Variant) -> void:
	if data is StatGroup:
		init(data as StatGroup)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(
			dict.get("stat_group", null) as StatGroup,
			bool(dict.get("is_hidden_on_zero_value", false)),
			bool(dict.get("use_long_name", false)),
			dict.get("compare_stat_group", null) as StatGroup
		)


func get_stat_view(stat_type: StatEnums.Type) -> StatView:
	for child: Node in get_children():
		if child is StatView:
			var sv: StatView = child as StatView
			if sv.get_stat() != null and sv.get_stat().type == stat_type:
				return sv
	return null


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	for child: Node in get_children():
		if child is StatView:
			(child as StatView).set_dialog_service(service)


func _ready() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	if _stat_group == null:
		return

	for stat_obj: Stat in _stat_group.get_all_stats():
		var view: StatView = STAT_VIEW_SCENE.instantiate() as StatView
		view.set_dialog_service(_dialogs_override)
		add_child(view)
		view.init(stat_obj, _use_long_name, _is_hidden_on_zero_value)
		if _compare_stat_group != null:
			var base_stat: Stat = _compare_stat_group.get_by_type(stat_obj.type)
			view.set_compare_baseline(base_stat.get_value() if base_stat != null else 0)
