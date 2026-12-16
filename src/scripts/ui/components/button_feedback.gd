class_name ButtonFeedback
extends Node

## Reusable child component for BaseButton nodes providing FluentTween scale
## bounce, UI sound playback, and haptic feedback on press.

@export var press_scale: Vector2 = Vector2(0.95, 0.95)
@export var duration: float = 0.08
@export var sound_id: String = "ui_click"
@export var haptic_preset: HapticsService.Preset = HapticsService.Preset.TAP
@export var play_sound: bool = true
@export var play_haptics: bool = true
@export var animate_scale: bool = true

var _button: BaseButton = null
var _tween: Tween = null


static func attach(
	button: BaseButton,
	p_sound_id: String = "ui_click",
	p_haptic: HapticsService.Preset = HapticsService.Preset.TAP,
	p_play_sound: bool = true,
	p_play_haptics: bool = true
) -> ButtonFeedback:
	if button == null:
		return null
	var existing: ButtonFeedback = button.get_node_or_null("ButtonFeedback") as ButtonFeedback
	if existing != null:
		existing.sound_id = p_sound_id
		existing.haptic_preset = p_haptic
		existing.play_sound = p_play_sound
		existing.play_haptics = p_play_haptics
		return existing
	var comp: ButtonFeedback = ButtonFeedback.new()
	comp.name = "ButtonFeedback"
	comp.sound_id = p_sound_id
	comp.haptic_preset = p_haptic
	comp.play_sound = p_play_sound
	comp.play_haptics = p_play_haptics
	button.add_child(comp)
	return comp


func _ready() -> void:
	_button = get_parent() as BaseButton
	if _button == null:
		return
	if not _button.button_down.is_connected(_on_button_down):
		_button.button_down.connect(_on_button_down)
	if not _button.button_up.is_connected(_on_button_up):
		_button.button_up.connect(_on_button_up)
	if not _button.pressed.is_connected(_on_pressed):
		_button.pressed.connect(_on_pressed)


func _exit_tree() -> void:
	if _button != null and is_instance_valid(_button):
		if _button.button_down.is_connected(_on_button_down):
			_button.button_down.disconnect(_on_button_down)
		if _button.button_up.is_connected(_on_button_up):
			_button.button_up.disconnect(_on_button_up)
		if _button.pressed.is_connected(_on_pressed):
			_button.pressed.disconnect(_on_pressed)
	_kill_tween()
	_button = null


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _animate_to(target_scale: Vector2) -> void:
	if not animate_scale or _button == null or not is_instance_valid(_button) or not is_inside_tree():
		return
	_kill_tween()
	var ft: FluentTween = FluentTween.new(_button)
	_tween = ft.parallel([
		ft.scale(_button, target_scale == Vector2.ONE, _button.scale, target_scale, duration, Tween.EASE_OUT),
	]).play()


func _on_button_down() -> void:
	if _button == null or _button.disabled:
		return
	_animate_to(press_scale)


func _on_button_up() -> void:
	_animate_to(Vector2.ONE)


func _on_pressed() -> void:
	if play_sound and not sound_id.is_empty():
		var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
		if audio_svc != null:
			audio_svc.play_ui(sound_id)
	if play_haptics:
		var haptics_svc: HapticsService = get_node_or_null("/root/Haptics") as HapticsService
		if haptics_svc != null:
			haptics_svc.trigger(haptic_preset)
