class_name FluentTween
extends RefCounted

## Fluent builder for Godot Tweens supporting sequenced/parallel UI animations
## (fade, scale, translate via offset_transform, rotate, delay, and callbacks).
##
## Example:
##   var ft: FluentTween = FluentTween.new(view)
##   ft.sequence([
##       ft.delay(0.5),
##       ft.create_parallel_action([
##           ft.fade(view, true),
##           ft.scale(view, true, Vector2(0.95, 0.95)),
##           ft.translate(view, true, Vector2(-10.0, 0.0)),
##       ]),
##       ft.create_action(func() -> void: print("Done")),
##   ]).play()

const DEFAULT_DURATION: float = 0.125
const DEFAULT_TRANSLATE_OFFSET: Vector2 = Vector2(0.0, 30.0)

var _target: Node = null
var _steps: Array[Callable] = []
var _trans: Tween.TransitionType = Tween.TRANS_QUAD
var _on_complete: Callable = Callable()


func _init(target: Node) -> void:
	_target = target


func transition(trans: Tween.TransitionType) -> FluentTween:
	_trans = trans
	return self


func sequence(actions: Array[Callable]) -> FluentTween:
	_steps.append(create_sequence_action(actions))
	return self


func parallel(actions: Array[Callable]) -> FluentTween:
	_steps.append(create_parallel_action(actions))
	return self


func create_sequence_action(actions: Array[Callable]) -> Callable:
	var captured: Array[Callable] = actions.duplicate()
	return func(tween: Tween) -> void:
		for action: Callable in captured:
			if action.is_valid():
				tween.set_parallel(false)
				action.call(tween)


func create_parallel_action(actions: Array[Callable]) -> Callable:
	var valid_actions: Array[Callable] = []
	for action: Callable in actions:
		if action.is_valid():
			valid_actions.append(action)
	return func(tween: Tween) -> void:
		if valid_actions.is_empty():
			return
		valid_actions[0].call(tween)
		for i: int in range(1, valid_actions.size()):
			tween.set_parallel(true)
			valid_actions[i].call(tween)


func fade(
	control: Control,
	fade_in: bool,
	from: Variant = 0.0,
	duration: float = DEFAULT_DURATION,
	ease_type: int = -1
) -> Callable:
	var control_ref: WeakRef = weakref(control) if control != null else null
	return func(tween: Tween) -> void:
		var ctrl: Control = FluentTween._resolve_control(control_ref)
		if ctrl == null:
			return
		if fade_in:
			var start_alpha: float = float(from) if (from is float or from is int) else 0.0
			var mod: Color = ctrl.modulate
			mod.a = start_alpha
			ctrl.modulate = mod
		var target_alpha: float = 1.0 if fade_in else 0.0
		var final_ease: Tween.EaseType = FluentTween._resolve_ease(
			ease_type,
			Tween.EASE_OUT if fade_in else Tween.EASE_IN
		)
		tween.tween_method(
			func(current_alpha: float) -> void:
				var live_ctrl: Control = FluentTween._resolve_control(control_ref)
				if live_ctrl == null:
					return
				var m: Color = live_ctrl.modulate
				m.a = current_alpha
				live_ctrl.modulate = m,
			ctrl.modulate.a,
			target_alpha,
			duration
		).set_trans(_trans).set_ease(final_ease)


func delay(duration: float) -> Callable:
	return func(tween: Tween) -> void:
		tween.tween_interval(duration)


func scale(
	control: Control,
	scale_in: bool,
	from: Variant = null,
	to: Variant = null,
	duration: float = DEFAULT_DURATION,
	ease_type: int = -1
) -> Callable:
	var control_ref: WeakRef = weakref(control) if control != null else null
	return func(tween: Tween) -> void:
		var ctrl: Control = FluentTween._resolve_control(control_ref)
		if ctrl == null:
			return
		var start_scale: Vector2 = (from as Vector2) if (from is Vector2) else (
			Vector2.ZERO if scale_in else Vector2.ONE
		)
		var target_scale: Vector2 = (to as Vector2) if (to is Vector2) else (
			Vector2.ONE if scale_in else Vector2.ZERO
		)
		var final_ease: Tween.EaseType = FluentTween._resolve_ease(
			ease_type,
			Tween.EASE_OUT if scale_in else Tween.EASE_IN
		)
		ctrl.pivot_offset = ctrl.size / 2.0
		ctrl.scale = start_scale
		tween.tween_method(
			func(current_scale: Vector2) -> void:
				var live_ctrl: Control = FluentTween._resolve_control(control_ref)
				if live_ctrl == null:
					return
				live_ctrl.pivot_offset = live_ctrl.size / 2.0
				live_ctrl.scale = current_scale,
			start_scale,
			target_scale,
			duration
		).set_trans(_trans).set_ease(final_ease)


func translate(
	control: Control,
	translate_in: bool,
	from: Variant = null,
	to: Variant = null,
	duration: float = DEFAULT_DURATION,
	ease_type: int = -1
) -> Callable:
	var control_ref: WeakRef = weakref(control) if control != null else null
	return func(tween: Tween) -> void:
		var ctrl: Control = FluentTween._resolve_control(control_ref)
		if ctrl == null:
			return
		ctrl.offset_transform_enabled = true
		var original_position: Vector2 = ctrl.offset_transform_position
		var start_pos: Vector2 = (from as Vector2) if (from is Vector2) else (
			original_position + DEFAULT_TRANSLATE_OFFSET if translate_in else original_position
		)
		var target_pos: Vector2 = (to as Vector2) if (to is Vector2) else (
			original_position if translate_in else original_position + DEFAULT_TRANSLATE_OFFSET
		)
		var final_ease: Tween.EaseType = FluentTween._resolve_ease(
			ease_type,
			Tween.EASE_OUT if translate_in else Tween.EASE_IN
		)
		ctrl.offset_transform_position = start_pos
		tween.tween_method(
			func(current_pos: Vector2) -> void:
				var live_ctrl: Control = FluentTween._resolve_control(control_ref)
				if live_ctrl == null:
					return
				live_ctrl.offset_transform_position = current_pos,
			start_pos,
			target_pos,
			duration
		).set_trans(_trans).set_ease(final_ease)


func rotate(
	control: Control,
	from_degrees: float,
	to_degrees: float,
	duration: float = DEFAULT_DURATION,
	ease_type: int = -1
) -> Callable:
	var control_ref: WeakRef = weakref(control) if control != null else null
	return func(tween: Tween) -> void:
		var ctrl: Control = FluentTween._resolve_control(control_ref)
		if ctrl == null:
			return
		var final_ease: Tween.EaseType = FluentTween._resolve_ease(ease_type, Tween.EASE_IN_OUT)
		ctrl.pivot_offset = ctrl.size / 2.0
		ctrl.rotation_degrees = from_degrees
		tween.tween_method(
			func(current_degrees: float) -> void:
				var live_ctrl: Control = FluentTween._resolve_control(control_ref)
				if live_ctrl == null:
					return
				live_ctrl.pivot_offset = live_ctrl.size / 2.0
				live_ctrl.rotation_degrees = current_degrees,
			from_degrees,
			to_degrees,
			duration
		).set_trans(_trans).set_ease(final_ease)


func on_complete(callback: Callable) -> FluentTween:
	_on_complete = callback
	return self


func create_action(action: Callable) -> Callable:
	return func(tween: Tween) -> void:
		if action.is_valid():
			tween.tween_callback(action)


func play() -> Tween:
	if _target == null or not is_instance_valid(_target):
		push_error("FluentTween.play: target node is null or freed.")
		return null
	var base_tween: Tween = _target.create_tween()
	for step: Callable in _steps:
		base_tween.set_parallel(false)
		step.call(base_tween)
	if _on_complete.is_valid():
		base_tween.set_parallel(false)
		base_tween.tween_callback(_on_complete)
	return base_tween


static func _resolve_control(control_ref: WeakRef) -> Control:
	if control_ref == null:
		return null
	var obj: Variant = control_ref.get_ref()
	if obj is Control and is_instance_valid(obj):
		return obj as Control
	return null


static func _resolve_ease(ease_type: int, default_ease: Tween.EaseType) -> Tween.EaseType:
	if ease_type >= 0:
		return ease_type as Tween.EaseType
	return default_ease
