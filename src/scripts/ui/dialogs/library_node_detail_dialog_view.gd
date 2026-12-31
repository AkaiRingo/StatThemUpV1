class_name LibraryNodeDetailDialogView
extends PanelContainer

## Stacked detail dialog for a single Library research node showing costs, materials,
## timer duration / remaining countdown, and Unlock / Start / Claim / Cancel actions.

signal unlock_requested(node_id: String)
signal claim_requested(node_id: String, slot_index: int)
signal cancel_requested(node_id: String, slot_index: int)

@onready var _icon_rect: TextureRect = %IconRect
@onready var _type_label: Label = %TypeLabel
@onready var _name_label: Label = %NameLabel
@onready var _description_label: RichTextLabel = %DescriptionLabel
@onready var _duration_label: Label = %DurationLabel
@onready var _materials_section: VBoxContainer = %MaterialsSection
@onready var _materials_header_label: Label = %MaterialsHeaderLabel
@onready var _materials_list: VBoxContainer = %MaterialsList
@onready var _status_label: Label = %StatusLabel
@onready var _error_label: RichTextLabel = %ErrorLabel
@onready var _cancel_button: Button = %CancelButton
@onready var _unlock_button: AurumButton = %UnlockButton

var _node: LibraryResearchNodeDefinition = null
var _state_info: Dictionary = {}


func init(node: LibraryResearchNodeDefinition, state_info: Dictionary) -> void:
	_node = node
	_state_info = state_info.duplicate(true)
	if is_node_ready():
		_apply_data()


func get_node_definition() -> LibraryResearchNodeDefinition:
	return _node


func get_unlock_button() -> AurumButton:
	return _unlock_button


func get_cancel_button() -> Button:
	return _cancel_button


