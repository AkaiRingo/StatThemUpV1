class_name BattleStageView
extends PanelContainer

## Live turn-based battlefield delegating arena rendering & VFX choreography to BattleArenaView,
## executing Action-Gauge turns via CombatEngine, recording event-sourced replays,
## syncing PartyBarView vitals/skills/status, and settling loot.

signal battle_started(map_id: String, stage_number: int)
signal battle_completed(result: CombatResult)
signal battle_fled(map_id: String, stage_number: int)
signal auto_loop_changed(enabled: bool)

const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const BATTLE_OUTCOME_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const BATTLE_REPLAY_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_replay_dialog_view.tscn")
const ENEMY_DETAIL_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn")
const HERO_BREAKDOWN_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/hero_combat_breakdown_dialog_view.tscn")
const MAP_STAGES_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const ICON_COMBAT_DAMAGE: Texture2D = BattleArenaView.ICON_COMBAT_DAMAGE
const ICON_COMBAT_CRIT: Texture2D = BattleArenaView.ICON_COMBAT_CRIT
const ICON_COMBAT_BLOCK: Texture2D = BattleArenaView.ICON_COMBAT_BLOCK
const ICON_COMBAT_HEAL: Texture2D = BattleArenaView.ICON_COMBAT_HEAL
const ICON_STATUS_BURN: Texture2D = BattleArenaView.ICON_STATUS_BURN
const ICON_STATUS_POISON: Texture2D = BattleArenaView.ICON_STATUS_POISON
const FLOATING_NUMBER_POOL_PREWARM: int = BattleArenaView.FLOATING_NUMBER_POOL_PREWARM
const SPEED_OPTIONS: Array[float] = [0.5, 1.0, 1.5, 2.0]
const AUTO_LOOP_CLOSE_DELAY_SEC: float = BattleOutcomeDialogView.DEFAULT_AUTO_LOOP_DELAY_SEC
const AUTO_LOOP_SILENT_RESTART_DELAY_SEC: float = AUTO_LOOP_CLOSE_DELAY_SEC
const TIMER_NORMAL_COLOR: Color = Color(0.92, 0.95, 1.0, 1.0)
const TIMER_WARNING_COLOR: Color = Color(0.98, 0.38, 0.36, 1.0)

@onready var _speed_button: Button = %SpeedButton
@onready var _afk_button: Button = %AfkButton
@onready var _stage_title_label: Label = %StageTitleLabel
@onready var _battle_timer_label: Label = %BattleTimerLabel
@onready var _stage_detail_button: Button = %StageDetailButton
@onready var _flee_button: Button = %FleeButton
@onready var _loop_button: Button = %LoopButton
@onready var _action_button: Button = %ActionButton
@onready var _arena: BattleArenaView = %ArenaPanel as BattleArenaView
@onready var _retry_button: Button = %RetryButton
@onready var _prev_stage_button: Button = %PrevStageButton
@onready var _prestige_down_button: Button = %PrestigeDownButton
@onready var _prestige_up_button: Button = %PrestigeUpButton
@onready var _next_stage_button: Button = %NextStageButton
@onready var _party_bar_slot: MarginContainer = %PartyBarSlot
@onready var _meter_area: Control = %MeterArea
@onready var _meter_spacer: Control = %MeterSpacer
@onready var _damage_meter: CombatDamageMeterView = %DamageMeter

var _engine: CombatEngine = null
var _recorder: CombatReplayRecorder = CombatReplayRecorder.new()
var _last_replay_record: CombatReplayRecord = null
var _party_bar: PartyBarView = null
var _game_state: GameStateService = null
var _dialogs_override: DialogService = null
var _toasts_override: ToastService = null
var _team_override: Team = null
var _inventory_override: Inventory = null
var _registry_override: ItemRegistry = null
var _progress_override: WorldMapProgress = null
var _afk_override: AfkState = null
var _app_settings_override: AppSettingsService = null
var _account_state_override: AccountState = null
var _bound_account_state: AccountState = null
var _isolated_without_game_state: bool = false

var _current_map_id: String = "map_whispering_woods"
var _current_stage: int = 1
var _current_prestige: int = 0
var _running: bool = false
var _speed_index: int = 1
var _post_action_cooldown: float = 0.0
var _last_result: CombatResult = null
var _active_outcome_view: BattleOutcomeDialogView = null
var _pending_finish_active: bool = false
var _pending_finish_participants: Array[Dictionary] = []
var _auto_loop_enabled: bool = false
var _pending_silent_loop_restart: bool = false
var _silent_loop_restart_remaining: float = 0.0
var _meter_rate_refresh_accum: float = 0.0
var _pending_entry_delay: float = 0.0
var _pending_entry_mode: BattleArenaView.EntryMode = BattleArenaView.EntryMode.NONE


func set_toast_service(service: ToastService) -> void:
	_toasts_override = service


func set_app_settings(settings_svc: AppSettingsService) -> void:
	_app_settings_override = settings_svc
	if is_node_ready():
		_apply_persisted_battle_speed()


func set_account_state(account_state: AccountState) -> void:
	_disconnect_account_signals()
	_account_state_override = account_state
	_connect_account_signals()
	if is_node_ready():
		_sync_stage_action_buttons()


func get_current_prestige() -> int:
	return _current_prestige


func get_prestige_down_button() -> Button:
	return _prestige_down_button


func get_prestige_up_button() -> Button:
	return _prestige_up_button


func bind_services(
	party_bar: PartyBarView,
	game_state: GameStateService = null,
	dialogs_svc: DialogService = null,
	team_override: Team = null,
	inventory_override: Inventory = null,
	registry_override: ItemRegistry = null,
	progress_override: WorldMapProgress = null,
	afk_override: AfkState = null
) -> void:
	_disconnect_service_signals()
	if _party_bar != null and is_instance_valid(_party_bar):
		_party_bar.set_active_character(null)
		_party_bar.set_has_combat_status_provider(false)
	_party_bar = party_bar
	if _party_bar != null and is_instance_valid(_party_bar):
		_party_bar.set_has_combat_status_provider(true)
	_game_state = game_state
	_dialogs_override = dialogs_svc
	_team_override = team_override
	_inventory_override = inventory_override
	_registry_override = registry_override
	_progress_override = progress_override
	_afk_override = afk_override
	_isolated_without_game_state = (
		game_state == null
		and (
			team_override != null
			or inventory_override != null
			or registry_override != null
			or progress_override != null
			or afk_override != null
		)
	)
	_connect_service_signals()
	_apply_persisted_battle_speed()
	_update_afk_button_text()
	_refresh_replay_history_ui()


func load_stage_preview(
	map_id: String,
	stage_number: int,
	entry_mode: BattleArenaView.EntryMode = BattleArenaView.EntryMode.NONE,
	use_zap_delay: bool = false,
	prestige_level: int = 0
) -> void:
	_cancel_silent_loop_restart()
	_pending_entry_delay = 0.0
	_pending_entry_mode = BattleArenaView.EntryMode.NONE
	_running = false
	_post_action_cooldown = 0.0
	_last_result = null
	_last_replay_record = null
	_recorder.discard()
	_pending_finish_active = false
	_pending_finish_participants.clear()
	_meter_rate_refresh_accum = 0.0
	if _arena != null:
		_arena.clear_combat_visuals()
		_arena.release_all_floating_numbers()
		_arena.reset_floating_jitter()
	_set_active_turn_actor("")
	_close_active_outcome_dialog_if_open()

	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		map_def = MapDefinition.get_first_map()
	if map_def == null:
		return

	_current_map_id = map_def.id
	_current_stage = clampi(stage_number, 1, maxi(1, map_def.get_effective_stage_count()))
	var prog_obj: WorldMapProgress = _resolve_progress()
	var acct_obj: AccountState = _resolve_account_state()
	var clamped_p: int = PrestigeScaling.clamp_prestige(prestige_level)
	if prog_obj != null:
		var max_p: int = prog_obj.get_max_selectable_prestige(_current_map_id, _current_stage, acct_obj)
		clamped_p = clampi(clamped_p, 0, max_p)
	elif acct_obj != null and not LibraryFeatureService.is_feature_unlocked(acct_obj, LibraryFeatureService.FEATURE_STAGE_PRESTIGE):
		clamped_p = 0
	_current_prestige = clamped_p
	if prog_obj != null and prog_obj.is_stage_unlocked(_current_map_id, _current_stage):
		if prog_obj.selected_map_id != _current_map_id or prog_obj.selected_stage != _current_stage or prog_obj.selected_prestige != _current_prestige:
			prog_obj.select_stage(_current_map_id, _current_stage, _current_prestige)
	var exp_bonus_pct: float = LibraryResearchService.get_exp_bonus_pct(acct_obj)
	var aurum_bonus_pct: float = LibraryResearchService.get_aurum_bonus_pct(acct_obj)
	var drop_bonus_pct: float = LibraryResearchService.get_drop_chance_bonus_pct(acct_obj)
	var encounter: StageEncounter = map_def.build_encounter(_current_stage, _current_prestige, exp_bonus_pct, aurum_bonus_pct, drop_bonus_pct)
	var team_obj: Team = _resolve_team()
	var members: Array[Member] = team_obj.active_members if team_obj != null else []
	var is_cleared: bool = (prog_obj != null and prog_obj.is_stage_prestige_cleared(_current_map_id, _current_stage, _current_prestige))
	var stage_buff: float = GameConfiguration.get_cleared_stage_buff_bonus() if is_cleared else 0.0

	_disconnect_engine_signals()
	_engine = CombatEngine.new()
	_engine.auto_battle = true
	_engine.setup(members, encounter, null, stage_buff, GameConfiguration.get_battle_timer_seconds(), team_obj)
	if _is_replay_recording_enabled():
		_recorder.attach(_engine, CombatReplayRecord.MODE_PVE_STAGE, team_obj)
	_connect_engine_signals()

	if _arena != null:
		var zap_delay: float = GameConfiguration.get_stage_zap_entry_delay_sec()
		if use_zap_delay and entry_mode != BattleArenaView.EntryMode.NONE and zap_delay > 0.0:
			_arena.clear_tokens()
			_pending_entry_delay = zap_delay
			_pending_entry_mode = entry_mode
		else:
			_arena.rebuild_tokens(_engine.heroes, _engine.enemies, entry_mode, get_speed_multiplier())
	_sync_all_ui(true, true)


func start_battle(
	map_id: String = "",
	stage_number: int = -1,
	entry_mode: BattleArenaView.EntryMode = BattleArenaView.EntryMode.NONE,
	prestige_level: int = -1
) -> void:
	_cancel_silent_loop_restart()
	_close_active_outcome_dialog_if_open()
	var eff_prestige: int = _current_prestige if prestige_level < 0 else prestige_level
	if not map_id.is_empty():
		var target_stage: int = stage_number if stage_number > 0 else 1
		load_stage_preview(map_id, target_stage, entry_mode, false, eff_prestige)
	elif _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		load_stage_preview(_current_map_id, _current_stage, entry_mode, false, eff_prestige)
	elif _pending_entry_delay > 0.0:
		_flush_pending_entry_spawn()

	if _engine == null:
		return
	_running = true
	_post_action_cooldown = 0.18
	_sync_stage_action_buttons()
	battle_started.emit(_current_map_id, _current_stage)


func is_entry_in_progress() -> bool:
	return (_pending_entry_delay > 0.0) or (_arena != null and _arena.is_entry_in_progress())


func is_entry_debounce_pending() -> bool:
	return _pending_entry_delay > 0.0


func finish_entry_immediate() -> void:
	if _pending_entry_delay > 0.0:
		_flush_pending_entry_spawn()
	if _arena != null:
		_arena.finish_entry_immediate()


func _flush_pending_entry_spawn() -> void:
	var mode: BattleArenaView.EntryMode = _pending_entry_mode
	_pending_entry_delay = 0.0
	_pending_entry_mode = BattleArenaView.EntryMode.NONE
	if _arena != null and _engine != null:
		_arena.rebuild_tokens(_engine.heroes, _engine.enemies, mode, get_speed_multiplier())
		_arena.sync_tokens(get_speed_multiplier(), true)


func pause_battle() -> void:
	_running = false
	_sync_stage_action_buttons()


func resume_battle() -> void:
	if _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		return
	_running = true
	_sync_stage_action_buttons()


func is_running() -> bool:
	return _running


func set_auto_loop(enabled: bool) -> void:
	var changed: bool = (_auto_loop_enabled != enabled)
	_auto_loop_enabled = enabled
	if is_node_ready() and _loop_button != null:
		_loop_button.set_pressed_no_signal(_auto_loop_enabled)
		_sync_loop_button_ui()
	if not _auto_loop_enabled:
		_cancel_silent_loop_restart()
		if _active_outcome_view != null and is_instance_valid(_active_outcome_view):
			_active_outcome_view.cancel_auto_close()
	if changed:
		auto_loop_changed.emit(_auto_loop_enabled)


func is_auto_loop_enabled() -> bool:
	return _auto_loop_enabled


func is_silent_loop_restart_pending() -> bool:
	return _pending_silent_loop_restart


func get_silent_loop_restart_remaining() -> float:
	return _silent_loop_restart_remaining


func flee_battle() -> void:
	var can_flee: bool = _running or (
		_engine != null
		and _engine.outcome == CombatResult.Outcome.ONGOING
		and (_engine.turn_number > 0 or _engine.elapsed_battle_seconds > 0.0)
	)
	if not can_flee:
		return
	set_auto_loop(false)
	_recorder.discard()
	_last_replay_record = null
	load_stage_preview(_current_map_id, _current_stage, BattleArenaView.EntryMode.NONE, false, _current_prestige)
	battle_fled.emit(_current_map_id, _current_stage)


func get_remaining_battle_time() -> float:
	if _engine != null:
		return _engine.get_remaining_battle_seconds()
	return GameConfiguration.get_battle_timer_seconds()


func get_elapsed_battle_time() -> float:
	return _engine.elapsed_battle_seconds if _engine != null else 0.0


func step_battle_turn() -> CombatActionEvent:
	if _engine == null:
		return null
	return _engine.step_turn()


func on_party_skill_slot_selected(character: Character, slot_index: int) -> void:
	if _engine == null:
		return
	_engine.request_reserve_skill(character, slot_index)


func get_engine() -> CombatEngine:
	return _engine


func get_last_result() -> CombatResult:
	return _last_result


func get_last_replay_record() -> CombatReplayRecord:
	return _last_replay_record


func get_last_outcome_dialog() -> BattleOutcomeDialogView:
	return _active_outcome_view if (_active_outcome_view != null and is_instance_valid(_active_outcome_view)) else null


func open_current_stage_details() -> MapStagesDialogView:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	var detail_view: MapStagesDialogView = MAP_STAGES_DIALOG_SCENE.instantiate() as MapStagesDialogView
	detail_view.set_account_state(_resolve_account_state())
	detail_view.set_prestige_editable(true)
	detail_view.init(
		_current_map_id,
		_resolve_progress(),
		_resolve_registry(),
		dialogs_svc,
		_current_stage,
		true,
		_current_prestige
	)
	dialogs_svc.open(detail_view, false)
	return detail_view


func open_replay_viewer(record: CombatReplayRecord) -> BattleReplayDialogView:
	if record == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	if _running:
		pause_battle()
	var replay_view: BattleReplayDialogView = BATTLE_REPLAY_DIALOG_SCENE.instantiate() as BattleReplayDialogView
	replay_view.init(record, _resolve_registry(), dialogs_svc)
	dialogs_svc.open(replay_view, false)
	return replay_view


func get_hero_tokens() -> Array[BattleUnitToken]:
	return _arena.get_hero_tokens() if _arena != null else []


func get_enemy_tokens() -> Array[BattleUnitToken]:
	return _arena.get_enemy_tokens() if _arena != null else []


func get_party_bar_slot() -> MarginContainer:
	return _party_bar_slot


func get_meter_area() -> Control:
	return _meter_area


func get_meter_spacer() -> Control:
	return _meter_spacer


func get_damage_meter() -> CombatDamageMeterView:
	return _damage_meter


func get_speed_multiplier() -> float:
	return SPEED_OPTIONS[_speed_index]


func get_active_floating_numbers() -> Array[FloatingNumber]:
	return _arena.get_active_floating_numbers() if _arena != null else []


func get_active_projectiles() -> Array[BattleProjectile]:
	return _arena.get_active_projectiles() if _arena != null else []


func get_active_oneshot_vfx_count() -> int:
	return _arena.get_active_oneshot_vfx_count() if _arena != null else 0


func is_action_in_progress() -> bool:
	return _arena.is_action_in_progress() if _arena != null else false


func get_arena_sky_height() -> float:
	return _arena.get_arena_sky_height() if _arena != null else 0.0


func get_walkable_ground_rect(for_heroes: bool = true) -> Rect2:
	return _arena.get_walkable_ground_rect(for_heroes) if _arena != null else Rect2()


func _ready() -> void:
	if _party_bar_slot != null:
		_party_bar_slot.visible = (_party_bar_slot.get_child_count() > 0)
	ButtonFeedback.attach(_speed_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_afk_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_flee_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_loop_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_action_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_retry_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_prev_stage_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_prestige_down_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_prestige_up_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_next_stage_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_stage_detail_button, "ui_click", HapticsService.Preset.TAP)

	if not _speed_button.pressed.is_connected(_on_speed_button_pressed):
		_speed_button.pressed.connect(_on_speed_button_pressed)
	if not _afk_button.pressed.is_connected(_on_afk_button_pressed):
		_afk_button.pressed.connect(_on_afk_button_pressed)
	if not _flee_button.pressed.is_connected(_on_flee_button_pressed):
		_flee_button.pressed.connect(_on_flee_button_pressed)
	if not _loop_button.toggled.is_connected(_on_loop_button_toggled):
		_loop_button.toggled.connect(_on_loop_button_toggled)
	if not _action_button.pressed.is_connected(_on_action_button_pressed):
		_action_button.pressed.connect(_on_action_button_pressed)
	if not _retry_button.pressed.is_connected(_on_retry_button_pressed):
		_retry_button.pressed.connect(_on_retry_button_pressed)
	if not _prev_stage_button.pressed.is_connected(_on_prev_stage_button_pressed):
		_prev_stage_button.pressed.connect(_on_prev_stage_button_pressed)
	if not _prestige_down_button.pressed.is_connected(_on_prestige_down_button_pressed):
		_prestige_down_button.pressed.connect(_on_prestige_down_button_pressed)
	if not _prestige_up_button.pressed.is_connected(_on_prestige_up_button_pressed):
		_prestige_up_button.pressed.connect(_on_prestige_up_button_pressed)
	if not _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.connect(_on_next_stage_button_pressed)
	if not _stage_detail_button.pressed.is_connected(_on_stage_detail_button_pressed):
		_stage_detail_button.pressed.connect(_on_stage_detail_button_pressed)
	if _damage_meter != null:
		if not _damage_meter.hero_row_pressed.is_connected(_on_damage_meter_hero_pressed):
			_damage_meter.hero_row_pressed.connect(_on_damage_meter_hero_pressed)
		if not _damage_meter.enemy_row_pressed.is_connected(_on_damage_meter_enemy_pressed):
			_damage_meter.enemy_row_pressed.connect(_on_damage_meter_enemy_pressed)
		if not _damage_meter.replay_selected.is_connected(_on_replay_history_selected):
			_damage_meter.replay_selected.connect(_on_replay_history_selected)
		if not _damage_meter.view_tab_changed.is_connected(_on_damage_meter_view_tab_changed):
			_damage_meter.view_tab_changed.connect(_on_damage_meter_view_tab_changed)
	if _meter_area != null and not _meter_area.resized.is_connected(_layout_meter_area):
		_meter_area.resized.connect(_layout_meter_area)

	_connect_account_signals()
	_apply_persisted_battle_speed()
	_sync_all_ui(true, true)
	_refresh_replay_history_ui()
	_layout_meter_area()
	call_deferred("_layout_meter_area")


func _exit_tree() -> void:
	_cancel_silent_loop_restart()
	_running = false
	_active_outcome_view = null
	_recorder.discard()
	_disconnect_engine_signals()
	_disconnect_service_signals()
	if _party_bar != null and is_instance_valid(_party_bar):
		_party_bar.set_active_character(null)
		_party_bar.set_has_combat_status_provider(false)
	if _speed_button != null and is_instance_valid(_speed_button) and _speed_button.pressed.is_connected(_on_speed_button_pressed):
		_speed_button.pressed.disconnect(_on_speed_button_pressed)
	if _afk_button != null and is_instance_valid(_afk_button) and _afk_button.pressed.is_connected(_on_afk_button_pressed):
		_afk_button.pressed.disconnect(_on_afk_button_pressed)
	if _flee_button != null and is_instance_valid(_flee_button) and _flee_button.pressed.is_connected(_on_flee_button_pressed):
		_flee_button.pressed.disconnect(_on_flee_button_pressed)
	if _loop_button != null and is_instance_valid(_loop_button) and _loop_button.toggled.is_connected(_on_loop_button_toggled):
		_loop_button.toggled.disconnect(_on_loop_button_toggled)
	if _action_button != null and is_instance_valid(_action_button) and _action_button.pressed.is_connected(_on_action_button_pressed):
		_action_button.pressed.disconnect(_on_action_button_pressed)
	if _retry_button != null and is_instance_valid(_retry_button) and _retry_button.pressed.is_connected(_on_retry_button_pressed):
		_retry_button.pressed.disconnect(_on_retry_button_pressed)
	if _prev_stage_button != null and is_instance_valid(_prev_stage_button) and _prev_stage_button.pressed.is_connected(_on_prev_stage_button_pressed):
		_prev_stage_button.pressed.disconnect(_on_prev_stage_button_pressed)
	if _prestige_down_button != null and is_instance_valid(_prestige_down_button) and _prestige_down_button.pressed.is_connected(_on_prestige_down_button_pressed):
		_prestige_down_button.pressed.disconnect(_on_prestige_down_button_pressed)
	if _prestige_up_button != null and is_instance_valid(_prestige_up_button) and _prestige_up_button.pressed.is_connected(_on_prestige_up_button_pressed):
		_prestige_up_button.pressed.disconnect(_on_prestige_up_button_pressed)
	if _next_stage_button != null and is_instance_valid(_next_stage_button) and _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.disconnect(_on_next_stage_button_pressed)
	if _stage_detail_button != null and is_instance_valid(_stage_detail_button) and _stage_detail_button.pressed.is_connected(_on_stage_detail_button_pressed):
		_stage_detail_button.pressed.disconnect(_on_stage_detail_button_pressed)
	if _damage_meter != null and is_instance_valid(_damage_meter):
		if _damage_meter.hero_row_pressed.is_connected(_on_damage_meter_hero_pressed):
			_damage_meter.hero_row_pressed.disconnect(_on_damage_meter_hero_pressed)
		if _damage_meter.enemy_row_pressed.is_connected(_on_damage_meter_enemy_pressed):
			_damage_meter.enemy_row_pressed.disconnect(_on_damage_meter_enemy_pressed)
		if _damage_meter.replay_selected.is_connected(_on_replay_history_selected):
			_damage_meter.replay_selected.disconnect(_on_replay_history_selected)
		if _damage_meter.view_tab_changed.is_connected(_on_damage_meter_view_tab_changed):
			_damage_meter.view_tab_changed.disconnect(_on_damage_meter_view_tab_changed)
	if _meter_area != null and is_instance_valid(_meter_area) and _meter_area.resized.is_connected(_layout_meter_area):
		_meter_area.resized.disconnect(_layout_meter_area)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_sync_all_ui(true)
		_refresh_replay_history_ui()


func _process(delta: float) -> void:
	var speed_mult: float = get_speed_multiplier()
	if _pending_entry_delay > 0.0:
		_pending_entry_delay = maxf(0.0, _pending_entry_delay - delta)
		if _pending_entry_delay <= 0.0:
			_flush_pending_entry_spawn()

	var entry_busy: bool = is_entry_in_progress()
	if _running and not entry_busy and _engine != null and _engine.outcome == CombatResult.Outcome.ONGOING:
		var did_timeout: bool = _engine.advance_battle_time(delta * speed_mult)
		_update_battle_timer_ui()
		if did_timeout:
			return
		_meter_rate_refresh_accum += delta
		if _meter_rate_refresh_accum >= 0.25:
			_meter_rate_refresh_accum = 0.0
			if _damage_meter != null and _damage_meter.is_per_second_enabled():
				_damage_meter.set_elapsed_seconds(_engine.elapsed_battle_seconds)

	if _pending_silent_loop_restart:
		if not _auto_loop_enabled:
			_cancel_silent_loop_restart()
		else:
			_silent_loop_restart_remaining = maxf(0.0, _silent_loop_restart_remaining - delta)
			if _silent_loop_restart_remaining <= 0.0:
				_cancel_silent_loop_restart()
				if _auto_loop_enabled and is_inside_tree():
					start_battle(_current_map_id, _current_stage, BattleArenaView.EntryMode.ENEMIES_ONLY, _current_prestige)
				return

	var action_completed: bool = _arena.tick(delta, speed_mult) if _arena != null else false
	if action_completed:
		_sync_all_ui(false)
		if _pending_finish_active:
			_pending_finish_active = false
			if _arena != null:
				_arena.schedule_delayed_callback(0.28, false, true, _finalize_battle_outcome_ui)
			else:
				_finalize_battle_outcome_ui()
		else:
			_post_action_cooldown = maxf(_post_action_cooldown, 0.12)

	if not _running or _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		return
	if is_entry_in_progress():
		return
	if _arena != null and _arena.is_action_in_progress():
		return

	_post_action_cooldown -= delta * speed_mult
	if _post_action_cooldown > 0.0:
		return
	_post_action_cooldown = 0.0
	step_battle_turn()


func _connect_engine_signals() -> void:
	if _engine == null:
		return
	if not _engine.state_changed.is_connected(_on_engine_state_changed):
		_engine.state_changed.connect(_on_engine_state_changed)
	if not _engine.action_resolved.is_connected(_on_engine_action_resolved):
		_engine.action_resolved.connect(_on_engine_action_resolved)
	if not _engine.battle_finished.is_connected(_on_engine_battle_finished):
		_engine.battle_finished.connect(_on_engine_battle_finished)


func _disconnect_engine_signals() -> void:
	if _engine == null:
		return
	if _engine.state_changed.is_connected(_on_engine_state_changed):
		_engine.state_changed.disconnect(_on_engine_state_changed)
	if _engine.action_resolved.is_connected(_on_engine_action_resolved):
		_engine.action_resolved.disconnect(_on_engine_action_resolved)
	if _engine.battle_finished.is_connected(_on_engine_battle_finished):
		_engine.battle_finished.disconnect(_on_engine_battle_finished)


func _connect_service_signals() -> void:
	var gs: GameStateService = _resolve_game_state()
	if gs != null:
		if not gs.team_loaded.is_connected(_on_team_reloaded):
			gs.team_loaded.connect(_on_team_reloaded)
		if not gs.replays_changed.is_connected(_on_replays_changed):
			gs.replays_changed.connect(_on_replays_changed)
		if not gs.state_reset.is_connected(_on_game_state_reset):
			gs.state_reset.connect(_on_game_state_reset)
	var team_obj: Team = _resolve_team()
	if team_obj != null:
		if not team_obj.changed.is_connected(_on_team_changed):
			team_obj.changed.connect(_on_team_changed)
		if not team_obj.buffs_changed.is_connected(_on_team_buffs_changed):
			team_obj.buffs_changed.connect(_on_team_buffs_changed)
	var afk_obj: AfkState = _resolve_afk_state()
	if afk_obj != null and not afk_obj.changed.is_connected(_update_afk_button_text):
		afk_obj.changed.connect(_update_afk_button_text)
	_connect_account_signals()


func _disconnect_service_signals() -> void:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and is_instance_valid(gs):
		if gs.team_loaded.is_connected(_on_team_reloaded):
			gs.team_loaded.disconnect(_on_team_reloaded)
		if gs.replays_changed.is_connected(_on_replays_changed):
			gs.replays_changed.disconnect(_on_replays_changed)
		if gs.state_reset.is_connected(_on_game_state_reset):
			gs.state_reset.disconnect(_on_game_state_reset)
	var team_obj: Team = _resolve_team()
	if team_obj != null:
		if team_obj.changed.is_connected(_on_team_changed):
			team_obj.changed.disconnect(_on_team_changed)
		if team_obj.buffs_changed.is_connected(_on_team_buffs_changed):
			team_obj.buffs_changed.disconnect(_on_team_buffs_changed)
	var afk_obj: AfkState = _resolve_afk_state()
	if afk_obj != null and afk_obj.changed.is_connected(_update_afk_button_text):
		afk_obj.changed.disconnect(_update_afk_button_text)
	_disconnect_account_signals()


func _connect_account_signals() -> void:
	var acct: AccountState = _resolve_account_state()
	if _bound_account_state == acct:
		return
	_disconnect_account_signals()
	_bound_account_state = acct
	if _bound_account_state != null and not _bound_account_state.library_nodes_changed.is_connected(_on_account_library_nodes_changed):
		_bound_account_state.library_nodes_changed.connect(_on_account_library_nodes_changed)


func _disconnect_account_signals() -> void:
	if _bound_account_state != null and is_instance_valid(_bound_account_state):
		if _bound_account_state.library_nodes_changed.is_connected(_on_account_library_nodes_changed):
			_bound_account_state.library_nodes_changed.disconnect(_on_account_library_nodes_changed)
	_bound_account_state = null


func _on_account_library_nodes_changed() -> void:
	if is_node_ready():
		_sync_stage_action_buttons()


func _on_team_reloaded(_new_team: Team) -> void:
	_disconnect_service_signals()
	_connect_service_signals()
	load_stage_preview(_current_map_id, _current_stage, BattleArenaView.EntryMode.NONE, false, _current_prestige)


func _on_game_state_reset() -> void:
	_auto_loop_enabled = false
	_disconnect_service_signals()
	_connect_service_signals()
	_apply_persisted_battle_speed()
	_update_afk_button_text()
	_refresh_replay_history_ui()
	var prog_obj: WorldMapProgress = _resolve_progress()
	var first_map: MapDefinition = MapDefinition.get_first_map()
	var target_map: String = prog_obj.selected_map_id if (prog_obj != null and not prog_obj.selected_map_id.is_empty()) else (first_map.id if first_map != null else "map_whispering_woods")
	var target_stage: int = prog_obj.selected_stage if prog_obj != null else 1
	var target_prestige: int = prog_obj.selected_prestige if (prog_obj != null and _is_prestige_feature_unlocked()) else 0
	load_stage_preview(target_map, target_stage, BattleArenaView.EntryMode.NONE, false, target_prestige)


func _on_replays_changed(battle_mode: String) -> void:
	if battle_mode.is_empty() or battle_mode == CombatReplayRecord.MODE_PVE_STAGE:
		_refresh_replay_history_ui()


func _refresh_replay_history_ui() -> void:
	if not is_node_ready() or _damage_meter == null:
		return
	var gs: GameStateService = _resolve_game_state()
	if gs != null:
		_damage_meter.set_replay_history(gs.list_combat_replays(CombatReplayRecord.MODE_PVE_STAGE))
	else:
		_damage_meter.set_replay_history([])


func _on_damage_meter_view_tab_changed(tab: CombatDamageMeterView.ViewTab) -> void:
	if tab == CombatDamageMeterView.ViewTab.HISTORY:
		_refresh_replay_history_ui()


func _on_replay_history_selected(replay_id: String) -> void:
	var gs: GameStateService = _resolve_game_state()
	if gs == null or replay_id.is_empty():
		return
	var rec: CombatReplayRecord = gs.load_combat_replay(replay_id)
	if rec != null:
		open_replay_viewer(rec)
	else:
		_refresh_replay_history_ui()


func _on_team_changed() -> void:
	if not _running and (_engine == null or _engine.turn_number == 0):
		load_stage_preview(_current_map_id, _current_stage, BattleArenaView.EntryMode.NONE, false, _current_prestige)


func _on_team_buffs_changed() -> void:
	if _engine == null:
		return
	if not _running and _engine.turn_number == 0 and _engine.outcome == CombatResult.Outcome.ONGOING:
		_engine.sync_hero_stats_from_team(true)
		_sync_all_ui(false, true)
	elif _engine.outcome == CombatResult.Outcome.ONGOING:
		_engine.sync_hero_stats_from_team(false)
		if _arena == null or not _arena.is_state_sync_deferred():
			_sync_all_ui(false, false)
	else:
		_sync_party_bar(false)


func _on_speed_button_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	_update_speed_button_text()
	if _arena != null:
		_arena.propagate_speed_multiplier(get_speed_multiplier())
	var settings_svc: AppSettingsService = _resolve_app_settings()
	if settings_svc != null:
		settings_svc.set_battle_speed_multiplier(get_speed_multiplier(), true)


func _on_afk_button_pressed() -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var afk_obj: AfkState = _resolve_afk_state()
	var prog_obj: WorldMapProgress = _resolve_progress()
	var gs: GameStateService = _resolve_game_state()
	var acct_obj: AccountState = gs.get_account_state() if gs != null else null
	var preview: Dictionary = AfkService.preview_rewards(afk_obj, prog_obj, -1, -1.0, 0.0, acct_obj)
	if bool(preview.get("has_cleared_stage", false)) and int(preview.get("victories_ready", 0)) > 0:
		AfkDialogView.claim_and_open_outcome(
			afk_obj,
			prog_obj,
			_resolve_team(),
			_resolve_inventory(),
			_resolve_registry(),
			dialogs_svc,
			_resolve_toasts(),
			acct_obj
		)
		_update_afk_button_text()
		return
	var afk_view: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	afk_view.init(
		afk_obj,
		prog_obj,
		_resolve_team(),
		_resolve_inventory(),
		_resolve_registry(),
		dialogs_svc,
		acct_obj
	)
	dialogs_svc.open(afk_view, false)


func _on_flee_button_pressed() -> void:
	flee_battle()


func _on_loop_button_toggled(pressed_val: bool) -> void:
	set_auto_loop(pressed_val)


func _on_outcome_auto_close_completed() -> void:
	_active_outcome_view = null
	if _auto_loop_enabled and is_inside_tree():
		start_battle(_current_map_id, _current_stage, BattleArenaView.EntryMode.ENEMIES_ONLY, _current_prestige)


func _on_outcome_stop_loop_requested() -> void:
	set_auto_loop(false)


func _on_outcome_replay_requested(record: CombatReplayRecord) -> void:
	if record != null:
		open_replay_viewer(record)


func _on_action_button_pressed() -> void:
	if _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		start_battle(_current_map_id, _current_stage, BattleArenaView.EntryMode.ENEMIES_ONLY, _current_prestige)
	elif _running:
		pause_battle()
	else:
		if _engine.turn_number == 0:
			start_battle()
		else:
			resume_battle()


func _on_retry_button_pressed() -> void:
	start_battle(_current_map_id, _current_stage, BattleArenaView.EntryMode.ENEMIES_ONLY, _current_prestige)


func _on_prev_stage_button_pressed() -> void:
	if not _can_go_to_previous_stage():
		return
	var prev_loc: Dictionary = _get_previous_stage_location()
	if prev_loc.is_empty():
		return
	var target_map: String = str(prev_loc["map_id"])
	var target_stage: int = int(prev_loc["stage_number"])
	var prog_obj: WorldMapProgress = _resolve_progress()
	var target_p: int = (
		prog_obj.get_default_prestige_for_stage(target_map, target_stage, _resolve_account_state())
		if (_is_prestige_feature_unlocked() and prog_obj != null)
		else 0
	)
	load_stage_preview(target_map, target_stage, BattleArenaView.EntryMode.BOTH_SIDES, true, target_p)


func _on_next_stage_button_pressed() -> void:
	if not _can_advance_to_next_stage():
		return
	var next_loc: Dictionary = _get_next_stage_location()
	if next_loc.is_empty():
		return
	var target_map: String = str(next_loc["map_id"])
	var target_stage: int = int(next_loc["stage_number"])
	var prog_obj: WorldMapProgress = _resolve_progress()
	var target_p: int = (
		prog_obj.get_default_prestige_for_stage(target_map, target_stage, _resolve_account_state())
		if (_is_prestige_feature_unlocked() and prog_obj != null)
		else 0
	)
	load_stage_preview(target_map, target_stage, BattleArenaView.EntryMode.BOTH_SIDES, true, target_p)


func _on_prestige_down_button_pressed() -> void:
	if _is_in_combat() or not _is_prestige_feature_unlocked():
		return
	var target_p: int = maxi(0, _current_prestige - 1)
	if target_p == _current_prestige:
		return
	load_stage_preview(_current_map_id, _current_stage, BattleArenaView.EntryMode.ENEMIES_ONLY, false, target_p)


func _on_prestige_up_button_pressed() -> void:
	if _is_in_combat() or not _is_prestige_feature_unlocked():
		return
	var prog_obj: WorldMapProgress = _resolve_progress()
	if prog_obj == null:
		return
	var max_p: int = prog_obj.get_max_selectable_prestige(_current_map_id, _current_stage, _resolve_account_state())
	var target_p: int = mini(max_p, _current_prestige + 1)
	if target_p == _current_prestige:
		return
	load_stage_preview(_current_map_id, _current_stage, BattleArenaView.EntryMode.ENEMIES_ONLY, false, target_p)


func _on_stage_detail_button_pressed() -> void:
	open_current_stage_details()


func _on_damage_meter_hero_pressed(unit: CombatUnit) -> void:
	if unit == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var per_sec: bool = _damage_meter.is_per_second_enabled() if _damage_meter != null else false
	var breakdown_view: HeroCombatBreakdownDialogView = HERO_BREAKDOWN_DIALOG_SCENE.instantiate() as HeroCombatBreakdownDialogView
	breakdown_view.init(unit, get_elapsed_battle_time(), per_sec)
	dialogs_svc.open(breakdown_view, false)


func _on_damage_meter_enemy_pressed(unit: CombatUnit) -> void:
	if unit == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
	var map_tier: int = map_def.tier if map_def != null else 1
	var exp_bonus_pct: float = _engine.encounter.exp_bonus_pct if (_engine != null and _engine.encounter != null) else 0.0
	var aurum_bonus_pct: float = _engine.encounter.aurum_bonus_pct if (_engine != null and _engine.encounter != null) else 0.0
	var enemy_view: EnemyDetailView = ENEMY_DETAIL_DIALOG_SCENE.instantiate() as EnemyDetailView
	enemy_view.set_dialog_service(dialogs_svc)
	enemy_view.init(unit, map_tier, _current_stage, dialogs_svc, _current_prestige, exp_bonus_pct, aurum_bonus_pct)
	dialogs_svc.open(enemy_view, false)


func _on_engine_state_changed() -> void:
	if _arena != null and _arena.is_state_sync_deferred():
		_sync_actor_cast_ui()
		return
	_sync_all_ui(false)


func _on_engine_action_resolved(event: CombatActionEvent) -> void:
	if event == null or not is_node_ready():
		return
	if event.kind == CombatActionEvent.Kind.BATTLE_ENDED:
		return
	if event.kind != CombatActionEvent.Kind.PASSIVE_TRIGGER:
		_set_active_turn_actor(event.actor_uid)

	var is_attack_or_skill: bool = (
		event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		or event.kind == CombatActionEvent.Kind.SKILL_CAST
	)
	if not is_attack_or_skill:
		if _arena != null:
			_arena.play_action_event(event, get_speed_multiplier(), false)
		if _running and event.kind != CombatActionEvent.Kind.PASSIVE_TRIGGER:
			_post_action_cooldown = maxf(_post_action_cooldown, 0.36)
		return

	if _arena != null:
		_arena.play_action_event(
			event,
			get_speed_multiplier(),
			_running,
			func() -> void: _sync_all_ui(false),
			_sync_actor_cast_ui
		)


func _on_engine_battle_finished(result: CombatResult) -> void:
	_running = false
	_set_active_turn_actor("")
	if result == null or result.outcome != CombatResult.Outcome.VICTORY:
		if _auto_loop_enabled:
			set_auto_loop(false)
	var snapshots: Array[Dictionary] = []
	if _engine != null:
		for h_unit: CombatUnit in _engine.heroes:
			if h_unit == null or h_unit.character == null:
				continue
			var ch: Character = h_unit.character
			var lvl_before: int = ch.progression.level if ch.progression != null else 1
			var exp_before: int = ch.progression.experience if ch.progression != null else 0
			snapshots.append({
				"character": ch,
				"level_before": lvl_before,
				"exp_before": exp_before,
			})

	if result != null and result.outcome == CombatResult.Outcome.VICTORY and _engine != null:
		var gs_for_acct: GameStateService = _resolve_game_state()
		var acct_obj: AccountState = gs_for_acct.get_account_state() if gs_for_acct != null else null
		_last_result = CombatRewardService.settle_victory(
			_engine.encounter,
			_resolve_team(),
			_resolve_inventory(),
			_resolve_registry(),
			_resolve_progress(),
			_engine.rng,
			result.turns_taken,
			acct_obj
		)
		_last_result.elapsed_seconds = _engine.elapsed_battle_seconds
	else:
		_last_result = result

	if _recorder.get_finalized_record() != null:
		_last_replay_record = _recorder.get_finalized_record()
	elif _recorder.is_recording():
		_last_replay_record = _recorder.finalize(_last_result)
	if _last_replay_record != null:
		var gs: GameStateService = _resolve_game_state()
		if gs != null:
			gs.save_combat_replay(_last_replay_record)

	var participants: Array[Dictionary] = []
	var is_victory: bool = (_last_result != null and _last_result.outcome == CombatResult.Outcome.VICTORY)
	for snap: Dictionary in snapshots:
		var ch: Character = snap["character"] as Character
		var lvl_before: int = int(snap["level_before"])
		var exp_before: int = int(snap["exp_before"])
		var lvl_after: int = ch.progression.level if ch.progression != null else lvl_before
		var exp_after: int = ch.progression.experience if ch.progression != null else exp_before
		var exp_gained: int = maxi(0, exp_after - exp_before) if is_victory else 0
		var sk_gain: Dictionary = {}
		if is_victory and _last_result != null:
			var raw_sk: Variant = _last_result.skill_exp_gains.get(ch.id, {})
			if raw_sk is Dictionary:
				sk_gain = raw_sk as Dictionary
		participants.append({
			"character": ch,
			"level_before": lvl_before,
			"level_after": lvl_after,
			"exp_before": exp_before,
			"exp_after": exp_after,
			"exp_gained": exp_gained,
			"skill_exp_gained": int(sk_gain.get("skill_exp_per_skill", 0)),
			"skill_deltas": sk_gain.get("skills", []),
		})

	if result != null and result.timed_out:
		if _arena != null:
			_arena.clear_combat_visuals()
		_pending_finish_participants = participants
		_finalize_battle_outcome_ui()
		return

	if _arena != null and _arena.is_action_in_progress():
		_pending_finish_active = true
		_pending_finish_participants = participants
		return

	_pending_finish_participants = participants
	_finalize_battle_outcome_ui()


func _sync_all_ui(update_labels: bool, immediate_bars: bool = false) -> void:
	if not is_node_ready():
		return

	if update_labels:
		var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
		if _arena != null:
			_arena.sync_backdrop(map_def)
		if map_def != null:
			var stage_str: String = PrestigeScaling.format_stage_label(map_def.tier, _current_stage, _current_prestige)
			if map_def.is_boss_stage(_current_stage):
				stage_str += " [%s]" % tr("WORLD_MAP_BOSS_BADGE")
			_stage_title_label.text = "%s · %s" % [map_def.get_localized_name(), stage_str]
		if _stage_detail_button != null:
			_stage_detail_button.tooltip_text = tr("BATTLE_STAGE_DETAILS_TOOLTIP")
		_update_speed_button_text()
		_update_afk_button_text()
		_sync_stage_action_buttons()
	_update_battle_timer_ui()

	if _arena != null:
		_arena.sync_tokens(get_speed_multiplier(), immediate_bars)

	_sync_party_bar(immediate_bars)
	if _damage_meter != null:
		var h_list: Array[CombatUnit] = []
		var e_list: Array[CombatUnit] = []
		if _engine != null:
			h_list = _engine.heroes
			e_list = _engine.enemies
		_damage_meter.sync_from_units(h_list, e_list, get_elapsed_battle_time())
		if update_labels:
			_layout_meter_area()


func _layout_meter_area() -> void:
	if not is_node_ready() or _meter_area == null or _damage_meter == null:
		return
	var avail_h: float = _meter_area.size.y
	var min_h: float = _damage_meter.get_combined_minimum_size().y
	var desired_h: float = _damage_meter.get_preferred_height()
	var meter_h: float = desired_h if avail_h <= 1.0 else clampf(desired_h, min_h, maxf(min_h, avail_h))
	_damage_meter.offset_left = 0.0
	_damage_meter.offset_right = 0.0
	_damage_meter.offset_top = -meter_h
	_damage_meter.offset_bottom = 0.0
	if _meter_spacer != null:
		_meter_spacer.offset_left = 0.0
		_meter_spacer.offset_right = 0.0
		_meter_spacer.offset_top = 0.0
		_meter_spacer.offset_bottom = -meter_h


func _set_active_turn_actor(actor_uid: String) -> void:
	if _arena != null:
		_arena.set_active_actor_uid(actor_uid)
	if _party_bar != null and is_instance_valid(_party_bar):
		var actor_char: Character = null
		if not actor_uid.is_empty() and _engine != null:
			var actor_unit: CombatUnit = _engine.get_unit_by_uid(actor_uid)
			if actor_unit != null and actor_unit.is_hero:
				actor_char = actor_unit.character
		_party_bar.set_active_character(actor_char)


func _sync_party_bar(immediate: bool = false) -> void:
	if _party_bar == null or _engine == null:
		return
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit == null or h_unit.character == null:
			continue
		var card: PartyUnitCard = _party_bar.get_card_for_character(h_unit.character)
		if card == null:
			continue
		card.set_combat_vitals(h_unit.current_hp, h_unit.max_hp, h_unit.current_mana, h_unit.max_mana, immediate, h_unit.get_total_shield())
		card.set_action_gauge(h_unit.action_gauge, CombatEngine.ACTION_GAUGE_THRESHOLD)
		card.set_status_effects(h_unit.get_status_ui_dicts())
		card.set_skill_slots(h_unit.get_skill_slot_dicts())


func _open_outcome_dialog(participants: Array[Dictionary]) -> void:
	if not is_node_ready() or _last_result == null:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	_close_active_outcome_dialog_if_open()
	if dialogs_svc.is_open():
		_show_silent_outcome_toast()
		if _auto_loop_enabled and _last_result.outcome == CombatResult.Outcome.VICTORY:
			_schedule_silent_loop_restart()
		return
	var outcome_view: BattleOutcomeDialogView = BATTLE_OUTCOME_DIALOG_SCENE.instantiate() as BattleOutcomeDialogView
	outcome_view.init(_last_result, participants, dialogs_svc)
	outcome_view.set_replay_record(_last_replay_record)
	outcome_view.auto_close_completed.connect(_on_outcome_auto_close_completed)
	outcome_view.stop_loop_requested.connect(_on_outcome_stop_loop_requested)
	outcome_view.replay_requested.connect(_on_outcome_replay_requested)
	_active_outcome_view = outcome_view
	dialogs_svc.open(outcome_view, false)
	if _auto_loop_enabled and _last_result.outcome == CombatResult.Outcome.VICTORY:
		outcome_view.enable_auto_close(AUTO_LOOP_CLOSE_DELAY_SEC)


func _show_silent_outcome_toast() -> void:
	if _last_result == null:
		return
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc == null:
		return
	if _last_result.outcome == CombatResult.Outcome.VICTORY:
		var loot_count: int = (
			_last_result.granted_stacks.size()
			+ _last_result.recruited_characters.size()
			+ _last_result.first_clear_granted_stacks.size()
			+ _last_result.first_clear_recruited_characters.size()
		)
		var msg: String = (
			tr("BATTLE_SILENT_VICTORY_LOOT_TOAST_FMT") % [_last_result.exp_awarded, _last_result.aurum_awarded, loot_count]
			if loot_count > 0
			else tr("BATTLE_SILENT_VICTORY_TOAST_FMT") % [_last_result.exp_awarded, _last_result.aurum_awarded]
		)
		toasts_svc.show_success(msg, 2.0)
	elif _last_result.timed_out:
		toasts_svc.show_warning(tr("BATTLE_SILENT_TIMEOUT_TOAST"), 2.6)
	else:
		toasts_svc.show_warning(tr("BATTLE_SILENT_DEFEAT_TOAST"), 2.6)


func _schedule_silent_loop_restart(delay_seconds: float = AUTO_LOOP_SILENT_RESTART_DELAY_SEC) -> void:
	_pending_silent_loop_restart = true
	_silent_loop_restart_remaining = maxf(0.05, delay_seconds)


func _cancel_silent_loop_restart() -> void:
	_pending_silent_loop_restart = false
	_silent_loop_restart_remaining = 0.0


func _close_active_outcome_dialog_if_open() -> void:
	if _active_outcome_view == null or not is_instance_valid(_active_outcome_view):
		_active_outcome_view = null
		return
	if _active_outcome_view.auto_close_completed.is_connected(_on_outcome_auto_close_completed):
		_active_outcome_view.auto_close_completed.disconnect(_on_outcome_auto_close_completed)
	if _active_outcome_view.stop_loop_requested.is_connected(_on_outcome_stop_loop_requested):
		_active_outcome_view.stop_loop_requested.disconnect(_on_outcome_stop_loop_requested)
	if _active_outcome_view.replay_requested.is_connected(_on_outcome_replay_requested):
		_active_outcome_view.replay_requested.disconnect(_on_outcome_replay_requested)
	_active_outcome_view.cancel_auto_close()
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc != null:
		var current_dlg: DialogView = dialogs_svc.get_current_dialog()
		if current_dlg != null and current_dlg.get_content_container().is_ancestor_of(_active_outcome_view):
			dialogs_svc.close_current()
	_active_outcome_view = null


func _update_battle_timer_ui() -> void:
	if _battle_timer_label == null or not is_node_ready():
		return
	var remaining: float = get_remaining_battle_time()
	var secs: int = 0 if remaining <= 0.0 else int(ceili(remaining))
	_battle_timer_label.text = "%02d:%02d" % [int(secs / 60), secs % 60]
	_battle_timer_label.add_theme_color_override("font_color", TIMER_WARNING_COLOR if remaining <= 10.0 else TIMER_NORMAL_COLOR)


func _sync_loop_button_ui() -> void:
	if _loop_button == null or not is_node_ready():
		return
	_loop_button.text = tr("BATTLE_LOOP")
	_loop_button.theme_type_variation = &"AccentButton" if _auto_loop_enabled else &""


func _update_speed_button_text() -> void:
	if _speed_button == null:
		return
	var mult: float = get_speed_multiplier()
	var label_num: String = str(int(round(mult))) if is_equal_approx(mult, round(mult)) else ("%.1f" % mult)
	_speed_button.text = tr("BATTLE_SPEED_FMT") % label_num


func _update_afk_button_text() -> void:
	if _afk_button == null or not is_node_ready():
		return
	var afk_obj: AfkState = _resolve_afk_state()
	if afk_obj == null:
		_afk_button.text = tr("AFK_BTN_SHORT")
		return
	var victories: int = afk_obj.get_victories_ready()
	_afk_button.text = (tr("AFK_BTN_READY_FMT") % victories) if victories > 0 else tr("AFK_BTN_SHORT")


func _sync_stage_action_buttons() -> void:
	if not is_node_ready():
		return
	var is_finished: bool = (_engine != null and _engine.outcome != CombatResult.Outcome.ONGOING)
	var is_paused_mid_battle: bool = (
		_engine != null
		and not _running
		and not is_finished
		and (_engine.turn_number > 0 or _engine.elapsed_battle_seconds > 0.0)
	)
	var in_combat: bool = _is_in_combat()
	var can_navigate: bool = not in_combat

	var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
	var prog_obj: WorldMapProgress = _resolve_progress()
	var acct_obj: AccountState = _resolve_account_state()
	var prestige_unlocked: bool = _is_prestige_feature_unlocked()
	var highest_cleared_p: int = prog_obj.get_highest_cleared_prestige(_current_map_id, _current_stage) if prog_obj != null else -1
	var show_prestige_nav: bool = (
		prestige_unlocked
		and map_def != null
		and map_def.is_battle_stage(_current_stage)
		and highest_cleared_p >= 0
		and can_navigate
	)
	var max_sel_p: int = prog_obj.get_max_selectable_prestige(_current_map_id, _current_stage, acct_obj) if (show_prestige_nav and prog_obj != null) else 0
	if _prestige_down_button != null:
		_prestige_down_button.visible = show_prestige_nav
		_prestige_down_button.disabled = (not show_prestige_nav) or (_current_prestige <= 0)
		_prestige_down_button.text = ""
		_prestige_down_button.tooltip_text = tr("BATTLE_PRESTIGE_DOWN_SHORT")
	if _prestige_up_button != null:
		_prestige_up_button.visible = show_prestige_nav
		_prestige_up_button.disabled = (not show_prestige_nav) or (_current_prestige >= max_sel_p)
		_prestige_up_button.text = ""
		_prestige_up_button.tooltip_text = tr("BATTLE_PRESTIGE_UP_SHORT")

	if _prev_stage_button != null:
		_prev_stage_button.visible = can_navigate
		_prev_stage_button.disabled = (not can_navigate) or (not _can_go_to_previous_stage())
		_prev_stage_button.text = ""
		_prev_stage_button.tooltip_text = tr("BATTLE_PREV_SHORT")

	if _flee_button != null:
		_flee_button.visible = in_combat
		_flee_button.disabled = not in_combat
		_flee_button.text = ""
		_flee_button.tooltip_text = tr("BATTLE_FLEE")

	if _action_button != null:
		_action_button.visible = true
		if _running:
			_action_button.text = tr("BATTLE_PAUSE")
			_action_button.theme_type_variation = &""
		elif is_paused_mid_battle:
			_action_button.text = tr("BATTLE_RESUME")
			_action_button.theme_type_variation = &"AccentButton"
		else:
			_action_button.text = tr("BATTLE_START")
			_action_button.theme_type_variation = &"AccentButton"

	if _next_stage_button != null:
		_next_stage_button.visible = can_navigate
		_next_stage_button.disabled = (not can_navigate) or (not _can_advance_to_next_stage())
		_next_stage_button.text = ""
		_next_stage_button.tooltip_text = tr("BATTLE_NEXT_SHORT")

	if _retry_button != null:
		_retry_button.visible = in_combat
		_retry_button.disabled = not is_paused_mid_battle
		_retry_button.text = ""
		_retry_button.tooltip_text = tr("BATTLE_RETRY")

	_sync_loop_button_ui()


func _can_go_to_previous_stage() -> bool:
	var prev_loc: Dictionary = _get_previous_stage_location()
	if prev_loc.is_empty():
		return false
	var prog_obj: WorldMapProgress = _resolve_progress()
	if prog_obj != null:
		return prog_obj.is_stage_unlocked(str(prev_loc["map_id"]), int(prev_loc["stage_number"]))
	return true


func _get_previous_stage_location() -> Dictionary:
	var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
	if map_def == null:
		return {}
	if _current_stage > 1:
		return {"map_id": map_def.id, "stage_number": _current_stage - 1}
	var all_maps: Array[MapDefinition] = MapDefinition.all_maps()
	var prev_idx: int = map_def.order_index - 1
	if prev_idx >= 0 and prev_idx < all_maps.size():
		var prev_map: MapDefinition = all_maps[prev_idx]
		return {"map_id": prev_map.id, "stage_number": maxi(1, prev_map.get_unlock_next_map_stage())}
	return {}


func _can_advance_to_next_stage() -> bool:
	var next_loc: Dictionary = _get_next_stage_location()
	if next_loc.is_empty():
		return false
	var prog_obj: WorldMapProgress = _resolve_progress()
	if prog_obj != null:
		return prog_obj.is_stage_unlocked(str(next_loc["map_id"]), int(next_loc["stage_number"]))
	return _last_result != null and _last_result.outcome == CombatResult.Outcome.VICTORY


func _get_next_stage_location() -> Dictionary:
	var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
	if map_def == null:
		return {}
	if _current_stage < map_def.get_effective_stage_count():
		return {"map_id": map_def.id, "stage_number": _current_stage + 1}
	var all_maps: Array[MapDefinition] = MapDefinition.all_maps()
	var next_idx: int = map_def.order_index + 1
	if next_idx >= 0 and next_idx < all_maps.size():
		return {"map_id": all_maps[next_idx].id, "stage_number": 1}
	return {}


func _finalize_battle_outcome_ui() -> void:
	var participants: Array[Dictionary] = _pending_finish_participants
	_pending_finish_participants = []
	_pending_finish_active = false
	_sync_all_ui(true)
	_open_outcome_dialog(participants)
	battle_completed.emit(_last_result)


func _sync_actor_cast_ui() -> void:
	if _party_bar == null or _engine == null:
		return
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit == null or h_unit.character == null:
			continue
		var card: PartyUnitCard = _party_bar.get_card_for_character(h_unit.character)
		if card == null:
			continue
		card.set_mana(h_unit.current_mana, h_unit.max_mana)
		card.set_action_gauge(h_unit.action_gauge, CombatEngine.ACTION_GAUGE_THRESHOLD)
		card.set_skill_slots(h_unit.get_skill_slot_dicts())


func _is_replay_recording_enabled() -> bool:
	var gs: GameStateService = _resolve_game_state()
	if gs != null:
		return gs.is_replay_recording_enabled()
	if _isolated_without_game_state:
		return GameConfiguration.get_replay_recording_enabled_default()
	var app_settings: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService if is_inside_tree() else AppSettingsService.instance
	if app_settings != null:
		return app_settings.is_replay_recording_enabled()
	return GameConfiguration.get_replay_recording_enabled_default()


func _resolve_app_settings() -> AppSettingsService:
	if _app_settings_override != null:
		return _app_settings_override
	if _isolated_without_game_state:
		return null
	if is_inside_tree():
		var node: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
		if node != null:
			return node
	return AppSettingsService.instance


func _apply_persisted_battle_speed() -> void:
	var settings_svc: AppSettingsService = _resolve_app_settings()
	var target_index: int = 1
	if settings_svc != null:
		var saved_mult: float = settings_svc.get_battle_speed_multiplier()
		for i: int in range(SPEED_OPTIONS.size()):
			if is_equal_approx(SPEED_OPTIONS[i], saved_mult):
				target_index = i
				break
	_speed_index = target_index
	_update_speed_button_text()
	if _arena != null:
		_arena.propagate_speed_multiplier(get_speed_multiplier())


func _resolve_game_state() -> GameStateService:
	if _game_state != null:
		return _game_state
	if _isolated_without_game_state:
		return null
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


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	if is_inside_tree():
		var node: ToastService = get_node_or_null("/root/Toasts") as ToastService
		if node != null:
			return node
	return ToastService.instance


func _resolve_team() -> Team:
	if _team_override != null:
		return _team_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_team() if gs != null else null


func _resolve_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_inventory() if gs != null else null


func _resolve_registry() -> ItemRegistry:
	if _registry_override != null:
		return _registry_override
	var gs: GameStateService = _resolve_game_state()
	if gs != null and gs.get_registry() != null:
		return gs.get_registry()
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _resolve_progress() -> WorldMapProgress:
	if _progress_override != null:
		return _progress_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_world_map_progress() if gs != null else null


func _is_in_combat() -> bool:
	var is_finished: bool = (_engine != null and _engine.outcome != CombatResult.Outcome.ONGOING)
	var is_paused_mid_battle: bool = (
		_engine != null
		and not _running
		and not is_finished
		and (_engine.turn_number > 0 or _engine.elapsed_battle_seconds > 0.0)
	)
	return _running or is_paused_mid_battle


func _is_prestige_feature_unlocked() -> bool:
	var acct: AccountState = _resolve_account_state()
	return acct != null and LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_STAGE_PRESTIGE)


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_account_state() if gs != null else null


func _resolve_afk_state() -> AfkState:
	if _afk_override != null:
		return _afk_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_afk_state() if gs != null else null
