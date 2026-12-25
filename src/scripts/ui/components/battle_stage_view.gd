class_name BattleStageView
extends PanelContainer

## Live turn-based battlefield rendering heroes and enemies via BattleUnitTokens,
## executing Action-Gauge turns, syncing PartyBarView vitals/skills/status, and settling loot.

signal battle_started(map_id: String, stage_number: int)
signal battle_completed(result: CombatResult)
signal battle_fled(map_id: String, stage_number: int)
signal auto_loop_changed(enabled: bool)

const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const BATTLE_OUTCOME_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const ENEMY_DETAIL_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn")
const HERO_BREAKDOWN_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/hero_combat_breakdown_dialog_view.tscn")
const MAP_STAGES_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const ICON_COMBAT_DAMAGE: Texture2D = preload("res://assets/icons/icon_combat_damage.png")
const ICON_COMBAT_CRIT: Texture2D = preload("res://assets/icons/icon_combat_crit.png")
const ICON_COMBAT_BLOCK: Texture2D = preload("res://assets/icons/icon_combat_block.png")
const ICON_COMBAT_HEAL: Texture2D = preload("res://assets/icons/icon_combat_heal.png")
const ICON_STATUS_BURN: Texture2D = preload("res://assets/icons/icon_status_burn.png")
const ICON_STATUS_POISON: Texture2D = preload("res://assets/icons/icon_status_poison.png")
const ARENA_BACKDROP_ATMOSPHERE_SHADER: Shader = preload("res://assets/shaders/arena_backdrop_atmosphere.gdshader")
const ARENA_FOREGROUND_ATMOSPHERE_SHADER: Shader = preload("res://assets/shaders/arena_foreground_atmosphere.gdshader")
const SPEED_OPTIONS: Array[float] = [0.5, 1.0, 1.5, 2.0]
const BASE_TURN_INTERVAL_SEC: float = 0.55
const FLOATING_NUMBER_POOL_PREWARM: int = 16
const FLOATING_X_OFFSETS: Array[float] = [-24.0, 24.0, -12.0, 12.0, 0.0]
const ARENA_SKY_RATIO: float = 0.45
const WALKABLE_TOP_INSET_PX: float = 10.0
const WALKABLE_BOTTOM_INSET_PX: float = 48.0
const HERO_WALKABLE_MIN_X_RATIO: float = 0.08
const HERO_WALKABLE_MAX_X_RATIO: float = 0.44
const ENEMY_WALKABLE_MIN_X_RATIO: float = 0.56
const ENEMY_WALKABLE_MAX_X_RATIO: float = 0.92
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
@onready var _backdrop_texture: TextureRect = %BackdropTexture
@onready var _backdrop_light_overlay: ColorRect = %BackdropLightOverlay
@onready var _arena_canvas: Control = %ArenaCanvas
@onready var _foreground_atmosphere: ColorRect = %ForegroundAtmosphere
@onready var _vfx_layer: Node2D = %VfxLayer
@onready var _floating_numbers_layer: Control = %FloatingNumbersLayer
@onready var _retry_button: Button = %RetryButton
@onready var _prev_stage_button: Button = %PrevStageButton
@onready var _next_stage_button: Button = %NextStageButton
@onready var _party_bar_slot: MarginContainer = %PartyBarSlot
@onready var _meter_area: Control = %MeterArea
@onready var _meter_spacer: Control = %MeterSpacer
@onready var _damage_meter: CombatDamageMeterView = %DamageMeter

var _engine: CombatEngine = null
var _party_bar: PartyBarView = null
var _game_state: GameStateService = null
var _dialogs_override: DialogService = null
var _toasts_override: ToastService = null
var _team_override: Team = null
var _inventory_override: Inventory = null
var _registry_override: ItemRegistry = null
var _progress_override: WorldMapProgress = null
var _afk_override: AfkState = null

var _hero_tokens: Array[BattleUnitToken] = []
var _enemy_tokens: Array[BattleUnitToken] = []
var _tokens_by_uid: Dictionary = {}

var _current_map_id: String = "map_whispering_woods"
var _current_stage: int = 1
var _running: bool = false
var _speed_index: int = 1
var _post_action_cooldown: float = 0.0
var _last_result: CombatResult = null
var _active_outcome_view: BattleOutcomeDialogView = null
var _floating_pool: Array[FloatingNumber] = []
var _active_floating_numbers: Array[FloatingNumber] = []
var _floating_jitter_idx: int = 0
var _active_projectiles: Array[BattleProjectile] = []
var _active_oneshot_vfx: Array[VfxPlayer] = []
var _delayed_callbacks: Array[Dictionary] = []
var _action_in_progress: bool = false
var _defer_state_sync_for_impact: bool = false
var _pending_finish_active: bool = false
var _pending_finish_participants: Array[Dictionary] = []
var _auto_loop_enabled: bool = false
var _pending_silent_loop_restart: bool = false
var _silent_loop_restart_remaining: float = 0.0
var _meter_rate_refresh_accum: float = 0.0
var _backdrop_atmo_material: ShaderMaterial = null
var _foreground_atmo_material: ShaderMaterial = null
var _current_lighting_cfg: Dictionary = {}


func set_toast_service(service: ToastService) -> void:
	_toasts_override = service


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
	_connect_service_signals()
	_update_afk_button_text()


func load_stage_preview(map_id: String, stage_number: int) -> void:
	_cancel_silent_loop_restart()
	_running = false
	_post_action_cooldown = 0.0
	_last_result = null
	_floating_jitter_idx = 0
	_meter_rate_refresh_accum = 0.0
	_clear_combat_visuals()
	_release_all_floating_numbers()
	_close_active_outcome_dialog_if_open()

	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		map_def = MapDefinition.get_first_map()
	if map_def == null:
		return

	_current_map_id = map_def.id
	_current_stage = clampi(stage_number, 1, map_def.stage_count)
	var prog_obj: WorldMapProgress = _resolve_progress()
	if prog_obj != null and prog_obj.is_stage_unlocked(_current_map_id, _current_stage):
		if prog_obj.selected_map_id != _current_map_id or prog_obj.selected_stage != _current_stage:
			prog_obj.select_stage(_current_map_id, _current_stage)
	var encounter: StageEncounter = map_def.build_encounter(_current_stage)
	var team_obj: Team = _resolve_team()
	var members: Array[Member] = team_obj.active_members if team_obj != null else []
	var is_cleared: bool = (prog_obj != null and prog_obj.is_stage_cleared(_current_map_id, _current_stage))
	var stage_buff: float = GameConfiguration.get_cleared_stage_buff_bonus() if is_cleared else 0.0

	_disconnect_engine_signals()
	_engine = CombatEngine.new()
	_engine.auto_battle = true
	_engine.setup(members, encounter, null, stage_buff, GameConfiguration.get_battle_timer_seconds(), team_obj)
	_connect_engine_signals()

	_rebuild_tokens()
	if is_node_ready() and _damage_meter != null:
		_damage_meter.clear_logs(tr("BATTLE_READY_HINT"))
	_sync_all_ui(true, true)


func start_battle(map_id: String = "", stage_number: int = -1) -> void:
	_cancel_silent_loop_restart()
	_close_active_outcome_dialog_if_open()
	if not map_id.is_empty():
		var target_stage: int = stage_number if stage_number > 0 else 1
		load_stage_preview(map_id, target_stage)
	elif _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		load_stage_preview(_current_map_id, _current_stage)

	if _engine == null:
		return
	_running = true
	_post_action_cooldown = 0.18
	_sync_stage_action_buttons()
	battle_started.emit(_current_map_id, _current_stage)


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
	load_stage_preview(_current_map_id, _current_stage)
	if is_node_ready() and _damage_meter != null:
		_damage_meter.append_log_entry(tr("BATTLE_FLED_HINT"), Color(0.95, 0.78, 0.42, 1.0))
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


