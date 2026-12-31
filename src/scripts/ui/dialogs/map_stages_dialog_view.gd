class_name MapStagesDialogView
extends PanelContainer

## Stage 2 map dialog: selected stage info and neutral icon-only drops at top,
## height-limited 2x5 scrollable stage grid below, and "Go to" preview button at bottom.

signal stage_selected(map_id: String, stage_number: int)
signal prestige_selected(map_id: String, stage_number: int, prestige_level: int)
signal go_to_requested(map_id: String, stage_number: int)

const SLOT_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/slot_button_view.tscn")
const DROP_CHANCES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/drop_chances_dialog_view.tscn")
const CHARACTER_VISUALS_SCENE: PackedScene = preload("res://scenes/ui/components/character_visuals.tscn")
const ENEMY_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn")
const ITEM_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const STAGE_DETAIL_SLOT_SIZE: Vector2 = Vector2(96.0, 96.0)
const ENEMY_ICON_SLOT_SIZE: Vector2 = STAGE_DETAIL_SLOT_SIZE

@onready var _map_title_label: Label = %MapTitleLabel
@onready var _map_progress_label: Label = %MapProgressLabel
@onready var _prestige_section: PanelContainer = %PrestigeSection
@onready var _prestige_row: HBoxContainer = %PrestigeRow
@onready var _prestige_label: Label = %PrestigeLabel
@onready var _prestige_dec_button: Button = %PrestigeDecButton
@onready var _prestige_value_label: Label = %PrestigeValueLabel
@onready var _prestige_inc_button: Button = %PrestigeIncButton
@onready var _prestige_max_button: Button = %PrestigeMaxButton
@onready var _prestige_slider: HSlider = %PrestigeSlider
@onready var _enemies_header_label: Label = %EnemiesHeaderLabel
@onready var _enemies_list: HFlowContainer = %EnemiesList
@onready var _first_clear_section: VBoxContainer = %FirstClearSection
@onready var _first_clear_header_label: Label = %FirstClearHeaderLabel
@onready var _first_clear_row: HFlowContainer = %FirstClearRow
@onready var _drops_header_label: Label = %DropsHeaderLabel
@onready var _drops_row: HFlowContainer = %DropsRow
@onready var _stage_grid_scroll: ScrollContainer = %StageGridScroll
@onready var _stage_grid: GridContainer = %StageGrid
@onready var _go_to_button: Button = %GoToButton

var _map_id: String = ""
var _progress: WorldMapProgress = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _account_state_override: AccountState = null
var _bound_account_state: AccountState = null
var _selected_stage: int = 1
var _selected_prestige: int = 0
var _prestige_editable: bool = true
var _syncing_prestige_slider: bool = false
var _detail_only: bool = false
var _current_encounter: StageEncounter = null

var _stage_buttons: Array[Button] = []
var _stage_button_callbacks: Array[Dictionary] = []
var _enemy_buttons: Array[Button] = []
var _enemy_visuals: Array[CharacterVisuals] = []
var _enemy_button_callbacks: Array[Dictionary] = []
var _drop_slots: Array[SlotButtonView] = []
var _currency_drop_slots: Array[SlotButtonView] = []
var _material_chance_drop_slots: Array[SlotButtonView] = []
var _character_drop_slots: Array[SlotButtonView] = []
var _rune_drop_slots: Array[SlotButtonView] = []
var _drop_slot_callbacks: Array[Dictionary] = []
var _first_clear_slots: Array[SlotButtonView] = []
var _first_clear_slot_callbacks: Array[Dictionary] = []


func init(
	map_id: String,
	progress: WorldMapProgress = null,
	registry: ItemRegistry = null,
	dialogs_svc: DialogService = null,
	stage_number: int = -1,
	detail_only: bool = false,
	prestige_level: int = -1
) -> void:
	_disconnect_progress_signals()
	_map_id = map_id
	_progress = progress if progress != null else _resolve_default_progress()
	_registry = registry if registry != null else _resolve_default_registry()
	_detail_only = detail_only
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc

	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def != null:
		var total_stages: int = map_def.get_effective_stage_count()
		if stage_number > 0:
			_selected_stage = clampi(stage_number, 1, total_stages)
		elif _progress != null and _progress.selected_map_id == _map_id and _progress.is_stage_unlocked(_map_id, _progress.selected_stage):
			_selected_stage = clampi(_progress.selected_stage, 1, total_stages)
		elif _progress != null:
			_selected_stage = clampi(_progress.get_highest_cleared_stage(_map_id) + 1, 1, total_stages)
		else:
			_selected_stage = 1
	else:
		_selected_stage = 1

	var target_prestige: int = 0
	if prestige_level >= 0:
		target_prestige = PrestigeScaling.clamp_prestige(prestige_level)
	elif _progress != null and _progress.selected_map_id == _map_id and _progress.selected_stage == _selected_stage:
		target_prestige = PrestigeScaling.clamp_prestige(_progress.selected_prestige)
	elif _progress != null and _is_prestige_feature_unlocked():
		target_prestige = _progress.get_default_prestige_for_stage(_map_id, _selected_stage, _resolve_account_state())
	if _progress != null:
		var max_sel_p: int = _progress.get_max_selectable_prestige(_map_id, _selected_stage, _resolve_account_state())
		target_prestige = clampi(target_prestige, 0, max_sel_p)
	_selected_prestige = target_prestige

	_connect_progress_signals()
	_connect_account_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var p_val: Variant = dict.get("progress", null)
		var r_val: Variant = dict.get("registry", null)
		var d_val: Variant = dict.get("dialogs", null)
		init(
			str(dict.get("map_id", "")),
			p_val as WorldMapProgress if p_val is WorldMapProgress else null,
			r_val as ItemRegistry if r_val is ItemRegistry else null,
			d_val as DialogService if d_val is DialogService else null,
			int(dict.get("stage_number", -1)),
			bool(dict.get("detail_only", false)),
			int(dict.get("prestige_level", -1))
		)
	else:
		init("")


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_account_state(account_state: AccountState) -> void:
	_disconnect_account_signals()
	_account_state_override = account_state
	_connect_account_signals()
	if is_node_ready():
		_apply_data()


func get_map() -> MapDefinition:
	return MapDefinition.get_by_id(_map_id)


func get_selected_stage() -> int:
	return _selected_stage


func get_selected_prestige() -> int:
	return _selected_prestige


func set_prestige_editable(editable: bool) -> void:
	_prestige_editable = editable
	if is_node_ready():
		_apply_data()


func is_prestige_stepper_visible() -> bool:
	return _prestige_section != null and _prestige_section.visible


func get_prestige_dec_button() -> Button:
	return _prestige_dec_button


func get_prestige_inc_button() -> Button:
	return _prestige_inc_button


func get_prestige_max_button() -> Button:
	return _prestige_max_button


func get_prestige_slider() -> HSlider:
	return _prestige_slider


func get_prestige_value_label() -> Label:
	return _prestige_value_label


func is_detail_only() -> bool:
	return _detail_only


func get_current_encounter() -> StageEncounter:
	return _current_encounter


func get_stage_buttons() -> Array[Button]:
	return _stage_buttons.duplicate()


func get_enemy_buttons() -> Array[Button]:
	return _enemy_buttons.duplicate()


func get_enemy_visuals() -> Array[CharacterVisuals]:
	return _enemy_visuals.duplicate()


func get_drop_slots() -> Array[SlotButtonView]:
	return _drop_slots.duplicate()


func get_currency_drop_slots() -> Array[SlotButtonView]:
	return _currency_drop_slots.duplicate()


func get_material_chance_drop_slots() -> Array[SlotButtonView]:
	return _material_chance_drop_slots.duplicate()


func get_character_drop_slots() -> Array[SlotButtonView]:
	return _character_drop_slots.duplicate()


func get_rune_drop_slots() -> Array[SlotButtonView]:
	return _rune_drop_slots.duplicate()


func get_first_clear_slots() -> Array[SlotButtonView]:
	return _first_clear_slots.duplicate()


func is_first_clear_section_visible() -> bool:
	return _first_clear_section != null and _first_clear_section.visible


func get_go_to_button() -> Button:
	return _go_to_button


func select_stage(stage_number: int) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def == null:
		return false
	if _progress != null and not _progress.is_stage_unlocked(_map_id, stage_number):
		return false
	var prev_stage: int = _selected_stage
	_selected_stage = clampi(stage_number, 1, map_def.get_effective_stage_count())
	if _selected_stage != prev_stage:
		if _progress != null and _is_prestige_feature_unlocked():
			_selected_prestige = _progress.get_default_prestige_for_stage(_map_id, _selected_stage, _resolve_account_state())
		else:
			_selected_prestige = 0
	if _progress != null:
		if _progress.selected_map_id != _map_id or _progress.selected_stage != _selected_stage or _progress.selected_prestige != _selected_prestige:
			_progress.select_stage(_map_id, _selected_stage, _selected_prestige)
		else:
			_apply_data()
	else:
		_apply_data()
	stage_selected.emit(_map_id, _selected_stage)
	return true


func select_prestige(prestige_level: int) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def == null or not map_def.is_battle_stage(_selected_stage):
		return false
	if not _is_prestige_feature_unlocked():
		return false
	if _progress == null:
		return false
	var acct: AccountState = _resolve_account_state()
	var max_sel_p: int = _progress.get_max_selectable_prestige(_map_id, _selected_stage, acct)
	var clamped_p: int = clampi(prestige_level, 0, max_sel_p)
	if not _progress.is_prestige_unlocked(_map_id, _selected_stage, clamped_p, acct):
		return false
	_selected_prestige = clamped_p
	if not _detail_only:
		if _progress.selected_map_id != _map_id or _progress.selected_stage != _selected_stage or _progress.selected_prestige != _selected_prestige:
			_progress.select_stage(_map_id, _selected_stage, _selected_prestige)
		else:
			_apply_data()
	else:
		_apply_data()
	prestige_selected.emit(_map_id, _selected_stage, _selected_prestige)
	return true


func _ready() -> void:
	ButtonFeedback.attach(_go_to_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_prestige_dec_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_prestige_inc_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_prestige_max_button, "ui_click", HapticsService.Preset.TAP)
	if not _go_to_button.pressed.is_connected(_on_go_to_button_pressed):
		_go_to_button.pressed.connect(_on_go_to_button_pressed)
	if not _prestige_dec_button.pressed.is_connected(_on_prestige_dec_pressed):
		_prestige_dec_button.pressed.connect(_on_prestige_dec_pressed)
	if not _prestige_inc_button.pressed.is_connected(_on_prestige_inc_pressed):
		_prestige_inc_button.pressed.connect(_on_prestige_inc_pressed)
	if not _prestige_max_button.pressed.is_connected(_on_prestige_max_pressed):
		_prestige_max_button.pressed.connect(_on_prestige_max_pressed)
	if not _prestige_slider.value_changed.is_connected(_on_prestige_slider_value_changed):
		_prestige_slider.value_changed.connect(_on_prestige_slider_value_changed)
	_apply_data()


func _exit_tree() -> void:
	_disconnect_progress_signals()
	_disconnect_account_signals()
	_clear_enemy_entries()
	_clear_stage_buttons()
	_clear_first_clear_slots()
	_clear_drop_slots()
	if _go_to_button != null and is_instance_valid(_go_to_button) and _go_to_button.pressed.is_connected(_on_go_to_button_pressed):
		_go_to_button.pressed.disconnect(_on_go_to_button_pressed)
	if _prestige_dec_button != null and is_instance_valid(_prestige_dec_button) and _prestige_dec_button.pressed.is_connected(_on_prestige_dec_pressed):
		_prestige_dec_button.pressed.disconnect(_on_prestige_dec_pressed)
	if _prestige_inc_button != null and is_instance_valid(_prestige_inc_button) and _prestige_inc_button.pressed.is_connected(_on_prestige_inc_pressed):
		_prestige_inc_button.pressed.disconnect(_on_prestige_inc_pressed)
	if _prestige_max_button != null and is_instance_valid(_prestige_max_button) and _prestige_max_button.pressed.is_connected(_on_prestige_max_pressed):
		_prestige_max_button.pressed.disconnect(_on_prestige_max_pressed)
	if _prestige_slider != null and is_instance_valid(_prestige_slider) and _prestige_slider.value_changed.is_connected(_on_prestige_slider_value_changed):
		_prestige_slider.value_changed.disconnect(_on_prestige_slider_value_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def == null:
		map_def = MapDefinition.get_first_map()
		_map_id = map_def.id if map_def != null else ""
	if map_def == null:
		return
	if _registry == null:
		_registry = _resolve_default_registry()

	var total_stages: int = map_def.get_effective_stage_count()
	_selected_stage = clampi(_selected_stage, 1, total_stages)
	var acct: AccountState = _resolve_account_state()
	var prestige_unlocked: bool = _is_prestige_feature_unlocked()
	if acct != null and not prestige_unlocked:
		_selected_prestige = 0
	elif _progress != null:
		var max_sel_p: int = _progress.get_max_selectable_prestige(map_def.id, _selected_stage, acct)
		_selected_prestige = clampi(_selected_prestige, 0, max_sel_p)
	else:
		_selected_prestige = PrestigeScaling.clamp_prestige(_selected_prestige)
	var cleared_in_map: int = _progress.get_highest_cleared_stage(map_def.id) if _progress != null else 0

	_map_progress_label.visible = not _detail_only
	_map_progress_label.text = "%d/%d %s" % [cleared_in_map, total_stages, tr("WORLD_MAP_CLEARED")]

	_update_prestige_stepper(map_def, prestige_unlocked, acct)
	_rebuild_stage_details(map_def)
	_stage_grid_scroll.visible = not _detail_only
	_go_to_button.visible = not _detail_only
	if _detail_only:
		_clear_stage_buttons()
	else:
		_rebuild_stage_grid(map_def, total_stages)


func _update_prestige_stepper(map_def: MapDefinition, prestige_unlocked: bool, acct: AccountState) -> void:
	if _prestige_section == null:
		return
	var highest_cleared_p: int = _progress.get_highest_cleared_prestige(map_def.id, _selected_stage) if _progress != null else -1
	var can_show: bool = prestige_unlocked and map_def.is_battle_stage(_selected_stage) and highest_cleared_p >= 0
	_prestige_section.visible = can_show
	if not can_show:
		return
	var max_sel_p: int = _progress.get_max_selectable_prestige(map_def.id, _selected_stage, acct) if _progress != null else 0
	_prestige_label.text = tr("PRESTIGE_LABEL")
	_prestige_value_label.text = tr("PRESTIGE_VALUE_FMT") % [_selected_prestige, GameConfiguration.get_max_prestige_level()]
	_prestige_dec_button.disabled = (not _prestige_editable) or (_selected_prestige <= 0)
	_prestige_inc_button.disabled = (not _prestige_editable) or (_selected_prestige >= max_sel_p)
	_prestige_max_button.text = tr("PRESTIGE_MAX_SHORT")
	_prestige_max_button.disabled = (not _prestige_editable) or (_selected_prestige >= max_sel_p)
	_syncing_prestige_slider = true
	_prestige_slider.min_value = 0.0
	_prestige_slider.max_value = float(maxi(1, max_sel_p))
	_prestige_slider.step = 1.0
	_prestige_slider.value = float(_selected_prestige)
	_prestige_slider.editable = _prestige_editable and (max_sel_p > 0)
	_syncing_prestige_slider = false


func _rebuild_stage_details(map_def: MapDefinition) -> void:
	var reward_acct: AccountState = _resolve_account_state()
	var drop_bonus_pct: float = LibraryResearchService.get_drop_chance_bonus_pct(reward_acct)
	_current_encounter = map_def.build_encounter(
		_selected_stage,
		_selected_prestige,
		LibraryResearchService.get_exp_bonus_pct(reward_acct),
		LibraryResearchService.get_aurum_bonus_pct(reward_acct),
		drop_bonus_pct
	)
	_enemies_header_label.text = tr("WORLD_MAP_ENEMIES")
	_drops_header_label.text = tr("WORLD_MAP_DROPS")
	_go_to_button.text = tr("WORLD_MAP_GO_TO")

	var stage_title: String = PrestigeScaling.format_stage_label(map_def.tier, _selected_stage, _selected_prestige)
	if _current_encounter.is_boss_stage:
		stage_title = "%s · [%s]" % [stage_title, tr("WORLD_MAP_BOSS_BADGE")]
	_map_title_label.text = "%s · %s" % [map_def.get_localized_name(), stage_title]

	_clear_enemy_entries()
	for enemy_idx: int in range(_current_encounter.enemies.size()):
		var enemy: EnemyDefinition = _current_encounter.enemies[enemy_idx]
		if enemy == null:
			continue
		var card: PanelContainer = _build_enemy_card(enemy, enemy_idx)
		_enemies_list.add_child(card)

	_rebuild_first_clear_rewards(map_def)

	_clear_drop_slots()
	var currency_entries: Array[CurrencyRewardEntry] = []
	if _current_encounter.exp_reward > 0:
		currency_entries.append(CurrencyRewardEntry.create_exp(_current_encounter.exp_reward))
	if _current_encounter.aurum_reward > 0:
		currency_entries.append(CurrencyRewardEntry.create_aurum(_current_encounter.aurum_reward))
	for cur_entry: CurrencyRewardEntry in currency_entries:
		var cur_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		cur_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
		cur_slot.init_currency_reward(cur_entry)
		var cur_cb: Callable = _on_drop_slot_pressed.bind(cur_entry.to_drop_preview_dict())
		cur_slot.pressed.connect(cur_cb)
		_drops_row.add_child(cur_slot)
		_currency_drop_slots.append(cur_slot)
		_drop_slot_callbacks.append({"slot": cur_slot, "callback": cur_cb})

	if _current_encounter.drop_table != null:
		var unique_drops: Array[Dictionary] = _current_encounter.drop_table.get_unique_drop_previews(
			_registry,
			_current_encounter.map_tier,
			_current_encounter.stage_number,
			_current_encounter.is_boss_stage,
			_current_encounter.map_stage_count,
			_selected_prestige
		)
		for chance_info: Dictionary in unique_drops:
			var def: ItemDefinition = chance_info.get("definition", null) as ItemDefinition
			if def == null:
				continue
			var slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
			slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
			slot.init_neutral_definition(def)
			var cb: Callable = _on_drop_slot_pressed.bind(chance_info)
			slot.pressed.connect(cb)
			_drops_row.add_child(slot)
			_drop_slots.append(slot)
			_drop_slot_callbacks.append({"slot": slot, "callback": cb})
		var mat_chance_drops: Array[Dictionary] = _current_encounter.drop_table.get_material_chance_drop_previews(
			_registry,
			_current_encounter.stage_number,
			_current_encounter.is_boss_stage,
			_selected_prestige,
			_current_encounter.drop_chance_bonus_pct
		)
		for mat_info: Dictionary in mat_chance_drops:
			var m_def: ItemDefinition = mat_info.get("definition", null) as ItemDefinition
			if m_def == null:
				continue
			var m_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
			m_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
			m_slot.init_neutral_definition(m_def)
			var m_cb: Callable = _on_drop_slot_pressed.bind(mat_info)
			m_slot.pressed.connect(m_cb)
			_drops_row.add_child(m_slot)
			_material_chance_drop_slots.append(m_slot)
			_drop_slot_callbacks.append({"slot": m_slot, "callback": m_cb})
		var char_drops: Array[Dictionary] = _current_encounter.drop_table.get_character_drop_previews(
			_current_encounter.stage_number,
			_current_encounter.is_boss_stage,
			_current_encounter.map_tier,
			_current_encounter.map_stage_count,
			_selected_prestige,
			_current_encounter.drop_chance_bonus_pct
		)
		for char_info: Dictionary in char_drops:
			var c_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
			c_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
			var c_icon: Texture2D = char_info.get("icon", null) as Texture2D
			c_slot.init_neutral_icon(c_icon, Color(0.95, 0.78, 0.34, 0.96))
			var c_cb: Callable = _on_drop_slot_pressed.bind(char_info)
			c_slot.pressed.connect(c_cb)
			_drops_row.add_child(c_slot)
			_character_drop_slots.append(c_slot)
			_drop_slot_callbacks.append({"slot": c_slot, "callback": c_cb})
		var runes_unlocked: bool = _is_runes_feature_unlocked()
		if runes_unlocked:
			var discovered_map: Dictionary = _progress.get_discovered_runes_map() if _progress != null else {}
			var rune_drops: Array[Dictionary] = _current_encounter.drop_table.get_rune_drop_previews(
				_registry,
				_current_encounter.stage_number,
				_current_encounter.is_boss_stage,
				discovered_map,
				_selected_prestige,
				_current_encounter.drop_chance_bonus_pct
			)
			for rune_info: Dictionary in rune_drops:
				var r_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
				r_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
				var is_disc: bool = bool(rune_info.get("is_discovered", false))
				if is_disc:
					var r_def: ItemDefinition = rune_info.get("definition", null) as ItemDefinition
					if r_def != null:
						r_slot.init_neutral_definition(r_def)
				else:
					var unknown_tex: Texture2D = ResourceLoader.load("res://assets/icons/icon_rune_unknown.png") as Texture2D
					r_slot.init_neutral_icon(unknown_tex, Color(0.32, 0.34, 0.42, 0.88))
					var tex_btn: TextureButton = r_slot.get_node_or_null("%TextureButton") as TextureButton
					if tex_btn != null:
						tex_btn.modulate = Color(0.75, 0.78, 0.86, 0.92)
				var r_cb: Callable = _on_drop_slot_pressed.bind(rune_info)
				r_slot.pressed.connect(r_cb)
				_drops_row.add_child(r_slot)
				_rune_drop_slots.append(r_slot)
				_drop_slot_callbacks.append({"slot": r_slot, "callback": r_cb})

	var stage_unlocked: bool = _progress == null or _progress.is_stage_unlocked(map_def.id, _selected_stage)
	_go_to_button.disabled = not stage_unlocked


func _rebuild_stage_grid(map_def: MapDefinition, total_stages: int) -> void:
	_clear_stage_buttons()
	for stage_num: int in range(1, total_stages + 1):
		var is_boss: bool = map_def.is_boss_stage(stage_num)
		var is_unlocked: bool = _progress == null or _progress.is_stage_unlocked(map_def.id, stage_num)
		var is_cleared: bool = _progress != null and _progress.is_stage_cleared(map_def.id, stage_num)
		var is_selected: bool = (stage_num == _selected_stage)

		var btn: Button = Button.new()
		btn.name = "StageBtn_%d" % stage_num
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 80.0)
		var base_label: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), stage_num]
		btn.text = ("%s [%s]" % [base_label, tr("WORLD_MAP_BOSS_BADGE")]) if is_boss else base_label
		btn.clip_text = true
		btn.disabled = not is_unlocked
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.focus_mode = Control.FOCUS_NONE
		_apply_stage_button_style(btn, is_selected, is_boss, is_cleared, is_unlocked)

		var cb: Callable = _on_stage_button_pressed.bind(stage_num)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(cb)
		_stage_grid.add_child(btn)
		_stage_buttons.append(btn)
		_stage_button_callbacks.append({"button": btn, "callback": cb})


func _build_enemy_card(enemy: EnemyDefinition, enemy_idx: int) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.name = "EnemyCard_%d" % enemy_idx
	card.custom_minimum_size = ENEMY_ICON_SLOT_SIZE
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.clip_contents = true
	var is_overflow: bool = (_current_encounter != null and _current_encounter.has_overflow_enemies())
	var card_style: StyleBoxFlat = StyleBoxFlat.new()
	card_style.set_corner_radius_all(8)
	card_style.set_border_width_all(3 if (enemy.is_boss or is_overflow) else 2)
	card_style.content_margin_left = 0.0
	card_style.content_margin_top = 0.0
	card_style.content_margin_right = 0.0
	card_style.content_margin_bottom = 0.0
	if is_overflow:
		card_style.bg_color = Color(0.18, 0.10, 0.26, 0.96)
		card_style.border_color = Color(0.76, 0.42, 0.98, 0.98)
	elif enemy.is_boss:
		card_style.bg_color = Color(0.20, 0.11, 0.13, 0.96)
		card_style.border_color = Color(0.95, 0.45, 0.34, 0.95)
	else:
		card_style.bg_color = Color(0.11, 0.13, 0.19, 0.94)
		card_style.border_color = Color(0.28, 0.33, 0.45, 0.90)
	card.add_theme_stylebox_override(&"panel", card_style)

	var icon_margin: MarginContainer = MarginContainer.new()
	icon_margin.name = "IconMargin"
	icon_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_margin.add_theme_constant_override(&"margin_left", 4)
	icon_margin.add_theme_constant_override(&"margin_top", 4)
	icon_margin.add_theme_constant_override(&"margin_right", 4)
	icon_margin.add_theme_constant_override(&"margin_bottom", 4)
	card.add_child(icon_margin)

	var visuals: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	visuals.name = "EnemyVisuals"
	visuals.auto_play = false
	visuals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visuals.modulate = enemy.visual_tint
	icon_margin.add_child(visuals)
	if enemy.sprite_texture != null:
		visuals.init_static_sprite(enemy.sprite_texture)
	else:
		var proxy: Character = Character.new(
			"stage_preview_%s_%d" % [enemy.id, enemy_idx],
			enemy.get_localized_name(),
			0,
			"",
			0,
			enemy.archetype_class_id
		)
		visuals.init(proxy)
	_enemy_visuals.append(visuals)

	var btn: Button = Button.new()
	btn.name = "EnemyCardButton"
	btn.tooltip_text = enemy.get_localized_name()
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var empty_style: StyleBoxEmpty = StyleBoxEmpty.new()
	var pressed_style: StyleBoxFlat = StyleBoxFlat.new()
	pressed_style.bg_color = Color(0.0, 0.0, 0.0, 0.16)
	pressed_style.set_corner_radius_all(8)
	btn.add_theme_stylebox_override(&"normal", empty_style)
	btn.add_theme_stylebox_override(&"focus", empty_style)
	btn.add_theme_stylebox_override(&"hover", empty_style)
	btn.add_theme_stylebox_override(&"pressed", pressed_style)
	var cb: Callable = _on_enemy_card_pressed.bind(enemy, enemy_idx)
	ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
	btn.pressed.connect(cb)
	card.add_child(btn)
	_enemy_buttons.append(btn)
	_enemy_button_callbacks.append({"button": btn, "callback": cb})

	return card


func _on_enemy_card_pressed(enemy: EnemyDefinition, slot_index: int) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if enemy == null or dialogs_svc == null:
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	var map_tier: int = _current_encounter.map_tier if _current_encounter != null else (map_def.tier if map_def != null else 1)
	var stage_num: int = _current_encounter.stage_number if _current_encounter != null else _selected_stage
	var rec_level: int = _current_encounter.recommended_level if _current_encounter != null else -1
	var spawn_spec: EnemySpawnSpec = null
	var stage_scale_mult: float = 1.0
	var stage_eff_scale: float = -1.0
	var boss_scale_mult: float = StageChapterDefinition.DEFAULT_BOSS_SCALE_MULTIPLIER
	var scale_base: float = StageChapterDefinition.DEFAULT_SCALE_BASE
	var scale_step: float = StageChapterDefinition.DEFAULT_SCALE_STEP
	var prestige_stat_mult: float = 1.0
	var overflow_enemies: int = 0
	var overflow_stat_mult: float = 1.0
	if _current_encounter != null:
		stage_scale_mult = _current_encounter.stage_scale_multiplier
		stage_eff_scale = _current_encounter.stage_effective_scale
		boss_scale_mult = _current_encounter.boss_scale_multiplier
		scale_base = _current_encounter.scale_base
		scale_step = _current_encounter.scale_step
		prestige_stat_mult = _current_encounter.prestige_stat_multiplier
		overflow_enemies = _current_encounter.overflow_enemies
		overflow_stat_mult = _current_encounter.overflow_stat_multiplier
		if slot_index >= 0 and slot_index < _current_encounter.enemy_spawns.size():
			spawn_spec = _current_encounter.enemy_spawns[slot_index]
	var preview_unit: CombatUnit = CombatUnit.from_enemy(
		enemy,
		map_tier,
		stage_num,
		slot_index,
		rec_level,
		spawn_spec,
		stage_scale_mult,
		stage_eff_scale,
		boss_scale_mult,
		scale_base,
		scale_step,
		prestige_stat_mult,
		overflow_enemies,
		overflow_stat_mult
	)
	var exp_bonus_pct: float = _current_encounter.exp_bonus_pct if _current_encounter != null else 0.0
	var aurum_bonus_pct: float = _current_encounter.aurum_bonus_pct if _current_encounter != null else 0.0
	var enemy_view: EnemyDetailView = ENEMY_DETAIL_SCENE.instantiate() as EnemyDetailView
	enemy_view.set_dialog_service(dialogs_svc)
	enemy_view.init(preview_unit, map_tier, stage_num, dialogs_svc, _selected_prestige, exp_bonus_pct, aurum_bonus_pct)
	dialogs_svc.open(enemy_view, false)


func _on_stage_button_pressed(stage_number: int) -> void:
	select_stage(stage_number)


func _on_prestige_dec_pressed() -> void:
	select_prestige(_selected_prestige - 1)


func _on_prestige_inc_pressed() -> void:
	select_prestige(_selected_prestige + 1)


func _on_prestige_max_pressed() -> void:
	if _progress == null:
		return
	var max_sel_p: int = _progress.get_max_selectable_prestige(_map_id, _selected_stage, _resolve_account_state())
	select_prestige(max_sel_p)


func _on_prestige_slider_value_changed(new_value: float) -> void:
	if _syncing_prestige_slider or not _prestige_editable:
		return
	select_prestige(int(round(new_value)))


func _on_drop_slot_pressed(chance_info: Dictionary) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	var subtitle: String = ""
	if map_def != null:
		var stage_str: String = PrestigeScaling.format_stage_label(map_def.tier, _selected_stage, _selected_prestige)
		if _current_encounter != null and _current_encounter.is_boss_stage:
			stage_str = "%s · [%s]" % [stage_str, tr("WORLD_MAP_BOSS_BADGE")]
		subtitle = "%s · %s" % [map_def.get_localized_name(), stage_str]
	var view: DropChancesDialogView = DROP_CHANCES_SCENE.instantiate() as DropChancesDialogView
	view.init(chance_info, subtitle)
	dialogs_svc.open(view, false)


func _on_go_to_button_pressed() -> void:
	if _map_id.is_empty():
		return
	if _progress != null and not _progress.is_stage_unlocked(_map_id, _selected_stage):
		return
	if _progress != null:
		var acct: AccountState = _resolve_account_state()
		var max_sel_p: int = _progress.get_max_selectable_prestige(_map_id, _selected_stage, acct)
		var eff_p: int = clampi(_selected_prestige, 0, max_sel_p)
		_progress.select_stage(_map_id, _selected_stage, eff_p)
	stage_selected.emit(_map_id, _selected_stage)
	go_to_requested.emit(_map_id, _selected_stage)


func _apply_stage_button_style(
	btn: Button,
	is_selected: bool,
	is_boss: bool,
	is_cleared: bool,
	is_unlocked: bool
) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(6)
	var border_w: int = 3 if (is_selected or is_boss) else 2
	style.border_width_left = border_w
	style.border_width_top = border_w
	style.border_width_right = border_w
	style.border_width_bottom = border_w

	if not is_unlocked:
		style.bg_color = Color(0.09, 0.10, 0.14, 0.65)
		style.border_color = Color(0.20, 0.22, 0.28, 0.6)
	elif is_selected:
		style.bg_color = Color(0.26, 0.21, 0.11, 0.98) if is_boss else Color(0.22, 0.24, 0.34, 1.0)
		style.border_color = Color(0.98, 0.84, 0.38, 1.0)
	elif is_boss:
		style.bg_color = Color(0.26, 0.12, 0.14, 0.95)
		style.border_color = Color(0.95, 0.42, 0.34, 1.0)
	elif is_cleared:
		style.bg_color = Color(0.11, 0.22, 0.15, 0.94)
		style.border_color = Color(0.28, 0.78, 0.44, 0.95)
	else:
		style.bg_color = Color(0.13, 0.15, 0.22, 0.95)
		style.border_color = Color(0.32, 0.36, 0.48, 1.0)

	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("disabled", style)


func _connect_progress_signals() -> void:
	if _progress != null and not _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.connect(_on_progress_changed)


func _disconnect_progress_signals() -> void:
	if _progress != null and _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.disconnect(_on_progress_changed)


func _connect_account_signals() -> void:
	var acct: AccountState = _resolve_account_state()
	if _bound_account_state == acct:
		return
	_disconnect_account_signals()
	_bound_account_state = acct
	if _bound_account_state != null and not _bound_account_state.library_nodes_changed.is_connected(_on_account_state_changed):
		_bound_account_state.library_nodes_changed.connect(_on_account_state_changed)


func _disconnect_account_signals() -> void:
	if _bound_account_state != null and is_instance_valid(_bound_account_state):
		if _bound_account_state.library_nodes_changed.is_connected(_on_account_state_changed):
			_bound_account_state.library_nodes_changed.disconnect(_on_account_state_changed)
	_bound_account_state = null


func _on_account_state_changed() -> void:
	if is_node_ready():
		_apply_data()


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_account_state() if gs != null else null


func _is_runes_feature_unlocked() -> bool:
	var acct: AccountState = _resolve_account_state()
	return acct != null and LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_RUNES)


func _is_prestige_feature_unlocked() -> bool:
	var acct: AccountState = _resolve_account_state()
	return acct != null and LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_STAGE_PRESTIGE)


func _on_progress_changed() -> void:
	if not _detail_only and _progress != null and _progress.selected_map_id == _map_id:
		_selected_stage = maxi(1, _progress.selected_stage)
		_selected_prestige = maxi(0, _progress.selected_prestige)
	_apply_data()


func _clear_enemy_entries() -> void:
	for entry: Dictionary in _enemy_button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_enemy_button_callbacks.clear()
	_enemy_buttons.clear()
	_enemy_visuals.clear()
	if _enemies_list != null:
		_clear_container(_enemies_list)


func _clear_stage_buttons() -> void:
	for entry: Dictionary in _stage_button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_stage_button_callbacks.clear()
	_stage_buttons.clear()
	if _stage_grid != null:
		_clear_container(_stage_grid)


func _rebuild_first_clear_rewards(map_def: MapDefinition) -> void:
	_clear_first_clear_slots()
	if _first_clear_section == null or _current_encounter == null:
		return
	var preview_milestone: int = PrestigeScaling.get_milestone_for_preview(_selected_prestige) if _selected_prestige > 0 else 0
	var fc: Dictionary = _current_encounter.first_clear_rewards
	if _selected_prestige > 0 and (_selected_prestige != preview_milestone or fc.is_empty()):
		var base_enc: StageEncounter = map_def.build_encounter(_selected_stage, 0)
		var base_aurum: int = base_enc.aurum_reward if base_enc != null else 0
		fc = PrestigeScaling.build_milestone_first_clear_reward(
			map_def,
			_selected_stage,
			preview_milestone,
			base_aurum,
			_current_encounter.drop_table
		)
	if fc.is_empty():
		_first_clear_section.visible = false
		return

	var fc_aurum: int = maxi(0, int(fc.get("aurum", 0)))
	var fc_mastery: int = maxi(0, int(fc.get("mastery_exp", 0)))
	var raw_items: Variant = fc.get("items", [])
	var items_arr: Array = raw_items as Array if raw_items is Array else []
	var raw_runes: Variant = fc.get("runes", [])
	var runes_arr: Array = raw_runes as Array if raw_runes is Array else []
	var raw_chars: Variant = fc.get("characters", [])
	var chars_arr: Array = raw_chars as Array if raw_chars is Array else []

	if fc_aurum <= 0 and fc_mastery <= 0 and items_arr.is_empty() and runes_arr.is_empty() and chars_arr.is_empty():
		_first_clear_section.visible = false
		return

	_first_clear_section.visible = true
	if _selected_prestige > 0:
		_first_clear_header_label.text = tr("WORLD_MAP_FIRST_CLEAR_PRESTIGE_FMT") % [tr("WORLD_MAP_FIRST_CLEAR_TITLE"), preview_milestone]
	else:
		_first_clear_header_label.text = tr("WORLD_MAP_FIRST_CLEAR_TITLE")

	var is_cleared: bool = (
		_progress != null
		and (
			_progress.is_stage_prestige_cleared(map_def.id, _selected_stage, preview_milestone)
			if _selected_prestige > 0
			else _progress.is_stage_cleared(map_def.id, _selected_stage)
		)
	)
	_first_clear_row.modulate = Color(0.65, 0.65, 0.72, 0.65) if is_cleared else Color.WHITE

	if fc_aurum > 0:
		var fc_aurum_entry: CurrencyRewardEntry = CurrencyRewardEntry.create_aurum(fc_aurum, true)
		var fc_cur_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		fc_cur_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
		fc_cur_slot.init_currency_reward(fc_aurum_entry)
		var fc_cur_cb: Callable = _on_drop_slot_pressed.bind(fc_aurum_entry.to_drop_preview_dict())
		fc_cur_slot.pressed.connect(fc_cur_cb)
		_first_clear_row.add_child(fc_cur_slot)
		_first_clear_slots.append(fc_cur_slot)
		_first_clear_slot_callbacks.append({"slot": fc_cur_slot, "callback": fc_cur_cb})

	if fc_mastery > 0:
		var fc_mastery_entry: CurrencyRewardEntry = CurrencyRewardEntry.create_mastery_exp(fc_mastery, true)
		var fc_mas_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		fc_mas_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
		fc_mas_slot.init_currency_reward(fc_mastery_entry)
		var fc_mas_cb: Callable = _on_drop_slot_pressed.bind(fc_mastery_entry.to_drop_preview_dict())
		fc_mas_slot.pressed.connect(fc_mas_cb)
		_first_clear_row.add_child(fc_mas_slot)
		_first_clear_slots.append(fc_mas_slot)
		_first_clear_slot_callbacks.append({"slot": fc_mas_slot, "callback": fc_mas_cb})

	if _registry != null:
		for raw_item_entry: Variant in items_arr:
			if not (raw_item_entry is Dictionary):
				continue
			var item_entry: Dictionary = raw_item_entry as Dictionary
			var item_id: String = str(item_entry.get("item_id", "")).strip_edges()
			var def: ItemDefinition = _registry.get_definition(item_id)
			if def == null:
				continue
			var qty: int = maxi(1, int(item_entry.get("quantity", 1)))
			var rarity_type: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
				item_entry.get("rarity", ItemEnums.RarityType.COMMON),
				ItemEnums.RarityType.COMMON
			)
			var item_obj: Item = _registry.create_item_from_record("", item_id, rarity_type, {})
			if item_obj == null:
				continue
			var preview_stack: ItemStack = EquipmentStack.new(item_obj as Equipment) if item_obj is Equipment else ItemStack.new(item_obj, clampi(qty, 1, def.max_stack_size))
			var slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
			slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
			slot.init(preview_stack)
			var cb: Callable = _on_first_clear_item_pressed.bind(preview_stack)
			slot.pressed.connect(cb)
			_first_clear_row.add_child(slot)
			_first_clear_slots.append(slot)
			_first_clear_slot_callbacks.append({"slot": slot, "callback": cb})

		if _is_runes_feature_unlocked():
			for raw_rune_entry: Variant in runes_arr:
				if not (raw_rune_entry is Dictionary):
					continue
				var rune_entry: Dictionary = raw_rune_entry as Dictionary
				var rune_id: String = str(rune_entry.get("rune_id", "")).strip_edges()
				if rune_id.is_empty() or not _registry.has_definition(rune_id):
					continue
				var rune_qty: int = maxi(1, int(rune_entry.get("quantity", 1)))
				var rune_rarity: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
					rune_entry.get("rarity", ItemEnums.RarityType.COMMON),
					ItemEnums.RarityType.COMMON
				)
				var rune_obj: Item = _registry.create_item_from_record("", rune_id, rune_rarity, {})
				if rune_obj == null:
					continue
				var r_stack: ItemStack = ItemStack.new(rune_obj, rune_qty)
				var r_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
				r_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
				r_slot.init(r_stack)
				var r_cb: Callable = _on_first_clear_item_pressed.bind(r_stack)
				r_slot.pressed.connect(r_cb)
				_first_clear_row.add_child(r_slot)
				_first_clear_slots.append(r_slot)
				_first_clear_slot_callbacks.append({"slot": r_slot, "callback": r_cb})

	var char_idx: int = 0
	for raw_char_entry: Variant in chars_arr:
		if not (raw_char_entry is Dictionary):
			continue
		var char_entry: Dictionary = raw_char_entry as Dictionary
		var class_id: String = ClassVisualProfile.normalize_class_id(str(char_entry.get("class_id", "ranger")))
		var char_rarity_type: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
			char_entry.get("rarity", ItemEnums.RarityType.COMMON),
			ItemEnums.RarityType.COMMON
		)
		var resolved_rarity: Rarity = _registry.get_rarity(char_rarity_type) if _registry != null else null
		if resolved_rarity == null:
			resolved_rarity = Rarity.get_default(char_rarity_type)
		var start_exp: int = maxi(0, int(char_entry.get("starting_experience", 0)))
		var disp_name: String = str(char_entry.get("name", "")).strip_edges()
		if disp_name.is_empty():
			var job_def: JobDefinition = JobDefinition.get_for_class_id(class_id)
			disp_name = job_def.get_display_name() if job_def != null else class_id.capitalize()
		var preview_ch: Character = Character.new(
			"fc_preview_%d" % char_idx,
			disp_name,
			start_exp,
			"",
			0,
			class_id,
			null,
			null,
			{},
			[],
			{},
			resolved_rarity
		)
		char_idx += 1
		var c_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
		c_slot.custom_minimum_size = STAGE_DETAIL_SLOT_SIZE
		c_slot.init_character(preview_ch)
		var c_cb: Callable = _on_first_clear_character_pressed.bind(preview_ch)
		c_slot.pressed.connect(c_cb)
		_first_clear_row.add_child(c_slot)
		_first_clear_slots.append(c_slot)
		_first_clear_slot_callbacks.append({"slot": c_slot, "callback": c_cb})

	_first_clear_row.visible = not _first_clear_slots.is_empty()


func _on_first_clear_item_pressed(stack: ItemStack) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if stack == null or dialogs_svc == null:
		return
	var detail_view: ItemStackDetailView = ITEM_DETAIL_SCENE.instantiate() as ItemStackDetailView
	detail_view.set_dialog_service(dialogs_svc)
	var empty_actions: Array[ItemStackActionButtonView] = []
	detail_view.init(stack, empty_actions)
	dialogs_svc.open(detail_view, false)


func _on_first_clear_character_pressed(character: Character) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if character == null or dialogs_svc == null:
		return
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(dialogs_svc, null, null)
	detail_view.set_compare_enabled(false)
	detail_view.init(character)
	dialogs_svc.open(detail_view, false)


func _clear_first_clear_slots() -> void:
	for entry: Dictionary in _first_clear_slot_callbacks:
		var slot: SlotButtonView = entry.get("slot", null) as SlotButtonView
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if slot != null and is_instance_valid(slot) and slot.pressed.is_connected(cb):
			slot.pressed.disconnect(cb)
	_first_clear_slot_callbacks.clear()
	_first_clear_slots.clear()
	if _first_clear_row != null:
		_clear_container(_first_clear_row)


func _clear_drop_slots() -> void:
	for entry: Dictionary in _drop_slot_callbacks:
		var slot: SlotButtonView = entry.get("slot", null) as SlotButtonView
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if slot != null and is_instance_valid(slot) and slot.pressed.is_connected(cb):
			slot.pressed.disconnect(cb)
	_drop_slot_callbacks.clear()
	_drop_slots.clear()
	_currency_drop_slots.clear()
	_material_chance_drop_slots.clear()
	_character_drop_slots.clear()
	_rune_drop_slots.clear()
	if _drops_row != null:
		_clear_container(_drops_row)


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _resolve_game_state() -> GameStateService:
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance


func _resolve_default_progress() -> WorldMapProgress:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and gs.get_world_map_progress() != null:
		return gs.get_world_map_progress()
	return WorldMapProgress.new()


func _resolve_default_registry() -> ItemRegistry:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and gs.get_registry() != null:
		return gs.get_registry()
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
