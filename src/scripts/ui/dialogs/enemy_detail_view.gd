class_name EnemyDetailView
extends PanelContainer

## Non-scrolling dialog inspecting an enemy's scaled combat stats, rewards, and interactive skills.
## Clicking active status chips or skill status keywords opens SkillEffectDetailView as a stacked keep-parent dialog.

const SKILL_EFFECT_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_effect_detail_view.tscn")

const BUFF_BG_COLOR: Color = Color(0.11, 0.21, 0.15, 0.95)
const BUFF_BORDER_COLOR: Color = Color(0.28, 0.78, 0.44, 0.95)
const BUFF_TEXT_COLOR: Color = Color(0.75, 0.96, 0.80, 1.0)

const DEBUFF_BG_COLOR: Color = Color(0.23, 0.11, 0.13, 0.95)
const DEBUFF_BORDER_COLOR: Color = Color(0.86, 0.30, 0.34, 0.95)
const DEBUFF_TEXT_COLOR: Color = Color(0.98, 0.74, 0.74, 1.0)

const SHIELD_BG_COLOR: Color = Color(0.14, 0.17, 0.22, 0.95)
const SHIELD_BORDER_COLOR: Color = Color(0.72, 0.80, 0.88, 0.95)
const SHIELD_TEXT_COLOR: Color = Color(0.86, 0.91, 0.96, 1.0)

const OUTLINE_COLOR: Color = Color(0.07, 0.065, 0.10, 1.0)
const STAT_VALUE_COLOR: Color = Color(0.92, 0.94, 0.98, 1.0)

@onready var _enemy_visuals: CharacterVisuals = %EnemyVisuals
@onready var _enemy_name_label: Label = %EnemyNameLabel
@onready var _boss_badge_label: Label = %BossBadgeLabel
@onready var _target_pref_badge: PanelContainer = %TargetPrefBadge
@onready var _target_pref_label: Label = %TargetPrefLabel
@onready var _overflow_badge: PanelContainer = %OverflowBadge
@onready var _overflow_badge_label: Label = %OverflowBadgeLabel
@onready var _rewards_row: HFlowContainer = %RewardsRow
@onready var _rewards_prefix_label: Label = %RewardsPrefixLabel
@onready var _rewards_exp_label: Label = %RewardsExpLabel
@onready var _rewards_aurum_label: Label = %RewardsAurumLabel
@onready var _stats_header_label: Label = %StatsHeaderLabel
@onready var _stats_grid: GridContainer = %StatsGrid
@onready var _active_effects_section: VBoxContainer = %ActiveEffectsSection
@onready var _active_effects_header_label: Label = %ActiveEffectsHeaderLabel
@onready var _no_active_effects_label: Label = %NoActiveEffectsLabel
@onready var _active_effects_row: HFlowContainer = %ActiveEffectsRow
@onready var _skills_header_label: Label = %SkillsHeaderLabel
@onready var _skills_list: VBoxContainer = %SkillsList
@onready var _no_skills_label: Label = %NoSkillsLabel

var _unit: CombatUnit = null
var _map_tier: int = 1
var _stage_number: int = 1
var _prestige_level: int = 0
var _modifiers: GlobalModifiers = GlobalModifiers.new()
var _rewards_text: String = ""
var _proxy_character: Character = null
var _dialogs_override: DialogService = null
var _skill_cards: Array[PanelContainer] = []
var _skill_rich_texts: Array[RichTextLabel] = []
var _skill_rt_connections: Array[Dictionary] = []
var _active_effect_chips: Array[PanelContainer] = []
var _active_effect_btn_connections: Array[Dictionary] = []


func init(
	unit: CombatUnit,
	map_tier: int = 1,
	stage_number: int = 1,
	dialogs_svc: DialogService = null,
	prestige_level: int = 0,
	modifiers: GlobalModifiers = null
) -> void:
	_unit = unit
	_map_tier = maxi(1, map_tier)
	_stage_number = maxi(1, stage_number)
	_prestige_level = maxi(0, prestige_level)
	_modifiers = GlobalModifiers.safe(modifiers).duplicate_mods()
	_proxy_character = null
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc
	_apply_data()


func init_data(data: Variant) -> void:
	if data is CombatUnit:
		init(data as CombatUnit, 1, 1)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_unit: Variant = dict.get("unit", null)
		var u_obj: CombatUnit = raw_unit as CombatUnit if raw_unit is CombatUnit else null
		var raw_dialogs: Variant = dict.get("dialogs", null)
		var d_obj: DialogService = raw_dialogs as DialogService if raw_dialogs is DialogService else null
		var raw_mods: Variant = dict.get("modifiers", null)
		var mods_obj: GlobalModifiers = null
		if raw_mods is GlobalModifiers:
			mods_obj = raw_mods as GlobalModifiers
		else:
			mods_obj = GlobalModifiers.new()
			mods_obj.exp_bonus_pct = maxf(0.0, float(dict.get("exp_bonus_pct", 0.0)))
			mods_obj.aurum_bonus_pct = maxf(0.0, float(dict.get("aurum_bonus_pct", 0.0)))
		init(
			u_obj,
			int(dict.get("map_tier", 1)),
			int(dict.get("stage_number", 1)),
			d_obj,
			int(dict.get("prestige_level", 0)),
			mods_obj
		)
	else:
		init(null, 1, 1)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func get_unit() -> CombatUnit:
	return _unit


func get_skill_card_count() -> int:
	return _skill_cards.size()


func get_skill_rich_texts() -> Array[RichTextLabel]:
	return _skill_rich_texts.duplicate()


func open_status_effect(status_id: String, skill: SkillDefinition = null) -> DialogView:
	var clean_id: String = status_id.strip_edges()
	if clean_id.is_empty():
		return null
	if StatusEffectDefinition.get_by_id(clean_id) == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	_play_link_feedback()
	var stats_ref: StatGroup = _unit.base_stats if _unit != null else null
	var effect_view: SkillEffectDetailView = SKILL_EFFECT_DETAIL_SCENE.instantiate() as SkillEffectDetailView
	effect_view.init(clean_id, skill, null, stats_ref, null)
	return dialogs_svc.open(effect_view, false)


func open_active_effect(inst: StatusEffectInstance) -> DialogView:
	if inst == null or inst.definition == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	_play_link_feedback()
	var stats_ref: StatGroup = _unit.base_stats if _unit != null else null
	var effect_view: SkillEffectDetailView = SKILL_EFFECT_DETAIL_SCENE.instantiate() as SkillEffectDetailView
	effect_view.init(inst.definition.id, null, null, stats_ref, inst)
	return dialogs_svc.open(effect_view, false)


func get_active_effect_chip_count() -> int:
	return _active_effect_chips.size()


func get_active_effect_chips() -> Array[PanelContainer]:
	return _active_effect_chips.duplicate()


func get_target_pref_text() -> String:
	return _target_pref_label.text if _target_pref_label != null else ""


func is_overflow_badge_visible() -> bool:
	return _overflow_badge != null and _overflow_badge.visible


func get_overflow_badge_text() -> String:
	return _overflow_badge_label.text if _overflow_badge_label != null else ""


func get_rewards_text() -> String:
	return _rewards_text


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
		if _overflow_badge != null:
			_overflow_badge.visible = false
		if _overflow_badge_label != null:
			_overflow_badge_label.text = ""
		_rewards_text = ""
		_rewards_exp_label.text = ""
		_rewards_aurum_label.text = ""
		_rewards_row.visible = false
		_active_effects_section.visible = false
		_no_active_effects_label.visible = false
		_active_effects_row.visible = false
		_no_skills_label.visible = false
		return

	_enemy_name_label.text = _unit.display_name
	_boss_badge_label.visible = _unit.is_boss

	var show_overflow: bool = _unit.has_overflow_boost()
	if _overflow_badge != null and _overflow_badge_label != null:
		_overflow_badge.visible = show_overflow
		_overflow_badge_label.text = (tr("ENEMY_OVERFLOW_BADGE_FMT") % [_unit.overflow_enemies, _unit.overflow_stat_multiplier]) if show_overflow else ""

	var edef: EnemyDefinition = _unit.enemy_def
	if edef != null:
		_target_pref_label.text = CombatEnums.get_target_preference_name(edef.target_preference)
		_target_pref_badge.visible = true
		var overflow_mult: float = _unit.overflow_stat_multiplier if show_overflow else 1.0
		var reward_mult: float = PrestigeScaling.compute_total_reward_multiplier(_prestige_level, overflow_mult)
		var exp_val: int = edef.calculate_exp_reward(_map_tier, _stage_number, reward_mult * _modifiers.get_exp_multiplier())
		var aurum_val: int = edef.calculate_aurum_reward(_map_tier, _stage_number, reward_mult * _modifiers.get_aurum_multiplier())
		_rewards_text = tr("ENEMY_INFO_REWARDS_FMT") % [exp_val, aurum_val]
		_rewards_prefix_label.text = tr("ENEMY_INFO_REWARD_PREFIX")
		_rewards_exp_label.text = "+%d" % exp_val
		_rewards_aurum_label.text = "+%d" % aurum_val
		_rewards_row.visible = true
		_enemy_visuals.modulate = edef.visual_tint
		if edef.sprite_texture != null:
			_enemy_visuals.init_static_sprite(edef.sprite_texture)
		else:
			if _proxy_character == null:
				_proxy_character = Character.new(
					_unit.uid,
					_unit.display_name,
					0,
					"",
					0,
					edef.archetype_class_id
				)
			_enemy_visuals.init(_proxy_character)
	else:
		if not _unit.is_hero:
			_target_pref_label.text = CombatEnums.get_target_preference_name(CombatEnums.TargetPreference.FRONT_FIRST)
			_target_pref_badge.visible = true
		else:
			_target_pref_label.text = ""
			_target_pref_badge.visible = false
		_rewards_text = ""
		_rewards_exp_label.text = ""
		_rewards_aurum_label.text = ""
		_rewards_row.visible = false
		_enemy_visuals.modulate = Color.WHITE
		_enemy_visuals.init(_unit.character)

	_build_stats_grid()
	_build_active_effects_list()
	_build_skills_list()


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
		_active_effects_section.visible = false
		_no_active_effects_label.visible = false
		_active_effects_row.visible = false
		return

	_active_effects_section.visible = true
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
	open_active_effect(inst)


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
	open_status_effect(status_id, skill)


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
