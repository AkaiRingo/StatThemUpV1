class_name ItemStackDetailView
extends PanelContainer

## Dialog view displaying item thumbnail, rarity styling, prices, stats, and action buttons.

@onready var _background: PanelContainer = %Background
@onready var _thumbnail: TextureRect = %Thumbnail
@onready var _rarity: Label = %Rarity
@onready var _quantity: Label = %Quantity
@onready var _display_name: Label = %DisplayName
@onready var _sell_price: Label = %SellPrice
@onready var _buy_price: Label = %BuyPrice
@onready var _description: Label = %Description
@onready var _equipment_details: Control = %EquipmentDetails
@onready var _stat_group_view: StatGroupView = %StatGroupView
@onready var _consumable_details: Control = %ConsumableDetails
@onready var _consumable_effect_summary: Label = %ConsumableEffectSummary
@onready var _consumable_stat_group_view: StatGroupView = %ConsumableStatGroupView
@onready var _rune_details: Control = %RuneDetails
@onready var _rune_effect_label: Label = %RuneEffectLabel
@onready var _rune_tags_label: Label = %RuneTagsLabel
@onready var _actions_container: Control = %ActionsContainer

var _stack: ItemStack = null
var _compare_stack: ItemStack = null
var _action_buttons: Array[ItemStackActionButtonView] = []
var _dialogs_override: DialogService = null


func init(
	stack: ItemStack,
	action_buttons: Array[ItemStackActionButtonView] = [],
	compare_stack: ItemStack = null
) -> void:
	_stack = stack
	_compare_stack = compare_stack
	_action_buttons = action_buttons.duplicate()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is ItemStack:
		init(data as ItemStack)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var stack_obj: ItemStack = dict.get("stack", null) as ItemStack
		var compare_obj: ItemStack = dict.get("compare_stack", null) as ItemStack
		var raw_buttons: Variant = dict.get("action_buttons", [])
		var buttons: Array[ItemStackActionButtonView] = []
		if raw_buttons is Array:
			for entry: Variant in raw_buttons as Array:
				if entry is ItemStackActionButtonView:
					buttons.append(entry as ItemStackActionButtonView)
		init(stack_obj, buttons, compare_obj)


func get_stat_group_view() -> StatGroupView:
	return _stat_group_view


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _stat_group_view != null:
		_stat_group_view.set_dialog_service(service)
	if is_node_ready() and _consumable_stat_group_view != null:
		_consumable_stat_group_view.set_dialog_service(service)


func _ready() -> void:
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	if not is_node_ready() or _stack == null or _stack.item == null or _stack.item.definition == null:
		return
	var item_obj: Item = _stack.item
	var def: ItemDefinition = item_obj.definition
	_display_name.text = def.get_localized_name()
	_description.text = def.get_localized_description()
	_rarity.text = item_obj.rarity.get_display_name() if item_obj.rarity != null else ""
	if item_obj is Consumable:
		var con_def: ConsumableDefinition = (item_obj as Consumable).get_consumable_definition()
		if con_def != null and con_def.is_map_unlock_key():
			var target_map: MapDefinition = MapDefinition.get_by_id(con_def.unlock_map_id)
			var map_name: String = target_map.get_localized_name() if target_map != null else con_def.unlock_map_id
			_consumable_effect_summary.text = tr("ITEM_CONSUMABLE_UNLOCK_MAP_FMT") % map_name
		elif con_def != null and con_def.has_effect():
			_consumable_effect_summary.text = (
				tr("ITEM_CONSUMABLE_TEAM_TURN")
				if con_def.duration_turns == 1
				else (tr("ITEM_CONSUMABLE_TEAM_TURNS_FMT") % con_def.duration_turns)
			)
	elif item_obj is RuneItem:
		var rune_item: RuneItem = item_obj as RuneItem
		var rune_def: RuneDefinition = rune_item.get_rune_definition()
		if rune_def != null:
			_rune_effect_label.text = rune_item.get_localized_effect_summary()
			_rune_tags_label.text = tr("RUNE_COMPATIBLE_TAGS_FMT") % rune_def.get_localized_required_tags_text()


func _apply_data() -> void:
	if not is_node_ready() or _stack == null or _stack.item == null or _stack.item.definition == null:
		return

	var item_obj: Item = _stack.item
	var def: ItemDefinition = item_obj.definition

	var tex: Texture2D = def.get_thumbnail()
	_thumbnail.texture = tex

	_refresh_localized_texts()
	_quantity.visible = def.is_stackable()
	_quantity.text = GameConfig.format_number(_stack.quantity)

	_rarity.add_theme_color_override(&"font_color", RarityColorMapper.map(item_obj.rarity))
	_background.add_theme_stylebox_override(&"panel", RarityColorMapper.create_panel_style(item_obj.rarity))

	_sell_price.text = GameConfig.format_number(item_obj.get_sell_price())
	_buy_price.text = GameConfig.format_number(item_obj.get_buy_price())

	for child: Node in _actions_container.get_children():
		_actions_container.remove_child(child)
		child.queue_free()

	_actions_container.visible = not _action_buttons.is_empty()
	for btn: ItemStackActionButtonView in _action_buttons:
		if btn != null:
			_actions_container.add_child(btn)

	_equipment_details.visible = false
	_consumable_details.visible = false
	_rune_details.visible = false
	if item_obj is Equipment:
		_equipment_details.visible = true
		var compare_stats: StatGroup = (
			(_compare_stack.item as Equipment).get_total_stats()
			if _compare_stack != null and _compare_stack.item is Equipment
			else null
		)
		_stat_group_view.set_dialog_service(_dialogs_override)
		_stat_group_view.init((item_obj as Equipment).get_total_stats(), true, false, compare_stats)
	elif item_obj is Consumable:
		var con_def: ConsumableDefinition = (item_obj as Consumable).get_consumable_definition()
		if con_def != null and con_def.is_map_unlock_key():
			_consumable_details.visible = true
			_consumable_stat_group_view.visible = false
		elif con_def != null and con_def.has_effect():
			_consumable_details.visible = true
			_consumable_stat_group_view.visible = true
			_consumable_stat_group_view.set_dialog_service(_dialogs_override)
			_consumable_stat_group_view.init(con_def.get_buff_stat_group(), true, false, null)
	elif item_obj is RuneItem:
		var rune_def: RuneDefinition = (item_obj as RuneItem).get_rune_definition()
		if rune_def != null:
			_rune_details.visible = true
