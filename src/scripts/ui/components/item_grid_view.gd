class_name ItemGridView
extends PanelContainer

## Reusable headed ItemStackGridView opening ItemStackDetailView or ItemStackCompareView on tap.

signal item_stack_clicked(stack: ItemStack)

const DETAIL_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const COMPARE_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_compare_view.tscn")
const ACTION_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/item_stack_action_button_view.tscn")

@onready var _heading_label: Label = %HeadingLabel
@onready var _item_stack_grid_view: ItemStackGridView = %ItemStackGridView

var _items: Array[ItemStack] = []
var _slot_count: int = 0
var _heading: String = ""
var _compare_item: ItemStack = null
var _has_data: bool = false
var _allow_actions: bool = true
var _grid_min_height: float = -1.0
var _slot_alignment: FlowContainer.AlignmentMode = FlowContainer.ALIGNMENT_BEGIN
var _dialogs_override: DialogService = null


func init(
	items: Array[ItemStack],
	slot_count: int = 0,
	heading: String = "",
	compare_item: ItemStack = null,
	allow_actions: bool = true
) -> void:
	_items = items.duplicate()
	_slot_count = maxi(0, slot_count)
	_heading = heading
	_compare_item = compare_item
	_allow_actions = allow_actions
	_has_data = true
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var typed_items: Array[ItemStack] = _to_item_stack_array(dict.get("items", []))
		init(
			typed_items,
			int(dict.get("slot_count", 0)),
			str(dict.get("heading", "")),
			dict.get("compare_item", null) as ItemStack,
			bool(dict.get("allow_actions", true))
		)
	elif data is Array:
		init(_to_item_stack_array(data))


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_grid_min_height(height: float) -> void:
	_grid_min_height = height
	if is_node_ready() and _item_stack_grid_view != null and _grid_min_height >= 0.0:
		_item_stack_grid_view.custom_minimum_size.y = _grid_min_height


func set_slot_alignment(alignment: FlowContainer.AlignmentMode) -> void:
	_slot_alignment = alignment
	if is_node_ready() and _item_stack_grid_view != null:
		_item_stack_grid_view.set_slot_alignment(_slot_alignment)


func get_slots() -> Array[SlotButtonView]:
	if is_node_ready() and _item_stack_grid_view != null:
		return _item_stack_grid_view.get_slots()
	var empty: Array[SlotButtonView] = []
	return empty


func _ready() -> void:
	if not _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
		_item_stack_grid_view.item_stack_clicked.connect(_on_item_stack_clicked)
	_item_stack_grid_view.set_slot_alignment(_slot_alignment)
	if _grid_min_height >= 0.0:
		_item_stack_grid_view.custom_minimum_size.y = _grid_min_height
	_apply_data()


func _exit_tree() -> void:
	if _item_stack_grid_view != null and is_instance_valid(_item_stack_grid_view) \
	and _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
		_item_stack_grid_view.item_stack_clicked.disconnect(_on_item_stack_clicked)


func _apply_data() -> void:
	if not is_node_ready() or not _has_data:
		return
	_item_stack_grid_view.init(_items, _slot_count)
	_heading_label.visible = not _heading.is_empty()
	_heading_label.text = _heading


func _on_item_stack_clicked(stack: ItemStack) -> void:
	if stack == null:
		return
	item_stack_clicked.emit(stack)

	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var actions: Array[ItemStackActionButtonView] = _build_action_buttons(stack, dialogs_svc)
	var result: Variant = null

	if _compare_item == null:
		var detail_view: ItemStackDetailView = DETAIL_VIEW_SCENE.instantiate() as ItemStackDetailView
		detail_view.set_dialog_service(dialogs_svc)
		detail_view.init(stack, actions)
		result = await dialogs_svc.open_and_wait(detail_view, false, Callable(), null)
	else:
		var compare_view: ItemStackCompareView = COMPARE_VIEW_SCENE.instantiate() as ItemStackCompareView
		compare_view.set_dialog_service(dialogs_svc)
		compare_view.init(
			{"stack": _compare_item},
			{"stack": stack, "action_buttons": actions}
		)
		result = await dialogs_svc.open_and_wait(compare_view, false, Callable(), null)

	if not is_instance_valid(self):
		return
	if result != null:
		dialogs_svc.close_with_result(result)


func _build_action_buttons(stack: ItemStack, dialogs_svc: DialogService) -> Array[ItemStackActionButtonView]:
	var actions: Array[ItemStackActionButtonView] = []
	if not _allow_actions:
		return actions
	if stack is EquipmentStack:
		var eq_stack: EquipmentStack = stack as EquipmentStack
		var equip_action: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
		equip_action.text = tr("BTN_EQUIP")
		equip_action.pressed.connect(func() -> void:
			dialogs_svc.close_with_result(eq_stack)
		)
		actions.append(equip_action)
	return actions


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _to_item_stack_array(raw: Variant) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is ItemStack:
				out.append(entry as ItemStack)
	return out
