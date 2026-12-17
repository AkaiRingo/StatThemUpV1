class_name SlotButtonView
extends PanelContainer

## Inventory slot button rendering an ItemStack thumbnail, rarity border, and quantity badge.

signal pressed()

@onready var _background: PanelContainer = %Background
@onready var _texture_button: TextureButton = %TextureButton
@onready var _placeholder_icon: TextureRect = %PlaceholderIcon
@onready var _quantity_control: Control = %QuantityControl
@onready var _quantity_label: Label = %QuantityLabel

var _data: ItemStack = null
var _placeholder_texture: Texture2D = null


func init(data: ItemStack) -> void:
	_data = data
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as ItemStack if data is ItemStack else null)


func get_data() -> ItemStack:
	return _data


func set_placeholder_icon(tex: Texture2D) -> void:
	_placeholder_texture = tex
	_apply_placeholder_visuals()


func get_placeholder_icon() -> Texture2D:
	return _placeholder_texture


func is_placeholder_visible() -> bool:
	return _placeholder_icon != null and _placeholder_icon.visible


func _ready() -> void:
	ButtonFeedback.attach(_texture_button, "ui_click", HapticsService.Preset.TAP)
	if not _texture_button.pressed.is_connected(_on_texture_button_pressed):
		_texture_button.pressed.connect(_on_texture_button_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _texture_button != null and is_instance_valid(_texture_button) and _texture_button.pressed.is_connected(_on_texture_button_pressed):
		_texture_button.pressed.disconnect(_on_texture_button_pressed)


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _data == null or _data.item == null or _data.item.definition == null:
		_reset_visuals()
		return
	_init_visuals()


func _init_visuals() -> void:
	var tex: Texture2D = _data.item.definition.get_thumbnail()

	_texture_button.texture_normal = tex
	_texture_button.texture_hover = tex
	_texture_button.texture_focused = tex

	_quantity_control.visible = _data.item.definition.is_stackable() and _data.quantity > 1
	_quantity_label.text = str(_data.quantity)

	_background.add_theme_stylebox_override(&"panel", RarityColorMapper.create_panel_style(_data.item.rarity))
	_apply_placeholder_visuals()


func _reset_visuals() -> void:
	_texture_button.texture_normal = null
	_texture_button.texture_hover = null
	_texture_button.texture_focused = null
	_quantity_control.visible = false
	_apply_placeholder_visuals()

	var empty_style: StyleBoxFlat = StyleBoxFlat.new()
	empty_style.bg_color = Color(0.14, 0.14, 0.16, 0.85)
	empty_style.border_color = Color(0.28, 0.28, 0.32, 0.7)
	empty_style.border_width_left = 2
	empty_style.border_width_top = 2
	empty_style.border_width_right = 2
	empty_style.border_width_bottom = 2
	empty_style.corner_radius_top_left = 8
	empty_style.corner_radius_top_right = 8
	empty_style.corner_radius_bottom_left = 8
	empty_style.corner_radius_bottom_right = 8
	_background.add_theme_stylebox_override(&"panel", empty_style)


func _apply_placeholder_visuals() -> void:
	if not is_node_ready() or _placeholder_icon == null:
		return
	var has_item: bool = _data != null and _data.item != null and _data.item.definition != null
	_placeholder_icon.texture = _placeholder_texture
	_placeholder_icon.visible = (not has_item) and (_placeholder_texture != null)


func _on_texture_button_pressed() -> void:
	pressed.emit()
