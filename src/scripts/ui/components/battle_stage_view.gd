class_name BattleStageView
extends PanelContainer

## Live turn-based battlefield rendering heroes and enemies via BattleUnitTokens,
## executing Action-Gauge turns, syncing PartyBarView vitals/skills/status, and settling loot.

signal battle_started(map_id: String, stage_number: int)
signal battle_completed(result: CombatResult)

const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const BATTLE_OUTCOME_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const ENEMY_DETAIL_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn")
const ICON_COMBAT_DAMAGE: Texture2D = preload("res://assets/icons/icon_combat_damage.png")
const ICON_COMBAT_CRIT: Texture2D = preload("res://assets/icons/icon_combat_crit.png")
const ICON_COMBAT_BLOCK: Texture2D = preload("res://assets/icons/icon_combat_block.png")
const ICON_COMBAT_HEAL: Texture2D = preload("res://assets/icons/icon_combat_heal.png")
const ICON_STATUS_BURN: Texture2D = preload("res://assets/icons/icon_status_burn.png")
const ICON_STATUS_POISON: Texture2D = preload("res://assets/icons/icon_status_poison.png")
const SPEED_OPTIONS: Array[float] = [1.0, 1.5, 2.0]
const BASE_TURN_INTERVAL_SEC: float = 0.55
const FLOATING_NUMBER_POOL_PREWARM: int = 16
const FLOATING_X_OFFSETS: Array[float] = [-24.0, 24.0, -12.0, 12.0, 0.0]

@onready var _auto_button: Button = %AutoButton
@onready var _speed_button: Button = %SpeedButton
@onready var _afk_button: Button = %AfkButton
@onready var _stage_title_label: Label = %StageTitleLabel
@onready var _action_button: Button = %ActionButton
@onready var _boss_hp_container: VBoxContainer = %BossHpContainer
@onready var _boss_name_label: Label = %BossNameLabel
@onready var _boss_hp_label: Label = %BossHpLabel
@onready var _boss_hp_bar: DeltaProgressBar = %BossHpBar
@onready var _arena_canvas: Control = %ArenaCanvas
@onready var _floating_numbers_layer: Control = %FloatingNumbersLayer
@onready var _retry_button: Button = %RetryButton
@onready var _prev_stage_button: Button = %PrevStageButton
@onready var _next_stage_button: Button = %NextStageButton
@onready var _combat_log_label: Label = %CombatLogLabel
@onready var _damage_meter: CombatDamageMeterView = %DamageMeter

var _engine: CombatEngine = null
var _party_bar: PartyBarView = null
var _game_state: GameStateService = null
var _dialogs_override: DialogService = null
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
var _speed_index: int = 0
var _step_accum: float = 0.0
var _last_result: CombatResult = null
var _active_outcome_view: BattleOutcomeDialogView = null
var _boss_bar_uid: String = ""
var _floating_pool: Array[FloatingNumber] = []
var _active_floating_numbers: Array[FloatingNumber] = []
var _floating_jitter_idx: int = 0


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
	_party_bar = party_bar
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
	_running = false
	_step_accum = 0.0
	_last_result = null
	_boss_bar_uid = ""
	_floating_jitter_idx = 0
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

	_disconnect_engine_signals()
	_engine = CombatEngine.new()
	_engine.auto_battle = _auto_button.button_pressed if is_node_ready() else true
	_engine.setup(members, encounter)
	_connect_engine_signals()

	_rebuild_tokens()
	_sync_all_ui(true, true)
	if is_node_ready():
		_combat_log_label.text = tr("BATTLE_READY_HINT")


func start_battle(map_id: String = "", stage_number: int = -1) -> void:
	_close_active_outcome_dialog_if_open()
	if not map_id.is_empty():
		var target_stage: int = stage_number if stage_number > 0 else 1
		load_stage_preview(map_id, target_stage)
	elif _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		load_stage_preview(_current_map_id, _current_stage)

	if _engine == null:
		return
	_running = true
	_step_accum = 0.0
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


func get_hero_tokens() -> Array[BattleUnitToken]:
	return _hero_tokens.duplicate()


func get_enemy_tokens() -> Array[BattleUnitToken]:
	return _enemy_tokens.duplicate()


func get_damage_meter() -> CombatDamageMeterView:
	return _damage_meter


func get_speed_multiplier() -> float:
	return SPEED_OPTIONS[_speed_index]


func get_active_floating_numbers() -> Array[FloatingNumber]:
	return _active_floating_numbers.duplicate()


func _ready() -> void:
	ButtonFeedback.attach(_auto_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_speed_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_afk_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_action_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_retry_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_prev_stage_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_next_stage_button, "ui_click", HapticsService.Preset.TAP)

	if not _auto_button.toggled.is_connected(_on_auto_button_toggled):
		_auto_button.toggled.connect(_on_auto_button_toggled)
	if not _speed_button.pressed.is_connected(_on_speed_button_pressed):
		_speed_button.pressed.connect(_on_speed_button_pressed)
	if not _afk_button.pressed.is_connected(_on_afk_button_pressed):
		_afk_button.pressed.connect(_on_afk_button_pressed)
	if not _action_button.pressed.is_connected(_on_action_button_pressed):
		_action_button.pressed.connect(_on_action_button_pressed)
	if not _retry_button.pressed.is_connected(_on_retry_button_pressed):
		_retry_button.pressed.connect(_on_retry_button_pressed)
	if not _prev_stage_button.pressed.is_connected(_on_prev_stage_button_pressed):
		_prev_stage_button.pressed.connect(_on_prev_stage_button_pressed)
	if not _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.connect(_on_next_stage_button_pressed)
	if _damage_meter != null and not _damage_meter.enemy_row_pressed.is_connected(_on_damage_meter_enemy_pressed):
		_damage_meter.enemy_row_pressed.connect(_on_damage_meter_enemy_pressed)
	if not _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.connect(_layout_tokens)

	_prewarm_floating_pool()
	_update_speed_button_text()
	_sync_all_ui(true, true)


func _exit_tree() -> void:
	_running = false
	_active_outcome_view = null
	_active_floating_numbers.clear()
	_floating_pool.clear()
	_disconnect_engine_signals()
	_disconnect_service_signals()
	_hero_tokens.clear()
	_enemy_tokens.clear()
	_tokens_by_uid.clear()
	if _auto_button != null and is_instance_valid(_auto_button) and _auto_button.toggled.is_connected(_on_auto_button_toggled):
		_auto_button.toggled.disconnect(_on_auto_button_toggled)
	if _speed_button != null and is_instance_valid(_speed_button) and _speed_button.pressed.is_connected(_on_speed_button_pressed):
		_speed_button.pressed.disconnect(_on_speed_button_pressed)
	if _afk_button != null and is_instance_valid(_afk_button) and _afk_button.pressed.is_connected(_on_afk_button_pressed):
		_afk_button.pressed.disconnect(_on_afk_button_pressed)
	if _action_button != null and is_instance_valid(_action_button) and _action_button.pressed.is_connected(_on_action_button_pressed):
		_action_button.pressed.disconnect(_on_action_button_pressed)
	if _retry_button != null and is_instance_valid(_retry_button) and _retry_button.pressed.is_connected(_on_retry_button_pressed):
		_retry_button.pressed.disconnect(_on_retry_button_pressed)
	if _prev_stage_button != null and is_instance_valid(_prev_stage_button) and _prev_stage_button.pressed.is_connected(_on_prev_stage_button_pressed):
		_prev_stage_button.pressed.disconnect(_on_prev_stage_button_pressed)
	if _next_stage_button != null and is_instance_valid(_next_stage_button) and _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.disconnect(_on_next_stage_button_pressed)
	if _damage_meter != null and is_instance_valid(_damage_meter) and _damage_meter.enemy_row_pressed.is_connected(_on_damage_meter_enemy_pressed):
		_damage_meter.enemy_row_pressed.disconnect(_on_damage_meter_enemy_pressed)
	if _arena_canvas != null and is_instance_valid(_arena_canvas) and _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.disconnect(_layout_tokens)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_sync_all_ui(true)


func _process(delta: float) -> void:
	_tick_floating_numbers(delta)
	if not _running or _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		return
	var step_interval: float = BASE_TURN_INTERVAL_SEC / get_speed_multiplier()
	_step_accum += delta
	if _step_accum < step_interval:
		return
	_step_accum = 0.0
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
	if team_obj != null and not team_obj.changed.is_connected(_on_team_changed):
		team_obj.changed.connect(_on_team_changed)
	var afk_obj: AfkState = _resolve_afk_state()
	if afk_obj != null and not afk_obj.changed.is_connected(_update_afk_button_text):
		afk_obj.changed.connect(_update_afk_button_text)


func _disconnect_service_signals() -> void:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and is_instance_valid(gs) and gs.team_loaded.is_connected(_on_team_reloaded):
		gs.team_loaded.disconnect(_on_team_reloaded)
	var team_obj: Team = _resolve_team()
	if team_obj != null and team_obj.changed.is_connected(_on_team_changed):
		team_obj.changed.disconnect(_on_team_changed)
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


func _on_auto_button_toggled(pressed_val: bool) -> void:
	if _engine != null:
		_engine.set_auto_battle(pressed_val)


func _on_speed_button_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	_update_speed_button_text()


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
	var prev_loc: Dictionary = _get_previous_stage_location()
	if prev_loc.is_empty():
		return
	load_stage_preview(str(prev_loc["map_id"]), int(prev_loc["stage_number"]))


func _on_next_stage_button_pressed() -> void:
	var next_loc: Dictionary = _get_next_stage_location()
	if next_loc.is_empty():
		return
	load_stage_preview(str(next_loc["map_id"]), int(next_loc["stage_number"]))


func _on_damage_meter_enemy_pressed(unit: CombatUnit) -> void:
	if unit == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
	var map_tier: int = map_def.tier if map_def != null else 1
	var enemy_view: EnemyDetailView = ENEMY_DETAIL_DIALOG_SCENE.instantiate() as EnemyDetailView
	enemy_view.init(unit, map_tier, _current_stage)
	dialogs_svc.open(enemy_view, false)


func _on_engine_state_changed() -> void:
	_sync_all_ui(false)


func _on_engine_action_resolved(event: CombatActionEvent) -> void:
	if event == null or not is_node_ready():
		return

	if not event.summary.is_empty():
		_combat_log_label.text = event.summary

	if event.kind == CombatActionEvent.Kind.BASIC_ATTACK or event.kind == CombatActionEvent.Kind.SKILL_CAST:
		var actor_token: BattleUnitToken = _tokens_by_uid.get(event.actor_uid, null) as BattleUnitToken
		if actor_token != null:
			actor_token.play_attack_anim()

	for t_info: Dictionary in event.targets:
		var t_uid: String = str(t_info.get("uid", ""))
		var t_token: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
		if t_token == null:
			continue
		var anchor: Vector2 = t_token.get_floating_number_anchor()
		var t_unit: CombatUnit = t_token.get_unit()
		var is_hero_target: bool = (t_unit != null and t_unit.is_hero)

		if bool(t_info.get("is_dodged", false)):
			_spawn_floating_number(anchor, tr("BATTLE_DODGE"), Color(0.76, 0.86, 1.0, 1.0), false, null, Color.WHITE)
			continue

		var dmg_hp: int = int(t_info.get("damage", 0))
		var shield_abs: int = int(t_info.get("shield_absorbed", 0))
		var total_dmg: int = dmg_hp + shield_abs
		if total_dmg > 0:
			t_token.play_hit_anim()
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


func _on_engine_battle_finished(result: CombatResult) -> void:
	_running = false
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
	else:
		_last_result = result

	var participants: Array[Dictionary] = []
	var is_victory: bool = (_last_result != null and _last_result.outcome == CombatResult.Outcome.VICTORY)
	for snap: Dictionary in snapshots:
		var ch: Character = snap["character"] as Character
		var lvl_before: int = int(snap["level_before"])
		var exp_before: int = int(snap["exp_before"])
		var lvl_after: int = ch.progression.level if ch.progression != null else lvl_before
		var exp_after: int = ch.progression.experience if ch.progression != null else exp_before
		var exp_gained: int = maxi(0, exp_after - exp_before) if is_victory else 0
		participants.append({
			"character": ch,
			"level_before": lvl_before,
			"level_after": lvl_after,
			"exp_before": exp_before,
			"exp_after": exp_after,
			"exp_gained": exp_gained,
		})

	_sync_all_ui(true)
	_open_outcome_dialog(participants)
	battle_completed.emit(_last_result)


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
	var canvas_size: Vector2 = _arena_canvas.size
	if canvas_size.x <= 1.0 or canvas_size.y <= 1.0:
		canvas_size = Vector2(980.0, 420.0)

	for token: BattleUnitToken in _hero_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var px: float = lerpf(0.11, 0.42, clampf(unit.formation_position.x, 0.0, 1.0)) * canvas_size.x
		var py: float = lerpf(0.14, 0.78, clampf(unit.formation_position.y, 0.0, 1.0)) * canvas_size.y
		token.position = Vector2(px - token.size.x * 0.5, py - token.size.y * 0.5)

	for token: BattleUnitToken in _enemy_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var px: float = lerpf(0.58, 0.89, clampf(unit.formation_position.x, 0.0, 1.0)) * canvas_size.x
		var py: float = lerpf(0.14, 0.78, clampf(unit.formation_position.y, 0.0, 1.0)) * canvas_size.y
		token.position = Vector2(px - token.size.x * 0.5, py - token.size.y * 0.5)