func _ready() -> void:
	ButtonFeedback.attach(_unlock_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_cancel_button, "ui_click", HapticsService.Preset.TAP)
	if not _unlock_button.pressed.is_connected(_on_unlock_pressed):
		_unlock_button.pressed.connect(_on_unlock_pressed)
	if not _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.connect(_on_cancel_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _unlock_button != null and is_instance_valid(_unlock_button) and _unlock_button.pressed.is_connected(_on_unlock_pressed):
		_unlock_button.pressed.disconnect(_on_unlock_pressed)
	if _cancel_button != null and is_instance_valid(_cancel_button) and _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.disconnect(_on_cancel_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready() or _node == null:
		return
	var n_state: int = int(_state_info.get("state", LibraryResearchService.NodeState.LOCKED))
	var is_completed: bool = bool(_state_info.get("is_completed", _state_info.get("is_unlocked", false)))
	var is_in_progress: bool = bool(_state_info.get("is_in_progress", false))
	var is_ready: bool = bool(_state_info.get("is_ready_to_claim", false))
	var has_enough_aurum: bool = bool(_state_info.get("has_enough_aurum", false))
	var can_start: bool = bool(_state_info.get("can_start", _state_info.get("can_unlock", false)))
	var aurum_cost: int = int(_state_info.get("aurum_cost", 0))
	var remaining_sec: int = maxi(0, int(_state_info.get("remaining_seconds", _node.duration_seconds)))
	var err_msg: String = str(_state_info.get("error_message", ""))

	_type_label.text = tr("LIBRARY_TAB_RESEARCH")
	_icon_rect.texture = _node.get_icon_texture()
	_name_label.text = _node.get_localized_name()
	AurumTextFormatter.apply_to_rich_text(_description_label, _node.get_localized_description())

	if is_in_progress:
		_duration_label.visible = true
		_duration_label.text = tr("LIBRARY_RESEARCH_REMAINING_FMT") % LibraryResearchNodeDefinition.format_duration(remaining_sec)
	elif not _node.is_instant() and not is_completed and not is_ready:
		_duration_label.visible = true
		_duration_label.text = tr("LIBRARY_RESEARCH_DURATION_FMT") % LibraryResearchNodeDefinition.format_duration(_node.duration_seconds)
	else:
		_duration_label.visible = false

	_rebuild_materials_list(is_completed or is_in_progress or is_ready)

	if is_completed:
		_status_label.text = tr("LIBRARY_NODE_UNLOCKED_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.46, 0.92, 0.58, 1.0))
	elif is_ready:
		_status_label.text = tr("LIBRARY_RESEARCH_READY_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.42, 0.96, 0.56, 1.0))
	elif is_in_progress:
		_status_label.text = tr("LIBRARY_RESEARCH_IN_PROGRESS_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.98, 0.78, 0.34, 1.0))
	elif n_state == LibraryResearchService.NodeState.AVAILABLE:
		_status_label.text = tr("LIBRARY_NODE_AVAILABLE_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.42, 0.84, 1.0, 1.0))
	else:
		_status_label.text = tr("LIBRARY_NODE_LOCKED_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.68, 0.72, 0.80, 1.0))

	_error_label.visible = (not is_completed and not is_in_progress and not is_ready and not err_msg.is_empty())
	AurumTextFormatter.apply_to_rich_text(_error_label, err_msg)

	_cancel_button.text = tr("LIBRARY_RESEARCH_CANCEL_BTN")
	_cancel_button.visible = is_in_progress

	if is_completed:
		_unlock_button.configure(tr("LIBRARY_NODE_UNLOCKED_TAG"), 0, false)
		_unlock_button.disabled = true
	elif is_ready:
		_unlock_button.configure(tr("LIBRARY_RESEARCH_CLAIM_BTN"), 0, false)
		_unlock_button.disabled = false
	elif is_in_progress:
		_unlock_button.configure(tr("LIBRARY_RESEARCH_IN_PROGRESS_TAG"), 0, false)
		_unlock_button.disabled = true
	else:
		var action_key: String = "LIBRARY_NODE_UNLOCK_BTN" if _node.is_instant() else "LIBRARY_RESEARCH_START_BTN"
		_unlock_button.configure(tr(action_key), aurum_cost, not has_enough_aurum)
		_unlock_button.disabled = not can_start


func _rebuild_materials_list(hide_section: bool) -> void:
	for child: Node in _materials_list.get_children():
		_materials_list.remove_child(child)
		child.queue_free()
	var raw_mats: Variant = _state_info.get("material_statuses", [])
	var mat_list: Array = raw_mats as Array if raw_mats is Array else []
	if hide_section or mat_list.is_empty():
		_materials_section.visible = false
		return

	_materials_section.visible = true
	_materials_header_label.text = tr("LIBRARY_RESEARCH_MATERIALS_HEADER")
	for raw_entry: Variant in mat_list:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var def: ItemDefinition = entry.get("definition", null) as ItemDefinition
		var item_id: String = str(entry.get("item_id", ""))
		var rarity_val: ItemEnums.RarityType = int(entry.get("rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
		var req_qty: int = int(entry.get("required", 0))
		var owned_qty: int = int(entry.get("owned", 0))
		var satisfied: bool = bool(entry.get("satisfied", owned_qty >= req_qty))

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.texture = def.get_thumbnail() if def != null else null
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.custom_minimum_size = Vector2(36.0, 36.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon_rect)

		var name_lbl: Label = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.text = def.get_localized_name() if def != null else item_id
		name_lbl.add_theme_color_override(&"font_color", RarityColorMapper.map_type(rarity_val, 1.0))
		row.add_child(name_lbl)

		var count_lbl: Label = Label.new()
		count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_lbl.text = "%d / %d" % [owned_qty, req_qty]
		count_lbl.add_theme_color_override(
			&"font_color",
			Color(0.46, 0.92, 0.58, 1.0) if satisfied else Color(0.95, 0.48, 0.44, 1.0)
		)
		row.add_child(count_lbl)

		_materials_list.add_child(row)


func _on_unlock_pressed() -> void:
	if _node == null:
		return
	var is_ready: bool = bool(_state_info.get("is_ready_to_claim", false))
	if is_ready:
		claim_requested.emit(_node.id, int(_state_info.get("slot_index", -1)))
		return
	unlock_requested.emit(_node.id)


func _on_cancel_pressed() -> void:
	if _node == null:
		return
	cancel_requested.emit(_node.id, int(_state_info.get("slot_index", -1)))
