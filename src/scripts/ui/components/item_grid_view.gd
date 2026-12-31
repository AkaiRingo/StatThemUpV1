class_name ItemGridView
extends PanelContainer

## Reusable headed ItemStackGridView opening ItemStackDetailView or ItemStackCompareView on tap.

signal item_stack_clicked(stack: ItemStack)
signal character_clicked(character: Character)
signal currency_reward_clicked(entry: CurrencyRewardEntry)

const DETAIL_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const COMPARE_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_compare_view.tscn")
const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const DROP_CHANCES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/drop_chances_dialog_view.tscn")
const ACTION_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/item_stack_action_button_view.tscn")

@onready var _heading_label: Label = %HeadingLabel
@onready var _item_stack_grid_view: ItemStackGridView = %ItemStackGridView

var _items: Array[ItemStack] = []
var _characters: Array[Character] = []
var _currency_rewards: Array[CurrencyRewardEntry] = []
var _slot_count: int = 0
var _heading: String = ""
var _compare_item: ItemStack = null
var _has_data: bool = false
var _allow_actions: bool = true
var _grid_min_height: float = -1.0
var _slot_alignment: FlowContainer.AlignmentMode = FlowContainer.ALIGNMENT_BEGIN
var _slot_size: Vector2 = Vector2.ZERO
var _dialogs_override: DialogService = null
var _inventory_override: Inventory = null


func init(
	items: Array[ItemStack],
	slot_count: int = 0,
	heading: String = "",
	compare_item: ItemStack = null,
	allow_actions: bool = true,
	characters: Array[Character] = [],
	currency_rewards: Array[CurrencyRewardEntry] = []
) -> void:
	_items = items.duplicate()
	_characters = _to_character_array(characters)
	_currency_rewards = _to_currency_reward_array(currency_rewards)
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
			bool(dict.get("allow_actions", true)),
			_to_character_array(dict.get("characters", [])),
			_to_currency_reward_array(dict.get("currency_rewards", []))
		)
	elif data is Array:
		init(_to_item_stack_array(data))


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_inventory(inventory: Inventory) -> void:
	_inventory_override = inventory


func set_grid_min_height(height: float) -> void:
	_grid_min_height = height
	if is_node_ready() and _item_stack_grid_view != null and _grid_min_height >= 0.0:
		_item_stack_grid_view.custom_minimum_size.y = _grid_min_height


func set_slot_alignment(alignment: FlowContainer.AlignmentMode) -> void:
	_slot_alignment = alignment
	if is_node_ready() and _item_stack_grid_view != null:
		_item_stack_grid_view.set_slot_alignment(_slot_alignment)


func set_slot_size(slot_size: Vector2) -> void:
	_slot_size = slot_size
	if is_node_ready() and _item_stack_grid_view != null:
		_item_stack_grid_view.set_slot_size(_slot_size)


func get_slot_size() -> Vector2:
	return _slot_size


func get_slots() -> Array[SlotButtonView]:
	if is_node_ready() and _item_stack_grid_view != null:
		return _item_stack_grid_view.get_slots()
	var empty: Array[SlotButtonView] = []
	return empty


func _ready() -> void:
	if not _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
		_item_stack_grid_view.item_stack_clicked.connect(_on_item_stack_clicked)
	if not _item_stack_grid_view.character_clicked.is_connected(_on_character_clicked):
		_item_stack_grid_view.character_clicked.connect(_on_character_clicked)
	if not _item_stack_grid_view.currency_reward_clicked.is_connected(_on_currency_reward_clicked):
		_item_stack_grid_view.currency_reward_clicked.connect(_on_currency_reward_clicked)
	_item_stack_grid_view.set_slot_alignment(_slot_alignment)
	_item_stack_grid_view.set_slot_size(_slot_size)
	if _grid_min_height >= 0.0:
		_item_stack_grid_view.custom_minimum_size.y = _grid_min_height
	_apply_data()


func _exit_tree() -> void:
	if _item_stack_grid_view != null and is_instance_valid(_item_stack_grid_view):
		if _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
			_item_stack_grid_view.item_stack_clicked.disconnect(_on_item_stack_clicked)
		if _item_stack_grid_view.character_clicked.is_connected(_on_character_clicked):
			_item_stack_grid_view.character_clicked.disconnect(_on_character_clicked)
		if _item_stack_grid_view.currency_reward_clicked.is_connected(_on_currency_reward_clicked):
			_item_stack_grid_view.currency_reward_clicked.disconnect(_on_currency_reward_clicked)


func _apply_data() -> void:
	if not is_node_ready() or not _has_data:
		return
	_item_stack_grid_view.init(_items, _slot_count, _characters, _currency_rewards)
	_heading_label.visible = not _heading.is_empty()
	_heading_label.text = _heading


func _on_currency_reward_clicked(entry: CurrencyRewardEntry) -> void:
	if entry == null:
		return
	currency_reward_clicked.emit(entry)
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var chances_view: DropChancesDialogView = DROP_CHANCES_SCENE.instantiate() as DropChancesDialogView
	chances_view.init(entry.to_drop_preview_dict())
	dialogs_svc.open(chances_view, false)


func _on_character_clicked(character: Character) -> void:
	if character == null:
		return
	character_clicked.emit(character)

	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	var gs: GameStateService = _get_game_state()
	var inv: Inventory = gs.get_inventory() if gs != null else null
	var world_progress: WorldMapProgress = gs.get_world_map_progress() if gs != null else null
	detail_view.set_services(dialogs_svc, inv, _get_toasts())
	if world_progress != null:
		detail_view.set_world_progress(world_progress)
	detail_view.set_compare_enabled(false)
	detail_view.init(character)
	dialogs_svc.open(detail_view, false)


func _on_item_stack_clicked(stack: ItemStack) -> void:
	if stack == null:
		return
	if stack.is_new:
		var inv: Inventory = _get_inventory()
		if inv != null and inv.stacks.has(stack):
			inv.mark_stack_seen(stack)
		else:
			stack.is_new = false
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
	elif stack != null and stack.item is RuneItem:
		var socket_action: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
		socket_action.text = tr("BTN_SOCKET")
		socket_action.pressed.connect(func() -> void:
			dialogs_svc.close_with_result(stack)
		)
		actions.append(socket_action)
	return actions


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _get_game_state() -> GameStateService:
	var node: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	return node if node != null else GameStateService.instance


func _get_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	var gs: GameStateService = _get_game_state()
	return gs.get_inventory() if gs != null else null


func _get_toasts() -> ToastService:
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance


func _to_item_stack_array(raw: Variant) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is ItemStack:
				out.append(entry as ItemStack)
	return out


func _to_character_array(raw: Variant) -> Array[Character]:
	var out: Array[Character] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Character:
				out.append(entry as Character)
	return out


func _to_currency_reward_array(raw: Variant) -> Array[CurrencyRewardEntry]:
	var out: Array[CurrencyRewardEntry] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is CurrencyRewardEntry:
				var cur: CurrencyRewardEntry = entry as CurrencyRewardEntry
				if cur.amount > 0:
					out.append(cur)
	return out
