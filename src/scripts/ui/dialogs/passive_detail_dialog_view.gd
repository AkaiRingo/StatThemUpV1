class_name PassiveDetailDialogView
extends PanelContainer

## Dialog displaying a passive ability's stats, description, and optional Unequip/Replace actions.

@onready var _passive_icon: TextureRect = %PassiveIcon
@onready var _type_label: Label = %TypeLabel
@onready var _name_label: Label = %PassiveNameLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _description_label: Label = %DescriptionLabel
@onready var _slot_action_row: HBoxContainer = %SlotActionRow
@onready var _unequip_button: Button = %UnequipButton
@onready var _replace_button: Button = %ReplaceButton

var _passive: PassiveDefinition = null
var _on_unequip: Callable = Callable()
var _on_replace: Callable = Callable()
var _can_replace: bool = false
var _show_actions: bool = false


func init(passive: PassiveDefinition) -> void:
	_passive = passive
	_apply_data()


func configure_slot_actions(on_unequip: Callable, on_replace: Callable, can_replace: bool) -> void:
	_on_unequip = on_unequip
	_on_replace = on_replace
	_can_replace = can_replace
	_show_actions = true
	if is_node_ready():
		_apply_data()


func get_unequip_button() -> Button:
	return _unequip_button


func get_replace_button() -> Button:
	return _replace_button


func _ready() -> void:
	ButtonFeedback.attach(_unequip_button, "ui_click", HapticsService.Preset.WARNING)
	ButtonFeedback.attach(_replace_button, "ui_click", HapticsService.Preset.TAP)
	if not _unequip_button.pressed.is_connected(_on_unequip_pressed):
		_unequip_button.pressed.connect(_on_unequip_pressed)
	if not _replace_button.pressed.is_connected(_on_replace_pressed):
		_replace_button.pressed.connect(_on_replace_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _unequip_button != null and is_instance_valid(_unequip_button) and _unequip_button.pressed.is_connected(_on_unequip_pressed):
		_unequip_button.pressed.disconnect(_on_unequip_pressed)
	if _replace_button != null and is_instance_valid(_replace_button) and _replace_button.pressed.is_connected(_on_replace_pressed):
		_replace_button.pressed.disconnect(_on_replace_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_type_label.text = tr("SKILLTREE_TYPE_PASSIVE")
	_unequip_button.text = tr("BTN_DEQUIP")
	_replace_button.text = tr("BTN_REPLACE")
	_slot_action_row.visible = _show_actions
	_replace_button.disabled = not _can_replace
	if _passive == null:
		_passive_icon.texture = null
		_name_label.text = ""
		_stats_label.text = ""
		_stats_label.visible = false
		_description_label.text = ""
		return
	_passive_icon.texture = _passive.get_icon_texture()
	_name_label.text = _passive.get_localized_name()
	var summary: String = _passive.format_stat_bonuses_summary()
	_stats_label.text = summary
	_stats_label.visible = not summary.is_empty()
	_description_label.text = _passive.get_localized_description()


func _on_unequip_pressed() -> void:
	if _on_unequip.is_valid():
		_on_unequip.call()


func _on_replace_pressed() -> void:
	if _on_replace.is_valid():
		_on_replace.call()
