class_name ScrapConfirmView
extends PanelContainer

## Confirmation dialog previewing expected scrap material yields before destroying equipment.

@onready var _title_label: Label = %TitleLabel
@onready var _body_label: Label = %BodyLabel
@onready var _item_grid_view: ItemGridView = %ItemGridView
@onready var _cancel_button: Button = %CancelButton
@onready var _confirm_button: Button = %ConfirmButton

var _item: Item = null
var _items: Array[Item] = []
var _yield_stacks: Array[ItemStack] = []
var _dialogs_override: DialogService = null


func init(item: Item, yield_stacks: Array[ItemStack]) -> void:
	_item = item
	_items.clear()
	if item != null:
		_items.append(item)
	_yield_stacks = yield_stacks.duplicate()
	_apply_data()


func init_batch(equipment_items: Array[Equipment], yield_stacks: Array[ItemStack]) -> void:
	var casted: Array[Item] = []
	for eq: Equipment in equipment_items:
		if eq != null:
			casted.append(eq)
	init_items_batch(casted, yield_stacks)


func init_items_batch(items: Array[Item], yield_stacks: Array[ItemStack]) -> void:
	_items.clear()
	for it: Item in items:
		if it != null:
			_items.append(it)
	_item = _items[0] if _items.size() == 1 else null
	_yield_stacks = yield_stacks.duplicate()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw: Variant = dict.get("yield", dict.get("rewards", dict.get("items", [])))
		if dict.has("scrap_items"):
			init_items_batch(_to_item_array(dict.get("scrap_items", [])), _to_item_stack_array(raw))
		elif dict.has("equipment_items"):
			init_batch(_to_equipment_array(dict.get("equipment_items", [])), _to_item_stack_array(raw))
		else:
			var single_item: Item = dict.get("item", dict.get("equipment", null)) as Item
			init(single_item, _to_item_stack_array(raw))


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _item_grid_view != null:
		_item_grid_view.set_dialog_service(service)


func get_equipment() -> Equipment:
	return _item as Equipment


func get_equipment_items() -> Array[Equipment]:
	var out: Array[Equipment] = []
	for it: Item in _items:
		if it is Equipment:
			out.append(it as Equipment)
	return out


func get_scrap_items() -> Array[Item]:
	return _items.duplicate()


func get_yield_stacks() -> Array[ItemStack]:
	return _yield_stacks


func _ready() -> void:
	ButtonFeedback.attach(_cancel_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_confirm_button, "ui_click", HapticsService.Preset.WARNING)
	if not _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.connect(_on_cancel_pressed)
	if not _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.connect(_on_confirm_pressed)
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()


func _exit_tree() -> void:
	if _cancel_button != null and is_instance_valid(_cancel_button) \
	and _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.disconnect(_on_cancel_pressed)
	if _confirm_button != null and is_instance_valid(_confirm_button) \
	and _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.disconnect(_on_confirm_pressed)


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _dialogs_override != null:
		_item_grid_view.set_dialog_service(_dialogs_override)
	_item_grid_view.init(_yield_stacks, _yield_stacks.size(), "", null, false)
	_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	if not is_node_ready():
		return
	var is_single_rune: bool = (_items.size() == 1 and _item is RuneItem)
	_title_label.text = tr("SCRAP_CONFIRM_RUNE_TITLE") if is_single_rune else tr("SCRAP_CONFIRM_TITLE")
	_cancel_button.text = tr("BTN_CANCEL")
	_confirm_button.text = tr("BTN_SCRAP")
	if _items.size() > 1:
		var high_rarity_count: int = 0
		for it: Item in _items:
			if it != null and it.rarity != null and int(it.rarity.rarity_type) >= int(ItemEnums.RarityType.EPIC):
				high_rarity_count += 1
		var body_text: String = tr("SCRAP_CONFIRM_BATCH_BODY") % _items.size()
		if high_rarity_count > 0:
			body_text += "\n" + (tr("SCRAP_CONFIRM_HIGH_RARITY_WARN") % high_rarity_count)
		_body_label.text = body_text
	elif _item != null and _item.definition != null:
		_body_label.text = tr("SCRAP_CONFIRM_BODY") % _item.definition.get_localized_name()
	else:
		_body_label.text = tr("SCRAP_CONFIRM_BODY_GENERIC")


func _on_cancel_pressed() -> void:
	var service: DialogService = _get_dialogs()
	if service != null:
		service.close_with_result(false)


func _on_confirm_pressed() -> void:
	var service: DialogService = _get_dialogs()
	if service != null:
		service.close_with_result(true)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _to_equipment_array(raw: Variant) -> Array[Equipment]:
	var out: Array[Equipment] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Equipment:
				out.append(entry as Equipment)
	return out


func _to_item_array(raw: Variant) -> Array[Item]:
	var out: Array[Item] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Item:
				out.append(entry as Item)
	return out


func _to_item_stack_array(raw: Variant) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is ItemStack:
				out.append(entry as ItemStack)
	return out