func get_last_outcome_dialog() -> BattleOutcomeDialogView:
	return _active_outcome_view if (_active_outcome_view != null and is_instance_valid(_active_outcome_view)) else null


func open_current_stage_details() -> MapStagesDialogView:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	var detail_view: MapStagesDialogView = MAP_STAGES_DIALOG_SCENE.instantiate() as MapStagesDialogView
	detail_view.init(
		_current_map_id,
		_resolve_progress(),
		_resolve_registry(),
		dialogs_svc,
		_current_stage,
		true
	)
	dialogs_svc.open(detail_view, false)
	return detail_view


func get_hero_tokens() -> Array[BattleUnitToken]:
	return _hero_tokens.duplicate()


func get_enemy_tokens() -> Array[BattleUnitToken]:
	return _enemy_tokens.duplicate()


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
	return _active_floating_numbers.duplicate()


func get_active_projectiles() -> Array[BattleProjectile]:
	return _active_projectiles.duplicate()


func get_active_oneshot_vfx_count() -> int:
	var count: int = 0
	for player: VfxPlayer in _active_oneshot_vfx:
		if player != null and is_instance_valid(player):
			count += 1
	return count


func is_action_in_progress() -> bool:
	return _action_in_progress


func get_arena_sky_height() -> float:
	return _get_arena_canvas_size().y * ARENA_SKY_RATIO


func get_walkable_ground_rect(for_heroes: bool = true) -> Rect2:
	var canvas_size: Vector2 = _get_arena_canvas_size()
	var horizon_y: float = canvas_size.y * ARENA_SKY_RATIO
	var top_y: float = minf(horizon_y + WALKABLE_TOP_INSET_PX, canvas_size.y - 4.0)
	var bottom_y: float = maxf(top_y + 16.0, canvas_size.y - WALKABLE_BOTTOM_INSET_PX)
	var min_x_ratio: float = HERO_WALKABLE_MIN_X_RATIO if for_heroes else ENEMY_WALKABLE_MIN_X_RATIO
	var max_x_ratio: float = HERO_WALKABLE_MAX_X_RATIO if for_heroes else ENEMY_WALKABLE_MAX_X_RATIO
	var left_x: float = canvas_size.x * min_x_ratio
	var right_x: float = canvas_size.x * max_x_ratio
	return Rect2(left_x, top_y, maxf(16.0, right_x - left_x), maxf(16.0, bottom_y - top_y))


func _get_arena_canvas_size() -> Vector2:
	if is_node_ready() and _arena_canvas != null:
		var s: Vector2 = _arena_canvas.size
		if s.x > 1.0 and s.y > 1.0:
			return s
	return Vector2(1036.0, 556.0)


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
	if not _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.connect(_on_next_stage_button_pressed)
	if not _stage_detail_button.pressed.is_connected(_on_stage_detail_button_pressed):
		_stage_detail_button.pressed.connect(_on_stage_detail_button_pressed)
	if _damage_meter != null and not _damage_meter.hero_row_pressed.is_connected(_on_damage_meter_hero_pressed):
		_damage_meter.hero_row_pressed.connect(_on_damage_meter_hero_pressed)
	if _damage_meter != null and not _damage_meter.enemy_row_pressed.is_connected(_on_damage_meter_enemy_pressed):
		_damage_meter.enemy_row_pressed.connect(_on_damage_meter_enemy_pressed)
	if not _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.connect(_layout_tokens)
	if _meter_area != null and not _meter_area.resized.is_connected(_layout_meter_area):
		_meter_area.resized.connect(_layout_meter_area)

	_backdrop_atmo_material = ShaderMaterial.new()
	_backdrop_atmo_material.shader = ARENA_BACKDROP_ATMOSPHERE_SHADER
	_backdrop_light_overlay.material = _backdrop_atmo_material

	_foreground_atmo_material = ShaderMaterial.new()
	_foreground_atmo_material.shader = ARENA_FOREGROUND_ATMOSPHERE_SHADER
	_foreground_atmosphere.material = _foreground_atmo_material

	_prewarm_floating_pool()
	_update_speed_button_text()
	_sync_all_ui(true, true)
	_layout_meter_area()
	call_deferred("_layout_meter_area")


func _exit_tree() -> void:
	_cancel_silent_loop_restart()
	_running = false
	_active_outcome_view = null
	_clear_combat_visuals()
	_active_floating_numbers.clear()
	_floating_pool.clear()
	_disconnect_engine_signals()
	_disconnect_service_signals()
	if _party_bar != null and is_instance_valid(_party_bar):
		_party_bar.set_has_combat_status_provider(false)
	_hero_tokens.clear()
	_enemy_tokens.clear()
	_tokens_by_uid.clear()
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
	if _next_stage_button != null and is_instance_valid(_next_stage_button) and _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.disconnect(_on_next_stage_button_pressed)
	if _stage_detail_button != null and is_instance_valid(_stage_detail_button) and _stage_detail_button.pressed.is_connected(_on_stage_detail_button_pressed):
		_stage_detail_button.pressed.disconnect(_on_stage_detail_button_pressed)
	if _damage_meter != null and is_instance_valid(_damage_meter) and _damage_meter.hero_row_pressed.is_connected(_on_damage_meter_hero_pressed):
		_damage_meter.hero_row_pressed.disconnect(_on_damage_meter_hero_pressed)
	if _damage_meter != null and is_instance_valid(_damage_meter) and _damage_meter.enemy_row_pressed.is_connected(_on_damage_meter_enemy_pressed):
		_damage_meter.enemy_row_pressed.disconnect(_on_damage_meter_enemy_pressed)
	if _arena_canvas != null and is_instance_valid(_arena_canvas) and _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.disconnect(_layout_tokens)
	if _meter_area != null and is_instance_valid(_meter_area) and _meter_area.resized.is_connected(_layout_meter_area):
		_meter_area.resized.disconnect(_layout_meter_area)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_sync_all_ui(true)


func _process(delta: float) -> void:
	var speed_mult: float = get_speed_multiplier()
	if _running and _engine != null and _engine.outcome == CombatResult.Outcome.ONGOING:
		var did_timeout: bool = _engine.advance_battle_time(delta * speed_mult)
		_update_battle_timer_ui()
		if did_timeout:
			return
		_meter_rate_refresh_accum += delta
		if _meter_rate_refresh_accum >= 0.25:
			_meter_rate_refresh_accum = 0.0
			if _damage_meter != null and _damage_meter.is_per_second_enabled():
				_damage_meter.set_elapsed_seconds(_engine.elapsed_battle_seconds)

	_tick_floating_numbers(delta)
	_tick_token_motions(delta)
	_tick_projectiles(delta)
	if _pending_silent_loop_restart:
		if not _auto_loop_enabled:
			_cancel_silent_loop_restart()
		else:
			_silent_loop_restart_remaining = maxf(0.0, _silent_loop_restart_remaining - delta)
			if _silent_loop_restart_remaining <= 0.0:
				_cancel_silent_loop_restart()
				if _auto_loop_enabled and is_inside_tree():
					start_battle(_current_map_id, _current_stage)
				return
	_tick_delayed_callbacks(delta, speed_mult)

	if _action_in_progress and not _has_pending_choreography():
		_action_in_progress = false
		_defer_state_sync_for_impact = false
		_sync_all_ui(false)
		if _pending_finish_active:
			_pending_finish_active = false
			_schedule_delayed_callback(0.28, false, true, _finalize_battle_outcome_ui)
		else:
			_post_action_cooldown = maxf(_post_action_cooldown, 0.12)

	if not _running or _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		return
	if _action_in_progress:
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
	if gs != null and not gs.team_loaded.is_connected(_on_team_reloaded):
		gs.team_loaded.connect(_on_team_reloaded)
	var team_obj: Team = _resolve_team()
	if team_obj != null:
		if not team_obj.changed.is_connected(_on_team_changed):
			team_obj.changed.connect(_on_team_changed)
		if not team_obj.buffs_changed.is_connected(_on_team_buffs_changed):
			team_obj.buffs_changed.connect(_on_team_buffs_changed)
	var afk_obj: AfkState = _resolve_afk_state()
	if afk_obj != null and not afk_obj.changed.is_connected(_update_afk_button_text):
		afk_obj.changed.connect(_update_afk_button_text)


