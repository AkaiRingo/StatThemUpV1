class_name SkillDetailView
extends PanelContainer

## Dialog content showing a skill's icon, metadata, and interactive BBCode description.
## Clicking a status effect keyword opens SkillEffectDetailView as a stacked keep-parent dialog.

const SKILL_EFFECT_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_effect_detail_view.tscn")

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
@onready var _skill_scaling_bonus_label: Label = %SkillScalingBonusLabel
@onready var _skill_exp_text_label: Label = %SkillExpTextLabel
@onready var _skill_exp_bar: ProgressBar = %SkillExpBar
@onready var _rune_slots_section: VBoxContainer = %RuneSlotsSection
@onready var _rune_slots_header_label: Label = %RuneSlotsHeaderLabel
@onready var _rune_slot_nodes: Array[PanelContainer] = [
	%RuneSlot0,
	%RuneSlot1,
	%RuneSlot2,
]

var _skill: SkillDefinition = null
var _owner_character: Character = null
var _dialogs_override: DialogService = null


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
	_apply_data()


func _exit_tree() -> void:
	_disconnect_owner_signals()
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
		return

	_skill_icon.texture = _skill.get_icon_texture()
	_skill_name_label.text = _skill.get_localized_name()
	_target_label.text = tr("SKILL_INFO_TARGET_FMT") % CombatEnums.get_target_type_name(_skill.target_type)
	_mana_label.text = tr("SKILL_INFO_MANA_FMT") % _skill.mana_cost

	if _skill.cooldown_turns > 0:
		_cooldown_label.text = tr("SKILL_INFO_COOLDOWN_FMT") % SkillDescriptionFormatter.format_turns(_skill.cooldown_turns)
	else:
		_cooldown_label.text = tr("SKILL_INFO_COOLDOWN_NONE")

	var bbcode_desc: String = _skill.get_localized_bbcode_description(_owner_character)
	_description_rich_text.text = bbcode_desc
	_description_rich_text.visible = not bbcode_desc.is_empty()
	_apply_skill_progress_ui()


func _apply_skill_progress_ui() -> void:
	var show_progress: bool = (_owner_character != null and _skill != null)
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
	var bonus_pct: int = int(info["scaling_bonus_percent"])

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

	if bonus_pct > 0:
		_skill_scaling_bonus_label.text = tr("SKILL_SCALING_BONUS_FMT") % bonus_pct
		_skill_scaling_bonus_label.visible = true
	else:
		_skill_scaling_bonus_label.text = ""
		_skill_scaling_bonus_label.visible = false

	_rune_slots_header_label.text = tr("SKILL_RUNE_SLOTS_HEADER_FMT") % [unlocked_slots, SkillProgression.MAX_RUNE_SLOTS]
	for i: int in range(_rune_slot_nodes.size()):
		var slot_panel: PanelContainer = _rune_slot_nodes[i]
		if slot_panel == null:
			continue
		var unlocked: bool = SkillProgression.is_rune_slot_unlocked(lvl, i)
		var slot_style: StyleBoxFlat = StyleBoxFlat.new()
		slot_style.set_corner_radius_all(6)
		slot_style.set_border_width_all(2)
		if unlocked:
			slot_style.bg_color = Color(0.11, 0.16, 0.24, 0.96)
			slot_style.border_color = Color(0.46, 0.78, 0.98, 0.90)
		else:
			slot_style.bg_color = Color(0.09, 0.10, 0.14, 0.85)
			slot_style.border_color = Color(0.28, 0.30, 0.38, 0.75)
		slot_panel.add_theme_stylebox_override(&"panel", slot_style)
		var slot_lbl: Label = slot_panel.get_node_or_null("SlotLabel") as Label
		if slot_lbl != null:
			if unlocked:
				slot_lbl.text = tr("SKILL_RUNE_SLOT_EMPTY")
				slot_lbl.add_theme_color_override(&"font_color", Color(0.76, 0.88, 0.98, 1.0))
			else:
				slot_lbl.text = tr("SKILL_RUNE_SLOT_LOCKED_FMT") % SkillProgression.get_rune_slot_unlock_level(i)
				slot_lbl.add_theme_color_override(&"font_color", Color(0.58, 0.62, 0.72, 1.0))


func _connect_owner_signals() -> void:
	if _owner_character != null and not _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.connect(_on_owner_changed)


func _disconnect_owner_signals() -> void:
	if _owner_character != null and is_instance_valid(_owner_character) and _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.disconnect(_on_owner_changed)


func _on_owner_changed() -> void:
	_apply_data()


func _on_description_meta_clicked(meta: Variant) -> void:
	var meta_str: String = str(meta)
	if not meta_str.begins_with("status:"):
		return
	var status_id: String = meta_str.substr(7).strip_edges()
	open_status_effect(status_id)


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
