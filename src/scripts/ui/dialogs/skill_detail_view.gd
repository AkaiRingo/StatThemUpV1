class_name SkillDetailView
extends PanelContainer

## Dialog content showing a skill's icon, metadata, and interactive BBCode description.
## Clicking a status effect keyword opens SkillEffectDetailView as a stacked keep-parent dialog.

const SKILL_EFFECT_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_effect_detail_view.tscn")
const ITEM_STACK_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const ITEM_GRID_SCENE: PackedScene = preload("res://scenes/ui/components/item_grid_view.tscn")
const ACTION_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/item_stack_action_button_view.tscn")
const MASTERY_INVEST_SCENE: PackedScene = preload("res://scenes/ui/dialogs/mastery_invest_dialog_view.tscn")

@onready var _skill_icon: TextureRect = %SkillIcon
@onready var _target_label: Label = %TargetLabel
@onready var _character_name_label: Label = %CharacterNameLabel
@onready var _skill_name_label: Label = %SkillNameLabel
@onready var _mana_label: Label = %ManaLabel
@onready var _cooldown_label: Label = %CooldownLabel
@onready var _skill_level_label: Label = %SkillLevelLabel
@onready var _description_rich_text: RichTextLabel = %DescriptionRichText
@onready var _skill_progress_separator: HSeparator = %SkillProgressSeparator
@onready var _skill_progress_section: VBoxContainer = %SkillProgressSection
@onready var _skill_progress_level_label: Label = %SkillProgressLevelLabel
@onready var _skill_exp_text_label: Label = %SkillExpTextLabel
@onready var _skill_exp_bar: ProgressBar = %SkillExpBar
@onready var _skill_next_level_preview_label: Label = %SkillNextLevelPreviewLabel
@onready var _invest_mastery_button: Button = %InvestMasteryButton
@onready var _rune_slots_section: VBoxContainer = %RuneSlotsSection
@onready var _rune_slots_header_label: Label = %RuneSlotsHeaderLabel
@onready var _rune_slot_nodes: Array[PanelContainer] = [
	%RuneSlot0,
	%RuneSlot1,
	%RuneSlot2,
]
@onready var _slot_action_row: HBoxContainer = %SlotActionRow
@onready var _unequip_skill_button: Button = %UnequipSkillButton
@onready var _replace_skill_button: Button = %ReplaceSkillButton
@onready var _skill_tree_section: VBoxContainer = %SkillTreeSection
@onready var _skill_tree_status_label: Label = %SkillTreeStatusLabel
@onready var _skill_tree_unlock_button: Button = %SkillTreeUnlockButton

var _skill: SkillDefinition = null
var _owner_character: Character = null
var _dialogs_override: DialogService = null
var _inventory_override: Inventory = null
var _toasts_override: ToastService = null
var _registry_override: ItemRegistry = null
var _account_state_override: AccountState = null
var _connected_account_state: AccountState = null
var _rune_controller: CharacterRuneController = CharacterRuneController.new()
var _rune_slot_callbacks: Array[Dictionary] = []
var _slot_actions_visible: bool = false
var _on_unequip_skill: Callable = Callable()
var _on_replace_skill: Callable = Callable()
var _can_replace_skill: bool = false
var _skill_tree: SkillTreeDefinition = null
var _skill_tree_node: SkillTreeNodeDefinition = null
var _on_skill_tree_unlock: Callable = Callable()


func init(skill: SkillDefinition, owner_character: Character = null) -> void:
	_disconnect_owner_signals()
	_skill = skill
	_owner_character = owner_character
	_connect_owner_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is SkillDefinition:
		init(data as SkillDefinition, null)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_skill: Variant = dict.get("skill", null)
		var skill_obj: SkillDefinition = raw_skill as SkillDefinition if raw_skill is SkillDefinition else null
		var raw_char: Variant = dict.get("character", null)
		var char_obj: Character = raw_char as Character if raw_char is Character else null
		init(skill_obj, char_obj)
	else:
		init(null, null)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_services(
	dialogs_svc: DialogService,
	inventory: Inventory = null,
	toasts_svc: ToastService = null,
	registry: ItemRegistry = null,
	account_state: AccountState = null
) -> void:
	_disconnect_account_signals()
	_dialogs_override = dialogs_svc
	_inventory_override = inventory
	_toasts_override = toasts_svc
	_registry_override = registry
	_account_state_override = account_state
	_rune_controller.set_inventory(inventory)
	_rune_controller.set_registry(registry)
	_connect_account_signals()
	if is_node_ready():
		_apply_data()


