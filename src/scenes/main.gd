extends Control

## Starter main scene demonstrating mobile template services: SafeAreaContainer,
## DialogService (Example/Confirm/Settings), ToastService, Haptics, ButtonFeedback,
## SceneRouter, and pixelfx VFX playback.

const EXAMPLE_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/example_dialog_view.tscn")
const AFK_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/afk_dialog_view.tscn")
const DEMO_TRANSITION_SCENE_PATH: String = "res://scenes/demo_transition.tscn"
const VFX_PREVIEW_SCALE: Vector2 = Vector2(4.0, 4.0)

@onready var _vfx_stage: Node2D = %VfxStage
@onready var _open_dialog_button: Button = %OpenDialogButton
@onready var _confirm_demo_button: Button = %ConfirmDemoButton
@onready var _toast_demo_button: Button = %ToastDemoButton
@onready var _scene_transition_button: Button = %SceneTransitionButton
@onready var _play_burst_vfx_button: Button = %PlayBurstVfxButton
@onready var _toggle_loop_vfx_button: Button = %ToggleLoopVfxButton
@onready var _battle_stage: BattleStageView = %BattleStage
@onready var _party_bar: PartyBarView = %PartyBar
@onready var _bottom_nav: BottomNavigationView = $SafeArea/LayoutVBox/BottomNavigation

var _loop_vfx_player: VfxPlayer = null


func _ready() -> void:
	ButtonFeedback.attach(_open_dialog_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_confirm_demo_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_toast_demo_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_scene_transition_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_play_burst_vfx_button, "", HapticsService.Preset.MEDIUM, false, true)
	ButtonFeedback.attach(_toggle_loop_vfx_button, "ui_click", HapticsService.Preset.TAP)

	if not _open_dialog_button.pressed.is_connected(_on_open_dialog_button_pressed):
		_open_dialog_button.pressed.connect(_on_open_dialog_button_pressed)
	if not _confirm_demo_button.pressed.is_connected(_on_confirm_demo_button_pressed):
		_confirm_demo_button.pressed.connect(_on_confirm_demo_button_pressed)
	if not _toast_demo_button.pressed.is_connected(_on_toast_demo_button_pressed):
		_toast_demo_button.pressed.connect(_on_toast_demo_button_pressed)
	if not _scene_transition_button.pressed.is_connected(_on_scene_transition_button_pressed):
		_scene_transition_button.pressed.connect(_on_scene_transition_button_pressed)
	if not _play_burst_vfx_button.pressed.is_connected(_on_play_burst_vfx_button_pressed):
		_play_burst_vfx_button.pressed.connect(_on_play_burst_vfx_button_pressed)
	if not _toggle_loop_vfx_button.pressed.is_connected(_on_toggle_loop_vfx_button_pressed):
		_toggle_loop_vfx_button.pressed.connect(_on_toggle_loop_vfx_button_pressed)

	if _party_bar != null and not _party_bar.skill_slot_selected.is_connected(_on_party_skill_slot_selected):
		_party_bar.skill_slot_selected.connect(_on_party_skill_slot_selected)
	if _bottom_nav != null and not _bottom_nav.stage_go_to_requested.is_connected(_on_stage_go_to_requested):
		_bottom_nav.stage_go_to_requested.connect(_on_stage_go_to_requested)
	if _bottom_nav != null and not _bottom_nav.battle_requested.is_connected(_on_battle_requested):
		_bottom_nav.battle_requested.connect(_on_battle_requested)
	if _battle_stage != null:
		var gs: GameStateService = _resolve_game_state()
		var dlgs: DialogService = _resolve_dialogs()
		if gs != null and not gs.afk_offline_session_ended.is_connected(_on_afk_offline_session_ended):
			gs.afk_offline_session_ended.connect(_on_afk_offline_session_ended)
		_battle_stage.bind_services(_party_bar, gs, dlgs)
		var prog: WorldMapProgress = gs.get_world_map_progress() if gs != null else null
		var map_id: String = prog.selected_map_id if prog != null and not prog.selected_map_id.is_empty() else "map_whispering_woods"
		var stage_num: int = prog.selected_stage if prog != null else 1
		var acct: AccountState = gs.get_account_state() if gs != null else null
		var prestige_unlocked: bool = acct != null and LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_STAGE_PRESTIGE)
		var prestige_lvl: int = prog.selected_prestige if (prog != null and prestige_unlocked) else 0
		_battle_stage.load_stage_preview(map_id, stage_num, BattleArenaView.EntryMode.BOTH_SIDES, false, prestige_lvl)
		if gs != null and DisplayServer.get_name() != "headless" and gs.consume_pending_offline_popup():
			call_deferred("_open_afk_dialog_if_idle")


