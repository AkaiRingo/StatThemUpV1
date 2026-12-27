class_name SlotButtonView
extends PanelContainer

## Inventory slot button rendering an ItemStack thumbnail, rarity border, and quantity badge.

signal pressed()

const CHECKBOX_CHECKED_TEX: Texture2D = preload("res://assets/sprites/ui_checkbox_checked.png")
const CHECKBOX_UNCHECKED_TEX: Texture2D = preload("res://assets/sprites/ui_checkbox_unchecked.png")

@onready var _background: PanelContainer = %Background
@onready var _texture_button: TextureButton = %TextureButton
@onready var _placeholder_icon: TextureRect = %PlaceholderIcon
@onready var _quantity_control: Control = %QuantityControl
@onready var _quantity_label: Label = %QuantityLabel
@onready var _selection_highlight: Panel = %SelectionHighlight
@onready var _selection_badge: TextureRect = %SelectionBadge
@onready var _empty_slot_hint_icon: TextureRect = %EmptySlotHintIcon
@onready var _new_badge_icon: TextureRect = %NewBadgeIcon

var _data: ItemStack = null
var _connected_data: ItemStack = null
var _character: Character = null
var _neutral_definition: ItemDefinition = null
var _neutral_icon_texture: Texture2D = null
var _neutral_border_color: Color = Color(0.88, 0.72, 0.32, 0.95)
var _currency_reward: CurrencyRewardEntry = null
var _placeholder_texture: Texture2D = null
var _selection_mode: bool = false
var _is_selected: bool = false
var _is_selection_eligible: bool = true
var _empty_slot_hint_enabled: bool = false
var _empty_slot_hint_count: int = 0


func init(data: ItemStack) -> void:
	_disconnect_data_signal()
	_data = data
	_character = null
	_neutral_definition = null
	_neutral_icon_texture = null
	_currency_reward = null
	_connect_data_signal()
	_apply_data()


func init_character(character: Character) -> void:
	_disconnect_data_signal()
	_data = null
	_character = character
	_neutral_definition = null
	_neutral_icon_texture = null
	_currency_reward = null
	_apply_data()


func get_character() -> Character:
	return _character


func init_neutral_definition(def: ItemDefinition) -> void:
	_disconnect_data_signal()
	_data = null
	_character = null
	_neutral_definition = def
	_neutral_icon_texture = null
	_currency_reward = null
	_apply_data()


func init_neutral_icon(
	icon_tex: Texture2D,
	border_color: Color = Color(0.88, 0.72, 0.32, 0.95)
) -> void:
	_disconnect_data_signal()
	_data = null
	_character = null
	_neutral_definition = null
	_neutral_icon_texture = icon_tex
	_neutral_border_color = border_color
	_currency_reward = null
	_apply_data()


func init_currency_reward(entry: CurrencyRewardEntry) -> void:
	_disconnect_data_signal()
	_data = null
	_character = null
	_neutral_definition = null
	_neutral_icon_texture = null
	_currency_reward = entry
	_apply_data()


func get_currency_reward() -> CurrencyRewardEntry:
	return _currency_reward


func get_neutral_icon() -> Texture2D:
	return _neutral_icon_texture


func get_neutral_definition() -> ItemDefinition:
	return _neutral_definition


func init_data(data: Variant) -> void:
	if data is CurrencyRewardEntry:
		init_currency_reward(data as CurrencyRewardEntry)
	elif data is Character:
		init_character(data as Character)
	else:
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


func set_selection_state(selection_mode: bool, selected: bool, eligible: bool = true) -> void:
	_selection_mode = selection_mode
	_is_selected = selected and eligible and selection_mode
	_is_selection_eligible = eligible
	_apply_selection_visuals()


func is_selected() -> bool:
	return _selection_mode and _is_selected and _is_selection_eligible


func is_selection_eligible() -> bool:
	return _is_selection_eligible


func set_empty_slot_hint(enabled: bool, available_count: int = 0) -> void:
	_empty_slot_hint_enabled = enabled
	_empty_slot_hint_count = maxi(0, available_count) if enabled else 0
	_apply_empty_slot_hint_visuals()


func is_empty_slot_hint_visible() -> bool:
	return _empty_slot_hint_icon != null and _empty_slot_hint_icon.visible


func get_empty_slot_hint_count() -> int:
	return _empty_slot_hint_count if is_empty_slot_hint_visible() else 0


func get_empty_slot_hint_icon() -> TextureRect:
	return _empty_slot_hint_icon


func is_new_badge_visible() -> bool:
	return _new_badge_icon != null and _new_badge_icon.visible


func get_new_badge_icon() -> TextureRect:
	return _new_badge_icon


func _ready() -> void:
	ButtonFeedback.attach(_texture_button, "ui_click", HapticsService.Preset.TAP)
	if not _texture_button.pressed.is_connected(_on_texture_button_pressed):
		_texture_button.pressed.connect(_on_texture_button_pressed)
	_apply_data()