func get_invest_mastery_button() -> Button:
	return _invest_mastery_button


func configure_slot_actions(on_unequip: Callable, on_replace: Callable, can_replace: bool) -> void:
	_on_unequip_skill = on_unequip
	_on_replace_skill = on_replace
	_can_replace_skill = can_replace
	_slot_actions_visible = true
	if is_node_ready():
		_apply_slot_action_ui()


func get_unequip_skill_button() -> Button:
	return _unequip_skill_button


func get_replace_skill_button() -> Button:
	return _replace_skill_button


func configure_skill_tree_node(
	tree: SkillTreeDefinition,
	node: SkillTreeNodeDefinition,
	on_unlock: Callable = Callable()
) -> void:
	_skill_tree = tree
	_skill_tree_node = node
	_on_skill_tree_unlock = on_unlock
	if is_node_ready():
		_apply_data()


func get_skill_tree_unlock_button() -> Button:
	return _skill_tree_unlock_button


func get_skill_tree_status_label() -> Label:
	return _skill_tree_status_label


func get_skill_tree_section() -> Control:
	return _skill_tree_section


func get_rune_slot_button(slot_index: int) -> Button:
	if slot_index < 0 or slot_index >= _rune_slot_nodes.size():
		return null
	var panel: PanelContainer = _rune_slot_nodes[slot_index]
	return panel.get_node_or_null("SlotButton") as Button if panel != null else null


func tap_rune_slot(slot_index: int) -> void:
	await _on_rune_slot_pressed(slot_index)


func get_skill() -> SkillDefinition:
	return _skill


func get_owner_character() -> Character:
	return _owner_character


func get_description_rich_text() -> RichTextLabel:
	return _description_rich_text


func get_skill_level_label() -> Label:
	return _skill_level_label


func get_skill_exp_bar() -> ProgressBar:
	return _skill_exp_bar


func get_skill_next_level_preview_label() -> Label:
	return _skill_next_level_preview_label


func get_rune_slot_nodes() -> Array[PanelContainer]:
	return _rune_slot_nodes.duplicate()


func open_status_effect(status_id: String) -> DialogView:
	var clean_id: String = status_id.strip_edges()
	if clean_id.is_empty():
		return null
	if StatusEffectDefinition.get_by_id(clean_id) == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	_play_link_feedback()
	var effect_view: SkillEffectDetailView = SKILL_EFFECT_DETAIL_SCENE.instantiate() as SkillEffectDetailView
	effect_view.init(clean_id, _skill, _owner_character)
	return dialogs_svc.open(effect_view, false)


func select_status_effect(status_id: String) -> DialogView:
	return open_status_effect(status_id)


