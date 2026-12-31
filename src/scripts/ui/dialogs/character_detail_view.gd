class_name CharacterDetailView
extends PanelContainer

## Full character detail dialog displaying animated visuals, class/EXP, summary stats, skills, and 9 gear slots.

const ALL_STATS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/all_stats_view.tscn")
const ITEM_GRID_SCENE: PackedScene = preload("res://scenes/ui/components/item_grid_view.tscn")
const ITEM_STACK_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const ACTION_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/item_stack_action_button_view.tscn")
const SKILL_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")
const SKILL_TREE_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_tree_dialog_view.tscn")
const ABILITY_PICKER_SCENE: PackedScene = preload("res://scenes/ui/dialogs/ability_picker_dialog_view.tscn")
const PASSIVE_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/passive_detail_dialog_view.tscn")
const CHARACTER_PICKER_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_picker_dialog_view.tscn")
const BACKDROP_SHADER: Shader = preload("res://assets/shaders/member_card_backdrop.gdshader")

@onready var _character_preview: PanelContainer = %CharacterPreview
@onready var _magic_circle_backdrop: ColorRect = %MagicCircleBackdrop
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _rarity_label: Label = %RarityLabel
@onready var _name_label: Label = %NameLabel
@onready var _job_crest_icon: TextureRect = %JobCrestIcon
@onready var _exp_progress: ExpProgressView = %ExpProgress
@onready var _simple_stat_container: SimpleStatContainerView = %SimpleStatContainer
@onready var _compare_button: Button = %CompareButton
@onready var _all_stats_button: Button = %AllStatsButton
@onready var _available_stat_points_badge: Control = %AvailableStatPointsBadge
@onready var _available_stat_points_label: Label = %AvailableStatPointsLabel
@onready var _skill_tree_button: Button = %SkillTreeButton
@onready var _available_skill_points_badge: Control = %AvailableSkillPointsBadge
@onready var _available_skill_points_label: Label = %AvailableSkillPointsLabel
@onready var _skills_container: HBoxContainer = %SkillsContainer
@onready var _passives_container: HBoxContainer = %PassivesContainer
@onready var _equipment_container: EquipmentGroupView = %EquipmentContainer

var _character: Character = null
var _equipment_controller: CharacterEquipmentController = CharacterEquipmentController.new()
var _dialogs_override: DialogService = null
var _toasts_override: ToastService = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null
var _team_override: Team = null
var _compare_enabled: bool = true
var _connected_inventory: Inventory = null
var _skill_slot_callbacks: Array[Callable] = []
var _skill_move_left_callbacks: Array[Callable] = []
var _skill_move_right_callbacks: Array[Callable] = []
var _passive_slot_callbacks: Array[Callable] = []
var _backdrop_material: ShaderMaterial = null
var _preview_palette: MemberCardPalette = MemberCardPalette.for_rarity_type(ItemEnums.RarityType.COMMON, true)


func init(character: Character) -> void:
	_disconnect_character_signals()
	_character = character
	_connect_character_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func set_services(
	dialogs_svc: DialogService = null,
	inventory: Inventory = null,
	toasts_svc: ToastService = null
) -> void:
	_dialogs_override = dialogs_svc
	_toasts_override = toasts_svc
	_equipment_controller.set_inventory(inventory)
	if is_node_ready():
		_connect_inventory_signal()
		if _simple_stat_container != null:
			_simple_stat_container.set_dialog_service(dialogs_svc)
		_update_equipment_slot_hints()


func set_world_progress(progress: WorldMapProgress) -> void:
	_world_progress_override = progress
	if is_node_ready() and _simple_stat_container != null:
		_simple_stat_container.set_world_progress(progress)


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	if is_node_ready() and _simple_stat_container != null:
		_simple_stat_container.set_account_state(account_state)


func set_team(team: Team) -> void:
	_team_override = team


func set_compare_enabled(enabled: bool) -> void:
	_compare_enabled = enabled
	if is_node_ready() and _compare_button != null:
		_compare_button.visible = _compare_enabled
		_compare_button.disabled = (not _compare_enabled) or (_character == null)


func is_compare_enabled() -> bool:
	return _compare_enabled


func get_compare_button() -> Button:
	return _compare_button


func get_character() -> Character:
	return _character


func get_equipment_controller() -> CharacterEquipmentController:
	return _equipment_controller


func get_equipment_container() -> EquipmentGroupView:
	return _equipment_container


func get_job_crest_icon() -> TextureRect:
	return _job_crest_icon


func get_magic_circle_backdrop() -> ColorRect:
	return _magic_circle_backdrop


func get_preview_palette() -> MemberCardPalette:
	return _preview_palette


func get_skill_tree_button() -> Button:
	return _skill_tree_button


