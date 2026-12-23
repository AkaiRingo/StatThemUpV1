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


func get_icon_rect() -> TextureRect:
	return _icon_rect


func get_label() -> Label:
	return _text_label


func _ready() -> void:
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


func _on_button_down() -> void:
	if disabled:
		return
	_set_pressed_content_offset(true)


func _on_button_up() -> void:
	_set_pressed_content_offset(false)