func _ready() -> void:
	if not _description_rich_text.meta_clicked.is_connected(_on_description_meta_clicked):
		_description_rich_text.meta_clicked.connect(_on_description_meta_clicked)
	ButtonFeedback.attach(_invest_mastery_button, "ui_click", HapticsService.Preset.TAP)
	if not _invest_mastery_button.pressed.is_connected(_on_invest_mastery_button_pressed):
		_invest_mastery_button.pressed.connect(_on_invest_mastery_button_pressed)
	ButtonFeedback.attach(_unequip_skill_button, "ui_click", HapticsService.Preset.WARNING)
	ButtonFeedback.attach(_replace_skill_button, "ui_click", HapticsService.Preset.TAP)
	if not _unequip_skill_button.pressed.is_connected(_on_unequip_skill_pressed):
		_unequip_skill_button.pressed.connect(_on_unequip_skill_pressed)
	if not _replace_skill_button.pressed.is_connected(_on_replace_skill_pressed):
		_replace_skill_button.pressed.connect(_on_replace_skill_pressed)
	ButtonFeedback.attach(_skill_tree_unlock_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _skill_tree_unlock_button.pressed.is_connected(_on_skill_tree_unlock_pressed):
		_skill_tree_unlock_button.pressed.connect(_on_skill_tree_unlock_pressed)
	_connect_account_signals()
	_connect_rune_slot_buttons()
	_apply_data()


func _exit_tree() -> void:
	_disconnect_owner_signals()
	_disconnect_account_signals()
	_disconnect_rune_slot_buttons()
	if _unequip_skill_button != null and is_instance_valid(_unequip_skill_button) and _unequip_skill_button.pressed.is_connected(_on_unequip_skill_pressed):
		_unequip_skill_button.pressed.disconnect(_on_unequip_skill_pressed)
	if _replace_skill_button != null and is_instance_valid(_replace_skill_button) and _replace_skill_button.pressed.is_connected(_on_replace_skill_pressed):
		_replace_skill_button.pressed.disconnect(_on_replace_skill_pressed)
	if _skill_tree_unlock_button != null and is_instance_valid(_skill_tree_unlock_button) and _skill_tree_unlock_button.pressed.is_connected(_on_skill_tree_unlock_pressed):
		_skill_tree_unlock_button.pressed.disconnect(_on_skill_tree_unlock_pressed)
	if _invest_mastery_button != null and is_instance_valid(_invest_mastery_button) and _invest_mastery_button.pressed.is_connected(_on_invest_mastery_button_pressed):
		_invest_mastery_button.pressed.disconnect(_on_invest_mastery_button_pressed)
	if _description_rich_text != null and is_instance_valid(_description_rich_text) and _description_rich_text.meta_clicked.is_connected(_on_description_meta_clicked):
		_description_rich_text.meta_clicked.disconnect(_on_description_meta_clicked)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	if _owner_character != null and not _owner_character.display_name.is_empty():
		_character_name_label.text = _owner_character.display_name
		_character_name_label.visible = true
	else:
		_character_name_label.text = ""
		_character_name_label.visible = false

	if _skill == null:
		_skill_icon.texture = null
		_target_label.text = ""
		_skill_name_label.text = ""
		_mana_label.text = ""
		_cooldown_label.text = ""
		_skill_level_label.text = ""
		_skill_level_label.visible = false
		_description_rich_text.text = ""
		_description_rich_text.visible = false
		_skill_progress_separator.visible = false
		_skill_progress_section.visible = false
		_rune_slots_section.visible = false
		_skill_tree_section.visible = false
		return

	var resolved: Dictionary = SkillModifierResolver.resolve_skill(_skill, _owner_character, _resolve_registry())
	var eff_mana: int = int(resolved.get("mana_cost", _skill.mana_cost))
	var eff_cd: int = int(resolved.get("cooldown_turns", _skill.cooldown_turns))

	_skill_icon.texture = _skill.get_icon_texture()
	_skill_name_label.text = _skill.get_localized_name()
	_target_label.text = tr("SKILL_INFO_TARGET_FMT") % CombatEnums.get_target_type_name(_skill.target_type)
	_mana_label.text = tr("SKILL_INFO_MANA_FMT") % eff_mana

	if eff_cd > 0:
		_cooldown_label.text = tr("SKILL_INFO_COOLDOWN_FMT") % SkillDescriptionFormatter.format_turns(eff_cd)
	else:
		_cooldown_label.text = tr("SKILL_INFO_COOLDOWN_NONE")

	var bbcode_desc: String = _skill.get_localized_bbcode_description(_owner_character)
	_description_rich_text.text = bbcode_desc
	_description_rich_text.visible = not bbcode_desc.is_empty()
	_apply_skill_progress_ui()
	_apply_slot_action_ui()
	_apply_skill_tree_ui()


func _apply_slot_action_ui() -> void:
	_slot_action_row.visible = _slot_actions_visible and (_owner_character != null and _skill != null)
	_unequip_skill_button.text = tr("BTN_DEQUIP")
	_replace_skill_button.text = tr("BTN_REPLACE")
	_replace_skill_button.disabled = not _can_replace_skill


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


func _on_skill_tree_unlock_pressed() -> void:
	if _on_skill_tree_unlock.is_valid():
		_on_skill_tree_unlock.call()


func _on_unequip_skill_pressed() -> void:
	if _on_unequip_skill.is_valid():
		_on_unequip_skill.call()


func _on_replace_skill_pressed() -> void:
	if _on_replace_skill.is_valid():
		_on_replace_skill.call()


func _apply_skill_progress_ui() -> void:
	var is_locked_tree_node: bool = (
		_skill_tree_node != null
		and _owner_character != null
		and not _owner_character.is_skill_node_unlocked(_skill_tree_node.id)
	)
	var show_progress: bool = (_owner_character != null and _skill != null and not is_locked_tree_node)
	_skill_level_label.visible = show_progress
	_skill_progress_separator.visible = show_progress
	_skill_progress_section.visible = show_progress
	_rune_slots_section.visible = show_progress
	if not show_progress:
		_skill_level_label.text = ""
		return

	var info: Dictionary = _owner_character.get_skill_progress_info(_skill.id)
	var lvl: int = int(info["level"])
	var max_lvl: int = int(info["max_level"])
	var is_max: bool = bool(info["is_max_level"])
	var cur_in_lvl: int = int(info["current_in_level"])
	var req_for_lvl: int = int(info["required_for_level"])
	var unlocked_slots: int = int(info["unlocked_rune_slots"])

	_skill_level_label.text = tr("SKILL_LEVEL_SHORT_FMT") % lvl
	if is_max:
		_skill_progress_level_label.text = "%s · %s" % [
			tr("SKILL_LEVEL_OF_MAX_FMT") % [lvl, max_lvl],
			tr("SKILL_LEVEL_MAX_TAG"),
		]
		_skill_exp_text_label.text = tr("SKILL_LEVEL_MAX_TAG")
		_skill_exp_bar.max_value = 1.0
		_skill_exp_bar.value = 1.0
	else:
		_skill_progress_level_label.text = tr("SKILL_LEVEL_OF_MAX_FMT") % [lvl, max_lvl]
		_skill_exp_text_label.text = tr("SKILL_EXP_PROGRESS_FMT") % [
			GameConfig.format_number(cur_in_lvl),
			GameConfig.format_number(req_for_lvl),
		]
		_skill_exp_bar.max_value = float(maxi(1, req_for_lvl))
		_skill_exp_bar.value = float(clampi(cur_in_lvl, 0, req_for_lvl))

	var next_preview_text: String = SkillProgression.format_next_level_preview_label(
		_skill,
		_owner_character,
		_resolve_registry()
	)
	if not next_preview_text.is_empty():
		_skill_next_level_preview_label.text = next_preview_text
		_skill_next_level_preview_label.visible = true
	else:
		_skill_next_level_preview_label.text = ""
		_skill_next_level_preview_label.visible = false

	_connect_account_signals()
	var acct: AccountState = _resolve_account_state()
	var can_invest: bool = (not is_max and acct != null and acct.mastery_exp_pool > 0)
	_invest_mastery_button.visible = can_invest
	if can_invest:
		_invest_mastery_button.text = tr("SKILL_INVEST_ESSENCE_BTN_FMT") % acct.format_mastery_exp()

	var runes_feature_unlocked: bool = (acct == null or LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_RUNES))
	if runes_feature_unlocked:
		_rune_slots_header_label.text = tr("SKILL_RUNE_SLOTS_HEADER_FMT") % [unlocked_slots, SkillProgression.MAX_RUNE_SLOTS]
	else:
		_rune_slots_header_label.text = tr("SKILL_RUNES_LOCKED_IN_LIBRARY")
	var empty_pad_style: StyleBoxEmpty = StyleBoxEmpty.new()
	var icon_pad_style: StyleBoxEmpty = StyleBoxEmpty.new()
	icon_pad_style.content_margin_left = 44.0
	icon_pad_style.content_margin_right = 6.0

	for i: int in range(_rune_slot_nodes.size()):
		var slot_panel: PanelContainer = _rune_slot_nodes[i]
		if slot_panel == null:
			continue
		var unlocked: bool = SkillProgression.is_rune_slot_unlocked(lvl, i)
		var rune_entry: Dictionary = _owner_character.get_socketed_rune(_skill.id, i) if unlocked else {}
		var has_rune: bool = not rune_entry.is_empty()

		var slot_style: StyleBoxFlat = StyleBoxFlat.new()
		slot_style.set_corner_radius_all(6)
		slot_style.set_border_width_all(2)
		slot_style.content_margin_left = 8.0
		slot_style.content_margin_right = 8.0
		slot_style.content_margin_top = 4.0
		slot_style.content_margin_bottom = 4.0

		var slot_icon: TextureRect = slot_panel.get_node_or_null("SlotIcon") as TextureRect
		var slot_lbl: Label = slot_panel.get_node_or_null("SlotLabel") as Label
		var slot_btn: Button = slot_panel.get_node_or_null("SlotButton") as Button

		if has_rune:
			var r_def_id: String = str(rune_entry.get("rune_definition_id", ""))
			var r_type: ItemEnums.RarityType = int(rune_entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
			var r_def: RuneDefinition = rune_entry.get("definition", null) as RuneDefinition
			if r_def == null:
				r_def = SkillModifierResolver.resolve_rune_definition(r_def_id, _resolve_registry())
			var r_col: Color = RarityColorMapper.map_type(r_type, 1.0)
			slot_style.bg_color = Color(0.11, 0.14, 0.22, 0.98)
			slot_style.border_color = r_col
			if slot_icon != null:
				slot_icon.texture = r_def.get_thumbnail() if r_def != null else null
				slot_icon.visible = (slot_icon.texture != null)
			if slot_lbl != null:
				slot_lbl.text = r_def.get_localized_short_badge(r_type) if r_def != null else r_def_id
				slot_lbl.add_theme_color_override(&"font_color", r_col)
				slot_lbl.add_theme_stylebox_override(&"normal", icon_pad_style if (slot_icon != null and slot_icon.visible) else empty_pad_style)
			if slot_btn != null:
				slot_btn.disabled = false
				slot_btn.tooltip_text = (
					"%s\n%s" % [r_def.get_localized_name(), r_def.get_localized_effect_summary(r_type)]
					if r_def != null
					else r_def_id
				)
		elif unlocked and runes_feature_unlocked:
			slot_style.bg_color = Color(0.11, 0.16, 0.24, 0.96)
			slot_style.border_color = Color(0.46, 0.78, 0.98, 0.90)
			if slot_icon != null:
				slot_icon.texture = null
				slot_icon.visible = false
			if slot_lbl != null:
				slot_lbl.text = tr("SKILL_RUNE_SLOT_EMPTY")
				slot_lbl.add_theme_color_override(&"font_color", Color(0.76, 0.88, 0.98, 1.0))
				slot_lbl.add_theme_stylebox_override(&"normal", empty_pad_style)
			if slot_btn != null:
				slot_btn.disabled = false
				slot_btn.tooltip_text = tr("SKILL_SELECT_RUNE_TITLE")
		elif unlocked:
			slot_style.bg_color = Color(0.09, 0.10, 0.14, 0.85)
			slot_style.border_color = Color(0.28, 0.30, 0.38, 0.75)
			if slot_icon != null:
				slot_icon.texture = null
				slot_icon.visible = false
			if slot_lbl != null:
				slot_lbl.text = tr("LIBRARY_NODE_LOCKED_TAG")
				slot_lbl.add_theme_color_override(&"font_color", Color(0.58, 0.62, 0.72, 1.0))
				slot_lbl.add_theme_stylebox_override(&"normal", empty_pad_style)
			if slot_btn != null:
				slot_btn.disabled = true
				slot_btn.tooltip_text = tr("SKILL_RUNES_LOCKED_IN_LIBRARY")
		else:
			slot_style.bg_color = Color(0.09, 0.10, 0.14, 0.85)
			slot_style.border_color = Color(0.28, 0.30, 0.38, 0.75)
			if slot_icon != null:
				slot_icon.texture = null
				slot_icon.visible = false
			if slot_lbl != null:
				slot_lbl.text = tr("SKILL_RUNE_SLOT_LOCKED_FMT") % SkillProgression.get_rune_slot_unlock_level(i)
				slot_lbl.add_theme_color_override(&"font_color", Color(0.58, 0.62, 0.72, 1.0))
				slot_lbl.add_theme_stylebox_override(&"normal", empty_pad_style)
			if slot_btn != null:
				slot_btn.disabled = true
				slot_btn.tooltip_text = ""

		slot_panel.add_theme_stylebox_override(&"panel", slot_style)


func _connect_owner_signals() -> void:
	if _owner_character != null and not _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.connect(_on_owner_changed)


func _disconnect_owner_signals() -> void:
	if _owner_character != null and is_instance_valid(_owner_character) and _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.disconnect(_on_owner_changed)


func _on_owner_changed() -> void:
	_apply_data()


func _connect_account_signals() -> void:
	var acct: AccountState = _resolve_account_state()
	if acct == _connected_account_state:
		return
	_disconnect_account_signals()
	_connected_account_state = acct
	if _connected_account_state != null and not _connected_account_state.changed.is_connected(_on_owner_changed):
		_connected_account_state.changed.connect(_on_owner_changed)


func _disconnect_account_signals() -> void:
	if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.changed.is_connected(_on_owner_changed):
		_connected_account_state.changed.disconnect(_on_owner_changed)
	_connected_account_state = null


func _on_invest_mastery_button_pressed() -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	var acct: AccountState = _resolve_account_state()
	if dialogs_svc == null or _owner_character == null or _skill == null or acct == null:
		return
	var invest_view: MasteryInvestDialogView = MASTERY_INVEST_SCENE.instantiate() as MasteryInvestDialogView
	invest_view.set_services(dialogs_svc, _resolve_toasts())
	invest_view.init(_owner_character, _skill, acct)
	dialogs_svc.open(invest_view, false)


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	return GameStateService.instance.get_account_state() if GameStateService.instance != null else null


func _on_description_meta_clicked(meta: Variant) -> void:
	var meta_str: String = str(meta)
	if not meta_str.begins_with("status:"):
		return
	var status_id: String = meta_str.substr(7).strip_edges()
	open_status_effect(status_id)


func _connect_rune_slot_buttons() -> void:
	_disconnect_rune_slot_buttons()
	for i: int in range(_rune_slot_nodes.size()):
		var btn: Button = get_rune_slot_button(i)
		if btn == null:
			continue
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		var cb: Callable = _on_rune_slot_pressed.bind(i)
		btn.pressed.connect(cb)
		_rune_slot_callbacks.append({"button": btn, "callback": cb})


func _disconnect_rune_slot_buttons() -> void:
	for entry: Dictionary in _rune_slot_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_rune_slot_callbacks.clear()


func _on_rune_slot_pressed(slot_index: int) -> void:
	if _owner_character == null or _skill == null:
		return
	var lvl: int = _owner_character.get_skill_level(_skill.id)
	if not SkillProgression.is_rune_slot_unlocked(lvl, slot_index):
		return
	_rune_controller.set_inventory(_resolve_inventory())
	_rune_controller.set_registry(_resolve_registry())

	var existing: Dictionary = _owner_character.get_socketed_rune(_skill.id, slot_index)
	if existing.is_empty():
		var acct: AccountState = _resolve_account_state()
		if acct != null and not LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_RUNES):
			_show_warning_toast(tr("SKILL_RUNES_LOCKED_IN_LIBRARY"))
			return
		await _select_and_socket_rune(slot_index)
	else:
		_open_socketed_rune_detail(slot_index, existing)


