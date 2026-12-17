class_name CategoryFilterBarView
extends HBoxContainer

## Horizontal icon tab bar for filtering InventoryView items by ItemEnums.ItemCategory.

signal category_selected(category_filter: int)

var _selected_filter: int = ItemEnums.FILTER_ALL
var _button_group: ButtonGroup = null
var _buttons_by_filter: Dictionary = {}
var _button_callbacks: Array[Dictionary] = []
var _buttons_built: bool = false
var _syncing_ui: bool = false


func init(selected_filter: int = ItemEnums.FILTER_ALL) -> void:
	_selected_filter = selected_filter
	_ensure_buttons_built()
	_sync_button_states()


func select_filter(category_filter: int, emit_signal: bool = false) -> void:
	var valid_filters: Array[int] = _get_filter_order()
	if not valid_filters.has(category_filter):
		category_filter = ItemEnums.FILTER_ALL
	_selected_filter = category_filter
	_ensure_buttons_built()
	_sync_button_states()
	if emit_signal:
		category_selected.emit(_selected_filter)


func get_selected_filter() -> int:
	return _selected_filter


func get_filter_button(category_filter: int) -> Button:
	_ensure_buttons_built()
	return _buttons_by_filter.get(category_filter, null) as Button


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
	_sync_button_states()
	_refresh_tooltips()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_tooltips()


func _exit_tree() -> void:
	for entry: Dictionary in _button_callbacks:
		var btn: Button = entry["button"] as Button
		var cb: Callable = entry["cb"] as Callable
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
	_button_group = ButtonGroup.new()
	_button_group.allow_unpress = false

	var normal_style: StyleBoxFlat = _create_tab_style(
		Color(0.14, 0.14, 0.16, 0.9),
		Color(0.28, 0.28, 0.34, 0.8),
		2
	)
	var hover_style: StyleBoxFlat = _create_tab_style(
		Color(0.24, 0.24, 0.28, 1.0),
		Color(0.45, 0.45, 0.55, 0.9),
		2
	)
	var pressed_style: StyleBoxFlat = _create_tab_style(
		Color(0.7557433, 0.17026162, 0.31203234, 1.0),
		Color(0.95, 0.88, 0.92, 0.95),
		3
	)

	for filter_val: int in _get_filter_order():
		var btn: Button = Button.new()
		btn.name = "FilterBtn_%s" % ("All" if filter_val == ItemEnums.FILTER_ALL else str(filter_val))
		btn.toggle_mode = true
		btn.button_group = _button_group
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.custom_minimum_size = Vector2(88, 84)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE

		var icon_path: String = ItemEnums.get_category_icon_path(filter_val)
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			btn.icon = ResourceLoader.load(icon_path) as Texture2D

		btn.tooltip_text = ItemEnums.get_filter_label(filter_val)
		btn.add_theme_stylebox_override(&"normal", normal_style)
		btn.add_theme_stylebox_override(&"hover", hover_style)
		btn.add_theme_stylebox_override(&"pressed", pressed_style)
		btn.add_theme_stylebox_override(&"focus", pressed_style)

		add_child(btn)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)

		var cb: Callable = _on_filter_button_pressed.bind(filter_val)
		btn.pressed.connect(cb)
		_button_callbacks.append({"button": btn, "cb": cb})
		_buttons_by_filter[filter_val] = btn


func _create_tab_style(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 10.0
	style.content_margin_top = 10.0
	style.content_margin_right = 10.0
	style.content_margin_bottom = 10.0
	return style


func _sync_button_states() -> void:
	if not _buttons_built:
		return
	_syncing_ui = true
	for raw_filter: Variant in _buttons_by_filter.keys():
		var filter_val: int = int(raw_filter)
		var btn: Button = _buttons_by_filter[raw_filter] as Button
		if btn != null:
			btn.set_pressed_no_signal(filter_val == _selected_filter)
	_syncing_ui = false


func _refresh_tooltips() -> void:
	if not _buttons_built:
		return
	for raw_filter: Variant in _buttons_by_filter.keys():
		var filter_val: int = int(raw_filter)
		var btn: Button = _buttons_by_filter[raw_filter] as Button
		if btn != null:
			btn.tooltip_text = ItemEnums.get_filter_label(filter_val)


func _on_filter_button_pressed(category_filter: int) -> void:
	if _syncing_ui:
		return
	select_filter(category_filter, true)