func _disconnect_service_signals() -> void:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and is_instance_valid(gs) and gs.team_loaded.is_connected(_on_team_reloaded):
		gs.team_loaded.disconnect(_on_team_reloaded)
	var team_obj: Team = _resolve_team()
	if team_obj != null:
		if team_obj.changed.is_connected(_on_team_changed):
			team_obj.changed.disconnect(_on_team_changed)
		if team_obj.buffs_changed.is_connected(_on_team_buffs_changed):
			team_obj.buffs_changed.disconnect(_on_team_buffs_changed)
	var afk_obj: AfkState = _resolve_afk_state()
	if afk_obj != null and afk_obj.changed.is_connected(_update_afk_button_text):
		afk_obj.changed.disconnect(_update_afk_button_text)


func _on_team_reloaded(_new_team: Team) -> void:
	_disconnect_service_signals()
	_connect_service_signals()
	load_stage_preview(_current_map_id, _current_stage)


func _on_team_changed() -> void:
	if not _running and (_engine == null or _engine.turn_number == 0):
		load_stage_preview(_current_map_id, _current_stage)


func _on_team_buffs_changed() -> void:
	if _engine == null:
		return
	if not _running and _engine.turn_number == 0 and _engine.outcome == CombatResult.Outcome.ONGOING:
		_engine.sync_hero_stats_from_team(true)
		_sync_all_ui(false, true)
	elif _engine.outcome == CombatResult.Outcome.ONGOING:
		_engine.sync_hero_stats_from_team(false)
		if not _defer_state_sync_for_impact:
			_sync_all_ui(false, false)
	else:
		_sync_party_bar(false)


func _on_speed_button_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	_update_speed_button_text()
	_propagate_speed_multiplier(get_speed_multiplier())


func _on_afk_button_pressed() -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var afk_view: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	afk_view.init(
		_resolve_afk_state(),
		_resolve_progress(),
		_resolve_team(),
		_resolve_inventory(),
		_resolve_registry(),
		dialogs_svc
	)
	dialogs_svc.open(afk_view, false)


func _on_flee_button_pressed() -> void:
	flee_battle()


func _on_loop_button_toggled(pressed_val: bool) -> void:
	set_auto_loop(pressed_val)


func _on_outcome_auto_close_completed() -> void:
	_active_outcome_view = null
	if _auto_loop_enabled and is_inside_tree():
		start_battle(_current_map_id, _current_stage)


func _on_outcome_stop_loop_requested() -> void:
	set_auto_loop(false)


func _on_action_button_pressed() -> void:
	if _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		start_battle(_current_map_id, _current_stage)
	elif _running:
		pause_battle()
	else:
		if _engine.turn_number == 0:
			start_battle()
		else:
			resume_battle()


func _on_retry_button_pressed() -> void:
	start_battle(_current_map_id, _current_stage)


func _on_prev_stage_button_pressed() -> void:
	if not _can_go_to_previous_stage():
		return
	var prev_loc: Dictionary = _get_previous_stage_location()
	if prev_loc.is_empty():
		return
	load_stage_preview(str(prev_loc["map_id"]), int(prev_loc["stage_number"]))


func _on_next_stage_button_pressed() -> void:
	if not _can_advance_to_next_stage():
		return
	var next_loc: Dictionary = _get_next_stage_location()
	if next_loc.is_empty():
		return
	load_stage_preview(str(next_loc["map_id"]), int(next_loc["stage_number"]))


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
	var enemy_view: EnemyDetailView = ENEMY_DETAIL_DIALOG_SCENE.instantiate() as EnemyDetailView
	enemy_view.set_dialog_service(dialogs_svc)
	enemy_view.init(unit, map_tier, _current_stage)
	dialogs_svc.open(enemy_view, false)


func _on_engine_state_changed() -> void:
	if _defer_state_sync_for_impact:
		_sync_actor_cast_ui()
		return
	_sync_all_ui(false)


func _on_engine_action_resolved(event: CombatActionEvent) -> void:
	if event == null or not is_node_ready():
		return

	if not event.summary.is_empty():
		_append_action_log_entry(event)

	var is_attack_or_skill: bool = (
		event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		or event.kind == CombatActionEvent.Kind.SKILL_CAST
	)
	if not is_attack_or_skill:
		_apply_all_targets_impact(event, {}, false)
		if _running:
			_post_action_cooldown = maxf(_post_action_cooldown, 0.36)
		return

	var actor_token: BattleUnitToken = _tokens_by_uid.get(event.actor_uid, null) as BattleUnitToken
	var actor_unit: CombatUnit = actor_token.get_unit() if actor_token != null else null
	var spec: Dictionary = (
		CombatVisualProfile.get_basic_attack_spec(actor_unit)
		if event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		else CombatVisualProfile.get_skill_spec(event.skill_id, actor_unit)
	)
	var is_choreographed: bool = _running and actor_token != null and _vfx_layer != null

	if actor_token == null:
		_apply_all_targets_impact(event, spec, true)
		return

	if is_choreographed:
		_action_in_progress = true
		_defer_state_sync_for_impact = true
		_sync_actor_cast_ui()

	var delivery: CombatVisualProfile.DeliveryMode = int(spec.get("delivery", CombatVisualProfile.DeliveryMode.TARGET_VFX)) as CombatVisualProfile.DeliveryMode
	match delivery:
		CombatVisualProfile.DeliveryMode.MELEE_LEAP, CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE:
			_dispatch_melee_action(event, actor_token, actor_unit, spec, delivery, is_choreographed)
		CombatVisualProfile.DeliveryMode.PROJECTILE:
			_dispatch_projectile_action(event, actor_token, spec, false, is_choreographed)
		CombatVisualProfile.DeliveryMode.PROJECTILE_VOLLEY:
			_dispatch_projectile_action(event, actor_token, spec, true, is_choreographed)
		_:
			_dispatch_vfx_cast_action(event, actor_token, spec, delivery, is_choreographed)


func _on_engine_battle_finished(result: CombatResult) -> void:
	_running = false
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
		_last_result = CombatRewardService.settle_victory(
			_engine.encounter,
			_resolve_team(),
			_resolve_inventory(),
			_resolve_registry(),
			_resolve_progress(),
			_engine.rng,
			result.turns_taken
		)
		_last_result.elapsed_seconds = _engine.elapsed_battle_seconds
	else:
		_last_result = result
	if is_node_ready() and _damage_meter != null and _last_result != null:
		if _last_result.outcome == CombatResult.Outcome.VICTORY:
			_damage_meter.append_log_entry(tr("BATTLE_VICTORY"), Color(0.98, 0.84, 0.38, 1.0))
		elif _last_result.timed_out:
			_damage_meter.append_log_entry(tr("BATTLE_TIME_UP"), Color(0.95, 0.38, 0.38, 1.0))
		else:
			_damage_meter.append_log_entry(tr("BATTLE_DEFEAT"), Color(0.95, 0.38, 0.38, 1.0))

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
		_clear_combat_visuals()
		_pending_finish_participants = participants
		_finalize_battle_outcome_ui()
		return

	if _action_in_progress:
		_pending_finish_active = true
		_pending_finish_participants = participants
		return

	_pending_finish_participants = participants
	_finalize_battle_outcome_ui()


func _rebuild_tokens() -> void:
	_clear_tokens()
	if not is_node_ready() or _engine == null:
		return

	for h_unit: CombatUnit in _engine.heroes:
		var token: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
		_arena_canvas.add_child(token)
		token.bind_unit(h_unit)
		_hero_tokens.append(token)
		_tokens_by_uid[h_unit.uid] = token

	for e_unit: CombatUnit in _engine.enemies:
		var token: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
		_arena_canvas.add_child(token)
		token.bind_unit(e_unit)
		_enemy_tokens.append(token)
		_tokens_by_uid[e_unit.uid] = token

	_layout_tokens()


func _clear_tokens() -> void:
	_hero_tokens.clear()
	_enemy_tokens.clear()
	_tokens_by_uid.clear()
	if _arena_canvas != null and is_instance_valid(_arena_canvas):
		for child: Node in _arena_canvas.get_children():
			_arena_canvas.remove_child(child)
			child.queue_free()


func _layout_tokens() -> void:
	if not is_node_ready():
		return
	var hero_rect: Rect2 = get_walkable_ground_rect(true)
	var enemy_rect: Rect2 = get_walkable_ground_rect(false)
	var all_tokens: Array[BattleUnitToken] = []

	for token: BattleUnitToken in _hero_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
		var foot_pos: Vector2 = Vector2(
			hero_rect.position.x + norm.x * hero_rect.size.x,
			hero_rect.position.y + norm.y * hero_rect.size.y
		)
		token.position = Vector2(
			roundf(foot_pos.x - BattleUnitToken.FOOT_OFFSET.x),
			roundf(foot_pos.y - BattleUnitToken.FOOT_OFFSET.y)
		)
		all_tokens.append(token)

	for token: BattleUnitToken in _enemy_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
		var foot_pos: Vector2 = Vector2(
			enemy_rect.position.x + norm.x * enemy_rect.size.x,
			enemy_rect.position.y + norm.y * enemy_rect.size.y
		)
		token.position = Vector2(
			roundf(foot_pos.x - BattleUnitToken.FOOT_OFFSET.x),
			roundf(foot_pos.y - BattleUnitToken.FOOT_OFFSET.y)
		)
		all_tokens.append(token)

	all_tokens.sort_custom(func(a: BattleUnitToken, b: BattleUnitToken) -> bool:
		var fa: Vector2 = a.get_feet_anchor()
		var fb: Vector2 = b.get_feet_anchor()
		if not is_equal_approx(fa.y, fb.y):
			return fa.y < fb.y
		return fa.x < fb.x
	)
	for idx: int in range(all_tokens.size()):
		var tok: BattleUnitToken = all_tokens[idx]
		if tok != null and is_instance_valid(tok) and tok.get_parent() == _arena_canvas:
			_arena_canvas.move_child(tok, idx)
	_apply_arena_lighting_to_tokens()


func _sync_all_ui(update_labels: bool, immediate_bars: bool = false) -> void:
	if not is_node_ready():
		return

	if update_labels:
		var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
		_sync_arena_backdrop(map_def)
		if map_def != null:
			var stage_str: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), _current_stage]
			if map_def.is_boss_stage(_current_stage):
				stage_str += " [%s]" % tr("WORLD_MAP_BOSS_BADGE")
			_stage_title_label.text = "%s · %s" % [map_def.get_localized_name(), stage_str]
		if _stage_detail_button != null:
			_stage_detail_button.tooltip_text = tr("BATTLE_STAGE_DETAILS_TOOLTIP")
		_update_speed_button_text()
		_update_afk_button_text()
		_sync_stage_action_buttons()
	_update_battle_timer_ui()

	for token: BattleUnitToken in _hero_tokens:
		token.set_vfx_speed_scale(get_speed_multiplier())
		token.sync_from_unit(immediate_bars)
	for token: BattleUnitToken in _enemy_tokens:
		token.set_vfx_speed_scale(get_speed_multiplier())
		token.sync_from_unit(immediate_bars)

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


func _sync_arena_backdrop(map_def: MapDefinition) -> void:
	if _backdrop_texture == null:
		return
	var bg_tex: Texture2D = map_def.battle_background if map_def != null else null
	_backdrop_texture.texture = bg_tex
	_backdrop_texture.visible = (bg_tex != null)

	_current_lighting_cfg = map_def.get_arena_lighting_config() if map_def != null else {}
	var atmo_active: bool = bool(_current_lighting_cfg.get("enabled", false))
	var light_col: Color = _current_lighting_cfg.get("atmosphere_light_color", Color(0.52, 0.80, 0.88, 1.0)) as Color
	var mote_col: Color = _current_lighting_cfg.get("atmosphere_mote_color", Color(0.76, 0.96, 0.56, 1.0)) as Color
	if _backdrop_light_overlay != null:
		_backdrop_light_overlay.visible = atmo_active
	if _foreground_atmosphere != null:
		_foreground_atmosphere.visible = atmo_active
	if _backdrop_atmo_material != null:
		_backdrop_atmo_material.set_shader_parameter(&"light_color", light_col)
	if _foreground_atmo_material != null:
		_foreground_atmo_material.set_shader_parameter(&"ray_color", light_col)
		_foreground_atmo_material.set_shader_parameter(&"mote_color", mote_col)
	_apply_arena_lighting_to_tokens()


func _apply_arena_lighting_to_tokens() -> void:
	var enabled: bool = bool(_current_lighting_cfg.get("enabled", false))
	var max_mist: float = clampf(float(_current_lighting_cfg.get("depth_mist_strength", 0.0)), 0.0, 0.4) if enabled else 0.0
	for token: BattleUnitToken in _hero_tokens:
		if token == null or not is_instance_valid(token):
			continue
		var unit: CombatUnit = token.get_unit()
		var depth_mist: float = 0.0
		if enabled and unit != null:
			var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
			depth_mist = (1.0 - norm.y) * max_mist
		token.apply_arena_lighting(_current_lighting_cfg, depth_mist)
	for token: BattleUnitToken in _enemy_tokens:
		if token == null or not is_instance_valid(token):
			continue
		var unit: CombatUnit = token.get_unit()
		var depth_mist: float = 0.0
		if enabled and unit != null:
			var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
			depth_mist = (1.0 - norm.y) * max_mist
		token.apply_arena_lighting(_current_lighting_cfg, depth_mist)


