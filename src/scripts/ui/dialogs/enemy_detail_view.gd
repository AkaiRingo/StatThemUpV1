class_name EnemyDetailView
extends PanelContainer

## Non-scrolling dialog inspecting an enemy's scaled combat stats, rewards, and interactive skills.

const BUFF_BG_COLOR: Color = Color(0.11, 0.21, 0.15, 0.95)
const BUFF_BORDER_COLOR: Color = Color(0.28, 0.78, 0.44, 0.95)
const BUFF_TEXT_COLOR: Color = Color(0.75, 0.96, 0.80, 1.0)

const DEBUFF_BG_COLOR: Color = Color(0.23, 0.11, 0.13, 0.95)
const DEBUFF_BORDER_COLOR: Color = Color(0.86, 0.30, 0.34, 0.95)
const DEBUFF_TEXT_COLOR: Color = Color(0.98, 0.74, 0.74, 1.0)

const SHIELD_BG_COLOR: Color = Color(0.12, 0.18, 0.25, 0.95)
const SHIELD_BORDER_COLOR: Color = Color(0.38, 0.70, 0.96, 0.95)
const SHIELD_TEXT_COLOR: Color = Color(0.78, 0.90, 0.99, 1.0)

const OUTLINE_COLOR: Color = Color(0.07, 0.065, 0.10, 1.0)
const STAT_VALUE_COLOR: Color = Color(0.92, 0.94, 0.98, 1.0)

@onready var _enemy_visuals: CharacterVisuals = %EnemyVisuals
@onready var _enemy_name_label: Label = %EnemyNameLabel
@onready var _boss_badge_label: Label = %BossBadgeLabel
@onready var _target_pref_badge: PanelContainer = %TargetPrefBadge
@onready var _target_pref_label: Label = %TargetPrefLabel
@onready var _rewards_label: Label = %RewardsLabel
@onready var _stats_header_label: Label = %StatsHeaderLabel
@onready var _stats_grid: GridContainer = %StatsGrid
@onready var _active_effects_header_label: Label = %ActiveEffectsHeaderLabel
@onready var _no_active_effects_label: Label = %NoActiveEffectsLabel
@onready var _active_effects_row: HFlowContainer = %ActiveEffectsRow
@onready var _skills_header_label: Label = %SkillsHeaderLabel
@onready var _skills_list: VBoxContainer = %SkillsList
@onready var _no_skills_label: Label = %NoSkillsLabel
@onready var _effect_info_panel: PanelContainer = %EffectInfoPanel
@onready var _effect_icon: TextureRect = %EffectIcon
@onready var _effect_title_label: Label = %EffectTitleLabel
@onready var _effect_meta_label: Label = %EffectMetaLabel
@onready var _effect_desc_label: Label = %EffectDescLabel

var _unit: CombatUnit = null
var _map_tier: int = 1
var _stage_number: int = 1
var _proxy_character: Character = null
var _skill_cards: Array[PanelContainer] = []
var _skill_rich_texts: Array[RichTextLabel] = []
var _skill_rt_connections: Array[Dictionary] = []
var _active_effect_chips: Array[PanelContainer] = []
var _active_effect_btn_connections: Array[Dictionary] = []
var _selected_status_id: String = ""
var _selected_skill: SkillDefinition = null
var _selected_active_effect: StatusEffectInstance = null


func init(unit: CombatUnit, map_tier: int = 1, stage_number: int = 1) -> void:
	_unit = unit
	_map_tier = maxi(1, map_tier)
	_stage_number = maxi(1, stage_number)
	_proxy_character = null
	_selected_status_id = ""
	_selected_skill = null
	_selected_active_effect = null
	_apply_data()


func init_data(data: Variant) -> void:
	if data is CombatUnit:
		init(data as CombatUnit, 1, 1)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_unit: Variant = dict.get("unit", null)
		var u_obj: CombatUnit = raw_unit as CombatUnit if raw_unit is CombatUnit else null
		init(u_obj, int(dict.get("map_tier", 1)), int(dict.get("stage_number", 1)))
	else:
		init(null, 1, 1)


func get_unit() -> CombatUnit:
	return _unit


func get_skill_card_count() -> int:
	return _skill_cards.size()


func get_skill_rich_texts() -> Array[RichTextLabel]:
	return _skill_rich_texts.duplicate()


func is_effect_info_visible() -> bool:
	return _effect_info_panel != null and _effect_info_panel.visible


func get_selected_status_id() -> String:
	return _selected_status_id


func get_active_effect_chip_count() -> int:
	return _active_effect_chips.size()


func get_active_effect_chips() -> Array[PanelContainer]:
	return _active_effect_chips.duplicate()


func get_target_pref_text() -> String:
	return _target_pref_label.text if _target_pref_label != null else ""


func refresh() -> void:
	_apply_data()


func _ready() -> void:
	_apply_data()


func _exit_tree() -> void:
	_disconnect_active_effect_signals()
	_active_effect_chips.clear()
	_disconnect_skill_rt_signals()
	_skill_cards.clear()
	_skill_rich_texts.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	_stats_header_label.text = tr("ENEMY_INFO_STATS")
	_active_effects_header_label.text = tr("ENEMY_INFO_ACTIVE_EFFECTS")
	_no_active_effects_label.text = tr("ENEMY_INFO_NO_ACTIVE_EFFECTS")
	_skills_header_label.text = tr("ENEMY_INFO_SKILLS")
	_no_skills_label.text = tr("ENEMY_INFO_NO_SKILLS")
	_boss_badge_label.text = "[%s]" % tr("WORLD_MAP_BOSS_BADGE")

	_clear_container(_stats_grid)
	_clear_active_effects()
	_clear_skills_list()

	if _unit == null:
		_enemy_name_label.text = ""
		_boss_badge_label.visible = false
		_target_pref_label.text = ""
		_target_pref_badge.visible = false
		_rewards_label.text = ""
		_rewards_label.visible = false
		_no_active_effects_label.visible = true
		_active_effects_row.visible = false
		_no_skills_label.visible = false
		_effect_info_panel.visible = false
		return

	_enemy_name_label.text = _unit.display_name
	_boss_badge_label.visible = _unit.is_boss

	var edef: EnemyDefinition = _unit.enemy_def
	if edef != null:
		_target_pref_label.text = CombatEnums.get_target_preference_name(edef.target_preference)
		_target_pref_badge.visible = true
		var exp_val: int = edef.calculate_exp_reward(_map_tier, _stage_number)
		var aurum_val: int = edef.calculate_aurum_reward(_map_tier, _stage_number)
		_rewards_label.text = tr("ENEMY_INFO_REWARDS_FMT") % [exp_val, aurum_val]
		_rewards_label.visible = true
		if _proxy_character == null:
			_proxy_character = Character.new(
				_unit.uid,
				_unit.display_name,
				0,
				"",
				0,
				edef.archetype_class_id
			)
		_enemy_visuals.modulate = edef.visual_tint
		_enemy_visuals.init(_proxy_character)
	else:
		if not _unit.is_hero:
			_target_pref_label.text = CombatEnums.get_target_preference_name(CombatEnums.TargetPreference.FRONT_FIRST)
			_target_pref_badge.visible = true
		else:
			_target_pref_label.text = ""
			_target_pref_badge.visible = false
		_rewards_label.text = ""
		_rewards_label.visible = false
		_enemy_visuals.modulate = Color.WHITE
		_enemy_visuals.init(_unit.character)

	_build_stats_grid()
	_build_active_effects_list()
	_build_skills_list()
	_refresh_effect_info()


func _build_stats_grid() -> void:
	var rows: Array[Dictionary] = [
		{
			"name": _short_stat_name(StatEnums.Type.MAX_HEALTH),
			"value": "%d / %d" % [maxi(0, _unit.current_hp), _unit.max_hp],
		},
		{
			"name": _short_stat_name(StatEnums.Type.MAX_MANA),
			"value": "%d / %d" % [maxi(0, _unit.current_mana), _unit.max_mana],
		},
		{
			"name": _short_stat_name(StatEnums.Type.P_DAMAGE),
			"value": str(_unit.get_effective_stat(StatEnums.Type.P_DAMAGE)),
		},
		{
			"name": _short_stat_name(StatEnums.Type.M_DAMAGE),
			"value": str(_unit.get_effective_stat(StatEnums.Type.M_DAMAGE)),
		},
		{
			"name": _short_stat_name(StatEnums.Type.P_DEFENSE),
			"value": str(_unit.get_effective_stat(StatEnums.Type.P_DEFENSE)),
		},
		{
			"name": _short_stat_name(StatEnums.Type.M_DEFENSE),
			"value": str(_unit.get_effective_stat(StatEnums.Type.M_DEFENSE)),
		},
		{
			"name": _short_stat_name(StatEnums.Type.INITIATIVE),
			"value": str(_unit.get_effective_stat(StatEnums.Type.INITIATIVE)),
		},
		{
			"name": _short_stat_name(StatEnums.Type.CRIT_CHANCE),
			"value": str(_unit.get_effective_stat(StatEnums.Type.CRIT_CHANCE)),
		},
	]

	for entry: Dictionary in rows:
		var cell: HBoxContainer = HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 8)

		var name_lbl: Label = Label.new()
		name_lbl.text = str(entry["name"])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_color_override("font_color", Color(0.76, 0.80, 0.90, 1.0))
		name_lbl.clip_text = true
		cell.add_child(name_lbl)

		var val_lbl: Label = Label.new()
		val_lbl.text = str(entry["value"])
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.add_theme_color_override("font_color", STAT_VALUE_COLOR)
		val_lbl.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
		val_lbl.add_theme_constant_override("outline_size", 3)
		cell.add_child(val_lbl)

		_stats_grid.add_child(cell)


func _build_active_effects_list() -> void:
	var active: Array[StatusEffectInstance] = []
	for inst: StatusEffectInstance in _unit.status_effects:
		if inst != null and not inst.is_expired() and inst.definition != null:
			active.append(inst)

	if active.is_empty():
		_no_active_effects_label.visible = true
		_active_effects_row.visible = false
		return

	_no_active_effects_label.visible = false
	_active_effects_row.visible = true
	for inst: StatusEffectInstance in active:
		var chip: PanelContainer = _build_active_effect_chip(inst)
		_active_effect_chips.append(chip)
		_active_effects_row.add_child(chip)


func _build_active_effect_chip(inst: StatusEffectInstance) -> PanelContainer:
	var status_def: StatusEffectDefinition = inst.definition
	var bg_color: Color = BUFF_BG_COLOR
	var border_color: Color = BUFF_BORDER_COLOR
	var text_color: Color = BUFF_TEXT_COLOR
	if status_def.kind == CombatEnums.StatusKind.SHIELD or status_def.id == "shield":
		bg_color = SHIELD_BG_COLOR
		border_color = SHIELD_BORDER_COLOR
		text_color = SHIELD_TEXT_COLOR
	elif status_def.is_debuff:
		bg_color = DEBUFF_BG_COLOR
		border_color = DEBUFF_BORDER_COLOR
		text_color = DEBUFF_TEXT_COLOR

	var chip: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = border_color
	style.set_corner_radius_all(6)
	style.content_margin_left = 8
	style.content_margin_top = 4
	style.content_margin_right = 8
	style.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", style)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 6)
	chip.add_child(hbox)

	var icon_tex: Texture2D = status_def.get_icon_texture()
	if icon_tex != null:
		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(36, 36)
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = icon_tex
		hbox.add_child(icon_rect)

	var label_parts: String = status_def.get_localized_name()
	if inst.stacks > 1:
		label_parts += " x%d" % inst.stacks
	if status_def.kind == CombatEnums.StatusKind.SHIELD and inst.potency > 0:
		label_parts += " %d" % inst.potency
	var dur_label: String = tr("PARTY_STATUS_PERMANENT") if inst.is_permanent() else SkillDescriptionFormatter.format_turns(inst.remaining_turns)
	label_parts += " (%s)" % dur_label

	var lbl: Label = Label.new()
	lbl.name = "EffectChipLabel"
	lbl.text = label_parts
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_color_override("font_color", text_color)
	lbl.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	lbl.add_theme_constant_override("outline_size", 2)
	hbox.add_child(lbl)

	var btn: Button = Button.new()
	btn.name = "EffectChipButton"
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cb: Callable = _on_active_effect_chip_pressed.bind(inst)
	btn.pressed.connect(cb)
	_active_effect_btn_connections.append({"btn": btn, "cb": cb})
	chip.add_child(btn)

	return chip


