class_name AurumButton
extends Button

## Reusable Button displaying the Aurum coin icon, formatted cost value, and action label.

const AURUM_ICON_TEXTURE: Texture2D = preload("res://assets/icons/icon_reward_aurum.png")
const AFFORDABLE_COLOR: Color = Color(0.98, 0.84, 0.38, 1.0)
const INSUFFICIENT_COLOR: Color = Color(0.95, 0.48, 0.44, 1.0)

var _action_text: String = ""
var _aurum_cost: int = 0
var _insufficient_aurum: bool = false

var _content_margin: MarginContainer = null
var _content_row: HBoxContainer = null
var _aurum_icon: TextureRect = null
var _amount_label: Label = null
var _action_label: Label = null
var _action_gap: Control = null


func _ready() -> void:
	_ensure_content()
	_refresh_visuals()


func configure(p_action_text: String, p_aurum_cost: int, p_insufficient_aurum: bool = false) -> void:
	_action_text = p_action_text
	_aurum_cost = maxi(0, p_aurum_cost)
	_insufficient_aurum = p_insufficient_aurum
	_ensure_content()
	_refresh_visuals()


func get_action_text() -> String:
	return _action_text


func get_aurum_cost() -> int:
	return _aurum_cost


func get_aurum_icon() -> TextureRect:
	_ensure_content()
	return _aurum_icon


func get_amount_label() -> Label:
	_ensure_content()
	return _amount_label


func get_action_label() -> Label:
	_ensure_content()
	return _action_label


func _ensure_content() -> void:
	if _content_row != null and is_instance_valid(_content_row):
		return

	_content_margin = MarginContainer.new()
	_content_margin.name = "AurumButtonMargin"
	_content_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_margin.add_theme_constant_override(&"margin_left", 14)
	_content_margin.add_theme_constant_override(&"margin_top", 4)
	_content_margin.add_theme_constant_override(&"margin_right", 14)
	_content_margin.add_theme_constant_override(&"margin_bottom", 8)
	add_child(_content_margin)

	_content_row = HBoxContainer.new()
	_content_row.name = "AurumButtonRow"
	_content_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_row.add_theme_constant_override(&"separation", 8)
	_content_margin.add_child(_content_row)

	_aurum_icon = TextureRect.new()
	_aurum_icon.name = "AurumIcon"
	_aurum_icon.texture = AURUM_ICON_TEXTURE
	_aurum_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_aurum_icon.custom_minimum_size = Vector2(32.0, 32.0)
	_aurum_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_aurum_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_aurum_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_aurum_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_row.add_child(_aurum_icon)

	_amount_label = Label.new()
	_amount_label.name = "AmountLabel"
	_amount_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_amount_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_row.add_child(_amount_label)

	# Keep the coin and amount close, with extra space before the action.
	_action_gap = Control.new()
	_action_gap.custom_minimum_size.x = 8.0
	_action_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_row.add_child(_action_gap)

	_action_label = Label.new()
	_action_label.name = "ActionLabel"
	_action_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_action_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_row.add_child(_action_label)


func _refresh_visuals() -> void:
	text = ""
	var show_cost: bool = _aurum_cost > 0
	var cost_str: String = GameConfig.format_number(_aurum_cost)
	if _aurum_icon != null:
		_aurum_icon.visible = show_cost
	if _amount_label != null:
		_amount_label.visible = show_cost
		_amount_label.text = cost_str
		_amount_label.add_theme_color_override(&"font_color", INSUFFICIENT_COLOR if _insufficient_aurum else AFFORDABLE_COLOR)
	_action_gap.visible = show_cost
	_action_label.text = _action_text
	if is_inside_tree():
		var content_size: Vector2 = _content_margin.get_combined_minimum_size()
		var minimum_height: float = float(get_theme_constant(&"minimum_height", &"AurumButton"))
		custom_minimum_size = Vector2(content_size.x, maxf(content_size.y, minimum_height))
	if show_cost:
		tooltip_text = "%s %s · %s" % [cost_str, tr("INVENTORY_AURUM"), _action_text]
	else:
		tooltip_text = _action_text
