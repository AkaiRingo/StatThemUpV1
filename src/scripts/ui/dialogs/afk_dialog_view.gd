class_name AfkDialogView
extends PanelContainer

## Dialog displaying the player's current stage AFK rate, offline-banked AFK progress & cap,
## and one-tap Claim settlement with BattleOutcomeDialogView EXP + loot summary.

signal rewards_claimed(result: AfkClaimResult)

const BATTLE_OUTCOME_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")

@onready var _cap_badge_label: Label = %CapBadgeLabel
@onready var _target_stage_label: Label = %TargetStageLabel
@onready var _rate_label: Label = %RateLabel
@onready var _elapsed_progress_bar: ProgressBar = %ElapsedProgressBar
@onready var _timer_label: Label = %TimerLabel
@onready var _victories_ready_label: Label = %VictoriesReadyLabel
@onready var _pending_rewards_label: Label = %PendingRewardsLabel
@onready var _claim_button: Button = %ClaimButton

var _afk_state: AfkState = null
var _progress: WorldMapProgress = null
var _team: Team = null
var _inventory: Inventory = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _clock_override_utc: int = -1
var _last_claim_result: AfkClaimResult = null


func init(
	p_afk_state: AfkState = null,
	p_progress: WorldMapProgress = null,
	p_team: Team = null,
	p_inventory: Inventory = null,
	p_registry: ItemRegistry = null,
	p_dialogs: DialogService = null
) -> void:
	_disconnect_domain_signals()
	var gs: GameStateService = _resolve_game_state()
	_afk_state = p_afk_state if p_afk_state != null else (gs.get_afk_state() if gs != null else AfkState.new())
	_progress = p_progress if p_progress != null else (gs.get_world_map_progress() if gs != null else WorldMapProgress.new())
	_team = p_team if p_team != null else (gs.get_team() if gs != null else null)
	_inventory = p_inventory if p_inventory != null else (gs.get_inventory() if gs != null else null)
	_registry = p_registry if p_registry != null else _resolve_default_registry(gs)
	_dialogs_override = p_dialogs
	_connect_domain_signals()
	refresh()


func init_data(data: Variant) -> void:
	if data is AfkState:
		init(data as AfkState)
	elif data is Dictionary:
		var d: Dictionary = data as Dictionary
		init(
			d.get("afk_state", null) as AfkState,
			d.get("progress", null) as WorldMapProgress,
			d.get("team", null) as Team,
			d.get("inventory", null) as Inventory,
			d.get("registry", null) as ItemRegistry,
			d.get("dialogs", null) as DialogService
		)
	else:
		init()


func set_clock_override(now_utc: int) -> void:
	_clock_override_utc = now_utc
	refresh()


func get_afk_state() -> AfkState:
	return _afk_state


func get_last_claim_result() -> AfkClaimResult:
	return _last_claim_result


func refresh() -> void:
	if not is_node_ready():
		return
	if _afk_state == null:
		init()
		return

	_cap_badge_label.text = tr("AFK_CAP_FMT") % _afk_state.cap_hours
	var preview: Dictionary = AfkService.preview_rewards(_afk_state, _progress, _clock_override_utc)
	var has_cleared_stage: bool = bool(preview.get("has_cleared_stage", false))
	if not has_cleared_stage:
		_target_stage_label.text = tr("AFK_LOCKED_STAGE_LABEL")
		_rate_label.visible = false
		_elapsed_progress_bar.max_value = float(AfkState.SECONDS_PER_VICTORY)
		_elapsed_progress_bar.value = 0.0
		_timer_label.text = tr("AFK_LOCKED_HINT")
		_victories_ready_label.text = tr("AFK_VICTORIES_READY_FMT") % 0
		_pending_rewards_label.visible = false
		_pending_rewards_label.text = ""
		_claim_button.text = tr("AFK_CLAIM")
		_claim_button.disabled = true
		return
	_rate_label.visible = true
	var eff_map_id: String = str(preview.get("map_id", ""))
	var eff_stage: int = maxi(1, int(preview.get("stage_number", 1)))
	var map_def: MapDefinition = MapDefinition.get_by_id(eff_map_id) if not eff_map_id.is_empty() else null
	var map_name: String = map_def.get_localized_name() if map_def != null else eff_map_id
	var tier_str: String = str(map_def.tier) if map_def != null else "1"
	var stage_label: String = tr("WORLD_MAP_STAGE_FMT") % [tier_str, eff_stage]

	var elapsed_sec: int = int(preview.get("elapsed_seconds", 0))
	var stage_fmt: String = tr("AFK_TARGET_FMT") if elapsed_sec > 0 else tr("AFK_CURRENT_STAGE_FMT")
	_target_stage_label.text = stage_fmt % [map_name, stage_label]

	var exp_hr: int = int(preview.get("exp_per_hour", 0))
	var exp_pct: int = int(round(float(preview.get("exp_multiplier", 0.25)) * 100.0))
	var aurum_hr: int = int(preview.get("aurum_per_hour", 0))
	_rate_label.text = tr("AFK_RATE_SCALED_FMT") % [exp_hr, exp_pct, aurum_hr]

	var is_capped: bool = bool(preview.get("is_capped", false))
	var remainder_sec: int = int(preview.get("remainder_seconds", 0))
	var secs_to_next: int = int(preview.get("seconds_to_next_victory", AfkState.SECONDS_PER_VICTORY))
	_elapsed_progress_bar.max_value = float(AfkState.SECONDS_PER_VICTORY)
	_elapsed_progress_bar.value = float(AfkState.SECONDS_PER_VICTORY) if is_capped else float(remainder_sec)

	if is_capped:
		_timer_label.text = tr("AFK_CAPPED_TAG")
	elif elapsed_sec > 0:
		_timer_label.text = tr("AFK_BANKED_TIME_FMT") % [_format_duration_hms(elapsed_sec), _format_duration_hms(secs_to_next)]
	else:
		_timer_label.text = tr("AFK_OFFLINE_ONLY_HINT")

	var victories: int = int(preview.get("victories_ready", 0))
	_victories_ready_label.text = tr("AFK_VICTORIES_READY_FMT") % victories
	var pend_exp: int = int(preview.get("pending_exp", 0))
	var pend_aurum: int = int(preview.get("pending_aurum", 0))
	_pending_rewards_label.visible = (victories > 0)
	_pending_rewards_label.text = (
		"%s   |   %s" % [
			tr("WORLD_MAP_EXP_FMT") % pend_exp,
			tr("WORLD_MAP_AURUM_FMT") % pend_aurum,
		]
	) if victories > 0 else ""

	_claim_button.text = tr("AFK_CLAIM")
	_claim_button.disabled = (victories <= 0)


