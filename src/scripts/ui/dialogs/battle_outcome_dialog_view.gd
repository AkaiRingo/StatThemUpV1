class_name BattleOutcomeDialogView
extends PanelContainer

## Standard dialog showing battle outcome summary, participating heroes with EXP progress, and earned loot.

signal confirmed()
signal auto_close_completed()
signal stop_loop_requested()
signal replay_requested(record: CombatReplayRecord)

const CHARACTER_VISUALS_SCENE: PackedScene = preload("res://scenes/ui/components/character_visuals.tscn")
const EXP_PROGRESS_SCENE: PackedScene = preload("res://scenes/ui/components/exp_progress_view.tscn")
const BACKDROP_SHADER: Shader = preload("res://assets/shaders/member_card_backdrop.gdshader")
const OutcomeFxClass: GDScript = preload("res://scripts/ui/components/battle_outcome_fx.gd")

const DEFAULT_AUTO_LOOP_DELAY_SEC: float = 5.0
const HERO_PORTRAIT_CLIP_SIZE: Vector2 = Vector2(116.0, 116.0)
const LOOT_SLOT_SIZE: Vector2 = HERO_PORTRAIT_CLIP_SIZE
const LOOT_SLOTS_PER_ROW: int = 6
const HERO_PORTRAIT_BORDER_WIDTH: int = 3
const HERO_PORTRAIT_CORNER_RADIUS: int = 6
const HERO_VISUALS_SIZE: Vector2 = Vector2(116.0, 116.0)
const HERO_VISUALS_OFFSET: Vector2 = Vector2(0.0, 0.0)
const VICTORY_TITLE_COLOR: Color = Color(0.98, 0.84, 0.38, 1.0)
const DEFEAT_TITLE_COLOR: Color = Color(0.95, 0.38, 0.38, 1.0)
const DETAILS_NORMAL_COLOR: Color = Color(0.92, 0.95, 1.0, 1.0)
const EXP_GAINED_COLOR: Color = Color(0.42, 0.90, 0.54, 1.0)
const SKILL_EXP_COLOR: Color = Color(0.54, 0.84, 1.0, 1.0)
const LEVEL_UP_COLOR: Color = Color(0.98, 0.84, 0.38, 1.0)
const OUTLINE_COLOR: Color = Color(0.07, 0.065, 0.10, 1.0)

@onready var _outcome_title_label: Label = %OutcomeTitleLabel
@onready var _stage_subtitle_label: Label = %StageSubtitleLabel
@onready var _outcome_details_label: Label = %OutcomeDetailsLabel
@onready var _content_vbox: VBoxContainer = %ContentVBox
@onready var _heroes_section: VBoxContainer = %HeroesSection
@onready var _heroes_header_label: Label = %HeroesHeaderLabel
@onready var _heroes_list: VBoxContainer = %HeroesList
@onready var _loot_section: VBoxContainer = %LootSection
@onready var _loot_header_label: Label = %LootHeaderLabel
@onready var _outcome_loot_grid: ItemGridView = %OutcomeLootGrid
@onready var _replay_row: HBoxContainer = %ReplayRow
@onready var _replay_button: Button = %ReplayButton
@onready var _action_row: HBoxContainer = %ActionRow
@onready var _stop_loop_button: Button = %StopLoopButton
@onready var _confirm_button: Button = %ConfirmButton

var _result: CombatResult = null
var _afk_result: AfkClaimResult = null
var _replay_record: CombatReplayRecord = null
var _participants: Array[Dictionary] = []
var _hero_rows: Array[PanelContainer] = []
var _dialogs_override: DialogService = null
var _auto_close_enabled: bool = false
var _auto_close_remaining: float = 0.0
var _outcome_fx: OutcomeFxClass = null
var _hero_row_fx_meta: Array[Dictionary] = []
var _celebration_generation: int = 0


func init(
	result: CombatResult,
	participants: Array[Dictionary],
	dialogs_svc: DialogService = null
) -> void:
	_result = result
	_afk_result = null
	_participants.clear()
	for entry: Dictionary in participants:
		if entry != null:
			_participants.append(entry.duplicate())
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc
	_apply_data()


