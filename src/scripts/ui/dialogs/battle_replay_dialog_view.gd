class_name BattleReplayDialogView
extends PanelContainer

## Full-screen read-only replay modal sharing BattleArenaView and CombatDamageMeterView.
## Supports Play/Pause, 0.5x–4x speed, ±1 turn stepping, O(1) timeline scrubbing,
## clickable log-to-event jumping, and live Hero/Enemy breakdown drilldowns.

const HERO_BREAKDOWN_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/hero_combat_breakdown_dialog_view.tscn")
const CHARACTER_DETAIL_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const ENEMY_DETAIL_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/enemy_detail_view.tscn")
const SKILL_DETAIL_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")
const SPEED_OPTIONS: Array[float] = [0.5, 1.0, 1.5, 2.0, 4.0]
const POST_EVENT_DELAY_SEC: float = 0.45

@onready var _replay_badge_label: Label = %ReplayBadgeLabel
@onready var _match_title_label: Label = %MatchTitleLabel
@onready var _progress_label: Label = %ProgressLabel
@onready var _error_label: Label = %ErrorLabel
@onready var _body_vbox: VBoxContainer = %BodyVBox
@onready var _arena: BattleArenaView = %ReplayArena
@onready var _timeline_slider: HSlider = %TimelineSlider
@onready var _restart_button: Button = %RestartButton
@onready var _prev_turn_button: Button = %PrevTurnButton
@onready var _play_pause_button: Button = %PlayPauseButton
@onready var _next_turn_button: Button = %NextTurnButton
@onready var _speed_button: Button = %SpeedButton
@onready var _party_bar: PartyBarView = %ReplayPartyBar
@onready var _log_panel: CombatLogPanelView = %ReplayLogPanel
@onready var _damage_meter: CombatDamageMeterView = %ReplayDamageMeter

var _player: CombatReplayPlayer = CombatReplayPlayer.new()
var _record: CombatReplayRecord = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _game_state_override: GameStateService = null
var _playing: bool = false
var _step_target_cursor: int = -1
var _speed_index: int = 1
var _post_event_cooldown: float = 0.0
var _syncing_slider: bool = false
var _slider_dragging: bool = false
var _loaded_ok: bool = false


func init(
	record: CombatReplayRecord,
	registry: ItemRegistry = null,
	dialogs_svc: DialogService = null
) -> void:
	_record = record
	_registry = registry
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc
	_apply_record()


func init_data(data: Variant) -> void:
	if data is CombatReplayRecord:
		init(data as CombatReplayRecord, null, null)
	elif data is Dictionary:
		var d: Dictionary = data as Dictionary
		init(
			d.get("record", null) as CombatReplayRecord,
			d.get("registry", null) as ItemRegistry,
			d.get("dialogs", null) as DialogService
		)
	else:
		init(null, null, null)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _party_bar != null:
		_party_bar.set_dialog_service(service)


func get_player() -> CombatReplayPlayer:
	return _player


func get_arena() -> BattleArenaView:
	return _arena


func get_party_bar() -> PartyBarView:
	return _party_bar


func get_log_panel() -> CombatLogPanelView:
	return _log_panel


func get_damage_meter() -> CombatDamageMeterView:
	return _damage_meter


func is_playing() -> bool:
	return _playing


func get_speed_multiplier() -> float:
	return SPEED_OPTIONS[_speed_index]


func set_playing(enabled: bool) -> void:
	_step_target_cursor = -1
	if not _loaded_ok:
		_playing = false
		_update_transport_ui()
		return
	if enabled and _player.is_at_end():
		_seek_to_event(-1)
	_playing = enabled
	if _playing:
		_post_event_cooldown = 0.08
	_update_transport_ui()


