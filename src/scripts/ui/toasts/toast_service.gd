class_name ToastService
extends Node

## Non-blocking toast / snackbar notification service on UiLayers.TOAST
## with queueing, deduplication, SafeArea support, and FluentTween animations.

signal toast_shown(message: String, kind: int)
signal toast_dismissed(message: String)

enum Kind {
	INFO,
	SUCCESS,
	WARNING,
	ERROR,
}

const MAX_QUEUE_SIZE: int = 5
const DEFAULT_DURATION_SEC: float = 2.2
const ANIM_DURATION_SEC: float = 0.16

static var instance: ToastService = null

var _layer: CanvasLayer = null
var _safe_area: SafeAreaContainer = null
var _panel: PanelContainer = null
var _accent_bar: ColorRect = null
var _label: Label = null
var _dismiss_timer: Timer = null
var _tween: Tween = null

var _queue: Array[Dictionary] = []
var _is_showing: bool = false
var _active_message: String = ""
var _anim_duration: float = ANIM_DURATION_SEC


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/Toasts"):
		instance = self
	_build_ui()


func _exit_tree() -> void:
	clear()
	if _dismiss_timer != null and is_instance_valid(_dismiss_timer):
		if _dismiss_timer.timeout.is_connected(_on_dismiss_timer_timeout):
			_dismiss_timer.timeout.disconnect(_on_dismiss_timer_timeout)
	if instance == self:
		instance = null


func set_animation_duration(duration_sec: float) -> void:
	_anim_duration = maxf(0.0, duration_sec)


func get_canvas_layer() -> CanvasLayer:
	return _layer


func get_safe_area_container() -> SafeAreaContainer:
	return _safe_area


func is_showing() -> bool:
	return _is_showing


func get_queue_count() -> int:
	return _queue.size()


func get_active_message() -> String:
	return _active_message


func show_message(
	message: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	kind: Kind = Kind.INFO
) -> void:
	var trimmed: String = message.strip_edges()
	if trimmed.is_empty():
		return
	var clamped_duration: float = maxf(0.1, duration_sec)

	if _is_showing and _active_message == trimmed and _queue.is_empty():
		if _dismiss_timer != null:
			_dismiss_timer.start(clamped_duration)
		return

	if _is_showing:
		if not _queue.is_empty():
			var last_item: Dictionary = _queue[_queue.size() - 1]
			if str(last_item.get("message", "")) == trimmed:
				return
		if _queue.size() >= MAX_QUEUE_SIZE:
			_queue.pop_front()
		_queue.append({
			"message": trimmed,
			"duration": clamped_duration,
			"kind": int(kind),
		})
		return

	_present_toast(trimmed, clamped_duration, kind)


func show_success(message: String, duration_sec: float = DEFAULT_DURATION_SEC) -> void:
	show_message(message, duration_sec, Kind.SUCCESS)


func show_warning(message: String, duration_sec: float = 2.6) -> void:
	show_message(message, duration_sec, Kind.WARNING)


func show_error(message: String, duration_sec: float = 3.0) -> void:
	show_message(message, duration_sec, Kind.ERROR)


func clear() -> void:
	_kill_tween()
	if _dismiss_timer != null:
		_dismiss_timer.stop()
	_queue.clear()
	var prev_msg: String = _active_message
	_is_showing = false
	_active_message = ""
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false
		_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_panel.scale = Vector2.ONE
	if not prev_msg.is_empty():
		toast_dismissed.emit(prev_msg)


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "ToastLayer"
	_layer.layer = UiLayers.TOAST
	add_child(_layer)

	_safe_area = SafeAreaContainer.new()
	_safe_area.name = "ToastSafeArea"
	_safe_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_area.base_margin_left = 36
	_safe_area.base_margin_right = 36
	_safe_area.base_margin_top = 24
	_safe_area.base_margin_bottom = 24
	_layer.add_child(_safe_area)

	_panel = PanelContainer.new()
	_panel.name = "ToastPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_panel.visible = false
	_safe_area.add_child(_panel)

	var inner_margin: MarginContainer = MarginContainer.new()
	inner_margin.name = "ToastMargin"
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_margin.add_theme_constant_override(&"margin_left", 8)
	inner_margin.add_theme_constant_override(&"margin_top", 4)
	inner_margin.add_theme_constant_override(&"margin_right", 12)
	inner_margin.add_theme_constant_override(&"margin_bottom", 4)
	_panel.add_child(inner_margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.name = "ToastRow"
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override(&"separation", 16)
	inner_margin.add_child(hbox)

	_accent_bar = ColorRect.new()
	_accent_bar.name = "AccentBar"
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_accent_bar.custom_minimum_size = Vector2(12.0, 0.0)
	_accent_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_accent_bar.color = _accent_for_kind(Kind.INFO)
	hbox.add_child(_accent_bar)

	_label = Label.new()
	_label.name = "ToastLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hbox.add_child(_label)

	_dismiss_timer = Timer.new()
	_dismiss_timer.name = "DismissTimer"
	_dismiss_timer.one_shot = true
	_dismiss_timer.timeout.connect(_on_dismiss_timer_timeout)
	add_child(_dismiss_timer)


func _present_toast(message: String, duration_sec: float, kind: Kind) -> void:
	if _panel == null or _label == null:
		return
	_kill_tween()
	_is_showing = true
	_active_message = message
	if _accent_bar != null:
		_accent_bar.color = _accent_for_kind(kind)
	_label.text = message
	_panel.visible = true
	_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_panel.scale = Vector2.ONE

	if _anim_duration > 0.0 and is_inside_tree():
		var ft: FluentTween = FluentTween.new(_panel)
		_tween = ft.parallel([
			ft.fade(_panel, true, 0.0, _anim_duration),
			ft.scale(_panel, true, Vector2(0.95, 0.95), Vector2.ONE, _anim_duration),
		]).play()

	_dismiss_timer.start(duration_sec)
	toast_shown.emit(message, int(kind))


func _on_dismiss_timer_timeout() -> void:
	_dismiss_active()


func _dismiss_active() -> void:
	if not _is_showing:
		return
	_kill_tween()
	if _anim_duration > 0.0 and is_inside_tree() and _panel != null and is_instance_valid(_panel):
		var ft: FluentTween = FluentTween.new(_panel)
		_tween = ft.parallel([
			ft.fade(_panel, false, null, _anim_duration),
			ft.scale(_panel, false, Vector2.ONE, Vector2(0.95, 0.95), _anim_duration),
		]).on_complete(_finish_dismiss).play()
	else:
		_finish_dismiss()


func _finish_dismiss() -> void:
	var dismissed_msg: String = _active_message
	_is_showing = false
	_active_message = ""
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false
		_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_panel.scale = Vector2.ONE
	toast_dismissed.emit(dismissed_msg)

	if not _queue.is_empty():
		var next_item: Dictionary = _queue.pop_front() as Dictionary
		var next_msg: String = str(next_item.get("message", ""))
		var next_dur: float = float(next_item.get("duration", DEFAULT_DURATION_SEC))
		var next_kind: Kind = int(next_item.get("kind", int(Kind.INFO))) as Kind
		if not next_msg.is_empty():
			_present_toast(next_msg, next_dur, next_kind)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


static func _accent_for_kind(kind: Kind) -> Color:
	match kind:
		Kind.SUCCESS:
			return Color(0.28, 0.78, 0.45, 1.0)
		Kind.WARNING:
			return Color(0.92, 0.7, 0.22, 1.0)
		Kind.ERROR:
			return Color(0.88, 0.28, 0.34, 1.0)
		_:
			return Color(0.35, 0.58, 0.9, 1.0)