func get_available_skill_points_badge() -> Control:
	return _available_skill_points_badge


func get_available_skill_points_label() -> Label:
	return _available_skill_points_label


func get_passive_slot_buttons() -> Array[SlotButtonView]:
	var out: Array[SlotButtonView] = []
	if _passives_container == null:
		return out
	for child: Node in _passives_container.get_children():
		if child is SlotButtonView:
			out.append(child as SlotButtonView)
	return out


func get_skill_slot_buttons() -> Array[SlotButtonView]:
	var out: Array[SlotButtonView] = []
	if _skills_container == null:
		return out
	for child: Node in _skills_container.get_children():
		if child is SlotButtonView:
			out.append(child as SlotButtonView)
		else:
			var slot_wrap: Node = child.get_node_or_null("SlotWrap")
			if slot_wrap != null:
				for sub: Node in slot_wrap.get_children():
					if sub is SlotButtonView:
						out.append(sub as SlotButtonView)
						break
	return out


func get_skill_move_left_button(slot_index: int) -> Button:
	if _skills_container == null or slot_index < 0 or slot_index >= _skills_container.get_child_count():
		return null
	return _skills_container.get_child(slot_index).get_node_or_null("OrderControls/MoveLeftButton") as Button


func get_skill_move_right_button(slot_index: int) -> Button:
	if _skills_container == null or slot_index < 0 or slot_index >= _skills_container.get_child_count():
		return null
	return _skills_container.get_child(slot_index).get_node_or_null("OrderControls/MoveRightButton") as Button


func _get_skill_priority_badge(slot_index: int) -> Control:
	if _skills_container == null or slot_index < 0 or slot_index >= _skills_container.get_child_count():
		return null
	return _skills_container.get_child(slot_index).get_node_or_null("SlotWrap/PriorityBadge") as Control


func _get_skill_level_badge(slot_index: int) -> Control:
	if _skills_container == null or slot_index < 0 or slot_index >= _skills_container.get_child_count():
		return null
	return _skills_container.get_child(slot_index).get_node_or_null("SlotWrap/SkillLevelBadge") as Control


func get_skill_level_label(slot_index: int) -> Label:
	if _skills_container == null or slot_index < 0 or slot_index >= _skills_container.get_child_count():
		return null
	return _skills_container.get_child(slot_index).get_node_or_null("SlotWrap/SkillLevelBadge/SkillLevelLabel") as Label


func get_simple_stats() -> Array[Stat]:
	return Character.get_summary_stats_for(_character)


func _ready() -> void:
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = BACKDROP_SHADER
	_magic_circle_backdrop.material = _backdrop_material
	if not _magic_circle_backdrop.resized.is_connected(_on_preview_backdrop_resized):
		_magic_circle_backdrop.resized.connect(_on_preview_backdrop_resized)
	_sync_preview_backdrop_size()

	ButtonFeedback.attach(_compare_button, "ui_click", HapticsService.Preset.TAP)
	if not _compare_button.pressed.is_connected(_on_compare_button_pressed):
		_compare_button.pressed.connect(_on_compare_button_pressed)
	ButtonFeedback.attach(_all_stats_button, "ui_click", HapticsService.Preset.TAP)
	if not _all_stats_button.pressed.is_connected(_on_all_stats_button_pressed):
		_all_stats_button.pressed.connect(_on_all_stats_button_pressed)
	ButtonFeedback.attach(_skill_tree_button, "ui_click", HapticsService.Preset.TAP)
	if not _skill_tree_button.pressed.is_connected(_on_skill_tree_button_pressed):
		_skill_tree_button.pressed.connect(_on_skill_tree_button_pressed)
	if not _equipment_container.equipment_slot_clicked.is_connected(_on_equipment_slot_clicked):
		_equipment_container.equipment_slot_clicked.connect(_on_equipment_slot_clicked)
	_skill_slot_callbacks.clear()
	_skill_move_left_callbacks.clear()
	_skill_move_right_callbacks.clear()
	_passive_slot_callbacks.clear()
	var passive_buttons: Array[SlotButtonView] = get_passive_slot_buttons()
	for pi: int in range(passive_buttons.size()):
		var p_btn: SlotButtonView = passive_buttons[pi]
		var p_cb: Callable = _on_passive_slot_pressed.bind(pi)
		_passive_slot_callbacks.append(p_cb)
		if p_btn != null and not p_btn.pressed.is_connected(p_cb):
			p_btn.pressed.connect(p_cb)
	var skill_buttons: Array[SlotButtonView] = get_skill_slot_buttons()
	for i: int in range(skill_buttons.size()):
		var slot_btn: SlotButtonView = skill_buttons[i]
		var cb: Callable = _on_skill_slot_pressed.bind(i)
		_skill_slot_callbacks.append(cb)
		if slot_btn != null and not slot_btn.pressed.is_connected(cb):
			slot_btn.pressed.connect(cb)
		var left_btn: Button = get_skill_move_left_button(i)
		var left_cb: Callable = _on_skill_move_left_pressed.bind(i)
		_skill_move_left_callbacks.append(left_cb)
		if left_btn != null:
			ButtonFeedback.attach(left_btn, "ui_click", HapticsService.Preset.TAP)
			if not left_btn.pressed.is_connected(left_cb):
				left_btn.pressed.connect(left_cb)
		var right_btn: Button = get_skill_move_right_button(i)
		var right_cb: Callable = _on_skill_move_right_pressed.bind(i)
		_skill_move_right_callbacks.append(right_cb)
		if right_btn != null:
			ButtonFeedback.attach(right_btn, "ui_click", HapticsService.Preset.TAP)
			if not right_btn.pressed.is_connected(right_cb):
				right_btn.pressed.connect(right_cb)
	_apply_data()