func _append_action_log_entry(event: CombatActionEvent) -> void:
	if _damage_meter == null or event == null or event.summary.is_empty():
		return
	var log_color: Color = Color(0.88, 0.91, 0.97, 1.0)
	match event.kind:
		CombatActionEvent.Kind.HOT_TICK:
			log_color = Color(0.46, 0.94, 0.60, 1.0)
		CombatActionEvent.Kind.DOT_TICK:
			log_color = Color(0.62, 0.92, 0.42, 1.0) if event.status_id == "poison" else Color(1.0, 0.56, 0.30, 1.0)
		CombatActionEvent.Kind.STUN_SKIP:
			log_color = Color(0.68, 0.82, 0.98, 1.0)
		CombatActionEvent.Kind.SKILL_CAST:
			log_color = Color(0.98, 0.86, 0.44, 1.0)
	_damage_meter.append_log_entry(event.summary, log_color, event.turn_number, _resolve_event_log_icon(event))


func _resolve_event_log_icon(event: CombatActionEvent) -> Texture2D:
	if event == null:
		return null
	match event.kind:
		CombatActionEvent.Kind.BASIC_ATTACK:
			return ICON_COMBAT_DAMAGE
		CombatActionEvent.Kind.SKILL_CAST:
			if not event.skill_id.is_empty():
				var sk_def: SkillDefinition = SkillDefinition.get_by_id(event.skill_id)
				if sk_def != null:
					var sk_icon: Texture2D = sk_def.get_icon_texture()
					if sk_icon != null:
						return sk_icon
			return ICON_COMBAT_DAMAGE
		CombatActionEvent.Kind.DOT_TICK, CombatActionEvent.Kind.HOT_TICK:
			if not event.status_id.is_empty():
				var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(event.status_id)
				if st_def != null:
					var st_icon: Texture2D = st_def.get_icon_texture()
					if st_icon != null:
						return st_icon
			if event.kind == CombatActionEvent.Kind.HOT_TICK:
				return ICON_COMBAT_HEAL
			if not event.targets.is_empty():
				var dt: CombatEnums.DamageType = int(event.targets[0].get("damage_type", -1)) as CombatEnums.DamageType
				if dt == CombatEnums.DamageType.FIRE:
					return ICON_STATUS_BURN
				if dt == CombatEnums.DamageType.POISON:
					return ICON_STATUS_POISON
			return ICON_COMBAT_DAMAGE
		CombatActionEvent.Kind.STUN_SKIP:
			var stun_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("stun")
			return stun_def.get_icon_texture() if stun_def != null else null
	return null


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
	outcome_view.auto_close_completed.connect(_on_outcome_auto_close_completed)
	outcome_view.stop_loop_requested.connect(_on_outcome_stop_loop_requested)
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
		var loot_count: int = _last_result.granted_stacks.size() + _last_result.recruited_characters.size()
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
	var in_combat: bool = _running or is_paused_mid_battle
	var can_navigate: bool = not in_combat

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
		return {"map_id": prev_map.id, "stage_number": prev_map.stage_count}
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
	if _current_stage < map_def.stage_count:
		return {"map_id": map_def.id, "stage_number": _current_stage + 1}
	var all_maps: Array[MapDefinition] = MapDefinition.all_maps()
	var next_idx: int = map_def.order_index + 1
	if next_idx >= 0 and next_idx < all_maps.size():
		return {"map_id": all_maps[next_idx].id, "stage_number": 1}
	return {}


func _prewarm_floating_pool() -> void:
	if not _floating_pool.is_empty() or _floating_numbers_layer == null:
		return
	for _i: int in range(FLOATING_NUMBER_POOL_PREWARM):
		var fn: FloatingNumber = FloatingNumber.new()
		fn.visible = false
		_floating_numbers_layer.add_child(fn)
		_floating_pool.append(fn)


func _acquire_floating_number() -> FloatingNumber:
	while not _floating_pool.is_empty():
		var pooled: FloatingNumber = _floating_pool.pop_back() as FloatingNumber
		if pooled != null and is_instance_valid(pooled):
			return pooled
	var fn: FloatingNumber = FloatingNumber.new()
	if _floating_numbers_layer != null:
		_floating_numbers_layer.add_child(fn)
	return fn


func _release_floating_number(fn: FloatingNumber) -> void:
	if fn == null or not is_instance_valid(fn):
		return
	fn.reset_for_pool()
	_floating_pool.append(fn)


func _release_all_floating_numbers() -> void:
	for fn: FloatingNumber in _active_floating_numbers:
		_release_floating_number(fn)
	_active_floating_numbers.clear()


func _tick_floating_numbers(delta: float) -> void:
	for i: int in range(_active_floating_numbers.size() - 1, -1, -1):
		var fn: FloatingNumber = _active_floating_numbers[i]
		if fn == null or not is_instance_valid(fn):
			_active_floating_numbers.remove_at(i)
			continue
		if fn.tick(delta):
			_active_floating_numbers.remove_at(i)
			_release_floating_number(fn)


func _spawn_floating_number(
	center_pos: Vector2,
	text_str: String,
	color: Color,
	is_crit: bool,
	icon: Texture2D,
	icon_tint: Color
) -> void:
	if not is_node_ready() or _floating_numbers_layer == null or text_str.is_empty():
		return
	var layer_size: Vector2 = _floating_numbers_layer.size
	if layer_size.x <= 1.0 or layer_size.y <= 1.0:
		layer_size = Vector2(1036.0, 560.0)
	var jitter_x: float = FLOATING_X_OFFSETS[_floating_jitter_idx % FLOATING_X_OFFSETS.size()]
	_floating_jitter_idx += 1
	var clamped_x: float = clampf(center_pos.x + jitter_x, 110.0, maxf(110.0, layer_size.x - 110.0))
	var clamped_y: float = clampf(center_pos.y, 36.0, maxf(36.0, layer_size.y - 36.0))
	var duration: float = clampf(0.85 / sqrt(get_speed_multiplier()), 0.55, 1.25)
	var fn: FloatingNumber = _acquire_floating_number()
	fn.launch(Vector2(clamped_x, clamped_y), text_str, color, is_crit, duration, icon, icon_tint)
	_active_floating_numbers.append(fn)


func _color_for_damage_type(dmg_type: CombatEnums.DamageType) -> Color:
	match dmg_type:
		CombatEnums.DamageType.MAGICAL:
			return Color(0.70, 0.84, 1.0, 1.0)
		CombatEnums.DamageType.FIRE:
			return Color(1.0, 0.45, 0.20, 1.0)
		CombatEnums.DamageType.ICE:
			return Color(0.55, 0.88, 1.0, 1.0)
		CombatEnums.DamageType.LIGHTNING:
			return Color(0.95, 0.92, 0.35, 1.0)
		CombatEnums.DamageType.POISON:
			return Color(0.45, 0.90, 0.38, 1.0)
		CombatEnums.DamageType.TRUE:
			return Color(1.0, 0.96, 0.65, 1.0)
	return Color(1.0, 0.94, 0.86, 1.0)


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


func _collect_target_tokens(event: CombatActionEvent) -> Array[BattleUnitToken]:
	var out: Array[BattleUnitToken] = []
	for t_info: Dictionary in event.targets:
		var t_uid: String = str(t_info.get("uid", ""))
		var tok: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
		if tok != null:
			out.append(tok)
	return out


func _compute_centroid_feet(tokens: Array[BattleUnitToken], fallback_token: BattleUnitToken) -> Vector2:
	if tokens.is_empty():
		return fallback_token.get_feet_anchor() if fallback_token != null else Vector2(490.0, 210.0)
	var sum: Vector2 = Vector2.ZERO
	for tok: BattleUnitToken in tokens:
		sum += tok.get_feet_anchor()
	return sum / float(tokens.size())


