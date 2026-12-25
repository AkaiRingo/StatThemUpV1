class_name DeltaProgressBar
extends ProgressBar

## ProgressBar extension rendering white damage trails, green heal previews,
## gain highlights, and steel-silver shield segments for combat HP bars.

const HATCH_TILE_SIZE: int = 10
const HATCH_STRIPE_WIDTH: int = 3
const THIN_BAR_HEIGHT_THRESHOLD: float = 18.0

enum DeltaMode {
	NONE,
	DAMAGE_TRAIL,
	GAIN_HIGHLIGHT,
	HEAL_PREVIEW,
}

@export var delta_color: Color = Color(0.97, 0.98, 1.0, 0.94)
@export var heal_preview_color: Color = Color(0.46, 1.0, 0.62, 0.94)
@export var trail_hold_sec: float = 0.22
@export var trail_decay_sec: float = 0.30
@export var heal_hold_sec: float = 0.22
@export var heal_fill_sec: float = 0.26
@export var gain_hold_sec: float = 0.28
@export var gain_fill_sec: float = 0.42
@export var shield_color: Color = Color(0.32, 0.39, 0.49, 1.0)
@export var shield_border_color: Color = Color(0.72, 0.80, 0.88, 1.0)
@export var shield_border_width: int = 2
@export var shield_hatch_enabled: bool = true
@export var shield_hatch_color: Color = Color(1.0, 1.0, 1.0, 0.13)

static var _hatch_texture: ImageTexture = null

var _delta_panel: Panel = null
var _delta_style: StyleBoxFlat = null
var _shield_panel: Panel = null
var _shield_style: StyleBoxFlat = null
var _shield_hatch_rect: TextureRect = null
var _trail_tween: Tween = null
var _mode: DeltaMode = DeltaMode.NONE
var _has_initialized_value: bool = false
var _trail_value: float = 0.0
var _target_value: float = 0.0
var _delta_from: float = 0.0
var _delta_to: float = 0.0
var _shield_value: float = 0.0
var _pending_gain_tween: bool = false


func _ready() -> void:
	_ensure_delta_panel()
	_ensure_shield_panel()
	_update_delta_visual()
	_update_shield_visual()
	if _pending_gain_tween and _mode == DeltaMode.GAIN_HIGHLIGHT:
		_start_gain_fill_tween()


func _exit_tree() -> void:
	_kill_trail_tween()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_update_shield_visual()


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
	_target_value = value
	_delta_from = value
	_delta_to = value
	_update_delta_visual()
	_update_shield_visual()


func set_combat_value(new_value: float, new_max: float = -1.0) -> void:
	if not _has_initialized_value:
		set_value_immediate(new_value, new_max)
		return

	if new_max >= 0.0:
		max_value = maxf(min_value + 0.001, new_max)
	var prev_target: float = _target_value
	var clamped_new: float = clampf(new_value, min_value, max_value)
	_target_value = clamped_new

	if clamped_new < prev_target - 0.001:
		var base_high: float = _trail_value if _mode == DeltaMode.DAMAGE_TRAIL else maxf(value, prev_target)
		value = clamped_new
		_trail_value = clampf(base_high, value, max_value)
		_mode = DeltaMode.DAMAGE_TRAIL
		_delta_from = value
		_delta_to = _trail_value
		_update_delta_visual()
		_update_shield_visual()
		_start_trail_decay_tween()
	elif clamped_new > prev_target + 0.001:
		_mode = DeltaMode.HEAL_PREVIEW
		_trail_value = clamped_new
		_delta_from = value
		_delta_to = clamped_new
		_update_delta_visual()
		_update_shield_visual()
		_start_heal_fill_tween()
	else:
		_update_shield_visual()


func set_gain_highlight(prev_value: float, current_value: float, new_min: float = NAN, new_max: float = -1.0, animate: bool = true) -> void:
	_kill_trail_tween()
	if not is_nan(new_min):
		min_value = new_min
	if new_max >= 0.0:
		max_value = maxf(min_value + 0.001, new_max)
	var clamped_curr: float = clampf(current_value, min_value, max_value)
	var clamped_prev: float = clampf(prev_value, min_value, clamped_curr)
	_has_initialized_value = true
	_trail_value = clamped_curr
	_target_value = clamped_curr

	if clamped_curr - clamped_prev > 0.001:
		_mode = DeltaMode.GAIN_HIGHLIGHT
		value = clamped_prev if animate else clamped_curr
		_delta_from = clamped_prev
		_delta_to = clamped_curr
		_update_delta_visual()
		_update_shield_visual()
		if animate:
			_start_gain_fill_tween()
	else:
		value = clamped_curr
		_mode = DeltaMode.NONE
		_delta_from = clamped_curr
		_delta_to = clamped_curr
		_update_delta_visual()
		_update_shield_visual()


func set_shield_value(shield_amount: float) -> void:
	_shield_value = maxf(0.0, shield_amount)
	_update_delta_visual()
	_update_shield_visual()


func get_shield_value() -> float:
	return _shield_value


func is_shield_visible() -> bool:
	return _shield_panel != null and _shield_panel.visible


func get_shield_panel() -> Panel:
	return _shield_panel


func get_shield_hatch_rect() -> TextureRect:
	return _shield_hatch_rect


func get_target_value() -> float:
	return _target_value


func clear_delta() -> void:
	_kill_trail_tween()
	_mode = DeltaMode.NONE
	_trail_value = value
	_target_value = value
	_delta_from = value
	_delta_to = value
	_update_delta_visual()
	_update_shield_visual()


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


