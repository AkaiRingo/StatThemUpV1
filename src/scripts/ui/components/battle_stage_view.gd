class_name BattleStageView
extends PanelContainer

## Live turn-based battlefield rendering heroes and enemies via BattleUnitTokens,
## executing Action-Gauge turns, syncing PartyBarView vitals/skills/status, and settling loot.

signal battle_started(map_id: String, stage_number: int)
signal battle_completed(result: CombatResult)

const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const SPEED_OPTIONS: Array[float] = [1.0, 1.5, 2.0]
const BASE_TURN_INTERVAL_SEC: float = 0.55

@onready var _auto_button: Button = %AutoButton
@onready var _speed_button: Button = %SpeedButton
@onready var _afk_button: Button = %AfkButton
@onready var _stage_title_label: Label = %StageTitleLabel
@onready var _action_button: Button = %ActionButton
@onready var _boss_hp_container: VBoxContainer = %BossHpContainer
@onready var _boss_name_label: Label = %BossNameLabel
@onready var _boss_hp_label: Label = %BossHpLabel
@onready var _boss_hp_bar: ProgressBar = %BossHpBar
@onready var _arena_canvas: Control = %ArenaCanvas
@onready var _outcome_overlay: CenterContainer = %OutcomeOverlay
@onready var _outcome_title_label: Label = %OutcomeTitleLabel
@onready var _outcome_details_label: Label = %OutcomeDetailsLabel
@onready var _outcome_loot_grid: ItemGridView = %OutcomeLootGrid
@onready var _retry_button: Button = %RetryButton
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
	if is_node_ready() and _outcome_loot_grid != null:
		_outcome_loot_grid.set_dialog_service(_resolve_dialogs())


func load_stage_preview(map_id: String, stage_number: int) -> void:
	_running = false
	_step_accum = 0.0
	_last_result = null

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
	_sync_all_ui(true)
	if is_node_ready():
		_outcome_overlay.visible = false
		_clear_outcome_loot_grid()
		_combat_log_label.text = tr("BATTLE_READY_HINT")


func start_battle(map_id: String = "", stage_number: int = -1) -> void:
	if not map_id.is_empty():
		var target_stage: int = stage_number if stage_number > 0 else 1
		load_stage_preview(map_id, target_stage)
	elif _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		load_stage_preview(_current_map_id, _current_stage)

	if _engine == null:
		return
	_running = true
	_step_accum = 0.0
	if is_node_ready():
		_outcome_overlay.visible = false
		_outcome_loot_grid.visible = false
	_sync_action_button_text()
	battle_started.emit(_current_map_id, _current_stage)


func pause_battle() -> void:
	_running = false
	_sync_action_button_text()


func resume_battle() -> void:
	if _engine == null or _engine.outcome != CombatResult.Outcome.ONGOING:
		return
	_running = true
	_sync_action_button_text()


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


func get_hero_tokens() -> Array[BattleUnitToken]:
	return _hero_tokens.duplicate()


func get_enemy_tokens() -> Array[BattleUnitToken]:
	return _enemy_tokens.duplicate()


func get_damage_meter() -> CombatDamageMeterView:
	return _damage_meter


func get_speed_multiplier() -> float:
	return SPEED_OPTIONS[_speed_index]


func _ready() -> void:
	ButtonFeedback.attach(_auto_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_speed_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_afk_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_action_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_retry_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_next_stage_button, "ui_click", HapticsService.Preset.CONFIRM)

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
	if not _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.connect(_on_next_stage_button_pressed)
	if not _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.connect(_layout_tokens)

	_outcome_loot_grid.set_slot_alignment(FlowContainer.ALIGNMENT_CENTER)
	_outcome_loot_grid.set_dialog_service(_resolve_dialogs())
	_update_speed_button_text()
	_sync_all_ui(true)


func _exit_tree() -> void:
	_running = false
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
	if _next_stage_button != null and is_instance_valid(_next_stage_button) and _next_stage_button.pressed.is_connected(_on_next_stage_button_pressed):
		_next_stage_button.pressed.disconnect(_on_next_stage_button_pressed)
	if _arena_canvas != null and is_instance_valid(_arena_canvas) and _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.disconnect(_layout_tokens)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_sync_all_ui(true)


func _process(delta: float) -> void:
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


func _on_next_stage_button_pressed() -> void:
	var next_loc: Dictionary = _get_next_stage_location()
	if next_loc.is_empty():
		return
	start_battle(str(next_loc["map_id"]), int(next_loc["stage_number"]))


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
		if bool(t_info.get("is_dodged", false)):
			t_token.spawn_floating_text(tr("BATTLE_DODGE"), Color(0.76, 0.86, 1.0, 1.0))
			continue
		var total_dmg: int = int(t_info.get("damage", 0)) + int(t_info.get("shield_absorbed", 0))
		if total_dmg > 0:
			t_token.play_hit_anim()
			var txt: String = "-%d" % total_dmg
			if bool(t_info.get("is_crit", false)):
				txt = "-%d!" % total_dmg
			t_token.spawn_floating_text(
				txt,
				Color(1.0, 0.84, 0.28, 1.0) if bool(t_info.get("is_crit", false)) else Color(0.98, 0.36, 0.36, 1.0)
			)
		var heal_amt: int = int(t_info.get("heal", 0))
		if heal_amt > 0:
			t_token.spawn_floating_text("+%d" % heal_amt, Color(0.36, 0.96, 0.48, 1.0))


func _on_engine_battle_finished(result: CombatResult) -> void:
	_running = false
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

	_sync_all_ui(true)
	_show_outcome_overlay()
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
		var px: float = lerpf(0.06, 0.42, clampf(unit.formation_position.x, 0.0, 1.0)) * canvas_size.x
		var py: float = lerpf(0.14, 0.78, clampf(unit.formation_position.y, 0.0, 1.0)) * canvas_size.y
		token.position = Vector2(px - token.size.x * 0.5, py - token.size.y * 0.5)

	for token: BattleUnitToken in _enemy_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var px: float = lerpf(0.58, 0.94, clampf(unit.formation_position.x, 0.0, 1.0)) * canvas_size.x
		var py: float = lerpf(0.14, 0.78, clampf(unit.formation_position.y, 0.0, 1.0)) * canvas_size.y
		token.position = Vector2(px - token.size.x * 0.5, py - token.size.y * 0.5)


func _sync_all_ui(update_labels: bool) -> void:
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
		_retry_button.text = tr("BATTLE_RETRY")
		_next_stage_button.text = tr("BATTLE_NEXT_STAGE")
		_update_speed_button_text()
		_update_afk_button_text()
		_sync_action_button_text()
		if _outcome_overlay.visible and _last_result != null:
			_show_outcome_overlay()

	for token: BattleUnitToken in _hero_tokens:
		token.sync_from_unit()
	for token: BattleUnitToken in _enemy_tokens:
		token.sync_from_unit()

	_sync_boss_bar()
	_sync_party_bar()
	if _damage_meter != null:
		var h_list: Array[CombatUnit] = []
		var e_list: Array[CombatUnit] = []
		if _engine != null:
			h_list = _engine.heroes
			e_list = _engine.enemies
		_damage_meter.sync_from_units(h_list, e_list)


func _sync_boss_bar() -> void:
	var boss_unit: CombatUnit = null
	if _engine != null:
		for e_unit: CombatUnit in _engine.enemies:
			if e_unit != null and e_unit.is_boss:
				boss_unit = e_unit
				break

	if boss_unit == null:
		_boss_hp_container.visible = false
		return

	_boss_hp_container.visible = true
	_boss_name_label.text = boss_unit.display_name
	_boss_hp_bar.max_value = float(maxi(1, boss_unit.max_hp))
	_boss_hp_bar.value = float(maxi(0, boss_unit.current_hp))
	_boss_hp_label.text = "%d/%d" % [maxi(0, boss_unit.current_hp), boss_unit.max_hp]


func _sync_party_bar() -> void:
	if _party_bar == null or _engine == null:
		return
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit == null or h_unit.character == null:
			continue
		var card: PartyUnitCard = _party_bar.get_card_for_character(h_unit.character)
		if card == null:
			continue
		card.set_combat_vitals(h_unit.current_hp, h_unit.max_hp, h_unit.current_mana, h_unit.max_mana)
		card.set_status_effects(h_unit.get_status_ui_dicts())
		card.set_skill_slots(h_unit.get_skill_slot_dicts())


func _show_outcome_overlay() -> void:
	if not is_node_ready() or _last_result == null:
		return
	_outcome_overlay.visible = true
	if _last_result.outcome == CombatResult.Outcome.VICTORY:
		_outcome_title_label.text = tr("BATTLE_VICTORY")
		_outcome_title_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38, 1))
		var exp_txt: String = tr("WORLD_MAP_EXP_FMT") % _last_result.exp_awarded
		var aurum_txt: String = tr("WORLD_MAP_AURUM_FMT") % _last_result.aurum_awarded
		_outcome_details_label.text = "%s   |   %s" % [exp_txt, aurum_txt]
		var has_loot: bool = not _last_result.granted_stacks.is_empty()
		if has_loot:
			_outcome_loot_grid.set_dialog_service(_resolve_dialogs())
			_outcome_loot_grid.set_slot_alignment(FlowContainer.ALIGNMENT_CENTER)
			var grid_height: float = 176.0 if _last_result.granted_stacks.size() <= 4 else 332.0
			_outcome_loot_grid.set_grid_min_height(grid_height)
			_outcome_loot_grid.init(
				_last_result.granted_stacks,
				_last_result.granted_stacks.size(),
				tr("BATTLE_VIEW_LOOT"),
				null,
				false
			)
			_outcome_loot_grid.visible = true
		else:
			_clear_outcome_loot_grid()
		_next_stage_button.visible = not _get_next_stage_location().is_empty()
	else:
		_outcome_title_label.text = tr("BATTLE_DEFEAT")
		_outcome_title_label.add_theme_color_override("font_color", Color(0.95, 0.38, 0.38, 1))
		_outcome_details_label.text = ""
		_clear_outcome_loot_grid()
		_next_stage_button.visible = false


func _clear_outcome_loot_grid() -> void:
	_outcome_loot_grid.visible = false
	var empty_stacks: Array[ItemStack] = []
	_outcome_loot_grid.init(empty_stacks, 0)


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


func _sync_action_button_text() -> void:
	if _action_button == null:
		return
	if _engine != null and _engine.outcome != CombatResult.Outcome.ONGOING:
		_action_button.text = tr("BATTLE_RETRY")
	elif _running:
		_action_button.text = tr("BATTLE_PAUSE")
	elif _engine != null and _engine.turn_number > 0:
		_action_button.text = tr("BATTLE_RESUME")
	else:
		_action_button.text = tr("BATTLE_START")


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
