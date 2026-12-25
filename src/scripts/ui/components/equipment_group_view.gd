class_name EquipmentGroupView
extends GridContainer

## Displays all 9 canonical EquipmentSlot tiles as interactive SlotButtonView buttons synced with EquipmentGroup.

signal equipment_slot_clicked(slot: ItemEnums.EquipmentSlot, stack: EquipmentStack)

const SLOT_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/slot_button_view.tscn")

const DISPLAYED_SLOTS: Array[ItemEnums.EquipmentSlot] = [
	ItemEnums.EquipmentSlot.HEAD,
	ItemEnums.EquipmentSlot.CHEST,
	ItemEnums.EquipmentSlot.LEGS,
	ItemEnums.EquipmentSlot.MAIN_HAND,
	ItemEnums.EquipmentSlot.HANDS,
	ItemEnums.EquipmentSlot.OFF_HAND,
	ItemEnums.EquipmentSlot.RING_LEFT,
	ItemEnums.EquipmentSlot.NECKLACE,
	ItemEnums.EquipmentSlot.RING_RIGHT,
]

var _data: EquipmentGroup = null
var _slot_buttons: Dictionary = {} # EquipmentSlot -> SlotButtonView
var _slot_callbacks: Array[Dictionary] = []
var _empty_slot_hint_counts: Dictionary = {} # ItemEnums.EquipmentSlot -> int


func init(data: EquipmentGroup) -> void:
	_disconnect_group_signals()
	_data = data
	_connect_group_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as EquipmentGroup if data is EquipmentGroup else null)


func get_slot_button(slot: ItemEnums.EquipmentSlot) -> SlotButtonView:
	return _slot_buttons.get(slot, null) as SlotButtonView


func set_empty_slot_hints(available_counts_by_slot: Dictionary) -> void:
	_empty_slot_hint_counts = available_counts_by_slot.duplicate()
	_apply_empty_slot_hints()


func get_hinted_empty_slots() -> Array[ItemEnums.EquipmentSlot]:
	var out: Array[ItemEnums.EquipmentSlot] = []
	for slot: ItemEnums.EquipmentSlot in DISPLAYED_SLOTS:
		var btn: SlotButtonView = get_slot_button(slot)
		if btn != null and btn.is_empty_slot_hint_visible():
			out.append(slot)
	return out


func _ready() -> void:
	_apply_data()


func _exit_tree() -> void:
	_disconnect_group_signals()
	_disconnect_slot_callbacks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_slot_tooltips()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_rebuild_slot_views()


func _rebuild_slot_views() -> void:
	_disconnect_slot_callbacks()
	_slot_buttons.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	for slot: ItemEnums.EquipmentSlot in DISPLAYED_SLOTS:
		var eq: Equipment = _data.get_by_slot(slot) if _data != null else null
		var stack: EquipmentStack = EquipmentStack.new(eq) if eq != null else null

		var view: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		view.name = "%sSlotView" % str(ItemEnums.EquipmentSlot.keys()[int(slot)])
		view.custom_minimum_size = Vector2(148.0, 148.0)
		add_child(view)

		var placeholder_path: String = ItemEnums.get_equipment_slot_icon_path(slot)
		var placeholder_tex: Texture2D = null
		if not placeholder_path.is_empty() and ResourceLoader.exists(placeholder_path):
			placeholder_tex = ResourceLoader.load(placeholder_path) as Texture2D
		view.set_placeholder_icon(placeholder_tex)
		view.tooltip_text = tr(ItemEnums.get_slot_key(slot))
		view.init(stack)

		var cb: Callable = _on_slot_pressed.bind(slot, stack)
		view.pressed.connect(cb)
		_slot_callbacks.append({"button": view, "cb": cb})
		_slot_buttons[slot] = view

	_apply_empty_slot_hints()


func _apply_empty_slot_hints() -> void:
	for slot: ItemEnums.EquipmentSlot in DISPLAYED_SLOTS:
		var btn: SlotButtonView = _slot_buttons.get(slot, null) as SlotButtonView
		if btn == null:
			continue
		var is_occupied: bool = (_data != null and _data.get_by_slot(slot) != null)
		var avail_count: int = int(_empty_slot_hint_counts.get(slot, 0))
		btn.set_empty_slot_hint((not is_occupied) and avail_count > 0, avail_count)


func _refresh_slot_tooltips() -> void:
	for raw_slot: Variant in _slot_buttons.keys():
		var slot: ItemEnums.EquipmentSlot = int(raw_slot) as ItemEnums.EquipmentSlot
		var btn: SlotButtonView = _slot_buttons[raw_slot] as SlotButtonView
		if btn != null:
			btn.tooltip_text = tr(ItemEnums.get_slot_key(slot))


func _connect_group_signals() -> void:
	if _data != null and not _data.changed.is_connected(_on_equipment_group_changed):
		_data.changed.connect(_on_equipment_group_changed)


func _disconnect_group_signals() -> void:
	if _data != null and _data.changed.is_connected(_on_equipment_group_changed):
		_data.changed.disconnect(_on_equipment_group_changed)


func _disconnect_slot_callbacks() -> void:
	for entry: Dictionary in _slot_callbacks:
		var btn: SlotButtonView = entry.get("button", null) as SlotButtonView
		var cb: Callable = entry.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_slot_callbacks.clear()


func _on_equipment_group_changed() -> void:
	_rebuild_slot_views()


func _on_slot_pressed(slot: ItemEnums.EquipmentSlot, stack: EquipmentStack) -> void:
	equipment_slot_clicked.emit(slot, stack)