func _ready() -> void:
	_connect_player_signals()
	ButtonFeedback.attach(_restart_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_prev_turn_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_play_pause_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_next_turn_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_speed_button, "ui_click", HapticsService.Preset.TAP)

	if not _restart_button.pressed.is_connected(_on_restart_pressed):
		_restart_button.pressed.connect(_on_restart_pressed)
	if not _prev_turn_button.pressed.is_connected(_on_prev_turn_pressed):
		_prev_turn_button.pressed.connect(_on_prev_turn_pressed)
	if not _play_pause_button.pressed.is_connected(_on_play_pause_pressed):
		_play_pause_button.pressed.connect(_on_play_pause_pressed)
	if not _next_turn_button.pressed.is_connected(_on_next_turn_pressed):
		_next_turn_button.pressed.connect(_on_next_turn_pressed)
	if not _speed_button.pressed.is_connected(_on_speed_pressed):
		_speed_button.pressed.connect(_on_speed_pressed)
	if _party_bar != null:
		_party_bar.set_game_state(null)
		_party_bar.set_has_combat_status_provider(true)
		_party_bar.set_dialog_service(_resolve_dialogs())
		if not _party_bar.character_selected.is_connected(_on_party_card_character_selected):
			_party_bar.character_selected.connect(_on_party_card_character_selected)
		if not _party_bar.skill_info_requested.is_connected(_on_party_card_skill_info_requested):
			_party_bar.skill_info_requested.connect(_on_party_card_skill_info_requested)
	if not _timeline_slider.value_changed.is_connected(_on_slider_value_changed):
		_timeline_slider.value_changed.connect(_on_slider_value_changed)
	if not _timeline_slider.drag_started.is_connected(_on_slider_drag_started):
		_timeline_slider.drag_started.connect(_on_slider_drag_started)
	if not _timeline_slider.drag_ended.is_connected(_on_slider_drag_ended):
		_timeline_slider.drag_ended.connect(_on_slider_drag_ended)
	if _log_panel != null:
		_log_panel.set_logs_clickable(true)
		if not _log_panel.log_row_pressed.is_connected(_on_log_row_pressed):
			_log_panel.log_row_pressed.connect(_on_log_row_pressed)
	if _damage_meter != null:
		_damage_meter.set_history_tab_visible(false)
		if not _damage_meter.hero_row_pressed.is_connected(_on_meter_hero_pressed):
			_damage_meter.hero_row_pressed.connect(_on_meter_hero_pressed)
		if not _damage_meter.enemy_row_pressed.is_connected(_on_meter_enemy_pressed):
			_damage_meter.enemy_row_pressed.connect(_on_meter_enemy_pressed)

	_apply_record()