func _sync_all_ui(update_labels: bool, immediate_bars: bool = false) -> void:
	if not is_node_ready():
		return

	if update_labels:
		var map_def: MapDefinition = MapDefinition.get_by_id(_current_map_id)
		if map_def != null:
			var stage_str: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), _current_stage]
			if map_def.is_boss_stage(_current_stage):
				stage_str += " [%s]" % tr("WORLD_MAP_BOSS_BADGE")
			_stage_title_label.text = "%s · %s" % [map_def.get_localized_name(), stage_str]
		_auto_button.text = tr("BATTLE_AUTO")
		_update_speed_button_text()
		_update_afk_button_text()
		_sync_stage_action_buttons()

	for token: BattleUnitToken in _hero_tokens:
		token.sync_from_unit(immediate_bars)
	for token: BattleUnitToken in _enemy_tokens:
		token.sync_from_unit(immediate_bars)

	_sync_boss_bar(immediate_bars)
	_sync_party_bar(immediate_bars)
	if _damage_meter != null:
		var h_list: Array[CombatUnit] = []
		var e_list: Array[CombatUnit] = []
		if _engine != null:
			h_list = _engine.heroes
			e_list = _engine.enemies
		_damage_meter.sync_from_units(h_list, e_list)


func _sync_boss_bar(immediate: bool = false) -> void:
	var boss_unit: CombatUnit = null
	if _engine != null:
		for e_unit: CombatUnit in _engine.enemies:
			if e_unit != null and e_unit.is_boss:
				boss_unit = e_unit
				break

	if boss_unit == null:
		_boss_bar_uid = ""
		_boss_hp_container.visible = false
		return

	var boss_changed: bool = (boss_unit.uid != _boss_bar_uid)
	_boss_bar_uid = boss_unit.uid
	_boss_hp_container.visible = true
	_boss_name_label.text = boss_unit.display_name
	var max_hp_f: float = float(maxi(1, boss_unit.max_hp))
	var cur_hp_f: float = float(maxi(0, boss_unit.current_hp))
	if immediate or boss_changed:
		_boss_hp_bar.set_value_immediate(cur_hp_f, max_hp_f)
	else:
		_boss_hp_bar.set_combat_value(cur_hp_f, max_hp_f)
	_boss_hp_label.text = "%d/%d" % [maxi(0, boss_unit.current_hp), boss_unit.max_hp]


func _sync_party_bar(immediate: bool = false) -> void:
	if _party_bar == null or _engine == null:
		return
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit == null or h_unit.character == null:
			continue
		var card: PartyUnitCard = _party_bar.get_card_for_character(h_unit.character)
		if card == null:
			continue
		card.set_combat_vitals(h_unit.current_hp, h_unit.max_hp, h_unit.current_mana, h_unit.max_mana, immediate)
		card.set_status_effects(h_unit.get_status_ui_dicts())
		card.set_skill_slots(h_unit.get_skill_slot_dicts())


func _open_outcome_dialog(participants: Array[Dictionary]) -> void:
	if not is_node_ready() or _last_result == null:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	_close_active_outcome_dialog_if_open()
	var outcome_view: BattleOutcomeDialogView = BATTLE_OUTCOME_DIALOG_SCENE.instantiate() as BattleOutcomeDialogView
	outcome_view.init(_last_result, participants, dialogs_svc)
	_active_outcome_view = outcome_view
	dialogs_svc.open(outcome_view, false)


func _close_active_outcome_dialog_if_open() -> void:
	if _active_outcome_view == null or not is_instance_valid(_active_outcome_view):
		_active_outcome_view = null
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc != null:
		var current_dlg: DialogView = dialogs_svc.get_current_dialog()
		if current_dlg != null and current_dlg.get_content_container().is_ancestor_of(_active_outcome_view):
			dialogs_svc.close_current()
	_active_outcome_view = null


func _update_speed_button_text() -> void:
	if _speed_button == null:
		return
	var mult: float = get_speed_multiplier()
	var label_num: String = "1.5" if is_equal_approx(mult, 1.5) else str(int(round(mult)))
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
	var is_paused_mid_battle: bool = (_engine != null and not _running and not is_finished and _engine.turn_number > 0)
	var can_navigate: bool = (not _running) and (not is_paused_mid_battle)

	if _prev_stage_button != null:
		_prev_stage_button.visible = can_navigate and _can_go_to_previous_stage()
		_prev_stage_button.text = tr("BATTLE_PREV_SHORT")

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

	if _retry_button != null:
		_retry_button.visible = is_paused_mid_battle
		_retry_button.text = tr("BATTLE_RETRY")

	if _next_stage_button != null:
		_next_stage_button.visible = can_navigate and _can_advance_to_next_stage()
		_next_stage_button.text = tr("BATTLE_NEXT_SHORT")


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
		layer_size = Vector2(980.0, 420.0)
	var jitter_x: float = FLOATING_X_OFFSETS[_floating_jitter_idx % FLOATING_X_OFFSETS.size()]
	_floating_jitter_idx += 1
	var clamped_x: float = clampf(center_pos.x + jitter_x, 110.0, maxf(110.0, layer_size.x - 110.0))
	var clamped_y: float = clampf(center_pos.y, 36.0, maxf(36.0, layer_size.y - 36.0))
	var duration: float = clampf(0.85 / sqrt(get_speed_multiplier()), 0.55, 0.85)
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