func _exit_tree() -> void:
	_disconnect_data_signal()
	if _texture_button != null and is_instance_valid(_texture_button) and _texture_button.pressed.is_connected(_on_texture_button_pressed):
		_texture_button.pressed.disconnect(_on_texture_button_pressed)


func _apply_data() -> void:
	if not is_node_ready():
		return
	_connect_data_signal()
	if _data != null and _data.item != null and _data.item.definition != null:
		_init_visuals()
		return
	if _character != null:
		_init_character_visuals()
		return
	if _currency_reward != null:
		_init_currency_reward_visuals()
		return
	if _neutral_definition != null:
		_init_neutral_visuals()
	elif _neutral_icon_texture != null:
		_init_neutral_icon_visuals()
	else:
		_reset_visuals()


func _init_currency_reward_visuals() -> void:
	var tex: Texture2D = _currency_reward.icon
	_texture_button.texture_normal = tex
	_texture_button.texture_hover = tex
	_texture_button.texture_focused = tex
	_texture_button.texture_disabled = tex
	_quantity_control.visible = (_currency_reward.amount > 0)
	_quantity_label.text = _currency_reward.format_amount()
	if _placeholder_icon != null:
		_placeholder_icon.visible = false

	var cur_style: StyleBoxFlat = StyleBoxFlat.new()
	cur_style.bg_color = _currency_reward.bg_color
	cur_style.border_color = _currency_reward.border_color
	cur_style.border_width_left = 2
	cur_style.border_width_top = 2
	cur_style.border_width_right = 2
	cur_style.border_width_bottom = 2
	cur_style.corner_radius_top_left = 8
	cur_style.corner_radius_top_right = 8
	cur_style.corner_radius_bottom_left = 8
	cur_style.corner_radius_bottom_right = 8
	_background.add_theme_stylebox_override(&"panel", cur_style)
	_apply_selection_visuals()
	_apply_new_badge_visuals()


func _init_neutral_icon_visuals() -> void:
	_texture_button.texture_normal = _neutral_icon_texture
	_texture_button.texture_hover = _neutral_icon_texture
	_texture_button.texture_focused = _neutral_icon_texture
	_texture_button.texture_disabled = _neutral_icon_texture
	_quantity_control.visible = false
	if _placeholder_icon != null:
		_placeholder_icon.visible = false

	var icon_style: StyleBoxFlat = StyleBoxFlat.new()
	icon_style.bg_color = Color(0.16, 0.14, 0.10, 0.95)
	icon_style.border_color = _neutral_border_color
	icon_style.border_width_left = 2
	icon_style.border_width_top = 2
	icon_style.border_width_right = 2
	icon_style.border_width_bottom = 2
	icon_style.corner_radius_top_left = 8
	icon_style.corner_radius_top_right = 8
	icon_style.corner_radius_bottom_left = 8
	icon_style.corner_radius_bottom_right = 8
	_background.add_theme_stylebox_override(&"panel", icon_style)
	_apply_selection_visuals()
	_apply_new_badge_visuals()


func _init_neutral_visuals() -> void:
	var tex: Texture2D = _neutral_definition.get_thumbnail()
	_texture_button.texture_normal = tex
	_texture_button.texture_hover = tex
	_texture_button.texture_focused = tex
	_texture_button.texture_disabled = tex
	_quantity_control.visible = false
	if _placeholder_icon != null:
		_placeholder_icon.visible = false

	var neutral_style: StyleBoxFlat = StyleBoxFlat.new()
	neutral_style.bg_color = Color(0.14, 0.15, 0.20, 0.94)
	neutral_style.border_color = Color(0.36, 0.40, 0.50, 0.92)
	neutral_style.border_width_left = 2
	neutral_style.border_width_top = 2
	neutral_style.border_width_right = 2
	neutral_style.border_width_bottom = 2
	neutral_style.corner_radius_top_left = 8
	neutral_style.corner_radius_top_right = 8
	neutral_style.corner_radius_bottom_left = 8
	neutral_style.corner_radius_bottom_right = 8
	_background.add_theme_stylebox_override(&"panel", neutral_style)
	_apply_selection_visuals()
	_apply_new_badge_visuals()


func _init_visuals() -> void:
	var tex: Texture2D = _data.item.definition.get_thumbnail()

	_texture_button.texture_normal = tex
	_texture_button.texture_hover = tex
	_texture_button.texture_focused = tex
	_texture_button.texture_disabled = tex

	_quantity_control.visible = _data.item.definition.is_stackable() and _data.quantity > 1
	_quantity_label.text = str(_data.quantity)

	_background.add_theme_stylebox_override(&"panel", RarityColorMapper.create_panel_style(_data.item.rarity))
	_apply_placeholder_visuals()
	_apply_selection_visuals()
	_apply_new_badge_visuals()


func _init_character_visuals() -> void:
	var tex: Texture2D = _resolve_character_crest_texture(_character)

	_texture_button.texture_normal = tex
	_texture_button.texture_hover = tex
	_texture_button.texture_focused = tex
	_texture_button.texture_disabled = tex

	_quantity_control.visible = false

	_background.add_theme_stylebox_override(&"panel", RarityColorMapper.create_panel_style(_character.get_rarity()))
	_apply_placeholder_visuals()
	_apply_selection_visuals()
	_apply_new_badge_visuals()


func _resolve_character_crest_texture(character: Character) -> Texture2D:
	if character == null:
		return null
	if character.job != null:
		var tex: Texture2D = character.job.get_crest_icon_texture()
		if tex != null:
			return tex
	var crest_path: String = JobDefinition.get_crest_icon_path(character.base_class_id)
	if not crest_path.is_empty() and ResourceLoader.exists(crest_path):
		return ResourceLoader.load(crest_path) as Texture2D
	return null


func _reset_visuals() -> void:
	_texture_button.texture_normal = null
	_texture_button.texture_hover = null
	_texture_button.texture_focused = null
	_texture_button.texture_disabled = null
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
	_apply_selection_visuals()
	_apply_new_badge_visuals()


func _apply_selection_visuals() -> void:
	if not is_node_ready():
		return
	var has_entry: bool = (_data != null and _data.item != null and _data.item.definition != null) or (_character != null)
	if not _selection_mode or not has_entry:
		_selection_highlight.visible = false
		_selection_badge.visible = false
		_texture_button.disabled = false
		_background.modulate = Color.WHITE
		_texture_button.modulate = Color.WHITE
		_apply_empty_slot_hint_visuals()
		return

	if _is_selection_eligible:
		_texture_button.disabled = false
		_background.modulate = Color.WHITE
		_texture_button.modulate = Color.WHITE
		_selection_highlight.visible = _is_selected
		_selection_badge.visible = true
		_selection_badge.texture = CHECKBOX_CHECKED_TEX if _is_selected else CHECKBOX_UNCHECKED_TEX
	else:
		_texture_button.disabled = true
		_selection_highlight.visible = false
		_selection_badge.visible = false
		_background.modulate = Color(0.55, 0.55, 0.62, 0.72)
		_texture_button.modulate = Color(0.5, 0.5, 0.55, 0.5)
	_apply_empty_slot_hint_visuals()


func _apply_empty_slot_hint_visuals() -> void:
	if not is_node_ready():
		return
	var is_empty: bool = (
		(_data == null or _data.item == null or _data.item.definition == null)
		and _character == null
		and _neutral_definition == null
		and _neutral_icon_texture == null
		and _currency_reward == null
	)
	var show_hint: bool = _empty_slot_hint_enabled and is_empty and not _selection_mode
	if _empty_slot_hint_icon != null:
		_empty_slot_hint_icon.visible = show_hint


func _apply_placeholder_visuals() -> void:
	if not is_node_ready() or _placeholder_icon == null:
		return
	var has_content: bool = (
		(_data != null and _data.item != null and _data.item.definition != null)
		or (_character != null)
		or (_currency_reward != null)
	)
	_placeholder_icon.texture = _placeholder_texture
	_placeholder_icon.visible = (not has_content) and (_placeholder_texture != null)


func _apply_new_badge_visuals() -> void:
	if not is_node_ready():
		return
	var show_new: bool = (
		_data != null
		and _data.item != null
		and _data.item.definition != null
		and _data.is_new
	)
	if _new_badge_icon != null:
		_new_badge_icon.visible = show_new


func _connect_data_signal() -> void:
	if _data == _connected_data:
		if _connected_data != null and is_instance_valid(_connected_data) and not _connected_data.changed.is_connected(_on_data_changed):
			_connected_data.changed.connect(_on_data_changed)
		return
	_disconnect_data_signal()
	_connected_data = _data
	if _connected_data != null and is_instance_valid(_connected_data) and not _connected_data.changed.is_connected(_on_data_changed):
		_connected_data.changed.connect(_on_data_changed)


func _disconnect_data_signal() -> void:
	if _connected_data != null and is_instance_valid(_connected_data) and _connected_data.changed.is_connected(_on_data_changed):
		_connected_data.changed.disconnect(_on_data_changed)
	_connected_data = null


func _on_data_changed() -> void:
	if not is_node_ready():
		return
	if _data != null and _data.item != null and _data.item.definition != null:
		_quantity_control.visible = _data.item.definition.is_stackable() and _data.quantity > 1
		_quantity_label.text = str(_data.quantity)
	_apply_new_badge_visuals()


func _on_texture_button_pressed() -> void:
	pressed.emit()
