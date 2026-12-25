class_name SkillEffectDetailView
extends PanelContainer

## Dialog content displaying details for a status effect referenced by a skill.

const BUFF_BG_COLOR: Color = Color(0.11, 0.21, 0.15, 0.95)
const BUFF_BORDER_COLOR: Color = Color(0.28, 0.78, 0.44, 0.95)
const BUFF_TEXT_COLOR: Color = Color(0.75, 0.96, 0.80, 1.0)

const DEBUFF_BG_COLOR: Color = Color(0.23, 0.11, 0.13, 0.95)
const DEBUFF_BORDER_COLOR: Color = Color(0.86, 0.30, 0.34, 0.95)
const DEBUFF_TEXT_COLOR: Color = Color(0.98, 0.74, 0.74, 1.0)

const SHIELD_BG_COLOR: Color = Color(0.14, 0.17, 0.22, 0.95)
const SHIELD_BORDER_COLOR: Color = Color(0.72, 0.80, 0.88, 0.95)
const SHIELD_TEXT_COLOR: Color = Color(0.86, 0.91, 0.96, 1.0)

@onready var _icon_frame: PanelContainer = %IconFrame
@onready var _effect_icon: TextureRect = %EffectIcon
@onready var _effect_title_label: Label = %EffectTitleLabel
@onready var _effect_meta_label: Label = %EffectMetaLabel
@onready var _effect_desc_label: Label = %EffectDescLabel

var _status_id: String = ""
var _skill: SkillDefinition = null
var _owner_character: Character = null
var _stats_override: StatGroup = null
var _active_effect: StatusEffectInstance = null


func init(
	status_id: String,
	skill: SkillDefinition = null,
	owner_character: Character = null,
	stats_override: StatGroup = null,
	active_effect: StatusEffectInstance = null
) -> void:
	_disconnect_owner_signals()
	_active_effect = active_effect
	var clean_id: String = status_id.strip_edges()
	if clean_id.is_empty() and _active_effect != null and _active_effect.definition != null:
		clean_id = _active_effect.definition.id
	_status_id = clean_id
	_skill = skill
	_owner_character = owner_character
	_stats_override = stats_override
	_connect_owner_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is String or data is StringName:
		init(str(data))
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var status_id_val: String = str(dict.get("status_id", ""))
		var raw_skill: Variant = dict.get("skill", null)
		var skill_obj: SkillDefinition = raw_skill as SkillDefinition if raw_skill is SkillDefinition else null
		var raw_char: Variant = dict.get("character", null)
		var char_obj: Character = raw_char as Character if raw_char is Character else null
		var raw_stats: Variant = dict.get("stats_override", null)
		var stats_obj: StatGroup = raw_stats as StatGroup if raw_stats is StatGroup else null
		var raw_active: Variant = dict.get("active_effect", null)
		var active_obj: StatusEffectInstance = raw_active as StatusEffectInstance if raw_active is StatusEffectInstance else null
		init(status_id_val, skill_obj, char_obj, stats_obj, active_obj)
	else:
		init("")


func get_status_id() -> String:
	return _status_id


func get_status_definition() -> StatusEffectDefinition:
	if _active_effect != null and _active_effect.definition != null:
		return _active_effect.definition
	return StatusEffectDefinition.get_by_id(_status_id) if not _status_id.is_empty() else null


func get_active_effect() -> StatusEffectInstance:
	return _active_effect


func get_skill() -> SkillDefinition:
	return _skill


func get_owner_character() -> Character:
	return _owner_character


func get_title_label() -> Label:
	return _effect_title_label


func get_meta_label() -> Label:
	return _effect_meta_label


func get_description_label() -> Label:
	return _effect_desc_label


func _ready() -> void:
	_apply_data()


func _exit_tree() -> void:
	_disconnect_owner_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _connect_owner_signals() -> void:
	if _owner_character != null and not _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.connect(_on_owner_changed)


func _disconnect_owner_signals() -> void:
	if _owner_character != null and is_instance_valid(_owner_character) and _owner_character.changed.is_connected(_on_owner_changed):
		_owner_character.changed.disconnect(_on_owner_changed)


func _on_owner_changed() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	var status_def: StatusEffectDefinition = get_status_definition()
	if status_def == null:
		_icon_frame.visible = false
		_effect_icon.texture = null
		_effect_title_label.text = ""
		_effect_meta_label.text = ""
		_effect_meta_label.visible = false
		_effect_desc_label.text = ""
		return

	var bg_color: Color = BUFF_BG_COLOR
	var border_color: Color = BUFF_BORDER_COLOR
	var title_color: Color = BUFF_TEXT_COLOR
	if status_def.kind == CombatEnums.StatusKind.SHIELD or _status_id == "shield":
		bg_color = SHIELD_BG_COLOR
		border_color = SHIELD_BORDER_COLOR
		title_color = SHIELD_TEXT_COLOR
	elif status_def.is_debuff:
		bg_color = DEBUFF_BG_COLOR
		border_color = DEBUFF_BORDER_COLOR
		title_color = DEBUFF_TEXT_COLOR

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = border_color
	style.set_corner_radius_all(8)
	_icon_frame.add_theme_stylebox_override(&"panel", style)

	var icon_tex: Texture2D = status_def.get_icon_texture()
	_effect_icon.texture = icon_tex
	_icon_frame.visible = (icon_tex != null)

	var title_text: String = status_def.get_localized_name()
	if _active_effect != null and _active_effect.stacks > 1:
		title_text += " x%d" % _active_effect.stacks
	_effect_title_label.text = title_text
	_effect_title_label.add_theme_color_override(&"font_color", title_color)

	var meta_text: String = ""
	if _active_effect != null:
		var dur_text: String = tr("PARTY_STATUS_PERMANENT") if _active_effect.is_permanent() else SkillDescriptionFormatter.format_turns(_active_effect.remaining_turns)
		if status_def.kind == CombatEnums.StatusKind.SHIELD and _active_effect.potency > 0:
			meta_text = "%d - %s" % [_active_effect.potency, dur_text]
		else:
			meta_text = dur_text
	else:
		meta_text = _format_status_meta(_status_id)
	_effect_meta_label.text = meta_text
	_effect_meta_label.visible = not meta_text.is_empty()

	if status_def.id == "regen":
		_effect_desc_label.text = SkillDescriptionFormatter.format_regen_description(_owner_character, _stats_override)
	else:
		_effect_desc_label.text = status_def.get_localized_description()


func _format_status_meta(status_id: String) -> String:
	var fx: SkillEffectData = _find_matching_skill_effect(status_id)
	if fx == null:
		return ""
	var dur_str: String = SkillDescriptionFormatter.format_turns(fx.status_duration)
	if fx.kind == CombatEnums.SkillEffectKind.SHIELD:
		var skill_level: int = _owner_character.get_skill_level(_skill.id) if (_owner_character != null and _skill != null) else 1
		var amount_str: String = SkillDescriptionFormatter.format_scaling_amount(fx, _owner_character, _stats_override, skill_level)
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
