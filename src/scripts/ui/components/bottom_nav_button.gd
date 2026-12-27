@tool
class_name BottomNavButton
extends TextureButton

## Reusable TextureButton for the bottom navigation bar showing a pixel-art
## icon above a localized label with a pressed-state content shift matching
## the beveled pixel button sprite.

const NORMAL_MARGIN_TOP: int = 8
const NORMAL_MARGIN_BOTTOM: int = 12
const PRESSED_MARGIN_TOP: int = 12
const PRESSED_MARGIN_BOTTOM: int = 8
const BADGE_NORMAL_TOP: float = 8.0
const BADGE_NORMAL_BOTTOM: float = 46.0
const BADGE_PRESSED_OFFSET_Y: float = 4.0

@export var icon_texture: Texture2D = null:
	set(value):
		icon_texture = value
		if is_node_ready():
			_apply_visuals()

@export var label_text: String = "":
	set(value):
		label_text = value
		if is_node_ready():
			_apply_visuals()

@onready var _content_margin: MarginContainer = %ContentMargin
@onready var _icon_rect: TextureRect = %IconRect
@onready var _text_label: Label = %TextLabel
@onready var _badge_icon: TextureRect = %BadgeIcon

var _badge_count: int = 0
var _badge_visible: bool = false


func get_icon_rect() -> TextureRect:
	return _icon_rect


func get_label() -> Label:
	return _text_label


func set_badge_visible(visible_flag: bool) -> void:
	_badge_visible = visible_flag
	if not _badge_visible:
		_badge_count = 0
	if is_node_ready():
		_apply_visuals()


func set_badge_count(count: int) -> void:
	_badge_count = maxi(0, count)
	_badge_visible = (_badge_count > 0)
	if is_node_ready():
		_apply_visuals()


func get_badge_count() -> int:
	return _badge_count


func is_badge_visible() -> bool:
	return _badge_icon != null and _badge_icon.visible


func get_badge_icon() -> TextureRect:
	return _badge_icon


func _ready() -> void:
	custom_minimum_size.y = float(get_theme_constant(&"minimum_height", &"BottomNavButton"))
	var icon_size: float = float(get_theme_constant(&"icon_size", &"BottomNavButton"))
	_icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)
	_apply_visuals()
	_set_pressed_content_offset(false)
	if not button_down.is_connected(_on_button_down):
		button_down.connect(_on_button_down)
	if not button_up.is_connected(_on_button_up):
		button_up.connect(_on_button_up)


func _exit_tree() -> void:
	if button_down.is_connected(_on_button_down):
		button_down.disconnect(_on_button_down)
	if button_up.is_connected(_on_button_up):
		button_up.disconnect(_on_button_up)


func _apply_visuals() -> void:
	if _icon_rect != null:
		_icon_rect.texture = icon_texture
		_icon_rect.visible = icon_texture != null
	if _text_label != null:
		_text_label.text = label_text
	if _badge_icon != null:
		_badge_icon.visible = _badge_visible


func _set_pressed_content_offset(is_pressed_offset: bool) -> void:
	if _content_margin == null:
		return
	_content_margin.add_theme_constant_override(
		&"margin_top",
		PRESSED_MARGIN_TOP if is_pressed_offset else NORMAL_MARGIN_TOP
	)
	_content_margin.add_theme_constant_override(
		&"margin_bottom",
		PRESSED_MARGIN_BOTTOM if is_pressed_offset else NORMAL_MARGIN_BOTTOM
	)
	if _badge_icon != null:
		var y_shift: float = BADGE_PRESSED_OFFSET_Y if is_pressed_offset else 0.0
		_badge_icon.offset_top = BADGE_NORMAL_TOP + y_shift
		_badge_icon.offset_bottom = BADGE_NORMAL_BOTTOM + y_shift


func _on_button_down() -> void:
	if disabled:
		return
	_set_pressed_content_offset(true)


func _on_button_up() -> void:
	_set_pressed_content_offset(false)