func _open_socketed_rune_detail(slot_index: int, entry: Dictionary) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var rune_stack: ItemStack = _rune_controller.create_rune_stack_from_entry(entry)
	if rune_stack == null:
		return

	var unsocket_btn: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
	unsocket_btn.text = tr("BTN_UNSOCKET")
	unsocket_btn.pressed.connect(_on_unsocket_rune_pressed.bind(slot_index, dialogs_svc))

	var replace_btn: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
	replace_btn.text = tr("BTN_REPLACE")
	replace_btn.pressed.connect(_on_replace_rune_pressed.bind(slot_index, dialogs_svc))

	var detail_view: ItemStackDetailView = ITEM_STACK_DETAIL_SCENE.instantiate() as ItemStackDetailView
	detail_view.set_dialog_service(dialogs_svc)
	detail_view.init(rune_stack, [unsocket_btn, replace_btn])
	dialogs_svc.open(detail_view, false)


func _on_unsocket_rune_pressed(slot_index: int, dialogs_svc: DialogService) -> void:
	if _owner_character == null or _skill == null:
		return
	_rune_controller.set_inventory(_resolve_inventory())
	_rune_controller.set_registry(_resolve_registry())
	var res: DomainResult = _rune_controller.unsocket_rune(_owner_character, _skill.id, slot_index)
	if res.is_failure():
		_show_warning_toast(tr("TOAST_INVENTORY_FULL") if res.error_code == ItemContainer.ERROR_CONTAINER_FULL else res.error_message)
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()


