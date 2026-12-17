class_name ClassFilterBarView
extends HBoxContainer

## Horizontal icon tab bar for filtering TeamView heroes by JobDefinition class ID.

signal class_selected(class_filter: String)

var _selected_filter: String = JobDefinition.FILTER_ALL
var _button_group: ButtonGroup = null
var _buttons_by_filter: Dictionary = {}
var _button_callbacks: Array[Dictionary] = []
var _buttons_built: bool = false
var _syncing_ui: bool = false


func init(selected_filter: String = JobDefinition.FILTER_ALL) -> void:
	_selected_filter = selected_filter
	_ensure_buttons_built()
	_sync_button_states()


func select_filter(class_filter: String, emit_signal: bool = false) -> void:
	var valid_filters: Array[String] = _get_filter_order()
	if not valid_filters.has(class_filter):
		class_filter = JobDefinition.FILTER_ALL
	_selected_filter = class_filter
	_ensure_buttons_built()
	_sync_button_states()
	if emit_signal:
		class_selected.emit(_selected_filter)


func get_selected_filter() -> String:
	return _selected_filter


func get_filter_button(class_filter: String) -> Button:
	_ensure_buttons_built()
	return _buttons_by_filter.get(class_filter, null) as Button


func get_filter_buttons() -> Array[Button]:
	_ensure_buttons_built()
	var out: Array[Button] = []
	for filter_val: String in _get_filter_order():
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


func _get_filter_order() -> Array[String]:
	var order: Array[String] = [JobDefinition.FILTER_ALL]
	for cid: String in JobDefinition.all_class_ids():
		order.append(cid)
	return order


func _ensure_buttons_built() -> void:
	if _buttons_built or not is_node_ready():
		return

	_buttons_built = true
	_button_group = ButtonGroup.new()
	_button_group.allow_unpress = false

	var normal_style: StyleBoxTexture = _create_pixel_tab_style(
		"res://assets/sprites/ui_button_normal.png",
		10.0,
		14.0
	)
	var hover_style: StyleBoxTexture = _create_pixel_tab_style(
		"res://assets/sprites/ui_button_hover.png",
		10.0,
		14.0
	)
	var pressed_style: StyleBoxTexture = _create_pixel_tab_style(
		"res://assets/sprites/ui_button_accent_normal.png",
		10.0,
		14.0
	)
	var hover_pressed_style: StyleBoxTexture = _create_pixel_tab_style(
		"res://assets/sprites/ui_button_accent_hover.png",
		10.0,
		14.0
	)

	for filter_val: String in _get_filter_order():
		var btn: Button = Button.new()
		btn.name = "FilterBtn_%s" % ("All" if filter_val == JobDefinition.FILTER_ALL else filter_val)
		btn.toggle_mode = true
		btn.button_group = _button_group
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.custom_minimum_size = Vector2(88, 84)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE

		var icon_path: String = JobDefinition.get_crest_icon_path(filter_val)
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			btn.icon = ResourceLoader.load(icon_path) as Texture2D

		btn.tooltip_text = JobDefinition.get_filter_label(filter_val)
		btn.add_theme_stylebox_override(&"normal", normal_style)
		btn.add_theme_stylebox_override(&"hover", hover_style)
		btn.add_theme_stylebox_override(&"pressed", pressed_style)
		btn.add_theme_stylebox_override(&"hover_pressed", hover_pressed_style)
		btn.add_theme_stylebox_override(&"focus", pressed_style)

		add_child(btn)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)

		var cb: Callable = _on_filter_button_pressed.bind(filter_val)
		btn.pressed.connect(cb)
		_button_callbacks.append({"button": btn, "cb": cb})
		_buttons_by_filter[filter_val] = btn


func _create_pixel_tab_style(
	tex_path: String,
	content_top: float,
	content_bottom: float
) -> StyleBoxTexture:
	var style: StyleBoxTexture = StyleBoxTexture.new()
	if ResourceLoader.exists(tex_path):
		style.texture = ResourceLoader.load(tex_path) as Texture2D
	style.texture_margin_left = 20.0
	style.texture_margin_top = 20.0
	style.texture_margin_right = 20.0
	style.texture_margin_bottom = 24.0
	style.content_margin_left = 12.0
	style.content_margin_top = content_top
	style.content_margin_right = 12.0
	style.content_margin_bottom = content_bottom
	return style


func _sync_button_states() -> void:
	if not _buttons_built:
		return
	_syncing_ui = true
	for raw_filter: Variant in _buttons_by_filter.keys():
		var filter_val: String = str(raw_filter)
		var btn: Button = _buttons_by_filter[raw_filter] as Button
		if btn != null:
			btn.set_pressed_no_signal(filter_val == _selected_filter)
	_syncing_ui = false


func _refresh_tooltips() -> void:
	if not _buttons_built:
		return
	for raw_filter: Variant in _buttons_by_filter.keys():
		var filter_val: String = str(raw_filter)
		var btn: Button = _buttons_by_filter[raw_filter] as Button
		if btn != null:
			btn.tooltip_text = JobDefinition.get_filter_label(filter_val)


func _on_filter_button_pressed(class_filter: String) -> void:
	if _syncing_ui:
		return
	select_filter(class_filter, true)
