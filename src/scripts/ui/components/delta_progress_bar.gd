class_name DeltaProgressBar
extends ProgressBar

## ProgressBar extension rendering white delta segments for combat damage trails and gain highlights.

enum DeltaMode {
	NONE,
	DAMAGE_TRAIL,
	GAIN_HIGHLIGHT,
}

@export var delta_color: Color = Color(0.97, 0.98, 1.0, 0.94)
@export var trail_hold_sec: float = 0.22
@export var trail_decay_sec: float = 0.30

var _delta_panel: Panel = null
var _delta_style: StyleBoxFlat = null
var _trail_tween: Tween = null
var _mode: DeltaMode = DeltaMode.NONE
var _has_initialized_value: bool = false
var _trail_value: float = 0.0
var _delta_from: float = 0.0
var _delta_to: float = 0.0


func _ready() -> void:
	_ensure_delta_panel()
	_update_delta_visual()


func _exit_tree() -> void:
	_kill_trail_tween()


func set_value_immediate(new_value: float, new_max: float = -1.0, new_min: float = NAN) -> void:
	_kill_trail_tween()
	if not is_nan(new_min):
		min_value = new_min
	if new_max >= 0.0:
		max_value = maxf(min_value + 0.001, new_max)
	value = clampf(new_value, min_value, max_value)
	_has_initialized_value = true
	_mode = DeltaMode.NONE
	_trail_value = value
	_delta_from = value
	_delta_to = value
	_update_delta_visual()


func set_combat_value(new_value: float, new_max: float = -1.0) -> void:
	if not _has_initialized_value:
		set_value_immediate(new_value, new_max)
		return

	var prev_value: float = value
	if new_max >= 0.0:
		max_value = maxf(min_value + 0.001, new_max)
	value = clampf(new_value, min_value, max_value)

	if value < prev_value - 0.001:
		var base_trail: float = _trail_value if _mode == DeltaMode.DAMAGE_TRAIL else prev_value
		_trail_value = clampf(maxf(base_trail, prev_value), value, max_value)
		_mode = DeltaMode.DAMAGE_TRAIL
		_delta_from = value
		_delta_to = _trail_value
		_update_delta_visual()
		_start_trail_decay_tween()
	elif value > prev_value + 0.001:
		if _mode == DeltaMode.DAMAGE_TRAIL:
			if value >= _trail_value - 0.001:
				clear_delta()
			else:
				_delta_from = value
				_update_delta_visual()
				_start_trail_decay_tween()
		elif _mode == DeltaMode.GAIN_HIGHLIGHT:
			clear_delta()


func set_gain_highlight(prev_value: float, current_value: float, new_min: float = NAN, new_max: float = -1.0) -> void:
	_kill_trail_tween()
	if not is_nan(new_min):
		min_value = new_min
	if new_max >= 0.0:
		max_value = maxf(min_value + 0.001, new_max)
	value = clampf(current_value, min_value, max_value)
	_has_initialized_value = true
	_trail_value = value

	var clamped_prev: float = clampf(prev_value, min_value, value)
	if value - clamped_prev > 0.001:
		_mode = DeltaMode.GAIN_HIGHLIGHT
		_delta_from = clamped_prev
		_delta_to = value
	else:
		_mode = DeltaMode.NONE
		_delta_from = value
		_delta_to = value
	_update_delta_visual()


func clear_delta() -> void:
	_kill_trail_tween()
	_mode = DeltaMode.NONE
	_trail_value = value
	_delta_from = value
	_delta_to = value
	_update_delta_visual()


func is_delta_visible() -> bool:
	return _delta_panel != null and _delta_panel.visible


func get_delta_mode() -> DeltaMode:
	return _mode


func get_delta_from() -> float:
	return _delta_from


func get_delta_to() -> float:
	return _delta_to


func get_trail_value() -> float:
	return _trail_value


func get_delta_panel() -> Panel:
	return _delta_panel


func _ensure_delta_panel() -> void:
	if _delta_panel != null and is_instance_valid(_delta_panel):
		if _delta_panel.get_parent() == self and _delta_panel.get_index() != 0:
			move_child(_delta_panel, 0)
		return

	_delta_panel = Panel.new()
	_delta_panel.name = "DeltaSegment"
	_delta_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delta_panel.visible = false
	_delta_panel.anchor_top = 0.0
	_delta_panel.anchor_bottom = 1.0
	_delta_panel.offset_left = 0.0
	_delta_panel.offset_top = 0.0
	_delta_panel.offset_right = 0.0
	_delta_panel.offset_bottom = 0.0

	_delta_style = StyleBoxFlat.new()
	_delta_style.bg_color = delta_color
	_delta_panel.add_theme_stylebox_override("panel", _delta_style)

	add_child(_delta_panel)
	move_child(_delta_panel, 0)


func _start_trail_decay_tween() -> void:
	_kill_trail_tween()
	if not is_inside_tree():
		return
	_trail_tween = create_tween()
	if trail_hold_sec > 0.0:
		_trail_tween.tween_interval(trail_hold_sec)
	_trail_tween.tween_method(
		_on_trail_tween_step,
		_trail_value,
		value,
		maxf(0.01, trail_decay_sec)
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_trail_tween.tween_callback(_on_trail_tween_finished)


func _on_trail_tween_step(v: float) -> void:
	_trail_value = maxf(value, v)
	_delta_from = value
	_delta_to = _trail_value
	_update_delta_visual()


func _on_trail_tween_finished() -> void:
	_trail_tween = null
	if _mode == DeltaMode.DAMAGE_TRAIL and _trail_value <= value + 0.001:
		_mode = DeltaMode.NONE
		_delta_from = value
		_delta_to = value
		_update_delta_visual()


func _kill_trail_tween() -> void:
	if _trail_tween != null and _trail_tween.is_valid():
		_trail_tween.kill()
	_trail_tween = null


func _update_delta_visual() -> void:
	if not is_node_ready():
		return
	_ensure_delta_panel()

	var span: float = max_value - min_value
	if _mode == DeltaMode.NONE or span <= 0.0001 or _delta_to <= _delta_from + 0.0001:
		_delta_panel.visible = false
		return

	var from_ratio: float = clampf((_delta_from - min_value) / span, 0.0, 1.0)
	var to_ratio: float = clampf((_delta_to - min_value) / span, 0.0, 1.0)
	if to_ratio <= from_ratio + 0.0001:
		_delta_panel.visible = false
		return

	_delta_panel.anchor_left = from_ratio
	_delta_panel.anchor_right = to_ratio
	_delta_panel.anchor_top = 0.0
	_delta_panel.anchor_bottom = 1.0
	_delta_panel.offset_left = 0.0
	_delta_panel.offset_top = 0.0
	_delta_panel.offset_right = 0.0
	_delta_panel.offset_bottom = 0.0

	var fill_sb: StyleBoxFlat = get_theme_stylebox("fill") as StyleBoxFlat
	var radius_tl: int = fill_sb.corner_radius_top_left if fill_sb != null else 2
	var radius_tr: int = fill_sb.corner_radius_top_right if fill_sb != null else 2
	var radius_bl: int = fill_sb.corner_radius_bottom_left if fill_sb != null else 2
	var radius_br: int = fill_sb.corner_radius_bottom_right if fill_sb != null else 2

	_delta_style.corner_radius_top_left = radius_tl if from_ratio <= 0.001 else 0
	_delta_style.corner_radius_bottom_left = radius_bl if from_ratio <= 0.001 else 0
	_delta_style.corner_radius_top_right = radius_tr
	_delta_style.corner_radius_bottom_right = radius_br
	_delta_style.bg_color = delta_color

	_delta_panel.visible = true
