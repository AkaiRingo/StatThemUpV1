class_name ItemStackGridView
extends VBoxContainer

## Scrollable HFlowContainer grid of SlotButtonView tiles emitting item_stack_clicked on tap.

signal item_stack_clicked(stack: ItemStack)
signal character_clicked(character: Character)
signal currency_reward_clicked(entry: CurrencyRewardEntry)
signal selection_changed(selected_stacks: Array[ItemStack])

const SLOT_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/slot_button_view.tscn")

@onready var _slot_container: HFlowContainer = %SlotContainer

var _items: Array[ItemStack] = []
var _characters: Array[Character] = []
var _currency_rewards: Array[CurrencyRewardEntry] = []
var _slot_count: int = 0
var _slot_alignment: FlowContainer.AlignmentMode = FlowContainer.ALIGNMENT_BEGIN
var _slot_size: Vector2 = Vector2.ZERO
var _slots: Array[SlotButtonView] = []
var _slot_callbacks: Array[Dictionary] = []
var _selection_mode: bool = false
var _selection_predicate: Callable = Callable()
var _selected_keys: Dictionary = {}


func init(
	items: Array[ItemStack],
	slot_count: int = 0,
	characters: Array[Character] = [],
	currency_rewards: Array[CurrencyRewardEntry] = []
) -> void:
	_items = items.duplicate()
	_characters = _filter_valid_characters(characters)
	_currency_rewards = _filter_valid_currency_rewards(currency_rewards)
	_slot_count = maxi(0, slot_count)
	var selection_pruned: bool = _prune_selected_keys()
	_apply_data()
	if _selection_mode and selection_pruned:
		selection_changed.emit(get_selected_stacks())


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var typed_items: Array[ItemStack] = _to_item_stack_array(dict.get("items", []))
		var typed_chars: Array[Character] = _to_character_array(dict.get("characters", []))
		var typed_currency: Array[CurrencyRewardEntry] = _to_currency_reward_array(dict.get("currency_rewards", []))
		init(typed_items, int(dict.get("slot_count", 0)), typed_chars, typed_currency)
	elif data is Array:
		init(_to_item_stack_array(data))


func set_slot_alignment(alignment: FlowContainer.AlignmentMode) -> void:
	_slot_alignment = alignment
	if is_node_ready() and _slot_container != null:
		_slot_container.alignment = _slot_alignment


func set_slot_size(slot_size: Vector2) -> void:
	_slot_size = slot_size
	if is_node_ready():
		for slot: SlotButtonView in _slots:
			if slot != null and is_instance_valid(slot):
				_apply_slot_size(slot)


func get_slot_size() -> Vector2:
	return _slot_size


func get_slots() -> Array[SlotButtonView]:
	return _slots.duplicate()


func set_selection_mode(enabled: bool, eligibility_predicate: Callable = Callable()) -> void:
	_selection_mode = enabled
	if _selection_mode:
		_selection_predicate = eligibility_predicate
		_prune_selected_keys()
	else:
		_selection_predicate = Callable()
		_selected_keys.clear()
	_refresh_slot_selection_visuals()
	selection_changed.emit(get_selected_stacks())


func is_selection_mode() -> bool:
	return _selection_mode


func is_stack_eligible(stack: ItemStack) -> bool:
	if stack == null or stack.item == null:
		return false
	if _selection_predicate.is_valid():
		return bool(_selection_predicate.call(stack))
	return true


func is_stack_selected(stack: ItemStack) -> bool:
	if not _selection_mode or stack == null or not is_stack_eligible(stack):
		return false
	return _selected_keys.has(_stack_key(stack))


func get_selected_stacks() -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if not _selection_mode:
		return out
	for stack: ItemStack in _items:
		if is_stack_selected(stack):
			out.append(stack)
	return out


func get_eligible_stacks() -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	for stack: ItemStack in _items:
		if is_stack_eligible(stack):
			out.append(stack)
	return out


func toggle_stack_selection(stack: ItemStack, emit_change: bool = true) -> void:
	if not _selection_mode or stack == null or not is_stack_eligible(stack):
		return
	var key: String = _stack_key(stack)
	if _selected_keys.has(key):
		_selected_keys.erase(key)
	else:
		_selected_keys[key] = true
	_refresh_slot_selection_visuals()
	if emit_change:
		selection_changed.emit(get_selected_stacks())


func set_selected_stacks(stacks: Array[ItemStack], emit_change: bool = true) -> void:
	if not _selection_mode:
		return
	var allowed_keys: Dictionary = {}
	for item_stack: ItemStack in _items:
		if item_stack != null and is_stack_eligible(item_stack):
			allowed_keys[_stack_key(item_stack)] = true
	_selected_keys.clear()
	for stack: ItemStack in stacks:
		if stack == null:
			continue
		var key: String = _stack_key(stack)
		if allowed_keys.has(key):
			_selected_keys[key] = true
	_refresh_slot_selection_visuals()
	if emit_change:
		selection_changed.emit(get_selected_stacks())


func select_matching(
	predicate: Callable,
	replace_existing: bool = true,
	emit_change: bool = true
) -> void:
	if not _selection_mode:
		return
	if replace_existing:
		_selected_keys.clear()
	for stack: ItemStack in _items:
		if not is_stack_eligible(stack):
			continue
		var matches: bool = true if not predicate.is_valid() else bool(predicate.call(stack))
		if matches:
			_selected_keys[_stack_key(stack)] = true
	_refresh_slot_selection_visuals()
	if emit_change:
		selection_changed.emit(get_selected_stacks())