func _exit_tree() -> void:
	_disconnect_character_signals()
	_disconnect_inventory_signal()
	if _magic_circle_backdrop != null and is_instance_valid(_magic_circle_backdrop) and _magic_circle_backdrop.resized.is_connected(_on_preview_backdrop_resized):
		_magic_circle_backdrop.resized.disconnect(_on_preview_backdrop_resized)
	if _compare_button != null and is_instance_valid(_compare_button) and _compare_button.pressed.is_connected(_on_compare_button_pressed):
		_compare_button.pressed.disconnect(_on_compare_button_pressed)
	if _all_stats_button != null and is_instance_valid(_all_stats_button) and _all_stats_button.pressed.is_connected(_on_all_stats_button_pressed):
		_all_stats_button.pressed.disconnect(_on_all_stats_button_pressed)
	if _skill_tree_button != null and is_instance_valid(_skill_tree_button) and _skill_tree_button.pressed.is_connected(_on_skill_tree_button_pressed):
		_skill_tree_button.pressed.disconnect(_on_skill_tree_button_pressed)
	var passive_buttons: Array[SlotButtonView] = get_passive_slot_buttons()
	for pi: int in range(passive_buttons.size()):
		if pi < _passive_slot_callbacks.size():
			var p_btn: SlotButtonView = passive_buttons[pi]
			var p_cb: Callable = _passive_slot_callbacks[pi]
			if p_btn != null and is_instance_valid(p_btn) and p_btn.pressed.is_connected(p_cb):
				p_btn.pressed.disconnect(p_cb)
	_passive_slot_callbacks.clear()
	if _equipment_container != null and is_instance_valid(_equipment_container) and _equipment_container.equipment_slot_clicked.is_connected(_on_equipment_slot_clicked):
		_equipment_container.equipment_slot_clicked.disconnect(_on_equipment_slot_clicked)
	var skill_buttons: Array[SlotButtonView] = get_skill_slot_buttons()
	for i: int in range(skill_buttons.size()):
		var slot_btn: SlotButtonView = skill_buttons[i]
		if i < _skill_slot_callbacks.size():
			var cb: Callable = _skill_slot_callbacks[i]
			if slot_btn != null and is_instance_valid(slot_btn) and slot_btn.pressed.is_connected(cb):
				slot_btn.pressed.disconnect(cb)
		if i < _skill_move_left_callbacks.size():
			var left_btn: Button = get_skill_move_left_button(i)
			var left_cb: Callable = _skill_move_left_callbacks[i]
			if left_btn != null and is_instance_valid(left_btn) and left_btn.pressed.is_connected(left_cb):
				left_btn.pressed.disconnect(left_cb)
		if i < _skill_move_right_callbacks.size():
			var right_btn: Button = get_skill_move_right_button(i)
			var right_cb: Callable = _skill_move_right_callbacks[i]
			if right_btn != null and is_instance_valid(right_btn) and right_btn.pressed.is_connected(right_cb):
				right_btn.pressed.disconnect(right_cb)
	_skill_slot_callbacks.clear()
	_skill_move_left_callbacks.clear()
	_skill_move_right_callbacks.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _character != null:
		_refresh_localized_texts()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _character == null:
		_rarity_label.text = ""
		_rarity_label.visible = false
		_apply_preview_backdrop(null, false)
		_name_label.text = tr("CHARACTER_DETAIL_TITLE")
		_job_crest_icon.texture = null
		_job_crest_icon.visible = false
		_job_crest_icon.tooltip_text = ""
		_available_stat_points_badge.visible = false
		_available_skill_points_badge.visible = false
		_compare_button.visible = _compare_enabled
		_compare_button.disabled = true
		_equipment_container.set_empty_slot_hints({})
		_clear_skill_slots()
		_clear_passive_slots()
		return

	_compare_button.visible = _compare_enabled
	_compare_button.disabled = not _compare_enabled
	_rarity_label.visible = true
	_rarity_label.text = _character.rarity.get_display_name() if _character.rarity != null else ""
	_rarity_label.add_theme_color_override(&"font_color", RarityColorMapper.map(_character.rarity))
	_apply_preview_backdrop(_character.rarity, true)
	_name_label.text = _character.display_name if not _character.display_name.is_empty() else tr("CHARACTER_DETAIL_TITLE")
	_job_crest_icon.texture = _character.job.get_crest_icon_texture() if _character.job != null else null
	_job_crest_icon.visible = (_job_crest_icon.texture != null)
	_refresh_localized_texts()
	_character_visuals.init(_character)
	_exp_progress.init(_character)
	_simple_stat_container.set_dialog_service(_dialogs_override)
	_simple_stat_container.set_owner_character(_character)
	_simple_stat_container.set_world_progress(_world_progress_override)
	_simple_stat_container.set_account_state(_account_state_override)
	_simple_stat_container.init(get_simple_stats())
	_connect_inventory_signal()
	_equipment_container.init(_character.equipment_group)
	_update_equipment_slot_hints()
	_populate_skill_slots()
	_populate_passive_slots()
	_update_stat_points_badge()
	_update_skill_points_badge()


func _refresh_localized_texts() -> void:
	if _character == null:
		return
	_rarity_label.text = _character.rarity.get_display_name() if _character.rarity != null else ""
	if _character.display_name.is_empty():
		_name_label.text = tr("CHARACTER_DETAIL_TITLE")
	_job_crest_icon.tooltip_text = _character.job.get_display_name() if _character.job != null else ""
	_compare_button.text = tr("CHARACTER_COMPARE")
	_skill_tree_button.text = tr("CHARACTER_SKILL_TREE")
	_populate_skill_slots()
	_populate_passive_slots()


func _clear_skill_slots() -> void:
	var buttons: Array[SlotButtonView] = get_skill_slot_buttons()
	for i: int in range(buttons.size()):
		var slot_btn: SlotButtonView = buttons[i]
		slot_btn.init(null)
		slot_btn.set_placeholder_icon(null)
		slot_btn.set_empty_slot_hint(false, 0)
		var tex_btn: TextureButton = slot_btn.get_node_or_null("%TextureButton") as TextureButton
		if tex_btn != null:
			tex_btn.tooltip_text = ""
		var badge: Control = _get_skill_priority_badge(i)
		if badge != null:
			badge.visible = false
		var lv_badge: Control = _get_skill_level_badge(i)
		if lv_badge != null:
			lv_badge.visible = false
		var left_btn: Button = get_skill_move_left_button(i)
		if left_btn != null:
			left_btn.disabled = true
			left_btn.tooltip_text = tr("SKILL_MOVE_LEFT_TOOLTIP")
		var right_btn: Button = get_skill_move_right_button(i)
		if right_btn != null:
			right_btn.disabled = true
			right_btn.tooltip_text = tr("SKILL_MOVE_RIGHT_TOOLTIP")


func _clear_passive_slots() -> void:
	for slot_btn: SlotButtonView in get_passive_slot_buttons():
		slot_btn.init(null)
		slot_btn.set_placeholder_icon(null)
		slot_btn.set_empty_slot_hint(false, 0)
		var tex_btn: TextureButton = slot_btn.get_node_or_null("%TextureButton") as TextureButton
		if tex_btn != null:
			tex_btn.tooltip_text = ""


