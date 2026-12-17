class_name SortOptionsView
extends HBoxContainer

## Primary, secondary, and direction sort OptionButtons for ItemContainer views.

signal sort_options_changed(
	primary: ItemEnums.SortProperty,
	secondary: ItemEnums.SortProperty,
	direction: ItemEnums.SortDirection
)

@onready var _sort_primary: OptionButton = %SortPrimary
@onready var _sort_secondary: OptionButton = %SortSecondary
@onready var _sort_direction: OptionButton = %SortDirection

var _primary: ItemEnums.SortProperty = ItemEnums.SortProperty.NAME
var _secondary: ItemEnums.SortProperty = ItemEnums.SortProperty.NAME
var _direction: ItemEnums.SortDirection = ItemEnums.SortDirection.ASCENDING
var _syncing_ui: bool = false


func init(
	primary: ItemEnums.SortProperty,
	secondary: ItemEnums.SortProperty,
	direction: ItemEnums.SortDirection
) -> void:
	_primary = primary
	_secondary = secondary
	_direction = direction
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(
			int(dict.get("primary", ItemEnums.SortProperty.NAME)) as ItemEnums.SortProperty,
			int(dict.get("secondary", ItemEnums.SortProperty.NAME)) as ItemEnums.SortProperty,
			int(dict.get("direction", ItemEnums.SortDirection.ASCENDING)) as ItemEnums.SortDirection
		)


func _ready() -> void:
	if not _sort_primary.item_selected.is_connected(_on_sort_option_selected):
		_sort_primary.item_selected.connect(_on_sort_option_selected)
	if not _sort_secondary.item_selected.is_connected(_on_sort_option_selected):
		_sort_secondary.item_selected.connect(_on_sort_option_selected)
	if not _sort_direction.item_selected.is_connected(_on_sort_option_selected):
		_sort_direction.item_selected.connect(_on_sort_option_selected)
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _exit_tree() -> void:
	if _sort_primary != null and is_instance_valid(_sort_primary) and _sort_primary.item_selected.is_connected(_on_sort_option_selected):
		_sort_primary.item_selected.disconnect(_on_sort_option_selected)
	if _sort_secondary != null and is_instance_valid(_sort_secondary) and _sort_secondary.item_selected.is_connected(_on_sort_option_selected):
		_sort_secondary.item_selected.disconnect(_on_sort_option_selected)
	if _sort_direction != null and is_instance_valid(_sort_direction) and _sort_direction.item_selected.is_connected(_on_sort_option_selected):
		_sort_direction.item_selected.disconnect(_on_sort_option_selected)


func _apply_data() -> void:
	if not is_node_ready():
		return

	_syncing_ui = true
	_sort_primary.clear()
	_sort_secondary.clear()
	_sort_direction.clear()

	for direction_val: ItemEnums.SortDirection in ItemEnums.all_sort_directions():
		_sort_direction.add_item(tr(ItemEnums.get_sort_direction_key(direction_val)), int(direction_val))

	for prop_val: ItemEnums.SortProperty in ItemEnums.all_sort_properties():
		var label_txt: String = tr(ItemEnums.get_sort_property_key(prop_val))
		_sort_primary.add_item(label_txt, int(prop_val))
		_sort_secondary.add_item(label_txt, int(prop_val))

	_select_by_id(_sort_primary, int(_primary))
	_select_by_id(_sort_secondary, int(_secondary))
	_select_by_id(_sort_direction, int(_direction))
	_syncing_ui = false


func _select_by_id(btn: OptionButton, target_id: int) -> void:
	var idx: int = btn.get_item_index(target_id)
	if idx >= 0:
		btn.select(idx)


func _on_sort_option_selected(_index: int) -> void:
	if _syncing_ui:
		return
	_primary = _sort_primary.get_selected_id() as ItemEnums.SortProperty
	_secondary = _sort_secondary.get_selected_id() as ItemEnums.SortProperty
	_direction = _sort_direction.get_selected_id() as ItemEnums.SortDirection
	sort_options_changed.emit(_primary, _secondary, _direction)