func _dispatch_melee_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	actor_unit: CombatUnit,
	spec: Dictionary,
	delivery: CombatVisualProfile.DeliveryMode,
	is_choreographed: bool
) -> void:
	var target_tokens: Array[BattleUnitToken] = _collect_target_tokens(event)
	var primary_target: BattleUnitToken = target_tokens[0] if not target_tokens.is_empty() else null
	var actor_is_hero: bool = (actor_unit == null or actor_unit.is_hero)
	var landing_center: Vector2 = actor_token.get_impact_center()
	var slash_pos: Vector2 = actor_token.get_feet_anchor()

	if delivery == CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE and not target_tokens.is_empty():
		var sum_center: Vector2 = Vector2.ZERO
		for tok: BattleUnitToken in target_tokens:
			sum_center += tok.get_impact_center()
		var center_avg: Vector2 = sum_center / float(target_tokens.size())
		var stop_off: float = -BattleUnitToken.MELEE_STOP_OFFSET_X if actor_is_hero else BattleUnitToken.MELEE_STOP_OFFSET_X
		landing_center = center_avg + Vector2(stop_off, 0.0)
		slash_pos = _compute_centroid_feet(target_tokens, actor_token)
	elif primary_target != null:
		landing_center = primary_target.get_melee_landing_center(actor_is_hero)
		slash_pos = Vector2(
			lerpf(landing_center.x, primary_target.get_impact_center().x, 0.45),
			primary_target.get_feet_anchor().y
		)

	var cast_vfx: String = str(spec.get("cast_vfx", ""))
	var cast_scale: float = float(spec.get("cast_scale", 1.5))
	var cast_speed: float = float(spec.get("cast_speed_scale", 1.0))
	var cast_tint: Color = spec.get("cast_tint", Color.WHITE) as Color
	var cast_add: bool = bool(spec.get("cast_additive", false))
	var cast_accent: Color = spec.get("cast_accent_color", Color(1.0, 0.90, 0.58, 1.0)) as Color
	var launch_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var launch_scale: float = float(spec.get("muzzle_scale", 1.15))
	var launch_pos: Vector2 = actor_token.get_impact_center()
	var flip_slash: bool = not actor_is_hero

	var launch_cb: Callable = func() -> void:
		if not launch_vfx.is_empty():
			_spawn_oneshot_vfx(launch_vfx, launch_pos, launch_scale, flip_slash, true, cast_accent, 2.2)

	var impact_cb: Callable = func() -> void:
		if not cast_vfx.is_empty():
			_spawn_oneshot_vfx(cast_vfx, slash_pos, cast_scale, flip_slash, cast_add, cast_tint, cast_speed)
		_apply_all_targets_impact(event, spec, true)
		_defer_state_sync_for_impact = false
		_sync_all_ui(false)

	var extra_cb: Callable = func() -> void:
		if primary_target != null and is_instance_valid(primary_target):
			var kb_dir: float = 1.0 if actor_is_hero else -1.0
			primary_target.play_hit_anim(kb_dir)
			_spawn_oneshot_vfx("vfx_impact_hit", _resolve_vfx_anchor(primary_target, "vfx_impact_hit"), 2.2 * primary_target.get_visual_scale_magnitude(), not actor_is_hero, false, Color.WHITE, 1.0)

	if is_choreographed:
		actor_token.start_melee_leap(landing_center, maxi(1, event.hit_count), get_speed_multiplier(), impact_cb, extra_cb, Callable(), cast_accent, launch_cb)
	else:
		actor_token.start_melee_leap(landing_center, maxi(1, event.hit_count), get_speed_multiplier(), Callable(), Callable(), Callable(), cast_accent)
		if not cast_vfx.is_empty():
			_spawn_oneshot_vfx(cast_vfx, slash_pos, cast_scale, flip_slash, cast_add, cast_tint, cast_speed)
		_apply_all_targets_impact(event, spec, true)


func _dispatch_projectile_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	is_volley: bool,
	is_choreographed: bool
) -> void:
	var proj_vfx: String = str(spec.get("projectile_vfx", "vfx_proj_arrow"))
	var proj_scale: float = float(spec.get("projectile_scale", 1.35))
	var proj_arc: float = float(spec.get("projectile_arc", 0.0))
	var proj_duration: float = float(spec.get("projectile_duration", 0.34))
	var proj_tint: Color = spec.get("projectile_tint", Color.WHITE) as Color
	var proj_add: bool = bool(spec.get("projectile_additive", false))
	var proj_speed_mult: float = float(spec.get("projectile_speed_mult", 1.0))
	var trail_color: Color = spec.get("trail_color", Color(1.0, 0.95, 0.80, 1.0)) as Color
	var trail_width: float = float(spec.get("trail_width", 14.0))
	var cast_accent: Color = spec.get("cast_accent_color", trail_color) as Color
	var muzzle_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var muzzle_scale: float = float(spec.get("muzzle_scale", 1.3))
	var impact_vfx: String = str(spec.get("impact_vfx", "vfx_impact_hit"))
	var impact_scale: float = float(spec.get("impact_scale", 1.3))
	var impact_speed: float = float(spec.get("impact_speed_scale", 1.0))
	var impact_tint: Color = spec.get("impact_tint", Color.WHITE) as Color
	var impact_add: bool = bool(spec.get("impact_additive", false))
	var actor_is_hero: bool = (actor_token.get_unit() == null or actor_token.get_unit().is_hero)

	actor_token.start_ranged_cast(get_speed_multiplier(), cast_accent)

	var valid_entries: Array[Dictionary] = []
	for t_info: Dictionary in event.targets:
		var t_uid: String = str(t_info.get("uid", ""))
		var tok: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
		if tok != null:
			valid_entries.append({"info": t_info, "token": tok})

	if valid_entries.is_empty():
		if is_choreographed:
			_defer_state_sync_for_impact = false
			_sync_all_ui(false)
		return

	var remaining_primary: Array[int] = [valid_entries.size()]
	var multi_bolts: int = 1 if (is_volley or valid_entries.size() > 1) else clampi(event.hit_count, 1, 3)
	var windup_sec: float = BattleUnitToken.RANGED_WINDUP_DURATION if is_choreographed else 0.0

	for idx: int in range(valid_entries.size()):
		var entry: Dictionary = valid_entries[idx]
		var t_info: Dictionary = entry["info"] as Dictionary
		var t_token: BattleUnitToken = entry["token"] as BattleUnitToken
		var t_uid: String = str(t_info.get("uid", ""))
		var start_pos: Vector2 = actor_token.get_projectile_origin()
		var end_pos: Vector2 = t_token.get_impact_center()
		var kb_dir: float = 1.0 if actor_is_hero else -1.0

		for b_idx: int in range(multi_bolts):
			var stagger_sec: float = float(idx) * 0.05 if is_volley else float(b_idx) * 0.075
			var delay_sec: float = windup_sec + stagger_sec
			var flash_scale: float = muzzle_scale if (b_idx == 0 and (not is_volley or idx == 0)) else (muzzle_scale * 0.78)
			var launch_cb: Callable = func() -> void:
				if not muzzle_vfx.is_empty():
					_spawn_oneshot_vfx(muzzle_vfx, start_pos, flash_scale, not actor_is_hero, true, cast_accent, 2.0)

			var cb: Callable = Callable()
			if is_choreographed:
				if b_idx == 0:
					cb = func() -> void:
						_apply_single_target_impact(event, t_info, spec, true)
						remaining_primary[0] -= 1
						if remaining_primary[0] <= 0:
							_defer_state_sync_for_impact = false
						_sync_all_ui(false)
				else:
					cb = func() -> void:
						if is_instance_valid(t_token):
							t_token.play_hit_anim(kb_dir)
							_spawn_oneshot_vfx(impact_vfx, _resolve_vfx_anchor(t_token, impact_vfx), impact_scale, not actor_is_hero, impact_add, impact_tint, impact_speed)

			var proj: BattleProjectile = BattleProjectile.new()
			_vfx_layer.add_child(proj)
			proj.launch(
				start_pos,
				end_pos,
				proj_duration,
				proj_arc,
				proj_vfx,
				proj_scale,
				proj_tint,
				proj_add,
				delay_sec,
				get_speed_multiplier(),
				t_uid,
				cb,
				proj_speed_mult,
				trail_color,
				trail_width,
				launch_cb
			)
			_active_projectiles.append(proj)

	if not is_choreographed:
		_apply_all_targets_impact(event, spec, true)


func _dispatch_vfx_cast_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	delivery: CombatVisualProfile.DeliveryMode,
	is_choreographed: bool
) -> void:
	var target_tokens: Array[BattleUnitToken] = _collect_target_tokens(event)
	var aoe_vfx: String = str(spec.get("aoe_vfx", ""))
	var cast_accent: Color = spec.get("cast_accent_color", Color(1.0, 0.94, 0.72, 1.0)) as Color
	var muzzle_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var muzzle_scale: float = float(spec.get("muzzle_scale", 1.4))
	var actor_is_hero: bool = (actor_token.get_unit() == null or actor_token.get_unit().is_hero)
	var muzzle_pos: Vector2 = (
		actor_token.get_impact_center()
		if delivery == CombatVisualProfile.DeliveryMode.SELF_VFX
		else actor_token.get_projectile_origin()
	)
	var center_pos: Vector2 = (
		actor_token.get_feet_anchor()
		if delivery == CombatVisualProfile.DeliveryMode.SELF_VFX
		else _compute_centroid_feet(target_tokens, actor_token)
	)
	var spawn_release_vfx: Callable = func() -> void:
		if not muzzle_vfx.is_empty():
			_spawn_oneshot_vfx(muzzle_vfx, muzzle_pos, muzzle_scale, not actor_is_hero, true, cast_accent, 1.8)
		if not aoe_vfx.is_empty():
			_spawn_oneshot_vfx(
				aoe_vfx,
				center_pos,
				float(spec.get("aoe_scale", 1.5)),
				false,
				bool(spec.get("aoe_additive", false)),
				spec.get("aoe_tint", Color.WHITE) as Color,
				float(spec.get("aoe_speed_scale", 1.0))
			)

	if is_choreographed:
		actor_token.start_ranged_cast(get_speed_multiplier(), cast_accent, spawn_release_vfx)
		_schedule_delayed_callback(BattleUnitToken.RANGED_WINDUP_DURATION + 0.14, true, true, func() -> void:
			_apply_all_targets_impact(event, spec, true)
			_defer_state_sync_for_impact = false
			_sync_all_ui(false)
		)
		_schedule_delayed_callback(BattleUnitToken.RANGED_WINDUP_DURATION + 0.30, true, true, func() -> void:
			pass
		)
	else:
		actor_token.start_ranged_cast(get_speed_multiplier(), cast_accent)
		spawn_release_vfx.call()
		_apply_all_targets_impact(event, spec, true)


func _apply_all_targets_impact(event: CombatActionEvent, spec: Dictionary, play_vfx: bool) -> void:
	for t_info: Dictionary in event.targets:
		_apply_single_target_impact(event, t_info, spec, play_vfx)


func _apply_single_target_impact(event: CombatActionEvent, t_info: Dictionary, spec: Dictionary, play_vfx: bool) -> void:
	var t_uid: String = str(t_info.get("uid", ""))
	var t_token: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
	if t_token == null:
		return
	var anchor: Vector2 = t_token.get_floating_number_anchor()
	var t_unit: CombatUnit = t_token.get_unit()
	var is_hero_target: bool = (t_unit != null and t_unit.is_hero)
	var actor_token: BattleUnitToken = _tokens_by_uid.get(event.actor_uid, null) as BattleUnitToken
	var actor_is_hero: bool = (actor_token == null or actor_token.get_unit() == null or actor_token.get_unit().is_hero)
	var kb_dir: float = 1.0 if actor_is_hero else -1.0

	if bool(t_info.get("is_dodged", false)):
		_spawn_floating_number(anchor, tr("BATTLE_DODGE"), Color(0.76, 0.86, 1.0, 1.0), false, null, Color.WHITE)
		return

	var dmg_hp: int = int(t_info.get("damage", 0))
	var shield_abs: int = int(t_info.get("shield_absorbed", 0))
	var total_dmg: int = dmg_hp + shield_abs
	if total_dmg > 0:
		t_token.play_hit_anim(kb_dir)
		var is_crit: bool = bool(t_info.get("is_crit", false))
		var is_blocked: bool = bool(t_info.get("is_blocked", false)) or (dmg_hp == 0 and shield_abs > 0)
		var dmg_type: CombatEnums.DamageType = int(t_info.get("damage_type", CombatEnums.DamageType.PHYSICAL)) as CombatEnums.DamageType
		var txt: String = ("-%d!" % total_dmg) if is_crit else ("-%d" % total_dmg)

		var num_color: Color = Color(1.0, 0.40, 0.38, 1.0)
		var icon_tex: Texture2D = ICON_COMBAT_DAMAGE
		var icon_tint: Color = Color.WHITE

		if is_crit:
			num_color = Color(1.0, 0.28, 0.28, 1.0) if is_hero_target else Color(1.0, 0.86, 0.22, 1.0)
			icon_tex = ICON_COMBAT_CRIT
			icon_tint = Color.WHITE
		elif is_blocked:
			num_color = Color(0.68, 0.82, 0.98, 1.0)
			icon_tex = ICON_COMBAT_BLOCK
			icon_tint = Color.WHITE
		elif event.kind == CombatActionEvent.Kind.DOT_TICK and (dmg_type == CombatEnums.DamageType.FIRE or dmg_type == CombatEnums.DamageType.POISON):
			num_color = _color_for_damage_type(dmg_type)
			icon_tex = ICON_STATUS_BURN if dmg_type == CombatEnums.DamageType.FIRE else ICON_STATUS_POISON
			icon_tint = Color.WHITE
		else:
			num_color = Color(1.0, 0.40, 0.38, 1.0) if is_hero_target else _color_for_damage_type(dmg_type)
			icon_tex = ICON_COMBAT_DAMAGE
			icon_tint = num_color

		_spawn_floating_number(anchor, txt, num_color, is_crit, icon_tex, icon_tint)

		if play_vfx:
			_spawn_damage_impact_vfx(t_token, spec, is_crit, is_blocked, is_hero_target, actor_is_hero)

	var heal_amt: int = int(t_info.get("heal", 0))
	if heal_amt > 0:
		var heal_anchor: Vector2 = anchor - Vector2(0.0, 28.0) if total_dmg > 0 else anchor
		_spawn_floating_number(
			heal_anchor,
			"+%d" % heal_amt,
			Color(0.32, 0.98, 0.50, 1.0),
			false,
			ICON_COMBAT_HEAL,
			Color.WHITE
		)
		if play_vfx:
			var heal_vfx: String = str(spec.get("impact_vfx", "vfx_holy_heal"))
			if not heal_vfx.is_empty():
				_spawn_oneshot_vfx(
					heal_vfx,
					_resolve_vfx_anchor(t_token, heal_vfx),
					float(spec.get("impact_scale", 2.5)) * t_token.get_visual_scale_magnitude(),
					false,
					bool(spec.get("impact_additive", false)),
					spec.get("impact_tint", Color.WHITE) as Color,
					float(spec.get("impact_speed_scale", 1.0))
				)
	elif total_dmg == 0 and play_vfx:
		var buff_vfx: String = str(spec.get("impact_vfx", ""))
		if not buff_vfx.is_empty():
			_spawn_oneshot_vfx(
				buff_vfx,
				_resolve_vfx_anchor(t_token, buff_vfx),
				float(spec.get("impact_scale", 2.5)) * t_token.get_visual_scale_magnitude(),
				false,
				bool(spec.get("impact_additive", false)),
				spec.get("impact_tint", Color.WHITE) as Color,
				float(spec.get("impact_speed_scale", 1.0))
			)


func _spawn_damage_impact_vfx(
	t_token: BattleUnitToken,
	spec: Dictionary,
	is_crit: bool,
	is_blocked: bool,
	is_hero_target: bool,
	actor_is_hero: bool
) -> void:
	var unit_scale: float = t_token.get_visual_scale_magnitude()
	if is_blocked:
		_spawn_oneshot_vfx("vfx_impact_block", _resolve_vfx_anchor(t_token, "vfx_impact_block"), 2.5 * unit_scale, not is_hero_target, false, Color.WHITE, 1.0)
		return
	var vfx_name: String = "vfx_impact_crit" if is_crit else str(spec.get("impact_vfx", "vfx_impact_hit"))
	if vfx_name.is_empty():
		return
	var p_scale: float = (2.5 if is_crit else float(spec.get("impact_scale", 2.5))) * unit_scale
	var p_add: bool = false if is_crit else bool(spec.get("impact_additive", false))
	var p_tint: Color = Color.WHITE if is_crit else (spec.get("impact_tint", Color.WHITE) as Color)
	var p_spd: float = 1.0 if is_crit else float(spec.get("impact_speed_scale", 1.0))
	_spawn_oneshot_vfx(vfx_name, _resolve_vfx_anchor(t_token, vfx_name), p_scale, not actor_is_hero, p_add, p_tint, p_spd)


func _resolve_vfx_anchor(token: BattleUnitToken, vfx_name: String) -> Vector2:
	if CombatVisualProfile.uses_impact_center_anchor(vfx_name):
		return token.get_impact_center()
	return token.get_feet_anchor()


func _spawn_oneshot_vfx(
	vfx_name: String,
	world_pos: Vector2,
	p_scale: float = 1.0,
	p_flip_h: bool = false,
	additive: bool = false,
	p_tint: Color = Color.WHITE,
	p_base_speed_scale: float = 1.0
) -> VfxPlayer:
	if vfx_name.is_empty() or _vfx_layer == null or not is_instance_valid(_vfx_layer):
		return null
	var base_spd: float = maxf(0.1, p_base_speed_scale)
	var eff_spd: float = base_spd * get_speed_multiplier()
	var player: VfxPlayer = VfxPlayer.spawn_at(
		_vfx_layer,
		vfx_name,
		world_pos,
		Vector2(p_scale, p_scale),
		p_flip_h,
		additive,
		VfxSheetLoader.DEFAULT_VFX_DIR,
		eff_spd,
		p_tint,
		0.0
	)
	if player == null:
		return null
	player.set_meta(&"base_vfx_speed", base_spd)
	_active_oneshot_vfx.append(player)
	if not player.vfx_finished.is_connected(_on_oneshot_vfx_finished):
		player.vfx_finished.connect(_on_oneshot_vfx_finished.bind(player))
	if player.definition != null and player.definition.loop:
		_schedule_delayed_callback(0.85, false, true, func() -> void:
			if is_instance_valid(player):
				player.stop_effect()
				_active_oneshot_vfx.erase(player)
				player.queue_free()
		)
	return player


func _on_oneshot_vfx_finished(_effect_name: String, player: VfxPlayer) -> void:
	_active_oneshot_vfx.erase(player)


func _schedule_delayed_callback(
	unscaled_sec: float,
	is_action_blocking: bool,
	scale_with_speed: bool,
	cb: Callable
) -> void:
	_delayed_callbacks.append({
		"remaining": maxf(0.0, unscaled_sec),
		"is_action_blocking": is_action_blocking,
		"scale_with_speed": scale_with_speed,
		"callback": cb,
	})


func _tick_token_motions(delta: float) -> void:
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.tick_motion(delta)
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.tick_motion(delta)


func _tick_projectiles(delta: float) -> void:
	for i: int in range(_active_projectiles.size() - 1, -1, -1):
		var proj: BattleProjectile = _active_projectiles[i]
		if proj == null or not is_instance_valid(proj):
			_active_projectiles.remove_at(i)
			continue
		if proj.tick(delta):
			_active_projectiles.remove_at(i)
			proj.queue_free()


func _tick_delayed_callbacks(delta: float, speed_mult: float) -> void:
	for i: int in range(_delayed_callbacks.size() - 1, -1, -1):
		var entry: Dictionary = _delayed_callbacks[i]
		var dt: float = delta * speed_mult if bool(entry.get("scale_with_speed", true)) else delta
		var rem: float = float(entry.get("remaining", 0.0)) - dt
		entry["remaining"] = rem
		if rem <= 0.0:
			_delayed_callbacks.remove_at(i)
			var cb: Callable = entry.get("callback", Callable()) as Callable
			if cb.is_valid():
				cb.call()


func _has_pending_choreography() -> bool:
	if not _active_projectiles.is_empty():
		return true
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token) and token.is_leaping():
			return true
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token) and token.is_leaping():
			return true
	for entry: Dictionary in _delayed_callbacks:
		if bool(entry.get("is_action_blocking", false)):
			return true
	return false


func _propagate_speed_multiplier(mult: float) -> void:
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.set_vfx_speed_scale(mult)
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.set_vfx_speed_scale(mult)
	for proj: BattleProjectile in _active_projectiles:
		if proj != null and is_instance_valid(proj):
			proj.set_playback_speed(mult)
	for i: int in range(_active_oneshot_vfx.size() - 1, -1, -1):
		var player: VfxPlayer = _active_oneshot_vfx[i]
		if player == null or not is_instance_valid(player):
			_active_oneshot_vfx.remove_at(i)
			continue
		var base_spd: float = float(player.get_meta(&"base_vfx_speed", 1.0))
		player.set_playback_speed(base_spd * mult)


func _clear_combat_visuals() -> void:
	_action_in_progress = false
	_defer_state_sync_for_impact = false
	_pending_finish_active = false
	_pending_finish_participants.clear()
	_delayed_callbacks.clear()
	for proj: BattleProjectile in _active_projectiles:
		if proj != null and is_instance_valid(proj):
			proj.cancel_and_free()
	_active_projectiles.clear()
	for player: VfxPlayer in _active_oneshot_vfx:
		if player != null and is_instance_valid(player):
			player.stop_effect()
			player.queue_free()
	_active_oneshot_vfx.clear()
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.reset_motion_immediate()
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.reset_motion_immediate()


func _resolve_game_state() -> GameStateService:
	if _game_state != null:
		return _game_state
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


func _resolve_afk_state() -> AfkState:
	if _afk_override != null:
		return _afk_override
	var gs: GameStateService = _resolve_game_state()
	return gs.get_afk_state() if gs != null else null