func _ready() -> void:
	ButtonFeedback.attach(_claim_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _claim_button.pressed.is_connected(_on_claim_button_pressed):
		_claim_button.pressed.connect(_on_claim_button_pressed)

	if _afk_state == null:
		init()
	else:
		refresh()


func _exit_tree() -> void:
	_disconnect_domain_signals()
	if _claim_button != null and is_instance_valid(_claim_button) and _claim_button.pressed.is_connected(_on_claim_button_pressed):
		_claim_button.pressed.disconnect(_on_claim_button_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()


func _connect_domain_signals() -> void:
	if _afk_state != null and not _afk_state.changed.is_connected(_on_state_changed):
		_afk_state.changed.connect(_on_state_changed)
	if _progress != null and not _progress.changed.is_connected(_on_state_changed):
		_progress.changed.connect(_on_state_changed)


func _disconnect_domain_signals() -> void:
	if _afk_state != null and _afk_state.changed.is_connected(_on_state_changed):
		_afk_state.changed.disconnect(_on_state_changed)
	if _progress != null and _progress.changed.is_connected(_on_state_changed):
		_progress.changed.disconnect(_on_state_changed)


func _on_state_changed() -> void:
	refresh()


func _on_claim_button_pressed() -> void:
	if _afk_state == null:
		return
	var snapshots: Array[Dictionary] = []
	if _team != null:
		for member: Member in _team.active_members:
			if member == null or member.character == null:
				continue
			var ch: Character = member.character
			var lvl_before: int = ch.progression.level if ch.progression != null else 1
			var exp_before: int = ch.progression.experience if ch.progression != null else 0
			snapshots.append({
				"character": ch,
				"level_before": lvl_before,
				"exp_before": exp_before,
			})

	var res: AfkClaimResult = AfkService.claim_rewards(
		_afk_state,
		_team,
		_inventory,
		_registry,
		_clock_override_utc,
		null,
		_progress
	)
	_last_claim_result = res

	var participants: Array[Dictionary] = []
	for snap: Dictionary in snapshots:
		var ch: Character = snap["character"] as Character
		var lvl_before: int = int(snap["level_before"])
		var exp_before: int = int(snap["exp_before"])
		var lvl_after: int = ch.progression.level if ch.progression != null else lvl_before
		var exp_after: int = ch.progression.experience if ch.progression != null else exp_before
		var exp_gained: int = maxi(0, exp_after - exp_before) if res.victories_claimed > 0 else 0
		participants.append({
			"character": ch,
			"level_before": lvl_before,
			"level_after": lvl_after,
			"exp_before": exp_before,
			"exp_after": exp_after,
			"exp_gained": exp_gained,
		})

	refresh()
	rewards_claimed.emit(res)

	if res.victories_claimed > 0:
		var toasts_svc: ToastService = _resolve_toasts()
		if toasts_svc != null:
			toasts_svc.show_success(tr("AFK_CLAIMED_TOAST_FMT") % [res.victories_claimed, res.exp_awarded, res.aurum_awarded])
		var dialogs_svc: DialogService = _resolve_dialogs()
		if dialogs_svc != null:
			var current_dlg: DialogView = dialogs_svc.get_current_dialog()
			if current_dlg != null and current_dlg.get_content_container().is_ancestor_of(self):
				dialogs_svc.close_current()
			var outcome_view: BattleOutcomeDialogView = BATTLE_OUTCOME_DIALOG_SCENE.instantiate() as BattleOutcomeDialogView
			outcome_view.init_afk_claim(res, participants, dialogs_svc)
			dialogs_svc.open(outcome_view, true)


func _format_duration_hms(total_seconds: int) -> String:
	var sec: int = maxi(0, total_seconds)
	var hours: int = int(sec / 3600)
	var mins: int = int((sec % 3600) / 60)
	var rem_s: int = sec % 60
	return "%02d:%02d:%02d" % [hours, mins, rem_s]


func _resolve_game_state() -> GameStateService:
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _resolve_default_registry(gs: GameStateService) -> ItemRegistry:
	if gs != null and gs.get_registry() != null:
		return gs.get_registry()
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance


func _resolve_toasts() -> ToastService:
	if is_inside_tree():
		var node: ToastService = get_node_or_null("/root/Toasts") as ToastService
		if node != null:
			return node
	return ToastService.instance
