class_name AfkDialogView
extends PanelContainer

## Dialog displaying active AFK target stage, UTC timer & extendable cap, pending victories,
## and one-tap Claim / Highest-Cleared-Stage targeting with RewardView loot preview.

signal rewards_claimed(result: AfkClaimResult)
signal target_changed(map_id: String, stage_number: int)

const REWARD_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/reward_view.tscn")

@onready var _cap_badge_label: Label = %CapBadgeLabel
@onready var _target_stage_label: Label = %TargetStageLabel
@onready var _rate_label: Label = %RateLabel
@onready var _elapsed_progress_bar: ProgressBar = %ElapsedProgressBar
@onready var _timer_label: Label = %TimerLabel
@onready var _victories_ready_label: Label = %VictoriesReadyLabel
@onready var _pending_rewards_label: Label = %PendingRewardsLabel
@onready var _set_highest_button: Button = %SetHighestButton
@onready var _claim_button: Button = %ClaimButton

var _afk_state: AfkState = null
var _progress: WorldMapProgress = null
var _team: Team = null
var _inventory: Inventory = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _clock_override_utc: int = -1
var _last_claim_result: AfkClaimResult = null
var _tick_accum: float = 0.0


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
	var preview: Dictionary = AfkService.preview_rewards(_afk_state, _clock_override_utc)
	var active: bool = bool(preview.get("is_active", false))

	var highest: Dictionary = AfkService.find_highest_cleared_stage(_progress)
	_set_highest_button.disabled = highest.is_empty()
	_set_highest_button.text = tr("AFK_SET_HIGHEST_CLEARED")
	_claim_button.text = tr("AFK_CLAIM")

	if not active:
		_target_stage_label.text = tr("AFK_NO_TARGET")
		_rate_label.text = tr("AFK_NO_CLEARED_STAGE") if highest.is_empty() else (tr("AFK_RATE_FMT") % [0, 0])
		_elapsed_progress_bar.max_value = float(AfkState.SECONDS_PER_VICTORY)
		_elapsed_progress_bar.value = 0.0
		_timer_label.text = ""
		_victories_ready_label.text = tr("AFK_VICTORIES_READY_FMT") % 0
		_pending_rewards_label.text = ""
		_claim_button.disabled = true
		return

	var map_def: MapDefinition = MapDefinition.get_by_id(_afk_state.target_map_id)
	var map_name: String = map_def.get_localized_name() if map_def != null else _afk_state.target_map_id
	var tier_str: String = str(map_def.tier) if map_def != null else "1"
	var stage_label: String = tr("WORLD_MAP_STAGE_FMT") % [tier_str, _afk_state.target_stage]
	_target_stage_label.text = tr("AFK_TARGET_FMT") % [map_name, stage_label]

	var exp_hr: int = int(preview.get("exp_per_hour", 0))
	var aurum_hr: int = int(preview.get("aurum_per_hour", 0))
	_rate_label.text = tr("AFK_RATE_FMT") % [exp_hr, aurum_hr]

	var is_capped: bool = bool(preview.get("is_capped", false))
	var remainder_sec: int = int(preview.get("remainder_seconds", 0))
	var secs_to_next: int = int(preview.get("seconds_to_next_victory", 0))
	_elapsed_progress_bar.max_value = float(AfkState.SECONDS_PER_VICTORY)
	_elapsed_progress_bar.value = float(AfkState.SECONDS_PER_VICTORY) if is_capped else float(remainder_sec)
	if is_capped:
		_timer_label.text = tr("AFK_CAPPED_TAG")
	else:
		_timer_label.text = tr("AFK_NEXT_IN_FMT") % _format_duration_hms(secs_to_next)

	var victories: int = int(preview.get("victories_ready", 0))
	_victories_ready_label.text = tr("AFK_VICTORIES_READY_FMT") % victories
	var pend_exp: int = int(preview.get("pending_exp", 0))
	var pend_aurum: int = int(preview.get("pending_aurum", 0))
	_pending_rewards_label.text = "%s   |   %s" % [
		tr("WORLD_MAP_EXP_FMT") % pend_exp,
		tr("WORLD_MAP_AURUM_FMT") % pend_aurum,
	]
	_claim_button.disabled = (victories <= 0)


func _ready() -> void:
	ButtonFeedback.attach(_set_highest_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_claim_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _set_highest_button.pressed.is_connected(_on_set_highest_button_pressed):
		_set_highest_button.pressed.connect(_on_set_highest_button_pressed)
	if not _claim_button.pressed.is_connected(_on_claim_button_pressed):
		_claim_button.pressed.connect(_on_claim_button_pressed)

	if _afk_state == null:
		init()
	else:
		refresh()


func _exit_tree() -> void:
	_disconnect_domain_signals()
	if _set_highest_button != null and is_instance_valid(_set_highest_button) and _set_highest_button.pressed.is_connected(_on_set_highest_button_pressed):
		_set_highest_button.pressed.disconnect(_on_set_highest_button_pressed)
	if _claim_button != null and is_instance_valid(_claim_button) and _claim_button.pressed.is_connected(_on_claim_button_pressed):
		_claim_button.pressed.disconnect(_on_claim_button_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()


func _process(delta: float) -> void:
	if _clock_override_utc >= 0 or _afk_state == null or not _afk_state.is_active:
		return
	_tick_accum += delta
	if _tick_accum < 1.0:
		return
	_tick_accum = 0.0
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


func _on_set_highest_button_pressed() -> void:
	var highest: Dictionary = AfkService.find_highest_cleared_stage(_progress)
	if highest.is_empty():
		return
	var map_id: String = str(highest["map_id"])
	var stage_num: int = int(highest["stage_number"])
	var switch_res: Dictionary = AfkService.switch_target_with_auto_claim(
		_afk_state,
		map_id,
		stage_num,
		_progress,
		_team,
		_inventory,
		_registry,
		_clock_override_utc
	)
	if bool(switch_res.get("ok", false)):
		target_changed.emit(map_id, stage_num)
		var toasts_svc: ToastService = _resolve_toasts()
		if toasts_svc != null:
			var m_def: MapDefinition = MapDefinition.get_by_id(map_id)
			var st_txt: String = tr("WORLD_MAP_STAGE_FMT") % [str(m_def.tier if m_def != null else 1), stage_num]
			toasts_svc.show_message(tr("AFK_TARGET_SET_TOAST_FMT") % st_txt)
		refresh()


func _on_claim_button_pressed() -> void:
	if _afk_state == null:
		return
	var res: AfkClaimResult = AfkService.claim_rewards(
		_afk_state,
		_team,
		_inventory,
		_registry,
		_clock_override_utc
	)
	_last_claim_result = res
	refresh()
	rewards_claimed.emit(res)

	if res.victories_claimed > 0:
		var toasts_svc: ToastService = _resolve_toasts()
		if toasts_svc != null:
			toasts_svc.show_success(tr("AFK_CLAIMED_TOAST_FMT") % [res.victories_claimed, res.exp_awarded, res.aurum_awarded])
		var dialogs_svc: DialogService = _resolve_dialogs()
		if dialogs_svc != null and not res.granted_stacks.is_empty():
			var reward_view: RewardView = REWARD_VIEW_SCENE.instantiate() as RewardView
			reward_view.set_dialog_service(dialogs_svc)
			reward_view.init(res.granted_stacks)
			dialogs_svc.open(reward_view, true)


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
