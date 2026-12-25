class_name InventoryFilterDialogView
extends PanelContainer

## Modal category-filter dialog presenting a clean 2-column grid of inventory categories.

@onready var _title_label: Label = %TitleLabel
@onready var _category_grid: GridContainer = %CategoryGrid

var _selected_filter: int = ItemEnums.FILTER_ALL
var _dialogs_override: DialogService = null
var _buttons_by_filter: Dictionary = {}
var _button_callbacks: Array[Dictionary] = []
var _buttons_built: bool = false


func init(selected_filter: int = ItemEnums.FILTER_ALL) -> void:
	_selected_filter = selected_filter
	_ensure_buttons_built()
	_refresh_ui()


func init_data(data: Variant) -> void:
	if data is int:
		init(int(data))
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(int(dict.get("selected_filter", ItemEnums.FILTER_ALL)))
	else:
		init(ItemEnums.FILTER_ALL)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func get_selected_filter() -> int:
	return _selected_filter


func get_filter_button(filter_val: int) -> Button:
	_ensure_buttons_built()
	return _buttons_by_filter.get(filter_val, null) as Button


func get_filter_buttons() -> Array[Button]:
	_ensure_buttons_built()
	var out: Array[Button] = []
	for filter_val: int in _get_filter_order():
		var btn: Button = _buttons_by_filter.get(filter_val, null) as Button
		if btn != null:
			out.append(btn)
	return out


func _ready() -> void:
	_ensure_buttons_built()
	_refresh_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_ui()


func _exit_tree() -> void:
	for entry: Dictionary in _button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_button_callbacks.clear()


func _get_filter_order() -> Array[int]:
	var order: Array[int] = [ItemEnums.FILTER_ALL]
	for cat: ItemEnums.ItemCategory in ItemEnums.all_categories():
		order.append(int(cat))
	return order


func _ensure_buttons_built() -> void:
	if _buttons_built or not is_node_ready():
		return
	_buttons_built = true
	for filter_val: int in _get_filter_order():
		var btn: Button = Button.new()
		btn.name = "FilterBtn_%s" % ("All" if filter_val == ItemEnums.FILTER_ALL else str(filter_val))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(280.0, 92.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.expand_icon = false
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		var icon_path: String = ItemEnums.get_category_icon_path(filter_val)
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			btn.icon = ResourceLoader.load(icon_path) as Texture2D
		btn.add_theme_constant_override(&"h_separation", 12)
		_category_grid.add_child(btn)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		var cb: Callable = _on_filter_button_pressed.bind(filter_val)
		btn.pressed.connect(cb)
		_button_callbacks.append({"button": btn, "callback": cb})
		_buttons_by_filter[filter_val] = btn


func _refresh_ui() -> void:
	if not is_node_ready():
		return
	_title_label.text = tr("INVENTORY_FILTER_TITLE")
	for filter_val: int in _get_filter_order():
		var btn: Button = _buttons_by_filter.get(filter_val, null) as Button
		if btn == null:
			continue
		var label_text: String = ItemEnums.get_filter_label(filter_val)
		btn.text = label_text
		btn.tooltip_text = label_text
		var is_active: bool = (filter_val == _selected_filter)
		btn.theme_type_variation = &"AccentButton" if is_active else &""


func _on_filter_button_pressed(filter_val: int) -> void:
	_selected_filter = filter_val
	_refresh_ui()
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		dialogs_svc.close_with_result(filter_val)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance
