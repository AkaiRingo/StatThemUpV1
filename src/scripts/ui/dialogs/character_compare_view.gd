class_name CharacterCompareView
extends VBoxContainer

## Dialog view stacking two CharacterSummaryCardView panels to compare heroes in Current or Base Lv. 1 mode.

@onready var _base_stats_toggle_label: Label = %BaseStatsToggleLabel
@onready var _base_stats_hint_label: Label = %BaseStatsHintLabel
@onready var _base_stats_toggle_button: CheckButton = %BaseStatsToggleButton
@onready var _first_character_card: CharacterSummaryCardView = %FirstCharacterCard
@onready var _selected_character_card: CharacterSummaryCardView = %SelectedCharacterCard

var _first_character: Character = null
var _selected_character: Character = null
var _first_base_snapshot: Character = null
var _selected_base_snapshot: Character = null
var _base_level_one_mode: bool = false
var _dialogs_override: DialogService = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null
var _connected_progress: WorldMapProgress = null
var _connected_account_state: AccountState = null


func init(first_character: Character, selected_character: Character) -> void:
	_first_character = first_character
	_selected_character = selected_character
	_first_base_snapshot = first_character.create_base_level_one_snapshot() if first_character != null else null
	_selected_base_snapshot = selected_character.create_base_level_one_snapshot() if selected_character != null else null
	_sync_progress_signal()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(
			dict.get("first_character", null) as Character,
			dict.get("selected_character", null) as Character
		)


func set_services(
	dialogs_svc: DialogService = null,
	world_progress: WorldMapProgress = null,
	account_state: AccountState = null
) -> void:
	_dialogs_override = dialogs_svc
	_world_progress_override = world_progress
	_account_state_override = account_state
	_sync_progress_signal()
	if is_node_ready():
		_first_character_card.set_services(_dialogs_override, _world_progress_override, _account_state_override)
		_selected_character_card.set_services(_dialogs_override, _world_progress_override, _account_state_override)
		_apply_data()


func set_base_level_one_mode(enabled: bool) -> void:
	_base_level_one_mode = enabled
	_sync_progress_signal()
	if is_node_ready():
		_base_stats_toggle_button.set_pressed_no_signal(_base_level_one_mode)
		_apply_data()


func is_base_level_one_mode() -> bool:
	return _base_level_one_mode


func get_first_card() -> CharacterSummaryCardView:
	return _first_character_card


func get_selected_card() -> CharacterSummaryCardView:
	return _selected_character_card


func get_base_stats_toggle() -> CheckButton:
	return _base_stats_toggle_button


func _ready() -> void:
	ButtonFeedback.attach(_base_stats_toggle_button, "ui_click", HapticsService.Preset.TAP)
	if not _base_stats_toggle_button.toggled.is_connected(_on_base_stats_toggled):
		_base_stats_toggle_button.toggled.connect(_on_base_stats_toggled)
	_base_stats_toggle_button.set_pressed_no_signal(_base_level_one_mode)
	_sync_progress_signal()
	_refresh_localized_texts()
	_apply_data()


func _exit_tree() -> void:
	_disconnect_progress_signal()
	if _base_stats_toggle_button != null and is_instance_valid(_base_stats_toggle_button):
		if _base_stats_toggle_button.toggled.is_connected(_on_base_stats_toggled):
			_base_stats_toggle_button.toggled.disconnect(_on_base_stats_toggled)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	_base_stats_toggle_label.text = tr("CHARACTER_COMPARE_BASE_TOGGLE")
	_base_stats_hint_label.text = tr("CHARACTER_COMPARE_BASE_TOGGLE_HINT")


func _apply_data() -> void:
	if not is_node_ready():
		return
	_refresh_localized_texts()
	_first_character_card.set_services(_dialogs_override, _world_progress_override, _account_state_override)
	_selected_character_card.set_services(_dialogs_override, _world_progress_override, _account_state_override)

	var include_stage_buff: bool = not _base_level_one_mode
	var first_stats_char: Character = _first_base_snapshot if _base_level_one_mode else _first_character
	var selected_stats_char: Character = _selected_base_snapshot if _base_level_one_mode else _selected_character

	var mods: GlobalModifiers = GlobalModifierResolver.resolve(_resolve_account_state(), _resolve_world_progress())

	var baselines: Dictionary = {}
	if first_stats_char != null:
		for s: Stat in Character.get_summary_stats_for(first_stats_char):
			if s == null:
				continue
			var base_val: int = s.get_value()
			baselines[s.type] = base_val + mods.compute_hero_stat_bonus_delta(s.type, base_val, include_stage_buff)

	var empty_baselines: Dictionary = {}
	_first_character_card.init(
		_first_character,
		first_stats_char,
		empty_baselines,
		_base_level_one_mode,
		include_stage_buff,
		"CHARACTER_COMPARE_CURRENT_TAG"
	)
	_selected_character_card.init(
		_selected_character,
		selected_stats_char,
		baselines,
		_base_level_one_mode,
		include_stage_buff,
		"CHARACTER_COMPARE_CANDIDATE_TAG"
	)


func _on_base_stats_toggled(pressed: bool) -> void:
	_base_level_one_mode = pressed
	_sync_progress_signal()
	_apply_data()


func _resolve_world_progress() -> WorldMapProgress:
	if _world_progress_override != null:
		return _world_progress_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_world_map_progress() if gs != null else null


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_account_state() if gs != null else null


func _sync_progress_signal() -> void:
	var target_prog: WorldMapProgress = null
	var target_acct: AccountState = null
	if _first_character != null:
		target_acct = _resolve_account_state()
		if not _base_level_one_mode:
			target_prog = _resolve_world_progress()
	if target_prog != _connected_progress:
		if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_world_progress_changed):
			_connected_progress.changed.disconnect(_on_world_progress_changed)
		_connected_progress = target_prog
		if _connected_progress != null and not _connected_progress.changed.is_connected(_on_world_progress_changed):
			_connected_progress.changed.connect(_on_world_progress_changed)
	if target_acct != _connected_account_state:
		if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
			_connected_account_state.library_nodes_changed.disconnect(_on_world_progress_changed)
		_connected_account_state = target_acct
		if _connected_account_state != null and not _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
			_connected_account_state.library_nodes_changed.connect(_on_world_progress_changed)


func _disconnect_progress_signal() -> void:
	if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_world_progress_changed):
		_connected_progress.changed.disconnect(_on_world_progress_changed)
	_connected_progress = null
	if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
		_connected_account_state.library_nodes_changed.disconnect(_on_world_progress_changed)
	_connected_account_state = null


func _on_world_progress_changed() -> void:
	if is_node_ready():
		_apply_data()