func _populate_skill_slots() -> void:
	var buttons: Array[SlotButtonView] = get_skill_slot_buttons()
	var skills: Array[SkillDefinition] = _character.get_skills() if _character != null else []
	var unequipped_count: int = _character.get_unequipped_unlocked_active_skills().size() if _character != null else 0
	for i: int in range(buttons.size()):
		var slot_btn: SlotButtonView = buttons[i]
		slot_btn.init(null)
		var skill: SkillDefinition = skills[i] if i < skills.size() else null
		var tex_btn: TextureButton = slot_btn.get_node_or_null("%TextureButton") as TextureButton
		if skill != null:
			var sk_lvl: int = _character.get_skill_level(skill.id) if _character != null else 1
			slot_btn.set_placeholder_icon(skill.get_icon_texture())
			slot_btn.set_empty_slot_hint(false, 0)
			if tex_btn != null:
				var resolved_sk: Dictionary = SkillModifierResolver.resolve_skill(skill, _character)
				var meta_line: String = tr("SKILL_MANA_CD_FMT") % [int(resolved_sk["mana_cost"]), int(resolved_sk["cooldown_turns"])]
				tex_btn.tooltip_text = "%s (%s)\n%s\n%s" % [
					skill.get_localized_name(),
					tr("SKILL_LEVEL_SHORT_FMT") % sk_lvl,
					meta_line,
					skill.get_localized_description(_character),
				]
			var lv_badge: Control = _get_skill_level_badge(i)
			if lv_badge != null:
				lv_badge.visible = true
			var lv_lbl: Label = get_skill_level_label(i)
			if lv_lbl != null:
				lv_lbl.text = tr("SKILL_LEVEL_SHORT_FMT") % sk_lvl
		else:
			slot_btn.set_placeholder_icon(null)
			slot_btn.set_empty_slot_hint(unequipped_count > 0, unequipped_count)
			if tex_btn != null:
				tex_btn.tooltip_text = tr("CHARACTER_EMPTY_SKILL_SLOT_HINT") if unequipped_count > 0 else ""
			var lv_badge: Control = _get_skill_level_badge(i)
			if lv_badge != null:
				lv_badge.visible = false
		var badge: Control = _get_skill_priority_badge(i)
		if badge != null:
			badge.visible = (skill != null)
		var left_btn: Button = get_skill_move_left_button(i)
		if left_btn != null:
			left_btn.disabled = (_character == null or i <= 0 or i >= skills.size())
			left_btn.tooltip_text = tr("SKILL_MOVE_LEFT_TOOLTIP")
		var right_btn: Button = get_skill_move_right_button(i)
		if right_btn != null:
			right_btn.disabled = (_character == null or i < 0 or i + 1 >= skills.size())
			right_btn.tooltip_text = tr("SKILL_MOVE_RIGHT_TOOLTIP")


func _populate_passive_slots() -> void:
	var buttons: Array[SlotButtonView] = get_passive_slot_buttons()
	var passives: Array[PassiveDefinition] = _character.get_equipped_passives() if _character != null else []
	var unequipped_count: int = _character.get_unequipped_unlocked_passive_skills().size() if _character != null else 0
	for i: int in range(buttons.size()):
		var slot_btn: SlotButtonView = buttons[i]
		slot_btn.init(null)
		var p: PassiveDefinition = passives[i] if i < passives.size() else null
		var tex_btn: TextureButton = slot_btn.get_node_or_null("%TextureButton") as TextureButton
		if p != null:
			slot_btn.set_placeholder_icon(p.get_icon_texture())
			slot_btn.set_empty_slot_hint(false, 0)
			if tex_btn != null:
				var stat_line: String = p.format_stat_bonuses_summary(_character)
				tex_btn.tooltip_text = (
					"%s\n%s\n%s" % [p.get_localized_name(), stat_line, p.get_localized_description()]
					if not stat_line.is_empty()
					else "%s\n%s" % [p.get_localized_name(), p.get_localized_description()]
				)
		else:
			slot_btn.set_placeholder_icon(null)
			slot_btn.set_empty_slot_hint(unequipped_count > 0, unequipped_count)
			if tex_btn != null:
				tex_btn.tooltip_text = tr("CHARACTER_EMPTY_PASSIVE_SLOT_HINT") if unequipped_count > 0 else ""


func _update_skill_points_badge() -> void:
	if _character == null:
		_available_skill_points_badge.visible = false
		return
	var pts: int = _character.get_available_skill_points()
	_available_skill_points_label.text = str(pts)
	_available_skill_points_badge.visible = (pts > 0)


func _update_stat_points_badge() -> void:
	if _character == null or _character.progression == null:
		_available_stat_points_badge.visible = false
		return
	var pts: int = _character.progression.available_stat_points
	_available_stat_points_label.text = str(pts)
	_available_stat_points_badge.visible = (pts > 0)


func _on_compare_button_pressed() -> void:
	if not _compare_enabled or _character == null:
		return
	var team_ref: Team = _resolve_team()
	var has_other: bool = false
	if team_ref != null:
		for m: Member in team_ref.members:
			if m != null and m.character != null and m.character.id != _character.id:
				has_other = true
				break
	if not has_other:
		_show_info_toast(tr("CHARACTER_COMPARE_NO_OTHERS"))
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var picker: CharacterPickerDialogView = CHARACTER_PICKER_SCENE.instantiate() as CharacterPickerDialogView
	picker.set_services(dialogs_svc, _world_progress_override, _account_state_override)
	picker.init(_character, team_ref)
	dialogs_svc.open(picker, true)


func _on_all_stats_button_pressed() -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null or _character == null:
		return
	var content: AllStatsView = ALL_STATS_SCENE.instantiate() as AllStatsView
	content.set_dialog_service(dialogs_svc)
	content.set_world_progress(_world_progress_override)
	content.set_account_state(_account_state_override)
	content.init(_character)
	dialogs_svc.open(content, true)


func _on_skill_tree_button_pressed() -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null or _character == null:
		return
	var tree_view: SkillTreeDialogView = SKILL_TREE_SCENE.instantiate() as SkillTreeDialogView
	tree_view.set_services(dialogs_svc, _get_toasts(), _equipment_controller.get_inventory())
	tree_view.init(_character)
	dialogs_svc.open(tree_view, false)


func _on_skill_slot_pressed(slot_index: int) -> void:
	if _character == null:
		return
	var skills: Array[SkillDefinition] = _character.get_skills()
	if slot_index < 0 or slot_index >= skills.size():
		await _pick_and_equip_active_skill(slot_index)
		return
	var skill: SkillDefinition = skills[slot_index]
	if skill == null:
		await _pick_and_equip_active_skill(slot_index)
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var available_unequipped: Array[SkillDefinition] = _character.get_unequipped_unlocked_active_skills()
	var skill_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
	skill_view.set_services(dialogs_svc, _equipment_controller.get_inventory(), _get_toasts())
	skill_view.configure_slot_actions(
		_on_unequip_active_skill_confirmed.bind(slot_index, dialogs_svc),
		_on_replace_active_skill_pressed.bind(slot_index, dialogs_svc),
		not available_unequipped.is_empty()
	)
	skill_view.init(skill, _character)
	dialogs_svc.open(skill_view, false)


func _on_unequip_active_skill_confirmed(slot_index: int, dialogs_svc: DialogService) -> void:
	if _character == null:
		return
	_character.unequip_active_skill(slot_index)
	if dialogs_svc != null:
		dialogs_svc.close_current()


func _on_replace_active_skill_pressed(slot_index: int, dialogs_svc: DialogService) -> void:
	if _character == null:
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()
	await _pick_and_equip_active_skill(slot_index)


func _pick_and_equip_active_skill(slot_index: int) -> void:
	if _character == null:
		return
	var available: Array[SkillDefinition] = _character.get_unequipped_unlocked_active_skills()
	if available.is_empty():
		_show_info_toast(tr("CHARACTER_NO_UNLOCKED_ACTIVES"))
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var picker: AbilityPickerDialogView = ABILITY_PICKER_SCENE.instantiate() as AbilityPickerDialogView
	picker.set_dialog_service(dialogs_svc)
	picker.init_active_skills(available, _character, tr("CHARACTER_SELECT_ACTIVE_SKILL"))
	var selected: Variant = await dialogs_svc.open_and_wait(picker, false, Callable(), "")
	if not is_instance_valid(self) or _character == null:
		return
	var sid: String = str(selected).strip_edges()
	if not sid.is_empty():
		_character.equip_active_skill(sid, slot_index)


func _on_passive_slot_pressed(slot_index: int) -> void:
	if _character == null:
		return
	var passives: Array[PassiveDefinition] = _character.get_equipped_passives()
	if slot_index < 0 or slot_index >= passives.size():
		await _pick_and_equip_passive(slot_index)
		return
	var p: PassiveDefinition = passives[slot_index]
	if p == null:
		await _pick_and_equip_passive(slot_index)
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var available_unequipped: Array[PassiveDefinition] = _character.get_unequipped_unlocked_passive_skills()
	var detail_view: PassiveDetailDialogView = PASSIVE_DETAIL_SCENE.instantiate() as PassiveDetailDialogView
	detail_view.configure_slot_actions(
		_on_unequip_passive_confirmed.bind(slot_index, dialogs_svc),
		_on_replace_passive_pressed.bind(slot_index, dialogs_svc),
		not available_unequipped.is_empty()
	)
	detail_view.init(p, _character)
	dialogs_svc.open(detail_view, false)


func _on_unequip_passive_confirmed(slot_index: int, dialogs_svc: DialogService) -> void:
	if _character == null:
		return
	_character.unequip_passive_skill(slot_index)
	if dialogs_svc != null:
		dialogs_svc.close_current()


func _on_replace_passive_pressed(slot_index: int, dialogs_svc: DialogService) -> void:
	if _character == null:
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()
	await _pick_and_equip_passive(slot_index)


func _pick_and_equip_passive(slot_index: int) -> void:
	if _character == null:
		return
	var available: Array[PassiveDefinition] = _character.get_unequipped_unlocked_passive_skills()
	if available.is_empty():
		_show_info_toast(tr("CHARACTER_NO_UNLOCKED_PASSIVES"))
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var picker: AbilityPickerDialogView = ABILITY_PICKER_SCENE.instantiate() as AbilityPickerDialogView
	picker.set_dialog_service(dialogs_svc)
	picker.init_passives(available, tr("CHARACTER_SELECT_PASSIVE"), "", _character)
	var selected: Variant = await dialogs_svc.open_and_wait(picker, false, Callable(), "")
	if not is_instance_valid(self) or _character == null:
		return
	var pid: String = str(selected).strip_edges()
	if not pid.is_empty():
		_character.equip_passive_skill(pid, slot_index)


