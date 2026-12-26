class_name PassiveDetailDialogView
extends PanelContainer

## Dialog displaying a passive ability or stat bonus node's details, plus optional Unequip/Replace
## or Skill Tree unlock actions.

@onready var _passive_icon: TextureRect = %PassiveIcon
@onready var _type_label: Label = %TypeLabel
@onready var _name_label: Label = %PassiveNameLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _description_separator: HSeparator = %DescriptionSeparator
@onready var _description_label: Label = %DescriptionLabel
@onready var _slot_action_row: HBoxContainer = %SlotActionRow
@onready var _unequip_button: Button = %UnequipButton
@onready var _replace_button: Button = %ReplaceButton
@onready var _skill_tree_section: VBoxContainer = %SkillTreeSection
@onready var _skill_tree_status_label: Label = %SkillTreeStatusLabel
@onready var _skill_tree_unlock_button: Button = %SkillTreeUnlockButton

var _passive: PassiveDefinition = null
var _stat_bonus_node: SkillTreeNodeDefinition = null
var _on_unequip: Callable = Callable()
var _on_replace: Callable = Callable()
var _can_replace: bool = false
var _show_actions: bool = false
var _owner_character: Character = null
var _skill_tree: SkillTreeDefinition = null
var _skill_tree_node: SkillTreeNodeDefinition = null
var _on_skill_tree_unlock: Callable = Callable()


func init(passive: PassiveDefinition, owner: Character = null) -> void:
	_passive = passive
	_stat_bonus_node = null
	if owner != null:
		_disconnect_owner_signals()
		_owner_character = owner
		_connect_owner_signals()
	_apply_data()


func init_stat_bonus(node: SkillTreeNodeDefinition) -> void:
	_passive = null
	_stat_bonus_node = node
	_apply_data()


func configure_slot_actions(on_unequip: Callable, on_replace: Callable, can_replace: bool) -> void:
	_on_unequip = on_unequip
	_on_replace = on_replace
	_can_replace = can_replace
	_show_actions = true
	if is_node_ready():
		_apply_data()


func configure_skill_tree_node(
	character: Character,
	tree: SkillTreeDefinition,
	node: SkillTreeNodeDefinition,
	on_unlock: Callable = Callable()
) -> void:
	_disconnect_owner_signals()
	_owner_character = character
	_skill_tree = tree
	_skill_tree_node = node
	_on_skill_tree_unlock = on_unlock
	_connect_owner_signals()
	if is_node_ready():
		_apply_data()


func get_unequip_button() -> Button:
	return _unequip_button


func get_replace_button() -> Button:
	return _replace_button


func get_skill_tree_unlock_button() -> Button:
	return _skill_tree_unlock_button


func get_skill_tree_status_label() -> Label:
	return _skill_tree_status_label


func get_skill_tree_section() -> Control:
	return _skill_tree_section


func get_name_label() -> Label:
	return _name_label


func get_stats_label() -> Label:
	return _stats_label