func _exit_tree() -> void:
	_playing = false
	_step_target_cursor = -1
	_disconnect_player_signals()
	if _restart_button != null and is_instance_valid(_restart_button) and _restart_button.pressed.is_connected(_on_restart_pressed):
		_restart_button.pressed.disconnect(_on_restart_pressed)
	if _prev_turn_button != null and is_instance_valid(_prev_turn_button) and _prev_turn_button.pressed.is_connected(_on_prev_turn_pressed):
		_prev_turn_button.pressed.disconnect(_on_prev_turn_pressed)
	if _play_pause_button != null and is_instance_valid(_play_pause_button) and _play_pause_button.pressed.is_connected(_on_play_pause_pressed):
		_play_pause_button.pressed.disconnect(_on_play_pause_pressed)
	if _next_turn_button != null and is_instance_valid(_next_turn_button) and _next_turn_button.pressed.is_connected(_on_next_turn_pressed):
		_next_turn_button.pressed.disconnect(_on_next_turn_pressed)
	if _speed_button != null and is_instance_valid(_speed_button) and _speed_button.pressed.is_connected(_on_speed_pressed):
		_speed_button.pressed.disconnect(_on_speed_pressed)
	if _party_bar != null and is_instance_valid(_party_bar):
		if _party_bar.character_selected.is_connected(_on_party_card_character_selected):
			_party_bar.character_selected.disconnect(_on_party_card_character_selected)
		if _party_bar.skill_info_requested.is_connected(_on_party_card_skill_info_requested):
			_party_bar.skill_info_requested.disconnect(_on_party_card_skill_info_requested)
	if _timeline_slider != null and is_instance_valid(_timeline_slider):
		if _timeline_slider.value_changed.is_connected(_on_slider_value_changed):
			_timeline_slider.value_changed.disconnect(_on_slider_value_changed)
		if _timeline_slider.drag_started.is_connected(_on_slider_drag_started):
			_timeline_slider.drag_started.disconnect(_on_slider_drag_started)
		if _timeline_slider.drag_ended.is_connected(_on_slider_drag_ended):
			_timeline_slider.drag_ended.disconnect(_on_slider_drag_ended)
	if _log_panel != null and is_instance_valid(_log_panel):
		if _log_panel.log_row_pressed.is_connected(_on_log_row_pressed):
			_log_panel.log_row_pressed.disconnect(_on_log_row_pressed)
	if _damage_meter != null and is_instance_valid(_damage_meter):
		if _damage_meter.hero_row_pressed.is_connected(_on_meter_hero_pressed):
			_damage_meter.hero_row_pressed.disconnect(_on_meter_hero_pressed)
		if _damage_meter.enemy_row_pressed.is_connected(_on_meter_enemy_pressed):
			_damage_meter.enemy_row_pressed.disconnect(_on_meter_enemy_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_header_ui()
		_update_transport_ui()
		_rebuild_full_log()


func _process(delta: float) -> void:
	if not _loaded_ok:
		return
	var speed_mult: float = get_speed_multiplier()
	if _arena != null and _arena.tick(delta, speed_mult):
		_sync_visuals(false)
		_post_event_cooldown = maxf(_post_event_cooldown, 0.12)

	var has_more_step_events: bool = (_step_target_cursor >= 0 and _player.cursor < _step_target_cursor)
	if _step_target_cursor >= 0 and not has_more_step_events and (_arena == null or not _arena.is_action_in_progress()):
		_step_target_cursor = -1

	if (not _playing and not has_more_step_events) or _slider_dragging:
		return
	if _arena != null and _arena.is_action_in_progress():
		return
	if _player.is_at_end():
		_step_target_cursor = -1
		if _playing:
			set_playing(false)
		return

	_post_event_cooldown -= delta * speed_mult
	if _post_event_cooldown > 0.0:
		return
	_post_event_cooldown = 0.0
	_player.step_next_event(true)


func _apply_record() -> void:
	if not is_node_ready():
		return
	_playing = false
	_step_target_cursor = -1
	_loaded_ok = _player.load_record(_record, _registry)
	_replay_badge_label.text = tr("BATTLE_REPLAY_BADGE")
	if not _loaded_ok:
		_error_label.text = tr("BATTLE_REPLAY_UNSUPPORTED")
		_error_label.visible = true
		_body_vbox.visible = false
		_match_title_label.text = ""
		_progress_label.text = ""
		if _party_bar != null:
			_party_bar.set_team(null)
		return

	_error_label.visible = false
	_body_vbox.visible = true

	var map_def: MapDefinition = MapDefinition.get_by_id(_record.map_id)
	if _arena != null:
		_arena.clear_combat_visuals()
		_arena.release_all_floating_numbers()
		_arena.reset_floating_jitter()
		_arena.sync_backdrop(map_def)
		_arena.rebuild_tokens(_player.heroes, _player.enemies)

	_syncing_slider = true
	_timeline_slider.min_value = -1.0
	_timeline_slider.max_value = float(maxi(0, _player.get_event_count() - 1))
	_timeline_slider.value = float(_player.cursor)
	_syncing_slider = false

	_bind_party_bar()
	_set_active_turn_actor("")
	_rebuild_full_log()
	_update_header_ui()
	_update_transport_ui()
	_sync_visuals(true)


func _connect_player_signals() -> void:
	if not _player.state_changed.is_connected(_on_player_state_changed):
		_player.state_changed.connect(_on_player_state_changed)
	if not _player.action_resolved.is_connected(_on_player_action_resolved):
		_player.action_resolved.connect(_on_player_action_resolved)
	if not _player.cursor_changed.is_connected(_on_player_cursor_changed):
		_player.cursor_changed.connect(_on_player_cursor_changed)
	if not _player.playback_finished.is_connected(_on_player_finished):
		_player.playback_finished.connect(_on_player_finished)


func _disconnect_player_signals() -> void:
	if _player.state_changed.is_connected(_on_player_state_changed):
		_player.state_changed.disconnect(_on_player_state_changed)
	if _player.action_resolved.is_connected(_on_player_action_resolved):
		_player.action_resolved.disconnect(_on_player_action_resolved)
	if _player.cursor_changed.is_connected(_on_player_cursor_changed):
		_player.cursor_changed.disconnect(_on_player_cursor_changed)
	if _player.playback_finished.is_connected(_on_player_finished):
		_player.playback_finished.disconnect(_on_player_finished)


func _on_player_state_changed() -> void:
	if _arena != null and _arena.is_state_sync_deferred():
		_sync_actor_cast_ui()
		return
	_sync_visuals(false)


func _on_player_action_resolved(event: CombatActionEvent) -> void:
	if event == null or _arena == null:
		return
	if event.kind == CombatActionEvent.Kind.BATTLE_ENDED:
		return
	if event.kind != CombatActionEvent.Kind.PASSIVE_TRIGGER:
		_set_active_turn_actor(event.actor_uid)
	var is_attack_or_skill: bool = (
		event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		or event.kind == CombatActionEvent.Kind.SKILL_CAST
	)
	var is_active_playback: bool = _playing or _step_target_cursor >= 0
	_arena.play_action_event(
		event,
		get_speed_multiplier(),
		is_active_playback and is_attack_or_skill,
		func() -> void: _sync_visuals(false),
		_sync_actor_cast_ui
	)
	if is_active_playback:
		_post_event_cooldown = maxf(_post_event_cooldown, 0.28 if not is_attack_or_skill else POST_EVENT_DELAY_SEC)


func _on_player_cursor_changed(event_index: int, _total_events: int, _turn_number: int, _total_turns: int) -> void:
	_syncing_slider = true
	_timeline_slider.value = float(event_index)
	_syncing_slider = false
	_update_header_ui()
	_update_transport_ui()
	if _log_panel != null:
		_log_panel.highlight_log_event(event_index)


func _on_player_finished() -> void:
	_playing = false
	_step_target_cursor = -1
	_set_active_turn_actor("")
	_update_transport_ui()


func _seek_to_event(target_index: int) -> void:
	set_playing(false)
	_step_target_cursor = -1
	if _arena != null:
		_arena.clear_combat_visuals()
		_arena.release_all_floating_numbers()
	_player.seek_to_event(target_index)
	if target_index < 0:
		_set_active_turn_actor("")
	_sync_visuals(true)


func _set_active_turn_actor(actor_uid: String) -> void:
	if _arena != null:
		_arena.set_active_actor_uid(actor_uid)
	if _party_bar != null and is_instance_valid(_party_bar):
		var actor_char: Character = null
		if not actor_uid.is_empty():
			var actor_unit: CombatUnit = _player.get_unit_by_uid(actor_uid)
			if actor_unit != null and actor_unit.is_hero:
				actor_char = actor_unit.character
		_party_bar.set_active_character(actor_char)


func _sync_visuals(immediate_bars: bool) -> void:
	if _arena != null:
		_arena.sync_tokens(get_speed_multiplier(), immediate_bars)
	if _damage_meter != null:
		_damage_meter.sync_from_units(_player.heroes, _player.enemies, _player.elapsed_seconds)
	_sync_party_bar(immediate_bars)


func _bind_party_bar() -> void:
	if _party_bar == null:
		return
	var replay_members: Array[Member] = []
	for h_unit: CombatUnit in _player.heroes:
		if h_unit != null and h_unit.character != null:
			replay_members.append(Member.new(h_unit.character, true, h_unit.slot_index))
	var replay_team: Team = Team.new(replay_members, "replay_party_bar")
	_party_bar.set_game_state(null)
	_party_bar.set_has_combat_status_provider(true)
	_party_bar.set_dialog_service(_resolve_dialogs())
	_party_bar.set_team(replay_team)


func _sync_party_bar(immediate: bool = false) -> void:
	if _party_bar == null:
		return
	for h_unit: CombatUnit in _player.heroes:
		if h_unit == null or h_unit.character == null:
			continue
		var card: PartyUnitCard = _party_bar.get_card_for_character(h_unit.character)
		if card == null:
			continue
		card.set_combat_vitals(h_unit.current_hp, h_unit.max_hp, h_unit.current_mana, h_unit.max_mana, immediate, h_unit.get_total_shield())
		card.set_action_gauge(h_unit.action_gauge, CombatEngine.ACTION_GAUGE_THRESHOLD)
		card.set_status_effects(h_unit.get_status_ui_dicts())
		card.set_skill_slots(h_unit.get_skill_slot_dicts())


func _sync_actor_cast_ui() -> void:
	if _party_bar == null:
		return
	for h_unit: CombatUnit in _player.heroes:
		if h_unit == null or h_unit.character == null:
			continue
		var card: PartyUnitCard = _party_bar.get_card_for_character(h_unit.character)
		if card == null:
			continue
		card.set_mana(h_unit.current_mana, h_unit.max_mana)
		card.set_action_gauge(h_unit.action_gauge, CombatEngine.ACTION_GAUGE_THRESHOLD)
		card.set_skill_slots(h_unit.get_skill_slot_dicts())


func _rebuild_full_log() -> void:
	if _log_panel == null:
		return
	_log_panel.clear_logs(tr("BATTLE_READY_HINT"))
	var unit_names_by_uid: Dictionary = {}
	for h_unit: CombatUnit in _player.heroes:
		if h_unit != null and not h_unit.uid.is_empty():
			unit_names_by_uid[h_unit.uid] = h_unit.get_battle_log_name()
	for e_unit: CombatUnit in _player.enemies:
		if e_unit != null and not e_unit.uid.is_empty():
			unit_names_by_uid[e_unit.uid] = e_unit.get_battle_log_name()
	var events: Array[CombatActionEvent] = _player.get_all_events()
	for i: int in range(events.size()):
		var ev: CombatActionEvent = events[i]
		if ev == null:
			continue
		var text: String = CombatLogFormatter.format_event_summary(ev, unit_names_by_uid)
		if text.is_empty():
			continue
		var col: Color = CombatLogFormatter.get_event_color(ev)
		var icon: Texture2D = CombatLogFormatter.get_event_icon(ev)
		_log_panel.append_log_entry(text, col, ev.turn_number, icon, i)
	_log_panel.highlight_log_event(_player.cursor)


func _update_header_ui() -> void:
	if not is_node_ready() or _record == null:
		return
	_replay_badge_label.text = tr("BATTLE_REPLAY_BADGE")
	var title: String = ""
	if _record.battle_mode == CombatReplayRecord.MODE_PVE_STAGE and not _record.map_id.is_empty():
		var map_def: MapDefinition = MapDefinition.get_by_id(_record.map_id)
		if map_def != null:
			var stage_str: String = PrestigeScaling.format_stage_label(map_def.tier, _record.stage_number, _record.prestige_level)
			if _record.is_boss_stage:
				stage_str += " [%s]" % tr("WORLD_MAP_BOSS_BADGE")
			title = "%s · %s" % [map_def.get_localized_name(), stage_str]
	if title.is_empty():
		if not _record.side_a_label.is_empty() and not _record.side_b_label.is_empty():
			title = "%s vs %s" % [_record.side_a_label, _record.side_b_label]
		else:
			title = _record.replay_id
	_match_title_label.text = title

	var cur_s: int = maxi(0, int(round(_player.elapsed_seconds)))
	var tot_s: int = maxi(0, int(round(_record.elapsed_seconds)))
	var cur_time: String = "%02d:%02d" % [int(cur_s / 60), cur_s % 60]
	var tot_time: String = "%02d:%02d" % [int(tot_s / 60), tot_s % 60]
	var turn_part: String = tr("BATTLE_REPLAY_TURN_FMT") % [_player.turn_number, _player.get_total_turns()]
	_progress_label.text = "%s / %s · %s" % [cur_time, tot_time, turn_part]


func _update_transport_ui() -> void:
	if not is_node_ready():
		return
	_play_pause_button.text = tr("BATTLE_REPLAY_PAUSE") if _playing else tr("BATTLE_REPLAY_PLAY")
	var mult: float = get_speed_multiplier()
	var label_num: String = str(int(round(mult))) if is_equal_approx(mult, round(mult)) else ("%.1f" % mult)
	_speed_button.text = tr("BATTLE_SPEED_FMT") % label_num
	_prev_turn_button.disabled = (not _loaded_ok or _player.cursor < 0)
	_restart_button.disabled = (not _loaded_ok or _player.cursor < 0)
	_next_turn_button.disabled = (not _loaded_ok or _player.is_at_end())


func _on_restart_pressed() -> void:
	_seek_to_event(-1)


func _on_prev_turn_pressed() -> void:
	set_playing(false)
	_step_target_cursor = -1
	if _arena != null:
		_arena.clear_combat_visuals()
		_arena.release_all_floating_numbers()
	_player.step_backward_turn()
	_sync_visuals(true)


func _on_play_pause_pressed() -> void:
	set_playing(not _playing)


func _on_next_turn_pressed() -> void:
	if not _loaded_ok or _player.is_at_end():
		return
	_playing = false
	if _step_target_cursor >= 0 or (_arena != null and _arena.is_action_in_progress()):
		if _step_target_cursor >= 0 and _player.cursor < _step_target_cursor:
			_player.seek_to_event(_step_target_cursor)
		_step_target_cursor = -1
		if _arena != null:
			_arena.clear_combat_visuals()
			_arena.release_all_floating_numbers()
		_sync_visuals(true)

	var next_end_idx: int = _player.get_next_turn_end_index()
	if next_end_idx <= _player.cursor:
		_update_transport_ui()
		return
	_step_target_cursor = next_end_idx
	_post_event_cooldown = 0.0
	_update_transport_ui()
	_player.step_next_event(true)


func _on_speed_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	_update_transport_ui()
	if _arena != null:
		_arena.propagate_speed_multiplier(get_speed_multiplier())


func set_game_state(gs: GameStateService) -> void:
	_game_state_override = gs


func _on_party_card_character_selected(character: Character) -> void:
	if character == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var matched_unit: CombatUnit = null
	for h_unit: CombatUnit in _player.heroes:
		if h_unit != null and h_unit.character == character:
			matched_unit = h_unit
			break
	var target_char: Character = _resolve_character_for_detail(matched_unit, character)
	if target_char == null:
		return
	var gs: GameStateService = _resolve_game_state()
	var is_live_char: bool = (target_char != character)
	var inv: Inventory = gs.get_inventory() if (is_live_char and gs != null) else null
	var toasts_svc: ToastService = get_node_or_null("/root/Toasts") as ToastService if is_inside_tree() else ToastService.instance
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_DIALOG_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(dialogs_svc, inv, toasts_svc if is_live_char else null)
	if gs != null and is_live_char:
		detail_view.set_world_progress(gs.get_world_map_progress())
	detail_view.init(target_char)
	dialogs_svc.open(detail_view, false)


func _resolve_character_for_detail(h_unit: CombatUnit, fallback_char: Character) -> Character:
	if _record != null and _record.battle_mode == CombatReplayRecord.MODE_PVE_STAGE and h_unit != null:
		var gs: GameStateService = _resolve_game_state()
		var team_obj: Team = gs.get_team() if gs != null else null
		if team_obj != null:
			for member: Member in team_obj.members:
				if member != null and member.character != null and member.character.id == h_unit.uid:
					return member.character
	return fallback_char


func _resolve_game_state() -> GameStateService:
	if _game_state_override != null:
		return _game_state_override
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _on_party_card_skill_info_requested(_character: Character, skill: SkillDefinition, _slot_index: int) -> void:
	if skill == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var skill_view: SkillDetailView = SKILL_DETAIL_DIALOG_SCENE.instantiate() as SkillDetailView
	skill_view.set_dialog_service(dialogs_svc)
	skill_view.init(skill, null)
	dialogs_svc.open(skill_view, false)


func _on_slider_drag_started() -> void:
	_slider_dragging = true
	set_playing(false)


func _on_slider_drag_ended(_value_changed: bool) -> void:
	_slider_dragging = false
	_seek_to_event(int(round(_timeline_slider.value)))


func _on_slider_value_changed(new_val: float) -> void:
	if _syncing_slider or not _loaded_ok:
		return
	if _slider_dragging:
		return
	_seek_to_event(int(round(new_val)))


func _on_log_row_pressed(event_index: int) -> void:
	_seek_to_event(event_index)


func _on_meter_hero_pressed(unit: CombatUnit) -> void:
	if unit == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var per_sec: bool = _damage_meter.is_per_second_enabled() if _damage_meter != null else false
	var breakdown_view: HeroCombatBreakdownDialogView = HERO_BREAKDOWN_DIALOG_SCENE.instantiate() as HeroCombatBreakdownDialogView
	breakdown_view.init(unit, _player.elapsed_seconds, per_sec)
	dialogs_svc.open(breakdown_view, false)


func _on_meter_enemy_pressed(unit: CombatUnit) -> void:
	if unit == null or not is_node_ready():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var map_tier: int = 1
	var stage_num: int = 1
	var prestige_lvl: int = 0
	if _record != null:
		var map_def: MapDefinition = MapDefinition.get_by_id(_record.map_id)
		map_tier = map_def.tier if map_def != null else 1
		stage_num = _record.stage_number
		prestige_lvl = _record.prestige_level
	var enemy_view: EnemyDetailView = ENEMY_DETAIL_DIALOG_SCENE.instantiate() as EnemyDetailView
	enemy_view.set_dialog_service(dialogs_svc)
	enemy_view.init(unit, map_tier, stage_num, dialogs_svc, prestige_lvl)
	dialogs_svc.open(enemy_view, false)


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance
