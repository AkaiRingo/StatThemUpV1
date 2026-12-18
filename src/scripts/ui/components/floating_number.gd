class_name FloatingNumber
extends HBoxContainer

## Pooled floating damage/crit/heal/block number with optional crisp pixel-art icon.

const NORMAL_FONT_SIZE: int = 48
const CRIT_FONT_SIZE: int = 62
const NORMAL_ICON_SIZE: int = 32
const CRIT_ICON_SIZE: int = 48
const BOX_WIDTH: float = 260.0
const BOX_HEIGHT: float = 64.0
const RISE_SPEED_PX: float = 78.0

var _elapsed: float = 0.0
var _duration: float = 0.85
var _current_font_size: int = NORMAL_FONT_SIZE
var _icon_rect: TextureRect = null
var _label: Label = null

var text: String:
	get:
		return _label.text if _label != null else ""
	set(value):
		if _label != null:
			_label.text = value


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 6)

	_icon_rect = TextureRect.new()
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_rect.custom_minimum_size = Vector2(float(NORMAL_ICON_SIZE), float(NORMAL_ICON_SIZE))
	_icon_rect.visible = false
	add_child(_icon_rect)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08, 0.98))
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.add_theme_font_size_override("font_size", NORMAL_FONT_SIZE)
	add_child(_label)


func launch(
	center_pos: Vector2,
	display_text: String,
	color: Color,
	is_crit: bool = false,
	duration: float = 0.85,
	icon: Texture2D = null,
	icon_tint: Color = Color.WHITE
) -> void:
	text = display_text
	_elapsed = 0.0
	_duration = maxf(0.1, duration)
	_current_font_size = CRIT_FONT_SIZE if is_crit else NORMAL_FONT_SIZE
	_label.add_theme_font_size_override("font_size", _current_font_size)
	_label.add_theme_color_override("font_color", color)

	if icon != null:
		_icon_rect.texture = icon
		_icon_rect.self_modulate = icon_tint
		var icon_px: float = float(CRIT_ICON_SIZE if is_crit else NORMAL_ICON_SIZE)
		_icon_rect.custom_minimum_size = Vector2(icon_px, icon_px)
		_icon_rect.visible = true
	else:
		_icon_rect.texture = null
		_icon_rect.self_modulate = Color.WHITE
		_icon_rect.visible = false

	modulate = Color(1.0, 1.0, 1.0, 1.0)
	size = Vector2(BOX_WIDTH, BOX_HEIGHT)
	position = center_pos - Vector2(BOX_WIDTH * 0.5, BOX_HEIGHT * 0.5)
	visible = true


func tick(delta: float) -> bool:
	_elapsed += delta
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)
	var speed_factor: float = 1.0 - 0.55 * t
	position.y -= RISE_SPEED_PX * speed_factor * delta
	if t > 0.55:
		var fade_t: float = (t - 0.55) / 0.45
		modulate.a = clampf(1.0 - fade_t, 0.0, 1.0)
	return t >= 1.0


func reset_for_pool() -> void:
	_elapsed = 0.0
	text = ""
	if _icon_rect != null:
		_icon_rect.texture = null
		_icon_rect.self_modulate = Color.WHITE
		_icon_rect.visible = false
	modulate = Color.WHITE
	visible = false


func get_icon_texture() -> Texture2D:
	return _icon_rect.texture if _icon_rect != null else null


func is_icon_visible() -> bool:
	return _icon_rect != null and _icon_rect.visible


func get_icon_modulate() -> Color:
	return _icon_rect.self_modulate if _icon_rect != null else Color.WHITE


func get_icon_min_size() -> Vector2:
	return _icon_rect.custom_minimum_size if _icon_rect != null else Vector2.ZERO


func get_text_color() -> Color:
	return _label.get_theme_color("font_color") if _label != null else Color.WHITE


func get_font_size() -> int:
	return _current_font_size
