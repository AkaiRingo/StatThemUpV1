class_name SkillDetailView
extends PanelContainer

## Dialog content showing a skill's icon, metadata, interactive BBCode description, and inline effect details.

const BUFF_BG_COLOR: Color = Color(0.11, 0.21, 0.15, 0.95)
const BUFF_BORDER_COLOR: Color = Color(0.28, 0.78, 0.44, 0.95)
const BUFF_TEXT_COLOR: Color = Color(0.75, 0.96, 0.80, 1.0)

const DEBUFF_BG_COLOR: Color = Color(0.23, 0.11, 0.13, 0.95)
const DEBUFF_BORDER_COLOR: Color = Color(0.86, 0.30, 0.34, 0.95)
const DEBUFF_TEXT_COLOR: Color = Color(0.98, 0.74, 0.74, 1.0)

const SHIELD_BG_COLOR: Color = Color(0.12, 0.18, 0.25, 0.95)
const SHIELD_BORDER_COLOR: Color = Color(0.38, 0.70, 0.96, 0.95)
const SHIELD_TEXT_COLOR: Color = Color(0.78, 0.90, 0.99, 1.0)

@onready var _skill_icon: TextureRect = %SkillIcon
@onready var _target_label: Label = %TargetLabel
@onready var _character_name_label: Label = %CharacterNameLabel
@onready var _skill_name_label: Label = %SkillNameLabel
@onready var _mana_label: Label = %ManaLabel
@onready var _cooldown_label: Label = %CooldownLabel
@onready var _description_rich_text: RichTextLabel = %DescriptionRichText
@onready var _effect_info_panel: PanelContainer = %EffectInfoPanel
@onready var _effect_icon: TextureRect = %EffectIcon
@onready var _effect_title_label: Label = %EffectTitleLabel
@onready var _effect_meta_label: Label = %EffectMetaLabel
@onready var _effect_desc_label: Label = %EffectDescLabel

var _skill: SkillDefinition = null
var _owner_character: Character = null
var _selected_status_id: String = ""


func init(skill: SkillDefinition, owner_character: Character = null) -> void:
	_disconnect_owner_signals()
	_skill = skill
	_owner_character = owner_character
	_selected_status_id = ""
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


func get_skill() -> SkillDefinition:
	return _skill


func get_owner_character() -> Character:
	return _owner_character


func get_selected_status_id() -> String:
	return _selected_status_id


func is_effect_info_visible() -> bool:
	return _effect_info_panel != null and _effect_info_panel.visible


func get_description_rich_text() -> RichTextLabel:
	return _description_rich_text


func select_status_effect(status_id: String) -> void:
	if status_id.is_empty():
		_selected_status_id = ""
		_refresh_effect_info()
		return
	_on_description_meta_clicked("status:%s" % status_id)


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
		_description_rich_text.text = ""
		_description_rich_text.visible = false
		_effect_info_panel.visible = false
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

	_refresh_effect_info()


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
	if status_id.is_empty():
		return
	if _selected_status_id == status_id:
		_selected_status_id = ""
	else:
		if StatusEffectDefinition.get_by_id(status_id) == null:
			return
		_selected_status_id = status_id
	_play_link_feedback()
	_refresh_effect_info()


func _refresh_effect_info() -> void:
	if not is_node_ready():
		return

	var status_def: StatusEffectDefinition = (
		StatusEffectDefinition.get_by_id(_selected_status_id)
		if not _selected_status_id.is_empty()
		else null
	)

	if status_def == null:
		_effect_info_panel.visible = false
		return

	_effect_info_panel.visible = true

	var bg_color: Color = BUFF_BG_COLOR
	var border_color: Color = BUFF_BORDER_COLOR
	var title_color: Color = BUFF_TEXT_COLOR
	if _selected_status_id == "shield":
		bg_color = SHIELD_BG_COLOR
		border_color = SHIELD_BORDER_COLOR
		title_color = SHIELD_TEXT_COLOR
	elif status_def.is_debuff:
		bg_color = DEBUFF_BG_COLOR
		border_color = DEBUFF_BORDER_COLOR
		title_color = DEBUFF_TEXT_COLOR

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = border_color
	style.set_corner_radius_all(6)
	_effect_info_panel.add_theme_stylebox_override("panel", style)

	var icon_tex: Texture2D = status_def.get_icon_texture()
	_effect_icon.texture = icon_tex
	_effect_icon.visible = (icon_tex != null)

	_effect_title_label.text = status_def.get_localized_name()
	_effect_title_label.add_theme_color_override("font_color", title_color)

	var meta_text: String = _format_status_meta(_selected_status_id)
	_effect_meta_label.text = meta_text
	_effect_meta_label.visible = not meta_text.is_empty()

	if _selected_status_id == "regen":
		_effect_desc_label.text = SkillDescriptionFormatter.format_regen_description(_owner_character)
	else:
		_effect_desc_label.text = status_def.get_localized_description()


func _format_status_meta(status_id: String) -> String:
	var fx: SkillEffectData = _find_matching_skill_effect(status_id)
	if fx == null:
		return ""
	var dur_str: String = SkillDescriptionFormatter.format_turns(fx.status_duration)
	if fx.kind == CombatEnums.SkillEffectKind.SHIELD:
		var amount_str: String = SkillDescriptionFormatter.format_scaling_amount(fx, _owner_character)
		return "%s - %s" % [amount_str, dur_str]
	if fx.status_chance < 0.999:
		var chance_str: String = tr("SKILL_EFFECT_STATUS_CHANCE_FMT") % roundi(fx.status_chance * 100.0)
		return "%s - %s" % [chance_str, dur_str]
	return dur_str


func _find_matching_skill_effect(status_id: String) -> SkillEffectData:
	if _skill == null:
		return null
	for fx: SkillEffectData in _skill.effects:
		if fx == null:
			continue
		if fx.kind == CombatEnums.SkillEffectKind.APPLY_STATUS and fx.status_id == status_id:
			return fx
		if fx.kind == CombatEnums.SkillEffectKind.SHIELD and (fx.status_id == status_id or status_id == "shield"):
			return fx
	return null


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