func _on_active_effect_chip_pressed(inst: StatusEffectInstance) -> void:
	if inst == null or inst.definition == null:
		return
	if _selected_active_effect == inst:
		_selected_active_effect = null
		_selected_status_id = ""
		_selected_skill = null
	else:
		_selected_active_effect = inst
		_selected_status_id = inst.definition.id
		_selected_skill = null
	_play_link_feedback()
	_refresh_effect_info()


func _build_skills_list() -> void:
	if _unit.skills.is_empty():
		_no_skills_label.visible = true
		return

	_no_skills_label.visible = false
	for skill: SkillDefinition in _unit.skills:
		if skill == null:
			continue
		var card: PanelContainer = _build_skill_card(skill)
		_skill_cards.append(card)
		_skills_list.add_child(card)


func _build_skill_card(skill: SkillDefinition) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = &"InsetPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(56, 56)
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = skill.get_icon_texture()
	hbox.add_child(icon_rect)

	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(right_vbox)

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	right_vbox.add_child(header_row)

	var name_lbl: Label = Label.new()
	name_lbl.name = "SkillNameLabel"
	name_lbl.text = skill.get_localized_name()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38, 1.0))
	name_lbl.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	name_lbl.add_theme_constant_override("outline_size", 3)
	name_lbl.clip_text = true
	header_row.add_child(name_lbl)

	var meta_lbl: Label = Label.new()
	meta_lbl.name = "SkillMetaLabel"
	var mana_str: String = "%d MP" % skill.mana_cost
	var cd_str: String = SkillDescriptionFormatter.format_turns(skill.cooldown_turns) if skill.cooldown_turns > 0 else "0"
	meta_lbl.text = "%s | %s" % [mana_str, cd_str] if skill.cooldown_turns > 0 else mana_str
	meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta_lbl.add_theme_color_override("font_color", Color(0.46, 0.78, 0.98, 1.0))
	header_row.add_child(meta_lbl)

	var rt: RichTextLabel = RichTextLabel.new()
	rt.name = "SkillDescRichText"
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.meta_underlined = true
	rt.add_theme_color_override("default_color", Color(0.88, 0.90, 0.95, 1.0))
	rt.add_theme_constant_override("line_separation", 4)
	rt.add_theme_font_size_override("normal_font_size", 48)
	rt.text = SkillDescriptionFormatter.format_bbcode(skill, null, _unit.base_stats)
	var cb: Callable = _on_skill_meta_clicked.bind(skill)
	rt.meta_clicked.connect(cb)
	_skill_rich_texts.append(rt)
	_skill_rt_connections.append({"rt": rt, "cb": cb})
	right_vbox.add_child(rt)

	return card


func _on_skill_meta_clicked(meta: Variant, skill: SkillDefinition) -> void:
	var meta_str: String = str(meta)
	if not meta_str.begins_with("status:"):
		return
	var status_id: String = meta_str.substr(7).strip_edges()
	if status_id.is_empty():
		return
	if _selected_active_effect == null and _selected_status_id == status_id and _selected_skill == skill:
		_selected_status_id = ""
		_selected_skill = null
	else:
		if StatusEffectDefinition.get_by_id(status_id) == null:
			return
		_selected_active_effect = null
		_selected_status_id = status_id
		_selected_skill = skill
	_play_link_feedback()
	_refresh_effect_info()


func _refresh_effect_info() -> void:
	if not is_node_ready():
		return
	var status_def: StatusEffectDefinition = (
		_selected_active_effect.definition
		if _selected_active_effect != null
		else (
			StatusEffectDefinition.get_by_id(_selected_status_id)
			if not _selected_status_id.is_empty()
			else null
		)
	)
	if status_def == null:
		_effect_info_panel.visible = false
		return

	_effect_info_panel.visible = true
	var bg_color: Color = BUFF_BG_COLOR
	var border_color: Color = BUFF_BORDER_COLOR
	var title_color: Color = BUFF_TEXT_COLOR
	if status_def.kind == CombatEnums.StatusKind.SHIELD or status_def.id == "shield":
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

	var title_text: String = status_def.get_localized_name()
	if _selected_active_effect != null and _selected_active_effect.stacks > 1:
		title_text += " x%d" % _selected_active_effect.stacks
	_effect_title_label.text = title_text
	_effect_title_label.add_theme_color_override("font_color", title_color)

	var meta_text: String = ""
	if _selected_active_effect != null:
		var dur_text: String = tr("PARTY_STATUS_PERMANENT") if _selected_active_effect.is_permanent() else SkillDescriptionFormatter.format_turns(_selected_active_effect.remaining_turns)
		if status_def.kind == CombatEnums.StatusKind.SHIELD and _selected_active_effect.potency > 0:
			meta_text = "%d - %s" % [_selected_active_effect.potency, dur_text]
		else:
			meta_text = dur_text
	else:
		meta_text = _format_status_meta(_selected_skill, _selected_status_id)
	_effect_meta_label.text = meta_text
	_effect_meta_label.visible = not meta_text.is_empty()

	var stats_ref: StatGroup = _unit.base_stats if _unit != null else null
	if status_def.id == "regen":
		_effect_desc_label.text = SkillDescriptionFormatter.format_regen_description(null, stats_ref)
	else:
		_effect_desc_label.text = status_def.get_localized_description()


func _format_status_meta(skill: SkillDefinition, status_id: String) -> String:
	var fx: SkillEffectData = _find_matching_skill_effect(skill, status_id)
	if fx == null:
		return ""
	var dur_str: String = SkillDescriptionFormatter.format_turns(fx.status_duration)
	if fx.kind == CombatEnums.SkillEffectKind.SHIELD:
		var stats_ref: StatGroup = _unit.base_stats if _unit != null else null
		var amount_str: String = SkillDescriptionFormatter.format_scaling_amount(fx, null, stats_ref)
		return "%s - %s" % [amount_str, dur_str]
	if fx.status_chance < 0.999:
		var chance_str: String = tr("SKILL_EFFECT_STATUS_CHANCE_FMT") % roundi(fx.status_chance * 100.0)
		return "%s - %s" % [chance_str, dur_str]
	return dur_str


func _find_matching_skill_effect(skill: SkillDefinition, status_id: String) -> SkillEffectData:
	if skill == null:
		return null
	for fx: SkillEffectData in skill.effects:
		if fx == null:
			continue
		if fx.kind == CombatEnums.SkillEffectKind.APPLY_STATUS and fx.status_id == status_id:
			return fx
		if fx.kind == CombatEnums.SkillEffectKind.SHIELD and (fx.status_id == status_id or status_id == "shield"):
			return fx
	return null


func _short_stat_name(stat_type: StatEnums.Type) -> String:
	var s: String = StatEnums.get_short_name(stat_type)
	return s if not s.is_empty() else StatEnums.get_long_name(stat_type)


func _clear_active_effects() -> void:
	_disconnect_active_effect_signals()
	_active_effect_chips.clear()
	_clear_container(_active_effects_row)


func _disconnect_active_effect_signals() -> void:
	for conn: Dictionary in _active_effect_btn_connections:
		var btn: Button = conn.get("btn", null) as Button
		var cb: Callable = conn.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_active_effect_btn_connections.clear()


func _clear_skills_list() -> void:
	_disconnect_skill_rt_signals()
	_skill_cards.clear()
	_skill_rich_texts.clear()
	_clear_container(_skills_list)


func _disconnect_skill_rt_signals() -> void:
	for conn: Dictionary in _skill_rt_connections:
		var rt: RichTextLabel = conn.get("rt", null) as RichTextLabel
		var cb: Callable = conn.get("cb", Callable()) as Callable
		if rt != null and is_instance_valid(rt) and cb.is_valid() and rt.meta_clicked.is_connected(cb):
			rt.meta_clicked.disconnect(cb)
	_skill_rt_connections.clear()


func _clear_container(container: Container) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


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
