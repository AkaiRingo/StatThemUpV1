class_name BattleOutcomeDialogView
extends PanelContainer

## Standard dialog showing battle outcome summary, participating heroes with EXP progress, and earned loot.

signal confirmed()
signal auto_close_completed()
signal stop_loop_requested()
signal replay_requested(record: CombatReplayRecord)

const CHARACTER_VISUALS_SCENE: PackedScene = preload("res://scenes/ui/components/character_visuals.tscn")
const EXP_PROGRESS_SCENE: PackedScene = preload("res://scenes/ui/components/exp_progress_view.tscn")

const DEFAULT_AUTO_LOOP_DELAY_SEC: float = 5.0
const HERO_PORTRAIT_CLIP_SIZE: Vector2 = Vector2(104.0, 96.0)
const HERO_VISUALS_SIZE: Vector2 = Vector2(112.0, 112.0)
const HERO_VISUALS_OFFSET: Vector2 = Vector2(-7.0, -8.0)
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
@onready var _first_clear_section: VBoxContainer = %FirstClearSection
@onready var _first_clear_header_label: Label = %FirstClearHeaderLabel
@onready var _first_clear_loot_grid: ItemGridView = %FirstClearLootGrid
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
	if is_node_ready() and _first_clear_loot_grid != null:
		_first_clear_loot_grid.set_dialog_service(_resolve_dialogs())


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


func get_first_clear_loot_grid() -> ItemGridView:
	return _first_clear_loot_grid


func is_first_clear_section_visible() -> bool:
	return _first_clear_section != null and _first_clear_section.visible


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
	_first_clear_loot_grid.set_slot_alignment(FlowContainer.ALIGNMENT_CENTER)
	_apply_data()


func _exit_tree() -> void:
	_auto_close_enabled = false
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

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
		_clear_first_clear_section()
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
		_clear_first_clear_section()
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
			_apply_first_clear_section()
			var vic_currencies: Array[CurrencyRewardEntry] = []
			if _result.exp_awarded > 0:
				vic_currencies.append(CurrencyRewardEntry.create_exp(_result.exp_awarded))
			if _result.aurum_awarded > 0:
				vic_currencies.append(CurrencyRewardEntry.create_aurum(_result.aurum_awarded))
			_apply_loot_stacks(_result.granted_stacks, _result.recruited_characters, vic_currencies)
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
			_clear_first_clear_section()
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
	_content_vbox.visible = _heroes_section.visible or _first_clear_section.visible or _loot_section.visible
	_update_replay_button_ui()
	_update_auto_close_ui()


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
	var row_count: int = clampi(int(ceili(float(total_count) / 5.0)), 1, 3)
	var grid_height: float = float(row_count) * 148.0 + float(maxi(0, row_count - 1)) * 14.0 + 8.0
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
			if int(delta.get("unlocked_slots_after", 0)) > int(delta.get("unlocked_slots_before", 0)):
				part += " (%s)" % tr("BATTLE_OUTCOME_RUNE_SLOT_UNLOCKED")
			skill_lv_up_parts.append(part)

	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.theme_type_variation = &"InsetPanel"
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_bottom", 0)
	row_panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	var portrait_clip: Control = Control.new()
	portrait_clip.name = "HeroPortraitClip"
	portrait_clip.clip_contents = true
	portrait_clip.custom_minimum_size = HERO_PORTRAIT_CLIP_SIZE
	portrait_clip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(portrait_clip)

	var visuals: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	visuals.name = "HeroVisuals"
	visuals.anchor_left = 0.0
	visuals.anchor_top = 0.0
	visuals.anchor_right = 0.0
	visuals.anchor_bottom = 0.0
	visuals.offset_left = HERO_VISUALS_OFFSET.x
	visuals.offset_top = HERO_VISUALS_OFFSET.y
	visuals.offset_right = HERO_VISUALS_OFFSET.x + HERO_VISUALS_SIZE.x
	visuals.offset_bottom = HERO_VISUALS_OFFSET.y + HERO_VISUALS_SIZE.y
	visuals.custom_minimum_size = HERO_VISUALS_SIZE
	visuals.auto_play = false
	portrait_clip.add_child(visuals)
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

	if level_after > level_before:
		var lvl_up_label: Label = Label.new()
		lvl_up_label.name = "LevelUpLabel"
		lvl_up_label.text = tr("BATTLE_OUTCOME_LEVEL_UP")
		lvl_up_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lvl_up_label.add_theme_color_override("font_color", LEVEL_UP_COLOR)
		lvl_up_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
		lvl_up_label.add_theme_constant_override("outline_size", 3)
		lvl_up_label.add_theme_font_size_override("font_size", 38)
		name_row.add_child(lvl_up_label)

	if exp_gained > 0:
		var exp_label: Label = Label.new()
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

	if skill_exp_gained > 0 or not skill_lv_up_parts.is_empty():
		var skill_row: HBoxContainer = HBoxContainer.new()
		skill_row.name = "SkillOutcomeRow"
		skill_row.add_theme_constant_override("separation", 8)
		right_vbox.add_child(skill_row)

		if skill_exp_gained > 0:
			var sk_exp_label: Label = Label.new()
			sk_exp_label.name = "SkillExpGainedLabel"
			sk_exp_label.text = tr("BATTLE_OUTCOME_SKILL_EXP_FMT") % skill_exp_gained
			sk_exp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sk_exp_label.add_theme_color_override("font_color", SKILL_EXP_COLOR)
			sk_exp_label.add_theme_font_size_override("font_size", 26)
			skill_row.add_child(sk_exp_label)

		if not skill_lv_up_parts.is_empty():
			var sk_lvl_label: Label = Label.new()
			sk_lvl_label.name = "SkillLevelUpLabel"
			sk_lvl_label.text = ", ".join(skill_lv_up_parts)
			sk_lvl_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sk_lvl_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sk_lvl_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			sk_lvl_label.clip_text = true
			sk_lvl_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sk_lvl_label.add_theme_color_override("font_color", LEVEL_UP_COLOR)
			sk_lvl_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
			sk_lvl_label.add_theme_constant_override("outline_size", 2)
			sk_lvl_label.add_theme_font_size_override("font_size", 26)
			skill_row.add_child(sk_lvl_label)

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


func _apply_first_clear_section() -> void:
	if _result == null or not _result.has_first_clear_rewards():
		_clear_first_clear_section()
		return
	_first_clear_header_label.text = tr("BATTLE_OUTCOME_FIRST_CLEAR_TITLE")

	var fc_currencies: Array[CurrencyRewardEntry] = []
	if _result.first_clear_aurum_awarded > 0:
		fc_currencies.append(CurrencyRewardEntry.create_aurum(_result.first_clear_aurum_awarded, true))
	if _result.first_clear_mastery_exp_awarded > 0:
		fc_currencies.append(CurrencyRewardEntry.create_mastery_exp(_result.first_clear_mastery_exp_awarded, true))

	var valid_stacks: Array[ItemStack] = []
	for st: ItemStack in _result.first_clear_granted_stacks:
		if st != null:
			valid_stacks.append(st)
	var valid_recruits: Array[Character] = []
	for r_ch: Character in _result.first_clear_recruited_characters:
		if r_ch != null:
			valid_recruits.append(r_ch)
	var total_count: int = fc_currencies.size() + valid_stacks.size() + valid_recruits.size()
	if total_count > 0:
		_first_clear_loot_grid.set_dialog_service(_resolve_dialogs())
		_first_clear_loot_grid.set_slot_alignment(FlowContainer.ALIGNMENT_CENTER)
		var row_count: int = clampi(int(ceili(float(total_count) / 5.0)), 1, 2)
		var grid_height: float = 124.0 if (_participants.size() >= 5 and row_count == 1) else (float(row_count) * 148.0 + float(maxi(0, row_count - 1)) * 14.0 + 8.0)
		_first_clear_loot_grid.set_grid_min_height(grid_height)
		_first_clear_loot_grid.init(
			valid_stacks,
			total_count,
			"",
			null,
			false,
			valid_recruits,
			fc_currencies
		)
		_first_clear_loot_grid.visible = true
	else:
		var empty_stacks: Array[ItemStack] = []
		var empty_chars: Array[Character] = []
		var empty_cur: Array[CurrencyRewardEntry] = []
		_first_clear_loot_grid.init(empty_stacks, 0, "", null, false, empty_chars, empty_cur)
		_first_clear_loot_grid.visible = false
	_first_clear_section.visible = true


func _clear_first_clear_section() -> void:
	if _first_clear_section != null:
		_first_clear_section.visible = false
	if _first_clear_loot_grid != null:
		var empty_stacks: Array[ItemStack] = []
		var empty_chars: Array[Character] = []
		var empty_cur: Array[CurrencyRewardEntry] = []
		_first_clear_loot_grid.init(empty_stacks, 0, "", null, false, empty_chars, empty_cur)
		_first_clear_loot_grid.visible = false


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


func _on_replay_pressed() -> void:
	if _replay_record == null:
		return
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
	cancel_auto_close()
	stop_loop_requested.emit()


func _on_confirm_pressed() -> void:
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