func init_afk_claim(
	claim_result: AfkClaimResult,
	participants: Array[Dictionary],
	dialogs_svc: DialogService = null
) -> void:
	_result = null
	_afk_result = claim_result
	_participants.clear()
	for entry: Dictionary in participants:
		if entry != null:
			_participants.append(entry.duplicate())
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var typed_participants: Array[Dictionary] = []
		var raw_parts: Variant = dict.get("participants", [])
		if raw_parts is Array:
			for entry: Variant in raw_parts as Array:
				if entry is Dictionary:
					typed_participants.append((entry as Dictionary).duplicate())
		var raw_dlgs: Variant = dict.get("dialogs", null)
		var dlgs_obj: DialogService = raw_dlgs as DialogService if raw_dlgs is DialogService else null
		var raw_afk: Variant = dict.get("afk_result", null)
		if raw_afk is AfkClaimResult:
			init_afk_claim(raw_afk as AfkClaimResult, typed_participants, dlgs_obj)
			return
		var raw_result: Variant = dict.get("result", null)
		var res_obj: CombatResult = raw_result as CombatResult if raw_result is CombatResult else null
		init(res_obj, typed_participants, dlgs_obj)
	else:
		init(null, [], null)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _outcome_loot_grid != null:
		_outcome_loot_grid.set_dialog_service(_resolve_dialogs())


func get_result() -> CombatResult:
	return _result


func get_afk_result() -> AfkClaimResult:
	return _afk_result


func get_hero_row_count() -> int:
	return _hero_rows.size()


func get_hero_rows() -> Array[PanelContainer]:
	return _hero_rows.duplicate()


func get_loot_grid() -> ItemGridView:
	return _outcome_loot_grid


func get_confirm_button() -> Button:
	return _confirm_button


func get_stop_loop_button() -> Button:
	return _stop_loop_button


func set_replay_record(record: CombatReplayRecord) -> void:
	_replay_record = record
	_update_replay_button_ui()


func get_replay_record() -> CombatReplayRecord:
	return _replay_record


func get_replay_button() -> Button:
	return _replay_button


func enable_auto_close(delay_seconds: float = DEFAULT_AUTO_LOOP_DELAY_SEC) -> void:
	_auto_close_enabled = true
	_auto_close_remaining = maxf(0.1, delay_seconds)
	_update_auto_close_ui()


func cancel_auto_close() -> void:
	_auto_close_enabled = false
	_auto_close_remaining = 0.0
	_update_auto_close_ui()


func is_auto_close_active() -> bool:
	return _auto_close_enabled


func get_auto_close_remaining() -> float:
	return _auto_close_remaining


func get_outcome_fx() -> OutcomeFxClass:
	return _outcome_fx


func is_celebration_playing() -> bool:
	return _outcome_fx != null and is_instance_valid(_outcome_fx) and _outcome_fx.is_celebrating()


func skip_celebration() -> void:
	if _outcome_fx != null and is_instance_valid(_outcome_fx):
		_outcome_fx.finish_immediately()


func _ready() -> void:
	if _replay_button != null:
		ButtonFeedback.attach(_replay_button, "ui_click", HapticsService.Preset.TAP)
		if not _replay_button.pressed.is_connected(_on_replay_pressed):
			_replay_button.pressed.connect(_on_replay_pressed)
	ButtonFeedback.attach(_stop_loop_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_confirm_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _stop_loop_button.pressed.is_connected(_on_stop_loop_pressed):
		_stop_loop_button.pressed.connect(_on_stop_loop_pressed)
	if not _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.connect(_on_confirm_pressed)
	_outcome_loot_grid.set_slot_alignment(FlowContainer.ALIGNMENT_CENTER)
	_ensure_outcome_fx()
	_apply_data()


func _exit_tree() -> void:
	_celebration_generation += 1
	_auto_close_enabled = false
	if _outcome_fx != null and is_instance_valid(_outcome_fx):
		_outcome_fx.clear()
	if _replay_button != null and is_instance_valid(_replay_button) and _replay_button.pressed.is_connected(_on_replay_pressed):
		_replay_button.pressed.disconnect(_on_replay_pressed)
	if _stop_loop_button != null and is_instance_valid(_stop_loop_button) and _stop_loop_button.pressed.is_connected(_on_stop_loop_pressed):
		_stop_loop_button.pressed.disconnect(_on_stop_loop_pressed)
	if _confirm_button != null and is_instance_valid(_confirm_button) and _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.disconnect(_on_confirm_pressed)


func _process(delta: float) -> void:
	if not _auto_close_enabled or not visible or not is_inside_tree():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc != null:
		var top_dlg: DialogView = dialogs_svc.get_current_dialog()
		if top_dlg != null and not top_dlg.get_content_container().is_ancestor_of(self):
			return
	_auto_close_remaining = maxf(0.0, _auto_close_remaining - delta)
	_update_auto_close_ui()
	if _auto_close_remaining <= 0.0:
		_auto_close_enabled = false
		_close_self_if_top()
		auto_close_completed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not is_inside_tree() or not is_celebration_playing():
		return
	var tap_pos: Vector2 = Vector2.ZERO
	var is_tap: bool = false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tap_pos = mb.position
			is_tap = true
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			tap_pos = st.position
			is_tap = true
	if not is_tap:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc != null:
		var top_dlg: DialogView = dialogs_svc.get_current_dialog()
		if top_dlg != null and not top_dlg.get_content_container().is_ancestor_of(self):
			return
	var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * tap_pos
	if Rect2(Vector2.ZERO, size).has_point(local_pt):
		skip_celebration()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data(false)


func _apply_data(play_celebration: bool = true) -> void:
	if not is_node_ready():
		return

	_celebration_generation += 1
	_hero_row_fx_meta.clear()
	if _outcome_fx != null and is_instance_valid(_outcome_fx):
		_outcome_fx.clear()

	_confirm_button.text = tr("BTN_CONFIRM")
	_heroes_header_label.text = tr("BATTLE_OUTCOME_PARTY")
	_loot_header_label.text = tr("BATTLE_VIEW_LOOT")
	_clear_hero_rows()

	if _result == null and _afk_result == null:
		_outcome_title_label.text = ""
		_stage_subtitle_label.text = ""
		_stage_subtitle_label.visible = false
		_outcome_details_label.text = ""
		_outcome_details_label.visible = false
		_heroes_section.visible = false
		_clear_loot_section()
		_content_vbox.visible = false
		_update_auto_close_ui()
		return

	if _afk_result != null:
		_outcome_title_label.text = tr("AFK_CLAIM_TITLE")
		_outcome_title_label.add_theme_color_override("font_color", VICTORY_TITLE_COLOR)
		var stage_sub: String = _format_stage_subtitle(_afk_result.map_id, _afk_result.stage_number, _afk_result.prestige_level)
		var afk_secs: int = _afk_result.total_afk_seconds if _afk_result.total_afk_seconds > 0 else (_afk_result.elapsed_seconds_consumed + _afk_result.remainder_seconds_preserved)
		var dur_fmt_key: String = "AFK_DURATION_CAPPED_FMT" if _afk_result.was_capped else "AFK_DURATION_FMT"
		var dur_txt: String = tr(dur_fmt_key) % _format_afk_duration(afk_secs)
		var vic_txt: String = tr("AFK_CLAIMED_VICTORY_ONE") if _afk_result.victories_claimed == 1 else (tr("AFK_CLAIMED_VICTORIES_FMT") % _afk_result.victories_claimed)
		_outcome_subtitle_set(stage_sub, "%s   |   %s" % [dur_txt, vic_txt])
		_outcome_details_label.text = ""
		_outcome_details_label.visible = false
		var afk_currencies: Array[CurrencyRewardEntry] = []
		if _afk_result.exp_awarded > 0:
			afk_currencies.append(CurrencyRewardEntry.create_exp(_afk_result.exp_awarded))
		if _afk_result.aurum_awarded > 0:
			afk_currencies.append(CurrencyRewardEntry.create_aurum(_afk_result.aurum_awarded))
		_apply_loot_stacks(_afk_result.granted_stacks, _afk_result.recruited_characters, afk_currencies)
	else:
		_stage_subtitle_label.text = _format_stage_subtitle(_result.map_id, _result.stage_number, _result.prestige_level)
		_stage_subtitle_label.visible = not _stage_subtitle_label.text.is_empty()

		if _result.outcome == CombatResult.Outcome.VICTORY:
			_outcome_title_label.text = tr("BATTLE_VICTORY")
			_outcome_title_label.add_theme_color_override("font_color", VICTORY_TITLE_COLOR)
			_outcome_details_label.text = ""
			_outcome_details_label.visible = false
			var vic_currencies: Array[CurrencyRewardEntry] = []
			if _result.exp_awarded > 0:
				vic_currencies.append(CurrencyRewardEntry.create_exp(_result.exp_awarded))
			var fc_aurum: int = _result.first_clear_aurum_awarded if _result.was_first_clear else 0
			var total_aurum: int = maxi(_result.aurum_awarded, fc_aurum)
			if total_aurum > 0:
				var aurum_only_from_fc: bool = (
					_result.was_first_clear
					and fc_aurum > 0
					and _result.aurum_awarded <= fc_aurum
				)
				vic_currencies.append(CurrencyRewardEntry.create_aurum(total_aurum, aurum_only_from_fc))
			if _result.was_first_clear and _result.first_clear_mastery_exp_awarded > 0:
				vic_currencies.append(CurrencyRewardEntry.create_mastery_exp(_result.first_clear_mastery_exp_awarded, true))
			var fc_stacks: Array[ItemStack] = []
			if _result.was_first_clear:
				fc_stacks = _result.first_clear_granted_stacks
			var vic_stacks: Array[ItemStack] = _combine_loot_stacks(_result.granted_stacks, fc_stacks)
			var vic_recruits: Array[Character] = []
			for r_ch: Character in _result.recruited_characters:
				if r_ch != null:
					vic_recruits.append(r_ch)
			if _result.was_first_clear:
				for fc_ch: Character in _result.first_clear_recruited_characters:
					if fc_ch != null:
						vic_recruits.append(fc_ch)
			_apply_loot_stacks(vic_stacks, vic_recruits, vic_currencies)
		else:
			_outcome_title_label.text = tr("BATTLE_DEFEAT")
			_outcome_title_label.add_theme_color_override("font_color", DEFEAT_TITLE_COLOR)
			if _result.timed_out:
				_outcome_details_label.text = tr("BATTLE_TIME_UP")
				_outcome_details_label.add_theme_color_override("font_color", DEFEAT_TITLE_COLOR)
				_outcome_details_label.visible = true
			else:
				_outcome_details_label.text = ""
				_outcome_details_label.visible = false
			_clear_loot_section()

	var show_exp_section: bool = (_afk_result != null) or (_result != null and _result.outcome == CombatResult.Outcome.VICTORY)
	if show_exp_section:
		for entry: Dictionary in _participants:
			var ch_var: Variant = entry.get("character", null)
			if not (ch_var is Character):
				continue
			var row: PanelContainer = _build_hero_row(entry)
			_hero_rows.append(row)
			_heroes_list.add_child(row)
	_heroes_section.visible = show_exp_section and not _hero_rows.is_empty()
	_content_vbox.visible = _heroes_section.visible or _loot_section.visible
	_update_replay_button_ui()
	_update_auto_close_ui()
	if play_celebration and show_exp_section:
		var gen: int = _celebration_generation
		call_deferred(&"_begin_celebration_if_current", gen)


func _outcome_subtitle_set(stage_sub: String, extra_sub: String) -> void:
	if not stage_sub.is_empty() and not extra_sub.is_empty():
		_stage_subtitle_label.text = "%s   |   %s" % [stage_sub, extra_sub]
	elif not stage_sub.is_empty():
		_stage_subtitle_label.text = stage_sub
	else:
		_stage_subtitle_label.text = extra_sub
	_stage_subtitle_label.visible = not _stage_subtitle_label.text.is_empty()


func _format_afk_duration(total_seconds: int) -> String:
	var sec: int = maxi(0, total_seconds)
	var hours: int = int(sec / 3600)
	var mins: int = int((sec % 3600) / 60)
	if hours > 0 and mins > 0:
		return "%dh %02dm" % [hours, mins]
	if hours > 0:
		return "%dh" % hours
	return "%dm" % mins


func _apply_loot_stacks(
	stacks: Array[ItemStack],
	recruits: Array[Character] = [],
	currency_rewards: Array[CurrencyRewardEntry] = []
) -> void:
	var valid_recruits: Array[Character] = []
	for r_ch: Character in recruits:
		if r_ch != null:
			valid_recruits.append(r_ch)
	var valid_currencies: Array[CurrencyRewardEntry] = []
	for c_entry: CurrencyRewardEntry in currency_rewards:
		if c_entry != null and c_entry.amount > 0:
			valid_currencies.append(c_entry)
	var total_count: int = valid_currencies.size() + stacks.size() + valid_recruits.size()
	if total_count <= 0:
		_clear_loot_section()
		return
	_outcome_loot_grid.set_dialog_service(_resolve_dialogs())
	_outcome_loot_grid.set_slot_alignment(FlowContainer.ALIGNMENT_CENTER)
	_outcome_loot_grid.set_slot_size(LOOT_SLOT_SIZE)
	var row_count: int = clampi(int(ceili(float(total_count) / float(LOOT_SLOTS_PER_ROW))), 1, 3)
	var grid_height: float = float(row_count) * LOOT_SLOT_SIZE.y + float(maxi(0, row_count - 1)) * 14.0 + 8.0
	_outcome_loot_grid.set_grid_min_height(grid_height)
	_outcome_loot_grid.init(
		stacks,
		total_count,
		"",
		null,
		false,
		valid_recruits,
		valid_currencies
	)
	if _afk_result != null:
		_loot_header_label.text = tr("BATTLE_VIEW_LOOT")
	elif _result != null and not _result.newly_discovered_rune_ids.is_empty():
		_loot_header_label.text = "%s · %s" % [tr("BATTLE_VIEW_LOOT"), tr("BATTLE_OUTCOME_NEW_RUNE_DISCOVERED")]
	else:
		_loot_header_label.text = tr("BATTLE_VIEW_LOOT")
	_loot_section.visible = true


func _build_hero_row(entry: Dictionary) -> PanelContainer:
	var ch: Character = entry.get("character", null) as Character
	var exp_gained: int = maxi(0, int(entry.get("exp_gained", 0)))
	var level_before: int = int(entry.get("level_before", 0))
	var level_after: int = int(entry.get("level_after", 0))
	var fallback_exp_before: int = (ch.progression.experience - exp_gained) if ch.progression != null else 0
	var exp_before: int = int(entry.get("exp_before", fallback_exp_before))
	var skill_exp_gained: int = maxi(0, int(entry.get("skill_exp_gained", 0)))
	var raw_deltas: Variant = entry.get("skill_deltas", [])
	var skill_lv_up_parts: Array[String] = []
	if raw_deltas is Array:
		for delta_var: Variant in raw_deltas as Array:
			if not (delta_var is Dictionary):
				continue
			var delta: Dictionary = delta_var as Dictionary
			var sk_lvl_before: int = int(delta.get("level_before", 1))
			var sk_lvl_after: int = int(delta.get("level_after", sk_lvl_before))
			if sk_lvl_after <= sk_lvl_before:
				continue
			var sk_id: String = str(delta.get("skill_id", ""))
			var sk_def: SkillDefinition = SkillDefinition.get_by_id(sk_id)
			var sk_name: String = sk_def.get_localized_name() if sk_def != null else sk_id
			var part: String = tr("BATTLE_OUTCOME_SKILL_LV_UP_FMT") % [sk_name, sk_lvl_after]
			skill_lv_up_parts.append(part)

	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.theme_type_variation = &"InsetPanel"
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inset_sb: StyleBox = get_theme_stylebox(&"panel", &"InsetPanel")
	if inset_sb != null:
		var row_sb: StyleBox = inset_sb.duplicate()
		row_sb.content_margin_top = 8.0
		row_sb.content_margin_bottom = 8.0
		row_panel.add_theme_stylebox_override(&"panel", row_sb)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_bottom", 0)
	row_panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	var rarity_obj: Rarity = ch.rarity if ch != null else null
	var palette: MemberCardPalette = MemberCardPalette.for_rarity(rarity_obj, true)
	var border_f: float = float(HERO_PORTRAIT_BORDER_WIDTH)

	var portrait_clip: PanelContainer = PanelContainer.new()
	portrait_clip.name = "HeroPortraitClip"
	portrait_clip.clip_contents = true
	portrait_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	portrait_clip.custom_minimum_size = HERO_PORTRAIT_CLIP_SIZE
	portrait_clip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var portrait_style: StyleBoxFlat = RarityColorMapper.create_panel_style(rarity_obj, HERO_PORTRAIT_BORDER_WIDTH, HERO_PORTRAIT_CORNER_RADIUS)
	portrait_style.bg_color = palette.bg_edge
	portrait_style.content_margin_left = border_f
	portrait_style.content_margin_top = border_f
	portrait_style.content_margin_right = border_f
	portrait_style.content_margin_bottom = border_f
	portrait_clip.add_theme_stylebox_override(&"panel", portrait_style)
	hbox.add_child(portrait_clip)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "MagicCircleBackdrop"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop_mat: ShaderMaterial = ShaderMaterial.new()
	backdrop_mat.shader = BACKDROP_SHADER
	backdrop_mat.set_shader_parameter(&"bg_edge_color", palette.bg_edge)
	backdrop_mat.set_shader_parameter(&"bg_center_color", palette.bg_center)
	backdrop_mat.set_shader_parameter(&"sigil_color", palette.sigil_color)
	backdrop_mat.set_shader_parameter(&"sigil_core_color", palette.sigil_core)
	backdrop_mat.set_shader_parameter(&"glow_color", palette.glow_color)
	backdrop_mat.set_shader_parameter(&"sigil_intensity", palette.sigil_intensity)
	backdrop_mat.set_shader_parameter(&"sigil_scale", 1.0)
	backdrop_mat.set_shader_parameter(&"sigil_points", palette.sigil_points)
	backdrop_mat.set_shader_parameter(&"pixel_snap", 1.0)
	backdrop_mat.set_shader_parameter(
		&"card_size",
		Vector2(HERO_PORTRAIT_CLIP_SIZE.x - border_f * 2.0, HERO_PORTRAIT_CLIP_SIZE.y - border_f * 2.0)
	)
	backdrop.material = backdrop_mat
	backdrop.resized.connect(
		func() -> void:
			if is_instance_valid(backdrop) and backdrop_mat != null:
				var sz: Vector2 = backdrop.size
				if sz.x > 1.0 and sz.y > 1.0:
					backdrop_mat.set_shader_parameter(&"card_size", sz)
	)
	portrait_clip.add_child(backdrop)

	var visuals_layer: Control = Control.new()
	visuals_layer.name = "HeroVisualsLayer"
	visuals_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_clip.add_child(visuals_layer)

	var vis_offset: Vector2 = HERO_VISUALS_OFFSET - Vector2(border_f, border_f)
	var visuals: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	visuals.name = "HeroVisuals"
	visuals.anchor_left = 0.0
	visuals.anchor_top = 0.0
	visuals.anchor_right = 0.0
	visuals.anchor_bottom = 0.0
	visuals.offset_left = vis_offset.x
	visuals.offset_top = vis_offset.y
	visuals.offset_right = vis_offset.x + HERO_VISUALS_SIZE.x
	visuals.offset_bottom = vis_offset.y + HERO_VISUALS_SIZE.y
	visuals.custom_minimum_size = HERO_VISUALS_SIZE
	visuals.auto_play = false
	visuals_layer.add_child(visuals)
	visuals.init(ch)
	visuals.set_animation_frame(0)

	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(right_vbox)

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	right_vbox.add_child(name_row)

	var name_label: Label = Label.new()
	name_label.name = "HeroNameLabel"
	name_label.text = ch.display_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", 40)
	name_row.add_child(name_label)

	var lvl_up_label: Label = null
	if level_after > level_before:
		lvl_up_label = Label.new()
		lvl_up_label.name = "LevelUpLabel"
		lvl_up_label.text = tr("BATTLE_OUTCOME_LEVEL_UP")
		lvl_up_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lvl_up_label.add_theme_color_override("font_color", LEVEL_UP_COLOR)
		lvl_up_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
		lvl_up_label.add_theme_constant_override("outline_size", 3)
		lvl_up_label.add_theme_font_size_override("font_size", 38)
		name_row.add_child(lvl_up_label)

	var exp_label: Label = null
	if exp_gained > 0:
		exp_label = Label.new()
		exp_label.name = "ExpGainedLabel"
		exp_label.text = tr("WORLD_MAP_EXP_FMT") % exp_gained
		exp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		exp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		exp_label.add_theme_color_override("font_color", EXP_GAINED_COLOR)
		exp_label.add_theme_font_size_override("font_size", 38)
		name_row.add_child(exp_label)

	var exp_progress: ExpProgressView = EXP_PROGRESS_SCENE.instantiate() as ExpProgressView
	exp_progress.name = "HeroExpProgress"
	exp_progress.add_theme_constant_override("separation", 2)
	var level_node: Label = exp_progress.get_node("%CurrentLevelLabel") as Label
	if level_node != null:
		level_node.add_theme_font_size_override("font_size", 36)
	var exp_flat_node: Label = exp_progress.get_node("%ExpFlatLabel") as Label
	if exp_flat_node != null:
		exp_flat_node.add_theme_font_size_override("font_size", 36)
	var exp_pct_node: Label = exp_progress.get_node("%ExpProgressPercentLabel") as Label
	if exp_pct_node != null:
		exp_pct_node.add_theme_font_size_override("font_size", 36)
		exp_pct_node.custom_minimum_size.x = 76.0
	var exp_bar_node: ProgressBar = exp_progress.get_node("%ExpProgressBar") as ProgressBar
	if exp_bar_node != null:
		exp_bar_node.custom_minimum_size.y = 18.0
	right_vbox.add_child(exp_progress)
	exp_progress.init(ch)
	if exp_gained > 0:
		exp_progress.set_exp_gain_highlight(exp_before, level_before)

	var skill_row: HBoxContainer = null
	var sk_lvl_label: Label = null
	if skill_exp_gained > 0 or not skill_lv_up_parts.is_empty():
		skill_row = HBoxContainer.new()
		skill_row.name = "SkillOutcomeRow"
		skill_row.add_theme_constant_override("separation", 8)
		right_vbox.add_child(skill_row)

		if skill_exp_gained > 0:
			var sk_exp_label: Label = Label.new()
			sk_exp_label.name = "SkillExpGainedLabel"
			sk_exp_label.text = tr("BATTLE_OUTCOME_SKILL_EXP_FMT") % skill_exp_gained
			sk_exp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sk_exp_label.add_theme_color_override("font_color", SKILL_EXP_COLOR)
			sk_exp_label.add_theme_font_size_override("font_size", 34)
			skill_row.add_child(sk_exp_label)

		if not skill_lv_up_parts.is_empty():
			sk_lvl_label = Label.new()
			sk_lvl_label.name = "SkillLevelUpLabel"
			sk_lvl_label.text = ", ".join(skill_lv_up_parts)
			sk_lvl_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sk_lvl_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sk_lvl_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			sk_lvl_label.clip_text = true
			sk_lvl_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sk_lvl_label.add_theme_color_override("font_color", LEVEL_UP_COLOR)
			sk_lvl_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
			sk_lvl_label.add_theme_constant_override("outline_size", 3)
			sk_lvl_label.add_theme_font_size_override("font_size", 34)
			skill_row.add_child(sk_lvl_label)

	var prev_level_ratio: float = 0.0
	if level_after > level_before:
		var prev_min_xp: int = ExpTable.get_xp_for_level(level_before)
		var prev_next_xp: int = ExpTable.get_xp_for_level(level_before + 1)
		var prev_span: int = maxi(1, prev_next_xp - prev_min_xp)
		prev_level_ratio = clampf(float(exp_before - prev_min_xp) / float(prev_span), 0.0, 0.94)

	_hero_row_fx_meta.append({
		"row": row_panel,
		"portrait_clip": portrait_clip,
		"backdrop": backdrop,
		"visuals": visuals,
		"exp_progress": exp_progress,
		"exp_bar": null,
		"exp_gained_label": exp_label,
		"level_up_label": lvl_up_label,
		"current_level_label": level_node,
		"skill_row": skill_row,
		"skill_level_up_label": sk_lvl_label,
		"exp_gained": exp_gained,
		"leveled_up": level_after > level_before,
		"prev_level_ratio": prev_level_ratio,
		"skill_leveled_up": not skill_lv_up_parts.is_empty(),
		"base_sigil_intensity": palette.sigil_intensity,
		"rarity_color": RarityColorMapper.map(rarity_obj, 1.0),
	})

	return row_panel


func _format_stage_subtitle(map_id: String, stage_number: int, prestige_level: int = 0) -> String:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return ""
	var stage_str: String = PrestigeScaling.format_stage_label(map_def.tier, stage_number, prestige_level)
	if map_def.is_boss_stage(stage_number):
		stage_str += " [%s]" % tr("WORLD_MAP_BOSS_BADGE")
	return "%s · %s" % [map_def.get_localized_name(), stage_str]


func _clear_hero_rows() -> void:
	_hero_rows.clear()
	for child: Node in _heroes_list.get_children():
		_heroes_list.remove_child(child)
		child.queue_free()


func _combine_loot_stacks(primary: Array[ItemStack], extra: Array[ItemStack]) -> Array[ItemStack]:
	var combined: Array[ItemStack] = []
	var stackable_indices: Dictionary = {}
	for st: ItemStack in primary:
		_append_combined_stack(combined, stackable_indices, st)
	for st: ItemStack in extra:
		_append_combined_stack(combined, stackable_indices, st)
	return combined


func _append_combined_stack(
	combined: Array[ItemStack],
	stackable_indices: Dictionary,
	st: ItemStack
) -> void:
	if st == null:
		return
	if st.item != null and st.item.definition != null and st.item.definition.is_stackable():
		var rarity_num: int = int(st.item.rarity.rarity_type) if st.item.rarity != null else int(ItemEnums.RarityType.COMMON)
		var merge_key: String = "%s:%d" % [st.item.definition.id, rarity_num]
		if stackable_indices.has(merge_key):
			var existing_idx: int = int(stackable_indices[merge_key])
			var existing: ItemStack = combined[existing_idx]
			if existing.quantity + st.quantity <= st.item.definition.max_stack_size:
				combined[existing_idx] = ItemStack.new(existing.item, existing.quantity + st.quantity)
				return
		stackable_indices[merge_key] = combined.size()
	combined.append(st)


func _clear_loot_section() -> void:
	_loot_section.visible = false
	var empty_stacks: Array[ItemStack] = []
	var empty_chars: Array[Character] = []
	var empty_cur: Array[CurrencyRewardEntry] = []
	_outcome_loot_grid.init(empty_stacks, 0, "", null, false, empty_chars, empty_cur)


func _update_replay_button_ui() -> void:
	if not is_node_ready():
		return
	var can_show: bool = (_replay_record != null and _afk_result == null)
	if _replay_button != null:
		_replay_button.text = tr("BATTLE_REPLAY_BTN")
		_replay_button.visible = can_show
	if _replay_row != null:
		_replay_row.visible = can_show


func _ensure_outcome_fx() -> void:
	if _outcome_fx != null and is_instance_valid(_outcome_fx):
		return
	_outcome_fx = OutcomeFxClass.ensure_on_dialog(self)


func _begin_celebration_if_current(gen: int) -> void:
	if gen != _celebration_generation or not is_inside_tree() or not is_node_ready() or not visible:
		return
	var is_celebratable: bool = (_afk_result != null) or (_result != null and _result.outcome == CombatResult.Outcome.VICTORY)
	if not is_celebratable:
		return
	_ensure_outcome_fx()
	if _outcome_fx == null or not is_instance_valid(_outcome_fx):
		return

	var loot_slots: Array[SlotButtonView] = []
	if _outcome_loot_grid != null:
		loot_slots = _outcome_loot_grid.get_slots()
	var new_runes: Array[String] = []
	var is_grand: bool = false
	if _afk_result != null:
		new_runes = _afk_result.newly_discovered_rune_ids.duplicate()
		if not _afk_result.recruited_characters.is_empty():
			is_grand = true
	elif _result != null:
		new_runes = _result.newly_discovered_rune_ids.duplicate()
		if _result.was_first_clear:
			is_grand = true
		var map_def: MapDefinition = MapDefinition.get_by_id(_result.map_id)
		if map_def != null and map_def.is_boss_stage(_result.stage_number):
			is_grand = true
		if not _result.recruited_characters.is_empty() or not _result.first_clear_recruited_characters.is_empty():
			is_grand = true

	if not is_grand:
		for slot: SlotButtonView in loot_slots:
			if slot == null or not is_instance_valid(slot):
				continue
			if slot.get_character() != null:
				is_grand = true
				break
			var st: ItemStack = slot.get_data()
			if st != null and st.item != null and st.item.rarity != null:
				if int(st.item.rarity.rarity_type) >= int(ItemEnums.RarityType.LEGENDARY):
					is_grand = true
					break

	var hero_entries: Array[Dictionary] = []
	for raw_meta: Dictionary in _hero_row_fx_meta:
		var resolved_meta: Dictionary = raw_meta.duplicate()
		var ep: ExpProgressView = resolved_meta.get("exp_progress", null) as ExpProgressView
		if ep != null and is_instance_valid(ep):
			resolved_meta["exp_bar"] = ep.get_exp_progress_bar()
			if resolved_meta.get("current_level_label", null) == null:
				resolved_meta["current_level_label"] = ep.get_node_or_null("%CurrentLevelLabel") as Label
		hero_entries.append(resolved_meta)

	_outcome_fx.play_celebration({
		"hero_entries": hero_entries,
		"loot_slots": loot_slots,
		"newly_discovered_rune_ids": new_runes,
		"is_grand": is_grand,
	})


func _on_replay_pressed() -> void:
	if _replay_record == null:
		return
	skip_celebration()
	if _auto_close_enabled:
		cancel_auto_close()
		stop_loop_requested.emit()
	replay_requested.emit(_replay_record)


func _update_auto_close_ui() -> void:
	if not is_node_ready():
		return
	_stop_loop_button.text = tr("BATTLE_STOP_LOOP")
	_stop_loop_button.visible = _auto_close_enabled
	_confirm_button.visible = _auto_close_enabled
	if _action_row != null:
		_action_row.visible = _auto_close_enabled
	if _auto_close_enabled:
		var secs_left: int = maxi(1, int(ceili(_auto_close_remaining)))
		_confirm_button.text = tr("BATTLE_AUTO_CLOSE_CONFIRM_FMT") % [tr("BTN_CONFIRM"), secs_left]
	else:
		_confirm_button.text = tr("BTN_CONFIRM")


func _close_self_if_top() -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc != null:
		var top_dlg: DialogView = dialogs_svc.get_current_dialog()
		if top_dlg != null and top_dlg.get_content_container().is_ancestor_of(self):
			dialogs_svc.close_current()


func _on_stop_loop_pressed() -> void:
	skip_celebration()
	cancel_auto_close()
	stop_loop_requested.emit()


func _on_confirm_pressed() -> void:
	skip_celebration()
	var was_auto_close: bool = _auto_close_enabled
	_auto_close_enabled = false
	_auto_close_remaining = 0.0
	_close_self_if_top()
	confirmed.emit()
	if was_auto_close:
		auto_close_completed.emit()


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance
