extends Control

## Starter main scene demonstrating mobile template services: SafeAreaContainer,
## DialogService (Example/Confirm/Settings), ToastService, Haptics, ButtonFeedback,
## SceneRouter, and pixelfx VFX playback.

const EXAMPLE_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/example_dialog_view.tscn")
const SETTINGS_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/settings_dialog_view.tscn")
const DEMO_TRANSITION_SCENE_PATH: String = "res://scenes/demo_transition.tscn"
const VFX_PREVIEW_SCALE: Vector2 = Vector2(4.0, 4.0)

@onready var _vfx_stage: Node2D = %VfxStage
@onready var _settings_button: Button = %SettingsButton
@onready var _open_dialog_button: Button = %OpenDialogButton
@onready var _confirm_demo_button: Button = %ConfirmDemoButton
@onready var _toast_demo_button: Button = %ToastDemoButton
@onready var _scene_transition_button: Button = %SceneTransitionButton
@onready var _play_burst_vfx_button: Button = %PlayBurstVfxButton
@onready var _toggle_loop_vfx_button: Button = %ToggleLoopVfxButton

var _loop_vfx_player: VfxPlayer = null


func _ready() -> void:
	ButtonFeedback.attach(_settings_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_open_dialog_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_confirm_demo_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_toast_demo_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_scene_transition_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_play_burst_vfx_button, "", HapticsService.Preset.MEDIUM, false, true)
	ButtonFeedback.attach(_toggle_loop_vfx_button, "ui_click", HapticsService.Preset.TAP)

	if not _settings_button.pressed.is_connected(_on_settings_button_pressed):
		_settings_button.pressed.connect(_on_settings_button_pressed)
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


func _exit_tree() -> void:
	if _settings_button != null and _settings_button.pressed.is_connected(_on_settings_button_pressed):
		_settings_button.pressed.disconnect(_on_settings_button_pressed)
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


func _on_settings_button_pressed() -> void:
	var dialogs_svc: DialogService = DialogService.instance
	if dialogs_svc != null:
		dialogs_svc.open_scene(SETTINGS_DIALOG_SCENE)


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