func _ready() -> void:
	ButtonFeedback.attach(_unequip_button, "ui_click", HapticsService.Preset.WARNING)
	ButtonFeedback.attach(_replace_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_skill_tree_unlock_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _unequip_button.pressed.is_connected(_on_unequip_pressed):
		_unequip_button.pressed.connect(_on_unequip_pressed)
	if not _replace_button.pressed.is_connected(_on_replace_pressed):
		_replace_button.pressed.connect(_on_replace_pressed)
	if not _skill_tree_unlock_button.pressed.is_connected(_on_skill_tree_unlock_pressed):
		_skill_tree_unlock_button.pressed.connect(_on_skill_tree_unlock_pressed)
	_apply_data()


func _exit_tree() -> void:
	_disconnect_owner_signals()
	if _unequip_button != null and is_instance_valid(_unequip_button) and _unequip_button.pressed.is_connected(_on_unequip_pressed):
		_unequip_button.pressed.disconnect(_on_unequip_pressed)
	if _replace_button != null and is_instance_valid(_replace_button) and _replace_button.pressed.is_connected(_on_replace_pressed):
		_replace_button.pressed.disconnect(_on_replace_pressed)
	if _skill_tree_unlock_button != null and is_instance_valid(_skill_tree_unlock_button) and _skill_tree_unlock_button.pressed.is_connected(_on_skill_tree_unlock_pressed):
		_skill_tree_unlock_button.pressed.disconnect(_on_skill_tree_unlock_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_unequip_button.text = tr("BTN_DEQUIP")
	_replace_button.text = tr("BTN_REPLACE")
	_slot_action_row.visible = _show_actions
	_replace_button.disabled = not _can_replace

	if _passive != null:
		_type_label.text = tr("SKILLTREE_TYPE_PASSIVE")
		_passive_icon.texture = _passive.get_icon_texture()
		_name_label.text = _passive.get_localized_name()
		var summary: String = _passive.format_stat_bonuses_summary(_owner_character)
		_stats_label.text = summary
		_stats_label.visible = not summary.is_empty()
		var desc_text: String = _passive.get_localized_description()
		_description_label.text = desc_text
		var has_desc: bool = not desc_text.is_empty()
		_description_separator.visible = has_desc
		_description_label.visible = has_desc
	elif _stat_bonus_node != null:
		_type_label.text = tr("SKILLTREE_TYPE_STAT")
		_passive_icon.texture = _stat_bonus_node.get_icon_texture()
		_name_label.text = _stat_bonus_node.get_localized_title()
		var summary: String = _stat_bonus_node.format_stat_bonuses_summary()
		_stats_label.text = summary
		_stats_label.visible = not summary.is_empty()
		var desc_text: String = (
			str(TranslationServer.translate(_stat_bonus_node.description_key))
			if not _stat_bonus_node.description_key.is_empty()
			else ""
		)
		_description_label.text = desc_text
		var has_desc: bool = not desc_text.is_empty()
		_description_separator.visible = has_desc
		_description_label.visible = has_desc
	else:
		_type_label.text = tr("SKILLTREE_TYPE_PASSIVE")
		_passive_icon.texture = null
		_name_label.text = ""
		_stats_label.text = ""
		_stats_label.visible = false
		_description_label.text = ""
		_description_separator.visible = false
		_description_label.visible = false

	_apply_skill_tree_ui()


func _apply_skill_tree_ui() -> void:
	var show_tree: bool = (_skill_tree_node != null and _owner_character != null)
	_skill_tree_section.visible = show_tree
	if not show_tree:
		return

	var state_info: Dictionary = SkillTreeService.get_node_state(_owner_character, _skill_tree_node)
	var n_state: int = int(state_info["state"])
	_skill_tree_status_label.text = str(state_info["reason_text"])
	match n_state:
		SkillTreeService.NodeState.UNLOCKED:
			_skill_tree_status_label.add_theme_color_override(&"font_color", Color(0.98, 0.84, 0.38, 1.0))
			_skill_tree_unlock_button.text = tr("SKILLTREE_STATE_UNLOCKED")
		SkillTreeService.NodeState.AVAILABLE:
			_skill_tree_status_label.add_theme_color_override(&"font_color", Color(0.46, 0.92, 0.58, 1.0))
			_skill_tree_unlock_button.text = tr("SKILLTREE_UNLOCK_BTN")
		SkillTreeService.NodeState.EXCLUDED:
			_skill_tree_status_label.add_theme_color_override(&"font_color", Color(0.95, 0.50, 0.46, 1.0))
			_skill_tree_unlock_button.text = tr("SKILLTREE_STATE_EXCLUDED")
		_:
			_skill_tree_status_label.add_theme_color_override(&"font_color", Color(0.84, 0.72, 0.56, 1.0))
			_skill_tree_unlock_button.text = tr("SKILLTREE_UNLOCK_BTN")
	_skill_tree_unlock_button.disabled = not bool(state_info["can_unlock"])


func _connect_owner_signals() -> void:
	if _owner_character != null and not _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.connect(_on_owner_changed)


func _disconnect_owner_signals() -> void:
	if _owner_character != null and is_instance_valid(_owner_character) and _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.disconnect(_on_owner_changed)


func _on_owner_changed() -> void:
	_apply_data()


func _on_unequip_pressed() -> void:
	if _on_unequip.is_valid():
		_on_unequip.call()


func _on_replace_pressed() -> void:
	if _on_replace.is_valid():
		_on_replace.call()


func _on_skill_tree_unlock_pressed() -> void:
	if _on_skill_tree_unlock.is_valid():
		_on_skill_tree_unlock.call()