func _exit_tree() -> void:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and is_instance_valid(gs) and gs.afk_offline_session_ended.is_connected(_on_afk_offline_session_ended):
		gs.afk_offline_session_ended.disconnect(_on_afk_offline_session_ended)
	if _party_bar != null and is_instance_valid(_party_bar) and _party_bar.skill_slot_selected.is_connected(_on_party_skill_slot_selected):
		_party_bar.skill_slot_selected.disconnect(_on_party_skill_slot_selected)
	if _bottom_nav != null and is_instance_valid(_bottom_nav) and _bottom_nav.stage_go_to_requested.is_connected(_on_stage_go_to_requested):
		_bottom_nav.stage_go_to_requested.disconnect(_on_stage_go_to_requested)
	if _bottom_nav != null and is_instance_valid(_bottom_nav) and _bottom_nav.battle_requested.is_connected(_on_battle_requested):
		_bottom_nav.battle_requested.disconnect(_on_battle_requested)
	if _open_dialog_button != null and _open_dialog_button.pressed.is_connected(_on_open_dialog_button_pressed):
		_open_dialog_button.pressed.disconnect(_on_open_dialog_button_pressed)
	if _confirm_demo_button != null and _confirm_demo_button.pressed.is_connected(_on_confirm_demo_button_pressed):
		_confirm_demo_button.pressed.disconnect(_on_confirm_demo_button_pressed)
	if _toast_demo_button != null and _toast_demo_button.pressed.is_connected(_on_toast_demo_button_pressed):
		_toast_demo_button.pressed.disconnect(_on_toast_demo_button_pressed)
	if _scene_transition_button != null and _scene_transition_button.pressed.is_connected(_on_scene_transition_button_pressed):
		_scene_transition_button.pressed.disconnect(_on_scene_transition_button_pressed)
	if _play_burst_vfx_button != null and _play_burst_vfx_button.pressed.is_connected(_on_play_burst_vfx_button_pressed):
		_play_burst_vfx_button.pressed.disconnect(_on_play_burst_vfx_button_pressed)
	if _toggle_loop_vfx_button != null and _toggle_loop_vfx_button.pressed.is_connected(_on_toggle_loop_vfx_button_pressed):
		_toggle_loop_vfx_button.pressed.disconnect(_on_toggle_loop_vfx_button_pressed)
	_stop_loop_vfx()


func _get_vfx_spawn_position() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.3)


func _stop_loop_vfx() -> void:
	if _loop_vfx_player != null and is_instance_valid(_loop_vfx_player):
		_loop_vfx_player.stop_effect()
		_loop_vfx_player.queue_free()
	_loop_vfx_player = null


func _on_open_dialog_button_pressed() -> void:
	var dialogs_svc: DialogService = DialogService.instance
	if dialogs_svc != null:
		dialogs_svc.open_scene(EXAMPLE_DIALOG_SCENE)


func _on_confirm_demo_button_pressed() -> void:
	var dialogs_svc: DialogService = DialogService.instance
	if dialogs_svc == null:
		return
	var accepted: bool = await dialogs_svc.confirm("CONFIRM_DEMO_TITLE", "CONFIRM_DEMO_BODY")
	if not is_inside_tree():
		return
	var toasts_svc: ToastService = ToastService.instance
	if toasts_svc != null:
		if accepted:
			toasts_svc.show_success(tr("TOAST_CONFIRMED"))
		else:
			toasts_svc.show_message(tr("TOAST_CANCELLED"))


func _on_toast_demo_button_pressed() -> void:
	var toasts_svc: ToastService = ToastService.instance
	if toasts_svc != null:
		toasts_svc.show_success(tr("TOAST_DEMO_MESSAGE"))


func _on_scene_transition_button_pressed() -> void:
	var router: SceneRouterService = SceneRouterService.instance
	if router != null:
		router.change_scene(DEMO_TRANSITION_SCENE_PATH)


func _on_play_burst_vfx_button_pressed() -> void:
	var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
	if audio_svc != null:
		audio_svc.play_sfx("vfx_spark_burst")
	VfxPlayer.spawn_at(_vfx_stage, "spark_burst", _get_vfx_spawn_position(), VFX_PREVIEW_SCALE)


func _on_toggle_loop_vfx_button_pressed() -> void:
	if _loop_vfx_player != null and is_instance_valid(_loop_vfx_player):
		_stop_loop_vfx()
		return
	_loop_vfx_player = VfxPlayer.spawn_at(
		_vfx_stage,
		"pulse_ring",
		_get_vfx_spawn_position(),
		VFX_PREVIEW_SCALE
	)


func _on_stage_go_to_requested(map_id: String, stage_number: int) -> void:
	if _battle_stage != null:
		var gs: GameStateService = _resolve_game_state()
		var prog: WorldMapProgress = gs.get_world_map_progress() if gs != null else null
		var acct: AccountState = gs.get_account_state() if gs != null else null
		var prestige_unlocked: bool = acct != null and LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_STAGE_PRESTIGE)
		var prestige_lvl: int = 0
		if prestige_unlocked and prog != null and prog.selected_map_id == map_id and prog.selected_stage == stage_number:
			prestige_lvl = prog.selected_prestige
		_battle_stage.load_stage_preview(map_id, stage_number, BattleArenaView.EntryMode.BOTH_SIDES, false, prestige_lvl)


func _on_battle_requested(map_id: String, stage_number: int) -> void:
	if _battle_stage != null:
		_battle_stage.start_battle(map_id, stage_number)


func _on_afk_offline_session_ended(_added_seconds: int, victories_ready: int) -> void:
	if DisplayServer.get_name() == "headless" or victories_ready <= 0:
		return
	var gs: GameStateService = _resolve_game_state()
	if gs != null:
		gs.consume_pending_offline_popup()
	call_deferred("_open_afk_dialog_if_idle")


func _open_afk_dialog_if_idle() -> void:
	if not is_inside_tree():
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	var gs: GameStateService = _resolve_game_state()
	if dialogs_svc == null or gs == null or dialogs_svc.is_open():
		return
	var afk_obj: AfkState = gs.get_afk_state()
	var prog_obj: WorldMapProgress = gs.get_world_map_progress()
	var preview: Dictionary = AfkService.preview_rewards(afk_obj, prog_obj)
	if bool(preview.get("has_cleared_stage", false)) and int(preview.get("victories_ready", 0)) > 0:
		var toasts_svc: ToastService = get_node_or_null("/root/Toasts") as ToastService
		AfkDialogView.claim_and_open_outcome(
			afk_obj,
			prog_obj,
			gs.get_team(),
			gs.get_inventory(),
			gs.get_registry(),
			dialogs_svc,
			toasts_svc,
			gs.get_account_state()
		)
		return
	var afk_view: AfkDialogView = AFK_DIALOG_SCENE.instantiate() as AfkDialogView
	afk_view.init(
		afk_obj,
		prog_obj,
		gs.get_team(),
		gs.get_inventory(),
		gs.get_registry(),
		dialogs_svc,
		gs.get_account_state()
	)
	dialogs_svc.open(afk_view, false)


func _on_party_skill_slot_selected(character: Character, slot_index: int) -> void:
	if _battle_stage != null:
		_battle_stage.on_party_skill_slot_selected(character, slot_index)


func _resolve_game_state() -> GameStateService:
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _resolve_dialogs() -> DialogService:
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance
