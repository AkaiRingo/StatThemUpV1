class_name CombatDamageMeterView
extends PanelContainer

## Live two-column combat statistics meter displaying Damage Done, Healing Done,
## and Damage Taken for every party hero and every enemy.

enum Metric { DAMAGE_DONE, HEALING_DONE, DAMAGE_TAKEN }

signal metric_changed(metric: Metric)
signal enemy_row_pressed(unit: CombatUnit)

const METRIC_COLORS: Dictionary = {
	Metric.DAMAGE_DONE: Color(0.84, 0.30, 0.24, 0.72),
	Metric.HEALING_DONE: Color(0.20, 0.68, 0.38, 0.72),
	Metric.DAMAGE_TAKEN: Color(0.28, 0.48, 0.84, 0.72),
}

@onready var _title_label: Label = %TitleLabel
@onready var _dmg_tab_button: Button = %DmgTabButton
@onready var _heal_tab_button: Button = %HealTabButton
@onready var _taken_tab_button: Button = %TakenTabButton
@onready var _heroes_header_label: Label = %HeroesHeaderLabel
@onready var _enemies_header_label: Label = %EnemiesHeaderLabel
@onready var _heroes_rows: VBoxContainer = %HeroesRows
@onready var _enemies_rows: VBoxContainer = %EnemiesRows

var _metric: Metric = Metric.DAMAGE_DONE
var _heroes: Array[CombatUnit] = []
var _enemies: Array[CombatUnit] = []
var _enemy_units_by_uid: Dictionary = {}
var _hero_entries: Array[Dictionary] = []
var _enemy_entries: Array[Dictionary] = []
var _row_button_connections: Array[Dictionary] = []
var _hero_total: int = 0
var _enemy_total: int = 0


func set_metric(metric: Metric) -> void:
	if _metric == metric:
		return
	_metric = metric
	metric_changed.emit(_metric)
	_refresh_all()


func get_metric() -> Metric:
	return _metric


func sync_from_units(heroes: Array[CombatUnit], enemies: Array[CombatUnit]) -> void:
	_heroes = heroes.duplicate()
	_enemies = enemies.duplicate()
	_enemy_units_by_uid.clear()
	for e_unit: CombatUnit in _enemies:
		if e_unit != null and not e_unit.uid.is_empty():
			_enemy_units_by_uid[e_unit.uid] = e_unit
	_refresh_all()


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


func get_enemy_row_button(index: int) -> Button:
	if not is_node_ready() or _enemies_rows == null:
		return null
	if index < 0 or index >= _enemies_rows.get_child_count():
		return null
	return _enemies_rows.get_child(index).get_node_or_null("RowClickButton") as Button


func _ready() -> void:
	for binding: Dictionary in _get_tab_bindings():
		var btn: Button = binding["button"] as Button
		var handler: Callable = binding["handler"] as Callable
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		if not btn.pressed.is_connected(handler):
			btn.pressed.connect(handler)
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_row_button_signals()
	for binding: Dictionary in _get_tab_bindings():
		var btn: Button = binding["button"] as Button
		var handler: Callable = binding["handler"] as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(handler):
			btn.pressed.disconnect(handler)
	_heroes.clear()
	_enemies.clear()
	_enemy_units_by_uid.clear()
	_hero_entries.clear()
	_enemy_entries.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_all()


func _get_tab_bindings() -> Array[Dictionary]:
	return [
		{"button": _dmg_tab_button, "metric": Metric.DAMAGE_DONE, "handler": _on_dmg_tab_pressed, "key": "BATTLE_METER_DMG"},
		{"button": _heal_tab_button, "metric": Metric.HEALING_DONE, "handler": _on_heal_tab_pressed, "key": "BATTLE_METER_HEAL"},
		{"button": _taken_tab_button, "metric": Metric.DAMAGE_TAKEN, "handler": _on_taken_tab_pressed, "key": "BATTLE_METER_TAKEN"},
	]


func _on_dmg_tab_pressed() -> void:
	set_metric(Metric.DAMAGE_DONE)


func _on_heal_tab_pressed() -> void:
	set_metric(Metric.HEALING_DONE)


func _on_taken_tab_pressed() -> void:
	set_metric(Metric.DAMAGE_TAKEN)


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

	_title_label.text = tr("BATTLE_METER_TITLE")
	_update_tab_buttons()
	_heroes_header_label.text = tr("BATTLE_METER_HEROES_FMT") % _hero_total
	_enemies_header_label.text = tr("BATTLE_METER_ENEMIES_FMT") % _enemy_total

	var fill_color: Color = METRIC_COLORS.get(_metric, METRIC_COLORS[Metric.DAMAGE_DONE]) as Color
	_disconnect_row_button_signals()
	_render_column_rows(_heroes_rows, _hero_entries, _hero_total, hero_max, fill_color, {})
	_render_column_rows(_enemies_rows, _enemy_entries, _enemy_total, enemy_max, fill_color, _enemy_units_by_uid)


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
		style.content_margin_left = 12.0
		style.content_margin_right = 12.0
		style.content_margin_top = 4.0
		style.content_margin_bottom = 4.0
		style.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)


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

	for unit: CombatUnit in units:
		if unit == null:
			continue
		var val: int = _read_unit_metric(unit)
		total += val
		if val > max_val:
			max_val = val
		raw_entries.append({
			"uid": unit.uid,
			"name": unit.display_name,
			"value": val,
			"percent": 0,
			"is_alive": unit.is_alive(),
			"is_boss": unit.is_boss,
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
	clickable_units_by_uid: Dictionary = {}
) -> void:
	_clear_container(container)
	for entry: Dictionary in entries:
		var uid: String = str(entry.get("uid", ""))
		var unit_obj: CombatUnit = clickable_units_by_uid.get(uid, null) as CombatUnit
		var row: PanelContainer = _build_row_node(entry, col_total, col_max, fill_color, unit_obj)
		container.add_child(row)


func _build_row_node(
	entry: Dictionary,
	col_total: int,
	col_max: int,
	fill_color: Color,
	clickable_unit: CombatUnit = null
) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 46)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row_bg: StyleBoxFlat = StyleBoxFlat.new()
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
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var alive: bool = bool(entry["is_alive"])
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 1.0) if alive else Color(0.58, 0.62, 0.70, 0.9))
	var display_txt: String = str(entry["name"])
	if bool(entry["is_boss"]):
		display_txt = "[BOSS] %s" % display_txt
	name_lbl.text = display_txt
	hbox.add_child(name_lbl)

	var val: int = int(entry["value"])
	var pct: int = int(entry["percent"])
	var val_lbl: Label = Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88, 1.0) if alive else Color(0.62, 0.66, 0.74, 0.9))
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
		var cb: Callable = _on_enemy_row_button_pressed.bind(clickable_unit.uid)
		click_btn.pressed.connect(cb)
		_row_button_connections.append({"btn": click_btn, "cb": cb})
		row.add_child(click_btn)

	return row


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