func clear_selection(emit_change: bool = true) -> void:
	if _selected_keys.is_empty():
		if emit_change:
			selection_changed.emit(get_selected_stacks())
		return
	_selected_keys.clear()
	_refresh_slot_selection_visuals()
	if emit_change:
		selection_changed.emit(get_selected_stacks())


func _ready() -> void:
	if _slot_container != null:
		_slot_container.alignment = _slot_alignment
	_apply_data()


func _exit_tree() -> void:
	_disconnect_slot_callbacks()


func _apply_data() -> void:
	if not is_node_ready():
		return

	_clear_slots()
	var currency_count: int = _currency_rewards.size()
	var items_end: int = currency_count + _items.size()
	var total_entries: int = items_end + _characters.size()
	var count: int = total_entries if _slot_count <= 0 else _slot_count
	for i: int in range(count):
		var slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		_apply_slot_size(slot)
		_slot_container.add_child(slot)
		_slots.append(slot)
		var cb: Callable = _on_slot_pressed.bind(slot)
		slot.pressed.connect(cb)
		_slot_callbacks.append({"slot": slot, "cb": cb})
		if i < currency_count:
			slot.init_currency_reward(_currency_rewards[i])
		elif i < items_end:
			slot.init(_items[i - currency_count])
		elif i < total_entries:
			slot.init_character(_characters[i - items_end])
		else:
			slot.init(null)
		var slot_data: ItemStack = slot.get_data()
		slot.set_selection_state(
			_selection_mode,
			is_stack_selected(slot_data),
			is_stack_eligible(slot_data)
		)


func _apply_slot_size(slot: SlotButtonView) -> void:
	if _slot_size.x <= 0.0 or _slot_size.y <= 0.0:
		return
	slot.custom_minimum_size = _slot_size
	if _slot_size.x <= 124.0:
		var qty_label: Label = slot.get_node_or_null("%QuantityLabel") as Label
		if qty_label != null:
			qty_label.add_theme_font_size_override(&"font_size", 40)


func _clear_slots() -> void:
	_disconnect_slot_callbacks()
	_slots.clear()
	for child: Node in _slot_container.get_children():
		_slot_container.remove_child(child)
		child.queue_free()


func _disconnect_slot_callbacks() -> void:
	for entry: Dictionary in _slot_callbacks:
		var slot: SlotButtonView = entry["slot"] as SlotButtonView
		var cb: Callable = entry["cb"] as Callable
		if slot != null and is_instance_valid(slot) and slot.pressed.is_connected(cb):
			slot.pressed.disconnect(cb)
	_slot_callbacks.clear()


func _on_slot_pressed(slot: SlotButtonView) -> void:
	if slot == null:
		return
	var cur_entry: CurrencyRewardEntry = slot.get_currency_reward()
	if cur_entry != null:
		if not _selection_mode:
			currency_reward_clicked.emit(cur_entry)
		return
	var ch: Character = slot.get_character()
	if ch != null:
		if not _selection_mode:
			character_clicked.emit(ch)
		return
	if slot.get_data() == null:
		return
	var stack: ItemStack = slot.get_data()
	if _selection_mode:
		if is_stack_eligible(stack):
			toggle_stack_selection(stack, true)
		return
	item_stack_clicked.emit(stack)


func _refresh_slot_selection_visuals() -> void:
	if not is_node_ready():
		return
	for slot: SlotButtonView in _slots:
		if slot == null or not is_instance_valid(slot):
			continue
		var stack: ItemStack = slot.get_data()
		slot.set_selection_state(
			_selection_mode,
			is_stack_selected(stack),
			is_stack_eligible(stack)
		)


func _prune_selected_keys() -> bool:
	if _selected_keys.is_empty():
		return false
	var valid_keys: Dictionary = {}
	for stack: ItemStack in _items:
		if stack != null and is_stack_eligible(stack):
			valid_keys[_stack_key(stack)] = true
	var removed_any: bool = false
	for raw_key: Variant in _selected_keys.keys():
		var key: String = str(raw_key)
		if not valid_keys.has(key):
			_selected_keys.erase(key)
			removed_any = true
	return removed_any


func _stack_key(stack: ItemStack) -> String:
	if stack == null:
		return ""
	if not stack.id.is_empty():
		return stack.id
	if stack.item != null and not stack.item.id.is_empty():
		return stack.item.id
	return str(stack.get_instance_id())


func _to_item_stack_array(raw: Variant) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is ItemStack:
				out.append(entry as ItemStack)
	return out


func _filter_valid_characters(chars: Array[Character]) -> Array[Character]:
	var out: Array[Character] = []
	for entry: Character in chars:
		if entry != null:
			out.append(entry)
	return out


func _to_character_array(raw: Variant) -> Array[Character]:
	var out: Array[Character] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Character:
				out.append(entry as Character)
	return out


func _filter_valid_currency_rewards(entries: Array[CurrencyRewardEntry]) -> Array[CurrencyRewardEntry]:
	var out: Array[CurrencyRewardEntry] = []
	for entry: CurrencyRewardEntry in entries:
		if entry != null and entry.amount > 0:
			out.append(entry)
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