func _on_skill_move_left_pressed(slot_index: int) -> void:
	if _character == null or slot_index <= 0:
		return
	_character.swap_skills(slot_index, slot_index - 1)


func _on_skill_move_right_pressed(slot_index: int) -> void:
	if _character == null:
		return
	_character.swap_skills(slot_index, slot_index + 1)


func _on_equipment_slot_clicked(slot: ItemEnums.EquipmentSlot, stack: EquipmentStack) -> void:
	if _character == null:
		return
	if stack == null:
		await _try_select_equipment_and_equip(slot)
	else:
		_show_equipment_details(stack)


func _show_equipment_details(equipment_stack: EquipmentStack) -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null or equipment_stack == null:
		return
	var actions: Array[ItemStackActionButtonView] = _build_equipment_action_buttons(equipment_stack, dialogs_svc)
	var detail_view: ItemStackDetailView = ITEM_STACK_DETAIL_SCENE.instantiate() as ItemStackDetailView
	detail_view.set_dialog_service(dialogs_svc)
	detail_view.init(equipment_stack, actions)
	dialogs_svc.open(detail_view, false)


func _build_equipment_action_buttons(
	equipment_stack: EquipmentStack,
	dialogs_svc: DialogService
) -> Array[ItemStackActionButtonView]:
	var dequip_btn: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
	dequip_btn.text = tr("BTN_DEQUIP")
	dequip_btn.pressed.connect(_on_dequip_action_pressed.bind(equipment_stack, dialogs_svc))

	var replace_btn: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
	replace_btn.text = tr("BTN_REPLACE")
	replace_btn.pressed.connect(_on_replace_action_pressed.bind(equipment_stack, dialogs_svc))

	return [dequip_btn, replace_btn]


func _on_dequip_action_pressed(equipment_stack: EquipmentStack, dialogs_svc: DialogService) -> void:
	if _character == null:
		return
	if not _equipment_controller.dequip(_character, equipment_stack):
		_show_warning_toast(tr("TOAST_INVENTORY_FULL"))
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()


func _on_replace_action_pressed(equipment_stack: EquipmentStack, dialogs_svc: DialogService) -> void:
	if _character == null:
		return
	var slot: ItemEnums.EquipmentSlot = CharacterEquipmentController.get_equipment_slot_from(equipment_stack)
	var available: Array[ItemStack] = _equipment_controller.get_available_equipment_for_slot(slot)
	if available.is_empty():
		_show_info_toast(tr("CHARACTER_NO_GEAR_FOR_SLOT"))
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()
	var selected_eq: Equipment = await _select_equipment_from_inventory(slot, available, equipment_stack)
	if not is_instance_valid(self) or _character == null or selected_eq == null:
		return
	if not _equipment_controller.replace(_character, equipment_stack, selected_eq):
		_show_warning_toast(tr("TOAST_INVENTORY_FULL"))


func _try_select_equipment_and_equip(slot: ItemEnums.EquipmentSlot) -> void:
	var available: Array[ItemStack] = _equipment_controller.get_available_equipment_for_slot(slot)
	if available.is_empty():
		_show_info_toast(tr("CHARACTER_NO_GEAR_FOR_SLOT"))
		return
	var selected_eq: Equipment = await _select_equipment_from_inventory(slot, available, null)
	if not is_instance_valid(self) or _character == null or selected_eq == null:
		return
	_equipment_controller.equip(_character, selected_eq)


func _select_equipment_from_inventory(
	slot: ItemEnums.EquipmentSlot,
	available: Array[ItemStack],
	compare_item: ItemStack
) -> Equipment:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return null
	var grid_view: ItemGridView = ITEM_GRID_SCENE.instantiate() as ItemGridView
	grid_view.set_dialog_service(dialogs_svc)
	grid_view.set_inventory(_equipment_controller.get_inventory())
	var heading: String = tr("CHARACTER_SELECT_SLOT") % ItemEnums.get_slot_name(slot)
	grid_view.init(available, 0, heading, compare_item, true)
	var selected: Variant = await dialogs_svc.open_and_wait(grid_view, false, Callable(), null)
	if selected is ItemStack and (selected as ItemStack).item is Equipment:
		return (selected as ItemStack).item as Equipment
	return null


func _connect_character_signals() -> void:
	if _character != null:
		if not _character.changed.is_connected(_on_character_changed):
			_character.changed.connect(_on_character_changed)
	if _character != null and _character.progression != null:
		if not _character.progression.level_up.is_connected(_on_points_changed):
			_character.progression.level_up.connect(_on_points_changed)
		if not _character.progression.stat_points_changed.is_connected(_on_points_changed):
			_character.progression.stat_points_changed.connect(_on_points_changed)


