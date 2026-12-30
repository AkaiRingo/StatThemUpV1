class_name CombatDamageMeterView
extends PanelContainer

## Tabbed Combat Meter & Replay History box with Damage/Healing/Taken tabs,
## optional per-second (DPS/HPS) toggle, clickable hero & enemy drilldowns,
## and recent battle replay cards.

enum ViewTab { METER, HISTORY }
enum Metric { DAMAGE_DONE, HEALING_DONE, DAMAGE_TAKEN }

signal view_tab_changed(tab: ViewTab)
signal metric_changed(metric: Metric)
signal per_second_changed(enabled: bool)
signal hero_row_pressed(unit: CombatUnit)
signal enemy_row_pressed(unit: CombatUnit)
signal replay_selected(replay_id: String)

const UNIT_ROW_HEIGHT: float = 46.0
const UNIT_ROW_SEPARATION: float = 4.0
const VISIBLE_UNIT_ROWS: float = 4.5

const METRIC_COLORS: Dictionary = {
	Metric.DAMAGE_DONE: Color(0.84, 0.30, 0.24, 0.72),
	Metric.HEALING_DONE: Color(0.20, 0.68, 0.38, 0.72),
	Metric.DAMAGE_TAKEN: Color(0.28, 0.48, 0.84, 0.72),
}

@onready var _margin_container: MarginContainer = $MarginContainer
@onready var _root_vbox: VBoxContainer = $MarginContainer/RootVBox
@onready var _heroes_column: VBoxContainer = $MarginContainer/RootVBox/MeterContent/ColumnsRow/HeroesColumn
@onready var _heroes_scroll: ScrollContainer = $MarginContainer/RootVBox/MeterContent/ColumnsRow/HeroesColumn/HeroesScroll
@onready var _enemies_scroll: ScrollContainer = $MarginContainer/RootVBox/MeterContent/ColumnsRow/EnemiesColumn/EnemiesScroll
@onready var _header_row: HBoxContainer = $MarginContainer/RootVBox/MeterContent/HeaderRow
@onready var _view_tabs_row: HBoxContainer = $MarginContainer/RootVBox/ViewTabsRow
@onready var _meter_view_tab_button: Button = %MeterViewTabButton
@onready var _history_view_tab_button: Button = %HistoryViewTabButton
@onready var _meter_content: VBoxContainer = %MeterContent
@onready var _history_content: PanelContainer = %HistoryContent
@onready var _dmg_tab_button: Button = %DmgTabButton
@onready var _heal_tab_button: Button = %HealTabButton
@onready var _taken_tab_button: Button = %TakenTabButton
@onready var _per_second_toggle_button: Button = %PerSecondToggleButton
@onready var _heroes_header_label: Label = %HeroesHeaderLabel
@onready var _enemies_header_label: Label = %EnemiesHeaderLabel
@onready var _heroes_rows: VBoxContainer = %HeroesRows
@onready var _enemies_rows: VBoxContainer = %EnemiesRows
@onready var _history_empty_label: Label = %HistoryEmptyLabel
@onready var _history_scroll: ScrollContainer = %HistoryScroll
@onready var _history_rows: VBoxContainer = %HistoryRows

var _view_tab: ViewTab = ViewTab.METER
var _metric: Metric = Metric.DAMAGE_DONE
var _per_second_enabled: bool = false
var _elapsed_seconds: float = 0.0
var _heroes: Array[CombatUnit] = []
var _enemies: Array[CombatUnit] = []
var _hero_units_by_uid: Dictionary = {}
var _enemy_units_by_uid: Dictionary = {}
var _hero_entries: Array[Dictionary] = []
var _enemy_entries: Array[Dictionary] = []
var _row_button_connections: Array[Dictionary] = []
var _hero_total: int = 0
var _enemy_total: int = 0
var _history_tab_visible: bool = true
var _history_metas: Array[Dictionary] = []
var _history_button_connections: Array[Dictionary] = []


func set_view_tab(tab: ViewTab) -> void:
	if tab == ViewTab.HISTORY and not _history_tab_visible:
		return
	if _view_tab == tab:
		return
	_view_tab = tab
	view_tab_changed.emit(_view_tab)
	_update_view_tabs_ui()


func get_view_tab() -> ViewTab:
	return _view_tab


func set_metric(metric: Metric) -> void:
	if _metric == metric:
		return
	_metric = metric
	metric_changed.emit(_metric)
	_refresh_all()


func get_metric() -> Metric:
	return _metric


func set_per_second_enabled(enabled: bool) -> void:
	if _per_second_enabled == enabled:
		return
	_per_second_enabled = enabled
	if is_node_ready() and _per_second_toggle_button != null:
		_per_second_toggle_button.set_pressed_no_signal(_per_second_enabled)
	per_second_changed.emit(_per_second_enabled)
	_refresh_all()


func is_per_second_enabled() -> bool:
	return _per_second_enabled


func set_elapsed_seconds(elapsed_seconds: float) -> void:
	_elapsed_seconds = maxf(0.0, elapsed_seconds)
	if _per_second_enabled:
		_refresh_all()


func sync_from_units(heroes: Array[CombatUnit], enemies: Array[CombatUnit], elapsed_seconds: float = 0.0) -> void:
	_heroes = heroes.duplicate()
	_enemies = enemies.duplicate()
	_elapsed_seconds = maxf(0.0, elapsed_seconds)
	_hero_units_by_uid.clear()
	for h_unit: CombatUnit in _heroes:
		if h_unit != null and not h_unit.uid.is_empty():
			_hero_units_by_uid[h_unit.uid] = h_unit
	_enemy_units_by_uid.clear()
	for e_unit: CombatUnit in _enemies:
		if e_unit != null and not e_unit.uid.is_empty():
			_enemy_units_by_uid[e_unit.uid] = e_unit
	_refresh_all()


func set_history_tab_visible(enabled: bool) -> void:
	_history_tab_visible = enabled
	if not _history_tab_visible and _view_tab == ViewTab.HISTORY:
		_view_tab = ViewTab.METER
		view_tab_changed.emit(_view_tab)
	_update_view_tabs_ui()


func set_replay_history(metas: Array[Dictionary]) -> void:
	_history_metas.clear()
	for meta: Dictionary in metas:
		if meta != null:
			_history_metas.append(meta.duplicate(true))
	_rebuild_history_ui()


func get_history_row_count() -> int:
	return _history_metas.size()


func get_history_row_button(index: int) -> Button:
	if not is_node_ready() or _history_rows == null:
		return null
	if index < 0 or index >= _history_rows.get_child_count():
		return null
	return _history_rows.get_child(index).get_node_or_null("ReplayRowButton") as Button


func get_heroes_scroll() -> ScrollContainer:
	return _heroes_scroll


func get_enemies_scroll() -> ScrollContainer:
	return _enemies_scroll


func get_target_unit_scroll_height() -> float:
	var row_h: float = UNIT_ROW_HEIGHT
	if is_node_ready() and _heroes_rows != null and _heroes_rows.get_child_count() > 0:
		var first_row: Control = _heroes_rows.get_child(0) as Control
		if first_row != null:
			row_h = maxf(row_h, first_row.get_combined_minimum_size().y)
	var row_sep: float = float(_heroes_rows.get_theme_constant(&"separation")) if (is_node_ready() and _heroes_rows != null) else UNIT_ROW_SEPARATION
	var gap_count: float = maxf(0.0, ceilf(VISIBLE_UNIT_ROWS) - 1.0)
	return VISIBLE_UNIT_ROWS * row_h + gap_count * row_sep


func get_preferred_height() -> float:
	if not is_node_ready():
		return 395.0
	var panel_sb: StyleBox = get_theme_stylebox(&"panel")
	var panel_v: float = panel_sb.get_minimum_size().y if panel_sb != null else 0.0
	var margin_v: float = float(
		_margin_container.get_theme_constant(&"margin_top")
		+ _margin_container.get_theme_constant(&"margin_bottom")
	)
	var col_header_h: float = maxf(
		_heroes_header_label.get_combined_minimum_size().y,
		_enemies_header_label.get_combined_minimum_size().y
	)
	var col_sep: float = float(_heroes_column.get_theme_constant(&"separation"))
	var scroll_h: float = get_target_unit_scroll_height()
	var meter_sep: float = float(_meter_content.get_theme_constant(&"separation"))
	var header_row_h: float = _header_row.get_combined_minimum_size().y
	var total: float = panel_v + margin_v + col_header_h + col_sep + scroll_h + meter_sep + header_row_h
	if _view_tabs_row != null and _view_tabs_row.visible:
		var root_sep: float = float(_root_vbox.get_theme_constant(&"separation"))
		var view_tabs_h: float = _view_tabs_row.get_combined_minimum_size().y
		total += root_sep + view_tabs_h
	return total


func get_hero_row_count() -> int:
	if not is_node_ready() or _heroes_rows == null:
		return 0
	return _heroes_rows.get_child_count()


func get_enemy_row_count() -> int:
	if not is_node_ready() or _enemies_rows == null:
		return 0
	return _enemies_rows.get_child_count()


func get_hero_entry_dicts() -> Array[Dictionary]:
	return _hero_entries.duplicate(true)


func get_enemy_entry_dicts() -> Array[Dictionary]:
	return _enemy_entries.duplicate(true)


func get_hero_row_button(index: int) -> Button:
	if not is_node_ready() or _heroes_rows == null:
		return null
	if index < 0 or index >= _heroes_rows.get_child_count():
		return null
	return _heroes_rows.get_child(index).get_node_or_null("RowClickButton") as Button


func get_enemy_row_button(index: int) -> Button:
	if not is_node_ready() or _enemies_rows == null:
		return null
	if index < 0 or index >= _enemies_rows.get_child_count():
		return null
	return _enemies_rows.get_child(index).get_node_or_null("RowClickButton") as Button


func _ready() -> void:
	ButtonFeedback.attach(_meter_view_tab_button, "ui_click", HapticsService.Preset.TAP)
	if _history_view_tab_button != null:
		ButtonFeedback.attach(_history_view_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_per_second_toggle_button, "ui_click", HapticsService.Preset.TAP)
	if not _meter_view_tab_button.pressed.is_connected(_on_meter_view_tab_pressed):
		_meter_view_tab_button.pressed.connect(_on_meter_view_tab_pressed)
	if _history_view_tab_button != null and not _history_view_tab_button.pressed.is_connected(_on_history_view_tab_pressed):
		_history_view_tab_button.pressed.connect(_on_history_view_tab_pressed)
	if not _per_second_toggle_button.toggled.is_connected(_on_per_second_toggled):
		_per_second_toggle_button.toggled.connect(_on_per_second_toggled)
	for binding: Dictionary in _get_tab_bindings():
		var btn: Button = binding["button"] as Button
		var handler: Callable = binding["handler"] as Callable
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		if not btn.pressed.is_connected(handler):
			btn.pressed.connect(handler)
	_update_view_tabs_ui()
	_rebuild_history_ui()
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_row_button_signals()
	_disconnect_history_button_signals()
	if _meter_view_tab_button != null and is_instance_valid(_meter_view_tab_button) and _meter_view_tab_button.pressed.is_connected(_on_meter_view_tab_pressed):
		_meter_view_tab_button.pressed.disconnect(_on_meter_view_tab_pressed)
	if _history_view_tab_button != null and is_instance_valid(_history_view_tab_button) and _history_view_tab_button.pressed.is_connected(_on_history_view_tab_pressed):
		_history_view_tab_button.pressed.disconnect(_on_history_view_tab_pressed)
	if _per_second_toggle_button != null and is_instance_valid(_per_second_toggle_button) and _per_second_toggle_button.toggled.is_connected(_on_per_second_toggled):
		_per_second_toggle_button.toggled.disconnect(_on_per_second_toggled)
	for binding: Dictionary in _get_tab_bindings():
		var btn: Button = binding["button"] as Button
		var handler: Callable = binding["handler"] as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(handler):
			btn.pressed.disconnect(handler)
	_heroes.clear()
	_enemies.clear()
	_hero_units_by_uid.clear()
	_enemy_units_by_uid.clear()
	_hero_entries.clear()
	_enemy_entries.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_view_tabs_ui()
		_rebuild_history_ui()
		_refresh_all()


func _get_tab_bindings() -> Array[Dictionary]:
	return [
		{"button": _dmg_tab_button, "metric": Metric.DAMAGE_DONE, "handler": _on_dmg_tab_pressed, "key": "BATTLE_METER_DMG"},
		{"button": _heal_tab_button, "metric": Metric.HEALING_DONE, "handler": _on_heal_tab_pressed, "key": "BATTLE_METER_HEAL"},
		{"button": _taken_tab_button, "metric": Metric.DAMAGE_TAKEN, "handler": _on_taken_tab_pressed, "key": "BATTLE_METER_TAKEN"},
	]


func _on_meter_view_tab_pressed() -> void:
	set_view_tab(ViewTab.METER)


func _on_history_view_tab_pressed() -> void:
	set_view_tab(ViewTab.HISTORY)


func _on_per_second_toggled(pressed_val: bool) -> void:
	set_per_second_enabled(pressed_val)


func _on_dmg_tab_pressed() -> void:
	set_metric(Metric.DAMAGE_DONE)


func _on_heal_tab_pressed() -> void:
	set_metric(Metric.HEALING_DONE)


func _on_taken_tab_pressed() -> void:
	set_metric(Metric.DAMAGE_TAKEN)


func _update_view_tabs_ui() -> void:
	if not is_node_ready():
		return
	var is_history: bool = (_view_tab == ViewTab.HISTORY and _history_tab_visible)
	var is_meter: bool = not is_history
	_meter_content.visible = is_meter
	if _history_content != null:
		_history_content.visible = is_history
	if _view_tabs_row != null:
		_view_tabs_row.visible = _history_tab_visible
	_meter_view_tab_button.visible = _history_tab_visible
	_meter_view_tab_button.text = tr("BATTLE_METER_TITLE")
	if _history_view_tab_button != null:
		_history_view_tab_button.visible = _history_tab_visible
		_history_view_tab_button.text = tr("BATTLE_TAB_HISTORY")
		_apply_view_tab_style(_history_view_tab_button, is_history)
	_apply_view_tab_style(_meter_view_tab_button, is_meter)


func _apply_view_tab_style(btn: Button, is_active: bool) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.22, 0.27, 0.39, 0.96) if is_active else Color(0.11, 0.13, 0.19, 0.90)
	style.border_width_left = 1
	style.border_width_top = 2 if is_active else 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.98, 0.84, 0.38, 0.95) if is_active else Color(0.24, 0.28, 0.40, 0.85)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	style.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)


func _refresh_all() -> void:
	var hero_data: Dictionary = _build_column_data(_heroes)
	_hero_entries = hero_data["entries"] as Array[Dictionary]
	_hero_total = int(hero_data["total"])
	var hero_max: int = int(hero_data["max_val"])

	var enemy_data: Dictionary = _build_column_data(_enemies)
	_enemy_entries = enemy_data["entries"] as Array[Dictionary]
	_enemy_total = int(enemy_data["total"])
	var enemy_max: int = int(enemy_data["max_val"])

	if not is_node_ready():
		return

	_update_tab_buttons()
	_per_second_toggle_button.text = tr("BATTLE_METER_PER_SEC")
	_per_second_toggle_button.set_pressed_no_signal(_per_second_enabled)
	_apply_per_second_button_style()

	if _per_second_enabled:
		_heroes_header_label.text = tr("BATTLE_METER_HEROES_RATE_FMT") % _format_rate(_hero_total)
		_enemies_header_label.text = tr("BATTLE_METER_ENEMIES_RATE_FMT") % _format_rate(_enemy_total)
	else:
		_heroes_header_label.text = tr("BATTLE_METER_HEROES_FMT") % _hero_total
		_enemies_header_label.text = tr("BATTLE_METER_ENEMIES_FMT") % _enemy_total

	var fill_color: Color = METRIC_COLORS.get(_metric, METRIC_COLORS[Metric.DAMAGE_DONE]) as Color
	_disconnect_row_button_signals()
	_render_column_rows(_heroes_rows, _hero_entries, _hero_total, hero_max, fill_color, _hero_units_by_uid, true)
	_render_column_rows(_enemies_rows, _enemy_entries, _enemy_total, enemy_max, fill_color, _enemy_units_by_uid, false)


func _update_tab_buttons() -> void:
	var active_color: Color = METRIC_COLORS.get(_metric, METRIC_COLORS[Metric.DAMAGE_DONE]) as Color
	for binding: Dictionary in _get_tab_bindings():
		var btn: Button = binding["button"] as Button
		var tab_metric: Metric = int(binding["metric"]) as Metric
		btn.text = tr(str(binding["key"]))
		var is_active: bool = (tab_metric == _metric)
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = active_color if is_active else Color(0.13, 0.15, 0.22, 0.92)
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.border_color = Color(0.98, 0.88, 0.56, 0.95) if is_active else Color(0.28, 0.32, 0.44, 0.9)
		style.content_margin_left = 8.0
		style.content_margin_right = 8.0
		style.content_margin_top = 4.0
		style.content_margin_bottom = 4.0
		style.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)


func _apply_per_second_button_style() -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.26, 0.42, 0.66, 0.95) if _per_second_enabled else Color(0.13, 0.15, 0.22, 0.92)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.98, 0.88, 0.56, 0.95) if _per_second_enabled else Color(0.28, 0.32, 0.44, 0.9)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	style.set_corner_radius_all(4)
	_per_second_toggle_button.add_theme_stylebox_override("normal", style)
	_per_second_toggle_button.add_theme_stylebox_override("hover", style)
	_per_second_toggle_button.add_theme_stylebox_override("pressed", style)


func _format_rate(total_value: int) -> String:
	if total_value <= 0:
		return "0.0/s"
	return "%.1f/s" % (float(total_value) / maxf(1.0, _elapsed_seconds))


func _read_unit_metric(unit: CombatUnit) -> int:
	if unit == null:
		return 0
	match _metric:
		Metric.HEALING_DONE:
			return unit.healing_done
		Metric.DAMAGE_TAKEN:
			return unit.damage_taken
		_:
			return unit.damage_done


func _build_column_data(units: Array[CombatUnit]) -> Dictionary:
	var total: int = 0
	var max_val: int = 0
	var raw_entries: Array[Dictionary] = []
	var denom: float = maxf(1.0, _elapsed_seconds)

	for unit: CombatUnit in units:
		if unit == null:
			continue
		var val: int = _read_unit_metric(unit)
		total += val
		if val > max_val:
			max_val = val
		raw_entries.append({
			"uid": unit.uid,
			"name": unit.get_battle_log_name(),
			"value": val,
			"rate": float(val) / denom,
			"percent": 0,
			"is_alive": unit.is_alive(),
			"is_boss": unit.is_boss,
			"is_overflow": unit.has_overflow_boost(),
			"overflow_enemies": unit.overflow_enemies,
			"overflow_stat_multiplier": unit.overflow_stat_multiplier,
			"slot_index": unit.slot_index,
		})

	for entry: Dictionary in raw_entries:
		var v: int = int(entry["value"])
		entry["percent"] = int(round(float(v) * 100.0 / float(total))) if total > 0 else 0

	raw_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: int = int(a["value"])
		var vb: int = int(b["value"])
		if va != vb:
			return va > vb
		return int(a["slot_index"]) < int(b["slot_index"])
	)

	return {
		"entries": raw_entries,
		"total": total,
		"max_val": max_val,
	}


func _render_column_rows(
	container: VBoxContainer,
	entries: Array[Dictionary],
	col_total: int,
	col_max: int,
	fill_color: Color,
	clickable_units_by_uid: Dictionary = {},
	is_hero_column: bool = false
) -> void:
	_clear_container(container)
	for entry: Dictionary in entries:
		var uid: String = str(entry.get("uid", ""))
		var unit_obj: CombatUnit = clickable_units_by_uid.get(uid, null) as CombatUnit
		var row: PanelContainer = _build_row_node(entry, col_total, col_max, fill_color, unit_obj, is_hero_column)
		container.add_child(row)


func _build_row_node(
	entry: Dictionary,
	col_total: int,
	col_max: int,
	fill_color: Color,
	clickable_unit: CombatUnit = null,
	is_hero_column: bool = false
) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, UNIT_ROW_HEIGHT)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var is_overflow: bool = (not is_hero_column) and bool(entry.get("is_overflow", false))
	var row_bg: StyleBoxFlat = StyleBoxFlat.new()
	if is_overflow:
		row_bg.bg_color = Color(0.17, 0.10, 0.24, 0.94)
		row_bg.border_width_left = 3
		row_bg.border_width_top = 1
		row_bg.border_width_right = 1
		row_bg.border_width_bottom = 1
		row_bg.border_color = Color(0.76, 0.42, 0.98, 0.95)
	else:
		row_bg.bg_color = Color(0.11, 0.13, 0.19, 0.92)
		row_bg.border_width_left = 1
		row_bg.border_width_top = 1
		row_bg.border_width_right = 1
		row_bg.border_width_bottom = 1
		row_bg.border_color = Color(0.20, 0.24, 0.34, 0.8)
	row_bg.set_corner_radius_all(4)
	row.add_theme_stylebox_override("panel", row_bg)

	var bar: ProgressBar = ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.max_value = float(maxi(1, col_max))
	bar.value = float(int(entry["value"]))

	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0, 0, 0, 0)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = fill_color
	bar_fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bar_bg)
	bar.add_theme_stylebox_override("fill", bar_fill)
	row.add_child(bar)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var name_lbl: Label = Label.new()
	name_lbl.name = "UnitNameLabel"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var alive: bool = bool(entry["is_alive"])
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 1.0) if alive else Color(0.58, 0.62, 0.70, 0.9))
	name_lbl.text = str(entry["name"])
	hbox.add_child(name_lbl)

	if is_overflow:
		var ov_mult: float = float(entry.get("overflow_stat_multiplier", 1.0))
		var ov_badge: PanelContainer = PanelContainer.new()
		ov_badge.name = "OverflowBadge"
		ov_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ov_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ov_sb: StyleBoxFlat = StyleBoxFlat.new()
		ov_sb.bg_color = Color(0.28, 0.12, 0.40, 0.96)
		ov_sb.border_width_left = 1
		ov_sb.border_width_top = 1
		ov_sb.border_width_right = 1
		ov_sb.border_width_bottom = 1
		ov_sb.border_color = Color(0.86, 0.60, 1.0, 0.98)
		ov_sb.set_corner_radius_all(3)
		ov_sb.content_margin_left = 4.0
		ov_sb.content_margin_right = 4.0
		ov_sb.content_margin_top = 1.0
		ov_sb.content_margin_bottom = 1.0
		ov_badge.add_theme_stylebox_override("panel", ov_sb)
		var ov_lbl: Label = Label.new()
		ov_lbl.name = "OverflowBadgeLabel"
		ov_lbl.text = "x%.2f" % ov_mult
		ov_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.56, 1.0))
		ov_lbl.add_theme_font_size_override("font_size", 32)
		ov_badge.add_child(ov_lbl)
		hbox.add_child(ov_badge)

	var val: int = int(entry["value"])
	var pct: int = int(entry["percent"])
	var val_lbl: Label = Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88, 1.0) if alive else Color(0.62, 0.66, 0.74, 0.9))
	if _per_second_enabled:
		val_lbl.text = ("%s (%d%%)" % [_format_rate(val), pct]) if col_total > 0 else "0.0/s"
	else:
		val_lbl.text = ("%d (%d%%)" % [val, pct]) if col_total > 0 else "0"
	hbox.add_child(val_lbl)

	if clickable_unit != null:
		var click_btn: Button = Button.new()
		click_btn.name = "RowClickButton"
		click_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		click_btn.flat = true
		click_btn.focus_mode = Control.FOCUS_NONE
		click_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
		var hover_sb: StyleBoxFlat = StyleBoxFlat.new()
		hover_sb.bg_color = Color(1.0, 1.0, 1.0, 0.10)
		hover_sb.set_corner_radius_all(4)
		click_btn.add_theme_stylebox_override("normal", empty_sb)
		click_btn.add_theme_stylebox_override("hover", hover_sb)
		click_btn.add_theme_stylebox_override("pressed", hover_sb)
		click_btn.add_theme_stylebox_override("disabled", empty_sb)
		click_btn.add_theme_stylebox_override("focus", empty_sb)
		ButtonFeedback.attach(click_btn, "ui_click", HapticsService.Preset.TAP)
		var cb: Callable = (
			_on_hero_row_button_pressed.bind(clickable_unit.uid)
			if is_hero_column
			else _on_enemy_row_button_pressed.bind(clickable_unit.uid)
		)
		click_btn.pressed.connect(cb)
		_row_button_connections.append({"btn": click_btn, "cb": cb})
		row.add_child(click_btn)

	return row


func _rebuild_history_ui() -> void:
	if not is_node_ready() or _history_rows == null:
		return
	_disconnect_history_button_signals()
	_clear_container(_history_rows)
	_history_empty_label.text = tr("BATTLE_REPLAY_HISTORY_EMPTY")
	if _history_metas.is_empty():
		_history_empty_label.visible = true
		_history_scroll.visible = false
		return
	_history_empty_label.visible = false
	_history_scroll.visible = true
	for meta: Dictionary in _history_metas:
		_history_rows.add_child(_build_history_row(meta))


func _build_history_row(meta: Dictionary) -> PanelContainer:
	var replay_id: String = str(meta.get("replay_id", ""))
	var map_id: String = str(meta.get("map_id", ""))
	var stage_num: int = int(meta.get("stage_number", 1))
	var prestige_lv: int = maxi(0, int(meta.get("prestige_level", 0)))
	var is_boss: bool = bool(meta.get("is_boss_stage", false))
	var outcome_val: int = int(meta.get("outcome", int(CombatResult.Outcome.ONGOING)))
	var timed_out: bool = bool(meta.get("timed_out", false))
	var turns: int = int(meta.get("turns_taken", 0))
	var elapsed: float = float(meta.get("elapsed_seconds", 0.0))
	var created_utc: int = int(meta.get("created_at_utc", 0))
	var battle_mode: String = str(meta.get("battle_mode", CombatReplayRecord.MODE_PVE_STAGE))

	var title_str: String = ""
	if battle_mode == CombatReplayRecord.MODE_PVE_STAGE and not map_id.is_empty():
		var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
		if map_def != null:
			var stage_str: String = PrestigeScaling.format_stage_label(map_def.tier, stage_num, prestige_lv)
			if is_boss:
				stage_str += " [%s]" % tr("WORLD_MAP_BOSS_BADGE")
			title_str = "%s · %s" % [map_def.get_localized_name(), stage_str]
	if title_str.is_empty():
		var label_a: String = str(meta.get("side_a_label", ""))
		var label_b: String = str(meta.get("side_b_label", ""))
		title_str = ("%s vs %s" % [label_a, label_b]) if (not label_a.is_empty() and not label_b.is_empty()) else ("Stage %d" % stage_num)

	var is_victory: bool = (outcome_val == int(CombatResult.Outcome.VICTORY))
	var outcome_text: String = tr("BATTLE_VICTORY") if is_victory else (tr("BATTLE_TIME_UP") if timed_out else tr("BATTLE_DEFEAT"))
	var outcome_color: Color = Color(0.98, 0.84, 0.38, 1.0) if is_victory else Color(0.95, 0.38, 0.38, 1.0)
	var time_secs: int = maxi(0, int(round(elapsed)))
	var duration_str: String = "%02d:%02d" % [int(time_secs / 60), time_secs % 60]
	var age_str: String = _format_relative_age(created_utc)
	var turns_str: String = tr("BATTLE_REPLAY_TURNS_SHORT_FMT") % turns

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 74)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_sb: StyleBoxFlat = StyleBoxFlat.new()
	card_sb.bg_color = Color(0.11, 0.13, 0.19, 0.94)
	card_sb.border_width_left = 3
	card_sb.border_width_top = 1
	card_sb.border_width_right = 1
	card_sb.border_width_bottom = 1
	card_sb.border_color = outcome_color
	card_sb.set_corner_radius_all(5)
	card.add_theme_stylebox_override("panel", card_sb)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var text_vbox: VBoxContainer = VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_vbox.add_theme_constant_override("separation", 2)
	text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(text_vbox)

	var title_lbl: Label = Label.new()
	title_lbl.name = "HistoryTitleLabel"
	title_lbl.text = title_str
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 1.0))
	text_vbox.add_child(title_lbl)

	var sub_lbl: Label = Label.new()
	sub_lbl.name = "HistoryMetaLabel"
	sub_lbl.text = "%s · %s · %s · %s" % [outcome_text, turns_str, duration_str, age_str]
	sub_lbl.clip_text = true
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_lbl.add_theme_color_override("font_color", outcome_color)
	text_vbox.add_child(sub_lbl)

	var play_lbl: Label = Label.new()
	play_lbl.text = "▶"
	play_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	play_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	play_lbl.custom_minimum_size = Vector2(40, 40)
	play_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38, 1.0))
	hbox.add_child(play_lbl)

	var btn: Button = Button.new()
	btn.name = "ReplayRowButton"
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
	var hover_sb: StyleBoxFlat = StyleBoxFlat.new()
	hover_sb.bg_color = Color(1.0, 1.0, 1.0, 0.08)
	hover_sb.set_corner_radius_all(5)
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
	ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
	var cb: Callable = _on_history_row_button_pressed.bind(replay_id)
	btn.pressed.connect(cb)
	_history_button_connections.append({"btn": btn, "cb": cb})
	card.add_child(btn)
	return card


func _format_relative_age(created_utc: int) -> String:
	if created_utc <= 0:
		return tr("BATTLE_REPLAY_JUST_NOW")
	var diff_sec: int = maxi(0, int(Time.get_unix_time_from_system()) - created_utc)
	if diff_sec < 60:
		return tr("BATTLE_REPLAY_JUST_NOW")
	if diff_sec < 3600:
		return tr("BATTLE_REPLAY_MINS_AGO_FMT") % int(diff_sec / 60)
	if diff_sec < 86400:
		return tr("BATTLE_REPLAY_HOURS_AGO_FMT") % int(diff_sec / 3600)
	return tr("BATTLE_REPLAY_DAYS_AGO_FMT") % int(diff_sec / 86400)


func _on_history_row_button_pressed(replay_id: String) -> void:
	if not replay_id.is_empty():
		replay_selected.emit(replay_id)


func _disconnect_history_button_signals() -> void:
	for conn: Dictionary in _history_button_connections:
		var btn: Button = conn.get("btn", null) as Button
		var cb: Callable = conn.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_history_button_connections.clear()


func _on_hero_row_button_pressed(uid: String) -> void:
	var unit: CombatUnit = _hero_units_by_uid.get(uid, null) as CombatUnit
	if unit != null:
		hero_row_pressed.emit(unit)


func _on_enemy_row_button_pressed(uid: String) -> void:
	var unit: CombatUnit = _enemy_units_by_uid.get(uid, null) as CombatUnit
	if unit != null:
		enemy_row_pressed.emit(unit)


func _disconnect_row_button_signals() -> void:
	for conn: Dictionary in _row_button_connections:
		var btn: Button = conn.get("btn", null) as Button
		var cb: Callable = conn.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_row_button_connections.clear()


func _clear_container(container: VBoxContainer) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.free()