func _on_replace_rune_pressed(slot_index: int, dialogs_svc: DialogService) -> void:
	if _owner_character == null or _skill == null:
		return
	_rune_controller.set_inventory(_resolve_inventory())
	_rune_controller.set_registry(_resolve_registry())
	var available: Array[ItemStack] = _rune_controller.get_compatible_runes_for_skill(_owner_character, _skill, slot_index)
	if available.is_empty():
		_show_info_toast(tr("SKILL_NO_COMPATIBLE_RUNES"))
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()
	var selected_rune: RuneItem = await _select_compatible_rune_from_inventory(available)
	if not is_instance_valid(self) or _owner_character == null or _skill == null or selected_rune == null:
		return
	var res: DomainResult = _rune_controller.replace_rune(_owner_character, _skill.id, slot_index, selected_rune)
	if res.is_failure():
		_show_warning_toast(tr("TOAST_INVENTORY_FULL") if res.error_code == ItemContainer.ERROR_CONTAINER_FULL else res.error_message)


func _select_and_socket_rune(slot_index: int) -> void:
	var available: Array[ItemStack] = _rune_controller.get_compatible_runes_for_skill(_owner_character, _skill, slot_index)
	if available.is_empty():
		_show_info_toast(tr("SKILL_NO_COMPATIBLE_RUNES"))
		return
	var selected_rune: RuneItem = await _select_compatible_rune_from_inventory(available)
	if not is_instance_valid(self) or _owner_character == null or _skill == null or selected_rune == null:
		return
	var res: DomainResult = _rune_controller.socket_rune(_owner_character, _skill.id, slot_index, selected_rune)
	if res.is_failure():
		_show_warning_toast(res.error_message)


func _select_compatible_rune_from_inventory(available: Array[ItemStack]) -> RuneItem:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	var grid_view: ItemGridView = ITEM_GRID_SCENE.instantiate() as ItemGridView
	grid_view.set_dialog_service(dialogs_svc)
	grid_view.set_inventory(_resolve_inventory())
	grid_view.init(available, 0, tr("SKILL_SELECT_RUNE_TITLE"), null, true)
	var selected: Variant = await dialogs_svc.open_and_wait(grid_view, false, Callable(), null)
	if selected is ItemStack and (selected as ItemStack).item is RuneItem:
		return (selected as ItemStack).item as RuneItem
	return null


func _show_info_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_message(msg)


func _show_warning_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_warning(msg)


func _resolve_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	if GameStateService.instance != null:
		return GameStateService.instance.get_inventory()
	return null


func _resolve_registry() -> ItemRegistry:
	if _registry_override != null:
		return _registry_override
	if GameStateService.instance != null:
		return GameStateService.instance.get_registry()
	return null


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _play_link_feedback() -> void:
	if is_inside_tree():
		var audio: AudioManager = get_node_or_null("/root/Audio") as AudioManager
		if audio != null:
			audio.play_ui("ui_click")
	var haptics: HapticsService = (get_node_or_null("/root/Haptics") as HapticsService) if is_inside_tree() else null
	if haptics == null:
		haptics = HapticsService.instance
	if haptics != null:
		haptics.trigger(HapticsService.Preset.TAP)