static func _get_or_create_hatch_texture() -> ImageTexture:
	if _hatch_texture != null:
		return _hatch_texture
	var img: Image = Image.create(HATCH_TILE_SIZE, HATCH_TILE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y: int in range(HATCH_TILE_SIZE):
		for x: int in range(HATCH_TILE_SIZE):
			if ((x + y) % HATCH_TILE_SIZE) < HATCH_STRIPE_WIDTH:
				img.set_pixel(x, y, Color.WHITE)
	_hatch_texture = ImageTexture.create_from_image(img)
	return _hatch_texture


func _resolve_shield_border_width() -> int:
	var h: float = size.y if size.y > 0.0 else custom_minimum_size.y
	if h > 0.0 and h < THIN_BAR_HEIGHT_THRESHOLD:
		return mini(1, maxi(0, shield_border_width))
	return maxi(0, shield_border_width)


func _ensure_shield_panel() -> void:
	if _shield_panel != null and is_instance_valid(_shield_panel):
		var target_idx: int = mini(1, get_child_count() - 1)
		if _shield_panel.get_parent() == self and _shield_panel.get_index() != target_idx:
			move_child(_shield_panel, target_idx)
		if _shield_hatch_rect == null or not is_instance_valid(_shield_hatch_rect):
			_create_shield_hatch_rect()
		return

	_shield_panel = Panel.new()
	_shield_panel.name = "ShieldSegment"
	_shield_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_panel.clip_contents = true
	_shield_panel.visible = false
	_shield_panel.anchor_top = 0.0
	_shield_panel.anchor_bottom = 1.0
	_shield_panel.offset_left = 0.0
	_shield_panel.offset_top = 0.0
	_shield_panel.offset_right = 0.0
	_shield_panel.offset_bottom = 0.0

	var bw: int = _resolve_shield_border_width()
	_shield_style = StyleBoxFlat.new()
	_shield_style.bg_color = shield_color
	_shield_style.border_width_left = bw
	_shield_style.border_width_top = bw
	_shield_style.border_width_right = bw
	_shield_style.border_width_bottom = bw
	_shield_style.border_color = shield_border_color
	_shield_panel.add_theme_stylebox_override("panel", _shield_style)

	add_child(_shield_panel)
	var insert_idx: int = mini(1, get_child_count() - 1)
	move_child(_shield_panel, insert_idx)
	_create_shield_hatch_rect()


func _create_shield_hatch_rect() -> void:
	var bw: float = float(_resolve_shield_border_width())
	_shield_hatch_rect = TextureRect.new()
	_shield_hatch_rect.name = "ShieldHatchOverlay"
	_shield_hatch_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_hatch_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shield_hatch_rect.stretch_mode = TextureRect.STRETCH_TILE
	_shield_hatch_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shield_hatch_rect.anchor_left = 0.0
	_shield_hatch_rect.anchor_top = 0.0
	_shield_hatch_rect.anchor_right = 1.0
	_shield_hatch_rect.anchor_bottom = 1.0
	_shield_hatch_rect.offset_left = bw
	_shield_hatch_rect.offset_top = bw
	_shield_hatch_rect.offset_right = -bw
	_shield_hatch_rect.offset_bottom = -bw
	_shield_hatch_rect.texture = _get_or_create_hatch_texture()
	_shield_hatch_rect.modulate = shield_hatch_color
	_shield_hatch_rect.visible = shield_hatch_enabled
	_shield_panel.add_child(_shield_hatch_rect)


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


func _start_heal_fill_tween() -> void:
	_kill_trail_tween()
	if not is_inside_tree():
		value = _target_value
		_mode = DeltaMode.NONE
		_trail_value = value
		_delta_from = value
		_delta_to = value
		_update_delta_visual()
		_update_shield_visual()
		return
	_trail_tween = create_tween()
	if heal_hold_sec > 0.0:
		_trail_tween.tween_interval(heal_hold_sec)
	_trail_tween.tween_method(
		_on_heal_tween_step,
		value,
		_target_value,
		maxf(0.01, heal_fill_sec)
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_trail_tween.tween_callback(_on_heal_tween_finished)


func _on_trail_tween_step(v: float) -> void:
	_trail_value = maxf(value, v)
	_delta_from = value
	_delta_to = _trail_value
	_update_delta_visual()
	_update_shield_visual()


func _on_trail_tween_finished() -> void:
	_trail_tween = null
	if _mode == DeltaMode.DAMAGE_TRAIL and _trail_value <= value + 0.001:
		_mode = DeltaMode.NONE
		_delta_from = value
		_delta_to = value
		_update_delta_visual()
		_update_shield_visual()


func _on_heal_tween_step(v: float) -> void:
	value = clampf(v, min_value, _target_value)
	_delta_from = value
	_delta_to = _target_value
	_update_delta_visual()
	_update_shield_visual()


func _on_heal_tween_finished() -> void:
	_trail_tween = null
	value = _target_value
	if _mode == DeltaMode.HEAL_PREVIEW:
		_mode = DeltaMode.NONE
		_trail_value = value
		_delta_from = value
		_delta_to = value
		_update_delta_visual()
		_update_shield_visual()


func _start_gain_fill_tween() -> void:
	_kill_trail_tween()
	if not is_inside_tree():
		_pending_gain_tween = true
		return
	_trail_tween = create_tween()
	if gain_hold_sec > 0.0:
		_trail_tween.tween_interval(gain_hold_sec)
	_trail_tween.tween_method(
		_on_gain_tween_step,
		value,
		_target_value,
		maxf(0.01, gain_fill_sec)
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_trail_tween.tween_callback(_on_gain_tween_finished)


func _on_gain_tween_step(v: float) -> void:
	value = clampf(v, min_value, _target_value)
	_delta_from = value
	_delta_to = _target_value
	_update_delta_visual()
	_update_shield_visual()


func _on_gain_tween_finished() -> void:
	_trail_tween = null
	value = _target_value
	if _mode == DeltaMode.GAIN_HIGHLIGHT:
		_mode = DeltaMode.NONE
		_trail_value = value
		_delta_from = value
		_delta_to = value
		_update_delta_visual()
		_update_shield_visual()


func _kill_trail_tween() -> void:
	_pending_gain_tween = false
	if _trail_tween != null and _trail_tween.is_valid():
		_trail_tween.kill()
	_trail_tween = null


func _get_effective_visual_span() -> float:
	var base_span: float = max_value - min_value
	if base_span <= 0.0001 or _shield_value <= 0.001:
		return base_span
	var hp_anchor_val: float = clampf(_target_value if _mode == DeltaMode.HEAL_PREVIEW else value, min_value, max_value)
	if _mode == DeltaMode.DAMAGE_TRAIL:
		hp_anchor_val = clampf(maxf(value, _trail_value), min_value, max_value)
	return maxf(base_span, maxf(0.0, hp_anchor_val - min_value) + _shield_value)


func _update_delta_visual() -> void:
	if not is_node_ready():
		return
	_ensure_delta_panel()

	var span: float = _get_effective_visual_span()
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
	_delta_style.bg_color = heal_preview_color if _mode == DeltaMode.HEAL_PREVIEW else delta_color

	_delta_panel.visible = true


func _update_shield_visual() -> void:
	if not is_node_ready():
		return
	_ensure_delta_panel()
	_ensure_shield_panel()

	var base_span: float = max_value - min_value
	if _shield_value <= 0.001 or base_span <= 0.0001:
		_shield_panel.visible = false
		return

	var hp_anchor_val: float = clampf(_target_value if _mode == DeltaMode.HEAL_PREVIEW else value, min_value, max_value)
	if _mode == DeltaMode.DAMAGE_TRAIL:
		hp_anchor_val = clampf(maxf(value, _trail_value), min_value, max_value)
	var hp_part: float = maxf(0.0, hp_anchor_val - min_value)
	var effective_span: float = maxf(base_span, hp_part + _shield_value)
	var from_ratio: float = clampf(hp_part / effective_span, 0.0, 1.0)
	var to_ratio: float = clampf((hp_part + _shield_value) / effective_span, 0.0, 1.0)

	if to_ratio <= from_ratio + 0.0001:
		_shield_panel.visible = false
		return

	_shield_panel.anchor_left = from_ratio
	_shield_panel.anchor_right = to_ratio
	_shield_panel.anchor_top = 0.0
	_shield_panel.anchor_bottom = 1.0
	_shield_panel.offset_left = 0.0
	_shield_panel.offset_top = 0.0
	_shield_panel.offset_right = 0.0
	_shield_panel.offset_bottom = 0.0

	var bw: int = _resolve_shield_border_width()
	_shield_style.border_width_left = bw
	_shield_style.border_width_top = bw
	_shield_style.border_width_right = bw
	_shield_style.border_width_bottom = bw

	var fill_sb: StyleBoxFlat = get_theme_stylebox("fill") as StyleBoxFlat
	var radius_tl: int = fill_sb.corner_radius_top_left if fill_sb != null else 2
	var radius_tr: int = fill_sb.corner_radius_top_right if fill_sb != null else 2
	var radius_bl: int = fill_sb.corner_radius_bottom_left if fill_sb != null else 2
	var radius_br: int = fill_sb.corner_radius_bottom_right if fill_sb != null else 2

	_shield_style.corner_radius_top_left = radius_tl if from_ratio <= 0.001 else 0
	_shield_style.corner_radius_bottom_left = radius_bl if from_ratio <= 0.001 else 0
	_shield_style.corner_radius_top_right = radius_tr if to_ratio >= 0.999 else 0
	_shield_style.corner_radius_bottom_right = radius_br if to_ratio >= 0.999 else 0
	_shield_style.bg_color = shield_color
	_shield_style.border_color = shield_border_color

	if _shield_hatch_rect != null and is_instance_valid(_shield_hatch_rect):
		var bw_f: float = float(bw)
		_shield_hatch_rect.offset_left = bw_f
		_shield_hatch_rect.offset_top = bw_f
		_shield_hatch_rect.offset_right = -bw_f
		_shield_hatch_rect.offset_bottom = -bw_f
		_shield_hatch_rect.modulate = shield_hatch_color
		_shield_hatch_rect.visible = shield_hatch_enabled

	_shield_panel.visible = true
