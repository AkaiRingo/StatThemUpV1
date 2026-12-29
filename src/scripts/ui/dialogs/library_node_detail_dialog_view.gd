class_name LibraryNodeDetailDialogView
extends PanelContainer

## Stacked detail dialog for a single Library research node, matching PassiveDetailDialogView styling.

signal unlock_requested(node_id: String)

@onready var _icon_rect: TextureRect = %IconRect
@onready var _type_label: Label = %TypeLabel
@onready var _name_label: Label = %NameLabel
@onready var _description_label: Label = %DescriptionLabel
@onready var _status_label: Label = %StatusLabel
@onready var _error_label: Label = %ErrorLabel
@onready var _unlock_button: AurumButton = %UnlockButton

var _node: LibraryNodeDefinition = null
var _state_info: Dictionary = {}


func init(node: LibraryNodeDefinition, state_info: Dictionary) -> void:
	_node = node
	_state_info = state_info.duplicate(true)
	if is_node_ready():
		_apply_data()


func get_node_definition() -> LibraryNodeDefinition:
	return _node


func get_unlock_button() -> AurumButton:
	return _unlock_button


func _ready() -> void:
	ButtonFeedback.attach(_unlock_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _unlock_button.pressed.is_connected(_on_unlock_pressed):
		_unlock_button.pressed.connect(_on_unlock_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _unlock_button != null and is_instance_valid(_unlock_button) and _unlock_button.pressed.is_connected(_on_unlock_pressed):
		_unlock_button.pressed.disconnect(_on_unlock_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready() or _node == null:
		return
	var n_state: int = int(_state_info.get("state", LibraryFeatureService.NodeState.LOCKED))
	var is_unlocked: bool = bool(_state_info.get("is_unlocked", false))
	var has_enough_aurum: bool = bool(_state_info.get("has_enough_aurum", false))
	var can_unlock: bool = bool(_state_info.get("can_unlock", false))
	var aurum_cost: int = int(_state_info.get("aurum_cost", 0))
	var err_msg: String = str(_state_info.get("error_message", ""))

	_type_label.text = tr("LIBRARY_TAB_RESEARCH")
	_icon_rect.texture = _node.get_icon_texture()
	_name_label.text = _node.get_localized_name()
	_description_label.text = _node.get_localized_description()

	if is_unlocked:
		_status_label.text = tr("LIBRARY_NODE_UNLOCKED_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.46, 0.92, 0.58, 1.0))
	elif n_state == LibraryFeatureService.NodeState.AVAILABLE:
		_status_label.text = tr("LIBRARY_NODE_AVAILABLE_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.42, 0.84, 1.0, 1.0))
	else:
		_status_label.text = tr("LIBRARY_NODE_LOCKED_TAG")
		_status_label.add_theme_color_override(&"font_color", Color(0.68, 0.72, 0.80, 1.0))

	_error_label.visible = (not is_unlocked and not err_msg.is_empty())
	_error_label.text = err_msg

	if is_unlocked:
		_unlock_button.configure(tr("LIBRARY_NODE_UNLOCKED_TAG"), 0, false)
		_unlock_button.disabled = true
	else:
		_unlock_button.configure(tr("LIBRARY_NODE_UNLOCK_BTN"), aurum_cost, not has_enough_aurum)
		_unlock_button.disabled = not can_unlock


func _on_unlock_pressed() -> void:
	if _node == null:
		return
	unlock_requested.emit(_node.id)
