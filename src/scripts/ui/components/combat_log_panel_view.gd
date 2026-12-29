class_name CombatLogPanelView
extends PanelContainer

## Standalone scrollable combat log panel displaying ability/status icons,
## optional clickable event rows, and active-event highlighting for battle replays.

signal log_row_pressed(event_index: int)

const MAX_LOG_ENTRIES: int = 240
const LOG_ROW_MIN_HEIGHT: float = 44.0
const LOG_ICON_SIZE: float = 32.0
const LOG_ROW_FONT_SIZE: int = 40

@export var logs_clickable: bool = true

@onready var _logs_empty_label: Label = %LogsEmptyLabel
@onready var _logs_scroll: ScrollContainer = %LogsScroll
@onready var _logs_rows_margin: MarginContainer = %LogsRowsMargin
@onready var _logs_rows: VBoxContainer = %LogsRows

var _log_entries: Array[Dictionary] = []
var _log_placeholder_text: String = ""
var _highlighted_event_index: int = -1
var _log_row_nodes_by_event: Dictionary = {}
var _log_button_connections: Array[Dictionary] = []


func set_logs_clickable(enabled: bool) -> void:
	if logs_clickable == enabled:
		return
	logs_clickable = enabled
	_rebuild_logs_ui()


func append_log_entry(
	text: String,
	color: Color = Color(0.88, 0.91, 0.97, 1.0),
	turn_number: int = -1,
	icon: Texture2D = null,
	event_index: int = -1
) -> void:
	if text.is_empty():
		return
	var formatted: String = ("[T%d] %s" % [turn_number, text]) if turn_number > 0 else text
	var entry: Dictionary = {
		"text": formatted,
		"color": color,
		"turn_number": turn_number,
		"icon": icon,
		"event_index": event_index,
	}
	_log_entries.append(entry)
	while _log_entries.size() > MAX_LOG_ENTRIES:
		var removed_entry: Dictionary = _log_entries[0]
		_log_entries.remove_at(0)
		var removed_ev_idx: int = int(removed_entry.get("event_index", -1))
		if removed_ev_idx >= 0:
			_log_row_nodes_by_event.erase(removed_ev_idx)
		if is_node_ready() and _logs_rows != null and _logs_rows.get_child_count() > 0:
			var oldest: Node = _logs_rows.get_child(0)
			_logs_rows.remove_child(oldest)
			oldest.queue_free()

	if is_node_ready() and _logs_rows != null:
		var row: Control = _create_log_row_control(formatted, color, icon, event_index)
		_logs_rows.add_child(row)
		_logs_empty_label.visible = false
		_logs_scroll.visible = true
		if event_index < 0:
			call_deferred("_scroll_logs_to_bottom")


func clear_logs(placeholder_text: String = "") -> void:
	_log_entries.clear()
	_highlighted_event_index = -1
	_disconnect_log_button_signals()
	_log_row_nodes_by_event.clear()
	_log_placeholder_text = placeholder_text
	if is_node_ready():
		_clear_container(_logs_rows)
		_logs_empty_label.text = _log_placeholder_text if not _log_placeholder_text.is_empty() else tr("BATTLE_READY_HINT")
		_logs_empty_label.visible = true
		_logs_scroll.visible = false


func highlight_log_event(event_index: int) -> void:
	_highlighted_event_index = event_index
	if not logs_clickable or not is_node_ready():
		return
	for raw_idx: Variant in _log_row_nodes_by_event.keys():
		var idx: int = int(raw_idx)
		var panel: PanelContainer = _log_row_nodes_by_event[raw_idx] as PanelContainer
		if panel == null or not is_instance_valid(panel):
			continue
		_apply_log_row_style(panel, idx == _highlighted_event_index)
	if _log_row_nodes_by_event.has(event_index) and _logs_scroll != null and is_instance_valid(_logs_scroll):
		var target_panel: Control = _log_row_nodes_by_event[event_index] as Control
		if target_panel != null and is_instance_valid(target_panel):
			call_deferred("_center_on_highlighted_row")


func get_log_entries() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in _log_entries:
		copy.append(entry.duplicate(false))
	return copy


func get_log_entry_count() -> int:
	return _log_entries.size()


func get_latest_log_text() -> String:
	if _log_entries.is_empty():
		return ""
	return str(_log_entries[_log_entries.size() - 1].get("text", ""))


func get_row_count() -> int:
	if not is_node_ready() or _logs_rows == null:
		return 0
	return _logs_rows.get_child_count()


func get_row_control(index: int) -> Control:
	if not is_node_ready() or _logs_rows == null:
		return null
	if index < 0 or index >= _logs_rows.get_child_count():
		return null
	return _logs_rows.get_child(index) as Control


func get_row_button(index: int) -> Button:
	var row: Control = get_row_control(index)
	if row == null:
		return null
	return row.get_node_or_null("LogRowButton") as Button


func get_logs_scroll() -> ScrollContainer:
	return _logs_scroll


func _ready() -> void:
	if _logs_scroll != null and not _logs_scroll.resized.is_connected(_on_logs_scroll_resized):
		_logs_scroll.resized.connect(_on_logs_scroll_resized)
	_rebuild_logs_ui()
	_update_center_padding()


func _exit_tree() -> void:
	if _logs_scroll != null and is_instance_valid(_logs_scroll) and _logs_scroll.resized.is_connected(_on_logs_scroll_resized):
		_logs_scroll.resized.disconnect(_on_logs_scroll_resized)
	_disconnect_log_button_signals()
	_log_row_nodes_by_event.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		if _log_entries.is_empty():
			_logs_empty_label.text = _log_placeholder_text if not _log_placeholder_text.is_empty() else tr("BATTLE_READY_HINT")


func _create_log_row_control(text: String, color: Color, icon: Texture2D, event_index: int) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0.0, LOG_ROW_MIN_HEIGHT)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_log_row_style(panel, logs_clickable and event_index >= 0 and event_index == _highlighted_event_index)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.name = "LogIcon"
	icon_rect.custom_minimum_size = Vector2(LOG_ICON_SIZE, LOG_ICON_SIZE)
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.texture = icon
	icon_rect.visible = (icon != null)
	hbox.add_child(icon_rect)

	var lbl: Label = Label.new()
	lbl.name = "LogLabel"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override(&"font_size", LOG_ROW_FONT_SIZE)
	lbl.add_theme_color_override("font_color", color)
	lbl.text = text
	hbox.add_child(lbl)

	if logs_clickable and event_index >= 0:
		_log_row_nodes_by_event[event_index] = panel
		var btn: Button = Button.new()
		btn.name = "LogRowButton"
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
		var hover_sb: StyleBoxFlat = StyleBoxFlat.new()
		hover_sb.bg_color = Color(1.0, 1.0, 1.0, 0.08)
		hover_sb.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", hover_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		var cb: Callable = _on_log_row_button_pressed.bind(event_index)
		btn.pressed.connect(cb)
		_log_button_connections.append({"btn": btn, "cb": cb})
		panel.add_child(btn)

	return panel


func _apply_log_row_style(panel: PanelContainer, is_active: bool) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.22, 0.14, 0.92) if is_active else Color(0.11, 0.13, 0.19, 0.65)
	sb.border_width_left = 4 if is_active else 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.98, 0.84, 0.38, 0.95) if is_active else Color(0.18, 0.22, 0.30, 0.65)
	sb.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", sb)


func _rebuild_logs_ui() -> void:
	if not is_node_ready():
		return
	_disconnect_log_button_signals()
	_log_row_nodes_by_event.clear()
	_clear_container(_logs_rows)
	if _log_entries.is_empty():
		_logs_empty_label.text = _log_placeholder_text if not _log_placeholder_text.is_empty() else tr("BATTLE_READY_HINT")
		_logs_empty_label.visible = true
		_logs_scroll.visible = false
		return
	_logs_empty_label.visible = false
	_logs_scroll.visible = true
	for entry: Dictionary in _log_entries:
		var row: Control = _create_log_row_control(
			str(entry["text"]),
			entry["color"] as Color,
			entry.get("icon", null) as Texture2D,
			int(entry.get("event_index", -1))
		)
		_logs_rows.add_child(row)
	_update_center_padding()
	if _highlighted_event_index >= 0 and _log_row_nodes_by_event.has(_highlighted_event_index):
		call_deferred("_center_on_highlighted_row")


func _on_logs_scroll_resized() -> void:
	_update_center_padding()
	if _highlighted_event_index >= 0 and _log_row_nodes_by_event.has(_highlighted_event_index):
		call_deferred("_center_on_highlighted_row")


func _update_center_padding() -> int:
	if _logs_rows_margin == null or not is_instance_valid(_logs_rows_margin):
		return 0
	if not logs_clickable or _logs_scroll == null or not is_instance_valid(_logs_scroll):
		_logs_rows_margin.add_theme_constant_override(&"margin_top", 0)
		_logs_rows_margin.add_theme_constant_override(&"margin_bottom", 0)
		return 0
	var vp_h: float = _logs_scroll.size.y
	if vp_h <= 1.0:
		vp_h = maxf(LOG_ROW_MIN_HEIGHT, custom_minimum_size.y - 12.0)
	var pad: int = maxi(0, int(floor((vp_h - LOG_ROW_MIN_HEIGHT) * 0.5)))
	_logs_rows_margin.add_theme_constant_override(&"margin_top", pad)
	_logs_rows_margin.add_theme_constant_override(&"margin_bottom", pad)
	return pad


func _center_on_highlighted_row() -> void:
	if not is_node_ready() or not logs_clickable or _logs_scroll == null or not is_instance_valid(_logs_scroll):
		return
	if not _log_row_nodes_by_event.has(_highlighted_event_index):
		return
	var target_panel: Control = _log_row_nodes_by_event[_highlighted_event_index] as Control
	if target_panel == null or not is_instance_valid(target_panel):
		return
	var pad: int = _update_center_padding()
	var vp_h: float = _logs_scroll.size.y
	if vp_h <= 1.0:
		return
	var row_h: float = target_panel.size.y if target_panel.size.y > 0.0 else LOG_ROW_MIN_HEIGHT
	var target_center_y: float = float(pad) + target_panel.position.y + row_h * 0.5
	var content_h: float = maxf(_logs_rows_margin.size.y, _logs_rows_margin.get_combined_minimum_size().y)
	var max_scroll: int = maxi(0, int(ceil(content_h - vp_h)))
	var desired_scroll: int = int(round(target_center_y - vp_h * 0.5))
	_logs_scroll.scroll_vertical = clampi(desired_scroll, 0, max_scroll)


func _on_log_row_button_pressed(event_index: int) -> void:
	log_row_pressed.emit(event_index)


func _disconnect_log_button_signals() -> void:
	for conn: Dictionary in _log_button_connections:
		var btn: Button = conn.get("btn", null) as Button
		var cb: Callable = conn.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_log_button_connections.clear()


func _scroll_logs_to_bottom() -> void:
	if not is_node_ready() or _logs_scroll == null or not is_instance_valid(_logs_scroll):
		return
	var vbar: VScrollBar = _logs_scroll.get_v_scroll_bar()
	if vbar != null:
		_logs_scroll.scroll_vertical = int(vbar.max_value)


func _clear_container(container: VBoxContainer) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.free()