func _disconnect_character_signals() -> void:
	if _character != null and is_instance_valid(_character):
		if _character.changed.is_connected(_on_character_changed):
			_character.changed.disconnect(_on_character_changed)
	if _character != null and _character.progression != null:
		if _character.progression.level_up.is_connected(_on_points_changed):
			_character.progression.level_up.disconnect(_on_points_changed)
		if _character.progression.stat_points_changed.is_connected(_on_points_changed):
			_character.progression.stat_points_changed.disconnect(_on_points_changed)


func _update_equipment_slot_hints() -> void:
	if not is_node_ready() or _equipment_container == null:
		return
	if _character == null:
		_equipment_container.set_empty_slot_hints({})
		return
	var counts: Dictionary = _equipment_controller.get_equippable_empty_slot_counts_for(_character)
	_equipment_container.set_empty_slot_hints(counts)


func _connect_inventory_signal() -> void:
	var inv: Inventory = _equipment_controller.get_inventory()
	if inv == _connected_inventory:
		if _connected_inventory != null and is_instance_valid(_connected_inventory) and not _connected_inventory.changed.is_connected(_on_inventory_changed):
			_connected_inventory.changed.connect(_on_inventory_changed)
		return
	_disconnect_inventory_signal()
	_connected_inventory = inv
	if _connected_inventory != null and is_instance_valid(_connected_inventory) and not _connected_inventory.changed.is_connected(_on_inventory_changed):
		_connected_inventory.changed.connect(_on_inventory_changed)


func _disconnect_inventory_signal() -> void:
	if _connected_inventory != null and is_instance_valid(_connected_inventory):
		if _connected_inventory.changed.is_connected(_on_inventory_changed):
			_connected_inventory.changed.disconnect(_on_inventory_changed)
	_connected_inventory = null


func _on_character_changed() -> void:
	_populate_skill_slots()
	_populate_passive_slots()
	_update_stat_points_badge()
	_update_skill_points_badge()
	_update_equipment_slot_hints()


func _on_inventory_changed() -> void:
	_update_equipment_slot_hints()


func _on_points_changed() -> void:
	_populate_skill_slots()
	_populate_passive_slots()
	_update_stat_points_badge()
	_update_skill_points_badge()


func _show_info_toast(msg: String) -> void:
	var toasts_svc: ToastService = _get_toasts()
	if toasts_svc != null:
		toasts_svc.show_message(msg)


func _show_warning_toast(msg: String) -> void:
	var toasts_svc: ToastService = _get_toasts()
	if toasts_svc != null:
		toasts_svc.show_warning(msg)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _resolve_team() -> Team:
	if _team_override != null:
		return _team_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_team() if gs != null else null


func _apply_preview_backdrop(rarity: Rarity, show_sigil: bool) -> void:
	var palette: MemberCardPalette = MemberCardPalette.for_rarity(rarity, show_sigil)
	_preview_palette = palette
	if _character_preview != null:
		var preview_style: StyleBoxFlat = RarityColorMapper.create_panel_style(rarity)
		preview_style.bg_color = palette.bg_edge
		preview_style.content_margin_left = 4.0
		preview_style.content_margin_top = 4.0
		preview_style.content_margin_right = 4.0
		preview_style.content_margin_bottom = 4.0
		_character_preview.add_theme_stylebox_override(&"panel", preview_style)
	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter(&"bg_edge_color", palette.bg_edge)
		_backdrop_material.set_shader_parameter(&"bg_center_color", palette.bg_center)
		_backdrop_material.set_shader_parameter(&"sigil_color", palette.sigil_color)
		_backdrop_material.set_shader_parameter(&"sigil_core_color", palette.sigil_core)
		_backdrop_material.set_shader_parameter(&"glow_color", palette.glow_color)
		_backdrop_material.set_shader_parameter(&"sigil_intensity", palette.sigil_intensity)
		_backdrop_material.set_shader_parameter(&"sigil_scale", 1.0)
		_backdrop_material.set_shader_parameter(&"sigil_points", palette.sigil_points)
		_sync_preview_backdrop_size()


func _sync_preview_backdrop_size() -> void:
	if _backdrop_material == null or _magic_circle_backdrop == null:
		return
	var sz: Vector2 = _magic_circle_backdrop.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = Vector2(maxf(1.0, _character_preview.custom_minimum_size.x - 8.0), maxf(1.0, _character_preview.custom_minimum_size.y - 8.0))
	_backdrop_material.set_shader_parameter(&"card_size", sz)


func _on_preview_backdrop_resized() -> void:
	_sync_preview_backdrop_size()


func _get_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
