class_name ItemStackGridView
extends VBoxContainer

## Scrollable HFlowContainer grid of SlotButtonView tiles emitting item_stack_clicked on tap.

signal item_stack_clicked(stack: ItemStack)

const SLOT_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/slot_button_view.tscn")

@onready var _slot_container: HFlowContainer = %SlotContainer

var _items: Array[ItemStack] = []
var _slot_count: int = 0
var _slot_alignment: FlowContainer.AlignmentMode = FlowContainer.ALIGNMENT_BEGIN
var _slots: Array[SlotButtonView] = []
var _slot_callbacks: Array[Dictionary] = []


func init(items: Array[ItemStack], slot_count: int = 0) -> void:
	_items = items.duplicate()
	_slot_count = maxi(0, slot_count)
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var typed_items: Array[ItemStack] = _to_item_stack_array(dict.get("items", []))
		init(typed_items, int(dict.get("slot_count", 0)))
	elif data is Array:
		init(_to_item_stack_array(data))


func set_slot_alignment(alignment: FlowContainer.AlignmentMode) -> void:
	_slot_alignment = alignment
	if is_node_ready() and _slot_container != null:
		_slot_container.alignment = _slot_alignment


func get_slots() -> Array[SlotButtonView]:
	return _slots.duplicate()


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
	var count: int = _items.size() if _slot_count <= 0 else _slot_count
	for i: int in range(count):
		var slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		_slot_container.add_child(slot)
		_slots.append(slot)
		var cb: Callable = _on_slot_pressed.bind(slot)
		slot.pressed.connect(cb)
		_slot_callbacks.append({"slot": slot, "cb": cb})
		if i < _items.size():
			slot.init(_items[i])
		else:
			slot.init(null)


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
	if slot != null and slot.get_data() != null:
		item_stack_clicked.emit(slot.get_data())


func _to_item_stack_array(raw: Variant) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is ItemStack:
				out.append(entry as ItemStack)
	return out
