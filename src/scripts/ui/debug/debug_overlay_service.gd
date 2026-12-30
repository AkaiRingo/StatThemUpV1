class_name DebugOverlayService
extends Node

## In-app mobile debug overlay (debug builds only) on UiLayers.DEBUG_OVERLAY.
## Toggle via F12 (desktop) or 5 rapid taps on the Version label in Settings.

signal visibility_changed(visible: bool)
signal safe_area_guide_changed(enabled: bool)
signal debug_mode_unlocked_changed(unlocked: bool)
signal log_recorded(entry: String)

const VERSION_TAP_COUNT: int = 5
const VERSION_TAP_WINDOW_MS: int = 2000
const MAX_LOG_ENTRIES: int = 24
const REFRESH_INTERVAL_SEC: float = 0.25
const GODOT_LOG_PATH: String = "user://logs/godot.log"
const SANDBOX_SCENE_PATH: String = "res://scenes/tests/skill_dummy_sandbox.tscn"


class _SafeAreaGuideControl extends Control:
	var insets: Vector4i = Vector4i.ZERO

	func _draw() -> void:
		var sz: Vector2 = size
		if sz.x <= 0.0 or sz.y <= 0.0:
			return
		var top_h: float = float(insets.y)
		var bottom_h: float = float(insets.w)
		var left_w: float = float(insets.x)
		var right_w: float = float(insets.z)
		var top_col: Color = Color(0.95, 0.25, 0.35, 0.28)
		var side_col: Color = Color(0.25, 0.65, 0.95, 0.28)
		if top_h > 0.0:
			draw_rect(Rect2(0.0, 0.0, sz.x, top_h), top_col)
		if bottom_h > 0.0:
			draw_rect(Rect2(0.0, sz.y - bottom_h, sz.x, bottom_h), top_col)
		if left_w > 0.0:
			draw_rect(Rect2(0.0, 0.0, left_w, sz.y), side_col)
		if right_w > 0.0:
			draw_rect(Rect2(sz.x - right_w, 0.0, right_w, sz.y), side_col)


static var instance: DebugOverlayService = null

var _force_available_for_tests: bool = false
var _overlay_visible: bool = false
var _safe_area_guide_enabled: bool = false
var _metrics_timer_acc: float = 0.0

var _debug_mode_unlocked: bool = false
var _version_tap_times: Array[int] = []
var _ring_logs: Array[String] = []
var _file_logs: Array[String] = []

var _layer: CanvasLayer = null
var _safe_area_guide: _SafeAreaGuideControl = null
var _panel_safe_area: SafeAreaContainer = null
var _panel: PanelContainer = null
var _metrics_label: Label = null
var _logs_label: Label = null
var _guide_btn: Button = null
var _refresh_logs_btn: Button = null
var _sandbox_btn: Button = null
var _reset_settings_btn: Button = null
var _close_btn: Button = null


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/DebugOverlay"):
		instance = self
	if not is_feature_available():
		set_process(false)
		set_process_input(false)
		return
	_ensure_ui()
	set_process(false)
	set_process_input(true)


func _exit_tree() -> void:
	_disconnect_ui_signals()
	if instance == self:
		instance = null


func is_feature_available() -> bool:
	return OS.is_debug_build() or _force_available_for_tests


func set_force_available_for_tests(enabled: bool) -> void:
	_force_available_for_tests = enabled
	if is_feature_available():
		_ensure_ui()
		set_process(_overlay_visible)
		set_process_input(true)


func get_canvas_layer() -> CanvasLayer:
	return _layer


func is_overlay_visible() -> bool:
	return _overlay_visible


func is_safe_area_guide_enabled() -> bool:
	return _safe_area_guide_enabled


func is_debug_mode_unlocked() -> bool:
	return _debug_mode_unlocked


func set_debug_mode_unlocked(unlocked: bool) -> void:
	var target: bool = unlocked and is_feature_available()
	if _debug_mode_unlocked == target:
		return
	_debug_mode_unlocked = target
	_version_tap_times.clear()
	if not _debug_mode_unlocked:
		if _safe_area_guide_enabled:
			set_safe_area_guide_enabled(false)
		hide_overlay()
	debug_mode_unlocked_changed.emit(_debug_mode_unlocked)


func register_version_tap(now_ms: int = -1) -> Dictionary:
	if not is_feature_available():
		return {"unlocked": false, "remaining": 0, "just_unlocked": false}
	if _debug_mode_unlocked:
		return {"unlocked": true, "remaining": 0, "just_unlocked": false}
	var resolved_ms: int = now_ms if now_ms >= 0 else Time.get_ticks_msec()
	_prune_version_taps(resolved_ms)
	_version_tap_times.append(resolved_ms)
	var remaining: int = maxi(0, VERSION_TAP_COUNT - _version_tap_times.size())
	if remaining <= 0:
		_version_tap_times.clear()
		set_debug_mode_unlocked(true)
		show_overlay()
		return {"unlocked": true, "remaining": 0, "just_unlocked": true}
	return {"unlocked": false, "remaining": remaining, "just_unlocked": false}


func show_overlay() -> void:
	if not is_feature_available():
		return
	_ensure_ui()
	if _overlay_visible:
		return
	_overlay_visible = true
	if _panel_safe_area != null:
		_panel_safe_area.visible = true
	set_process(true)
	refresh_metrics()
	refresh_logs_from_file()
	visibility_changed.emit(true)


func hide_overlay() -> void:
	if not _overlay_visible:
		return
	_overlay_visible = false
	if _panel_safe_area != null:
		_panel_safe_area.visible = false
	set_process(false)
	visibility_changed.emit(false)


func toggle_overlay() -> void:
	if _overlay_visible:
		hide_overlay()
	else:
		show_overlay()


func set_safe_area_guide_enabled(enabled: bool) -> void:
	if not is_feature_available():
		return
	_ensure_ui()
	_safe_area_guide_enabled = enabled
	if not SafeAreaContainer.is_mobile_platform():
		SafeAreaContainer.set_desktop_simulation(
			enabled,
			SafeAreaContainer.DEFAULT_SIMULATED_INSETS,
			get_tree()
		)
	_update_safe_area_guide_visuals()
	if _guide_btn != null:
		_guide_btn.text = "SafeArea: ON" if enabled else "SafeArea: OFF"
	safe_area_guide_changed.emit(enabled)
	if _overlay_visible:
		refresh_metrics()


func toggle_safe_area_guide() -> void:
	set_safe_area_guide_enabled(not _safe_area_guide_enabled)


func log_message(message: String) -> void:
	var trimmed: String = message.strip_edges()
	if trimmed.is_empty():
		return
	_ring_logs.append(trimmed)
	while _ring_logs.size() > MAX_LOG_ENTRIES:
		_ring_logs.pop_front()
	_update_logs_label()
	log_recorded.emit(trimmed)


func get_recent_logs() -> Array[String]:
	return _ring_logs.duplicate()


func clear_logs() -> void:
	_ring_logs.clear()
	_file_logs.clear()
	_update_logs_label()


func refresh_logs_from_file(max_lines: int = 12) -> void:
	if not FileAccess.file_exists(GODOT_LOG_PATH):
		_update_logs_label()
		return
	var file: FileAccess = FileAccess.open(GODOT_LOG_PATH, FileAccess.READ)
	if file == null:
		_update_logs_label()
		return
	var content: String = file.get_as_text()
	file.close()
	var raw_lines: PackedStringArray = content.split("\n", false)
	var tail_start: int = maxi(0, raw_lines.size() - maxi(1, max_lines))
	var parsed: Array[String] = []
	for idx: int in range(tail_start, raw_lines.size()):
		var line: String = raw_lines[idx].strip_edges()
		if not line.is_empty():
			parsed.append(line)
	_file_logs = parsed
	_update_logs_label()


func refresh_metrics() -> void:
	if _metrics_label == null or not is_instance_valid(_metrics_label):
		return
	var fps: float = Engine.get_frames_per_second()
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var mem_mb: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var vram_mb: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var vp_size: Vector2 = _get_viewport_size()
	var win_size: Vector2i = DisplayServer.window_get_size()
	var insets: Vector4i = _resolve_display_insets()

	var settings_svc: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
	var ver: String = settings_svc.get_app_version() if settings_svc != null else str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	var locale: String = settings_svc.get_locale() if settings_svc != null else TranslationServer.get_locale()

	var dialogs_svc: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	var dialog_count: int = dialogs_svc.get_stack_count() if dialogs_svc != null else 0

	var router_svc: SceneRouterService = get_node_or_null("/root/SceneRouter") as SceneRouterService
	var scene_path: String = router_svc.get_current_scene_path() if router_svc != null else ""
	if scene_path.is_empty() and get_tree() != null and get_tree().current_scene != null:
		scene_path = get_tree().current_scene.scene_file_path

	_metrics_label.text = (
		"FPS: %.0f (%.1f ms) | Mem: %.1f MB | VRAM: %.1f MB | Orphans: %d | v%s\n"
		+ "VP: %dx%d | Win: %dx%d | Safe: L%d T%d R%d B%d\n"
		+ "Locale: %s | Dialogs: %d | Scene: %s"
	) % [
		fps,
		frame_ms,
		mem_mb,
		vram_mb,
		orphans,
		ver,
		int(vp_size.x),
		int(vp_size.y),
		win_size.x,
		win_size.y,
		insets.x,
		insets.y,
		insets.z,
		insets.w,
		locale,
		dialog_count,
		scene_path.get_file() if not scene_path.is_empty() else "-",
	]


func _process(delta: float) -> void:
	if not _overlay_visible:
		return
	_metrics_timer_acc += delta
	if _metrics_timer_acc >= REFRESH_INTERVAL_SEC:
		_metrics_timer_acc = 0.0
		refresh_metrics()


func _input(event: InputEvent) -> void:
	if not is_feature_available():
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_F12:
			if not _debug_mode_unlocked:
				set_debug_mode_unlocked(true)
			toggle_overlay()


func _prune_version_taps(now_ms: int) -> void:
	var kept: Array[int] = []
	for ts: int in _version_tap_times:
		if now_ms - ts <= VERSION_TAP_WINDOW_MS:
			kept.append(ts)
	_version_tap_times = kept


func _get_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var rect_size: Vector2 = vp.get_visible_rect().size
		if rect_size.x > 0.0 and rect_size.y > 0.0:
			return rect_size
	return Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1080)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 1920))
	)


func _resolve_display_insets() -> Vector4i:
	if SafeAreaContainer.is_mobile_platform():
		return SafeAreaContainer.compute_viewport_insets(
			DisplayServer.get_display_safe_area(),
			DisplayServer.window_get_size(),
			_get_viewport_size()
		)
	if SafeAreaContainer.is_desktop_simulation_enabled():
		return SafeAreaContainer.get_desktop_simulation_insets()
	return Vector4i.ZERO


func _update_safe_area_guide_visuals() -> void:
	if _safe_area_guide == null or not is_instance_valid(_safe_area_guide):
		return
	_safe_area_guide.insets = _resolve_display_insets()
	_safe_area_guide.visible = _safe_area_guide_enabled
	_safe_area_guide.queue_redraw()


func _update_logs_label() -> void:
	if _logs_label == null or not is_instance_valid(_logs_label):
		return
	var combined: Array[String] = _file_logs.duplicate()
	for entry: String in _ring_logs:
		if not combined.has(entry):
			combined.append(entry)
	if combined.is_empty():
		_logs_label.text = "Logs: (empty)"
		return
	var display_start: int = maxi(0, combined.size() - 8)
	var lines: PackedStringArray = PackedStringArray()
	for idx: int in range(display_start, combined.size()):
		lines.append(combined[idx])
	_logs_label.text = "\n".join(lines)


func _ensure_ui() -> void:
	if _layer != null and is_instance_valid(_layer):
		return
	_layer = CanvasLayer.new()
	_layer.name = "DebugOverlayLayer"
	_layer.layer = UiLayers.DEBUG_OVERLAY
	add_child(_layer)

	_safe_area_guide = _SafeAreaGuideControl.new()
	_safe_area_guide.name = "SafeAreaGuide"
	_safe_area_guide.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_area_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_area_guide.visible = false
	_layer.add_child(_safe_area_guide)

	_panel_safe_area = SafeAreaContainer.new()
	_panel_safe_area.name = "DebugPanelSafeArea"
	_panel_safe_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_safe_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_safe_area.base_margin_left = 16
	_panel_safe_area.base_margin_top = 16
	_panel_safe_area.base_margin_right = 16
	_panel_safe_area.base_margin_bottom = 16
	_panel_safe_area.visible = false
	_layer.add_child(_panel_safe_area)

	_panel = PanelContainer.new()
	_panel.name = "DebugPanel"
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.92)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.35, 0.72, 0.95, 0.85)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override(&"panel", style)
	_panel_safe_area.add_child(_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 12)
	_panel.add_child(vbox)

	_metrics_label = Label.new()
	_metrics_label.name = "MetricsLabel"
	_metrics_label.add_theme_font_size_override(&"font_size", 40)
	_metrics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_metrics_label)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override(&"separation", 12)
	vbox.add_child(btn_row)

	_guide_btn = Button.new()
	_guide_btn.text = "SafeArea: OFF"
	_guide_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_btn.custom_minimum_size = Vector2(0.0, 64.0)
	_guide_btn.add_theme_font_size_override(&"font_size", 40)
	_guide_btn.pressed.connect(toggle_safe_area_guide)
	btn_row.add_child(_guide_btn)

	_refresh_logs_btn = Button.new()
	_refresh_logs_btn.text = "Logs"
	_refresh_logs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_refresh_logs_btn.custom_minimum_size = Vector2(0.0, 64.0)
	_refresh_logs_btn.add_theme_font_size_override(&"font_size", 40)
	_refresh_logs_btn.pressed.connect(refresh_logs_from_file)
	btn_row.add_child(_refresh_logs_btn)

	_sandbox_btn = Button.new()
	_sandbox_btn.name = "SandboxButton"
	_sandbox_btn.text = "Sandbox"
	_sandbox_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_btn.custom_minimum_size = Vector2(0.0, 64.0)
	_sandbox_btn.add_theme_font_size_override(&"font_size", 40)
	_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	btn_row.add_child(_sandbox_btn)

	_reset_settings_btn = Button.new()
	_reset_settings_btn.text = "Reset DB"
	_reset_settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_settings_btn.custom_minimum_size = Vector2(0.0, 64.0)
	_reset_settings_btn.add_theme_font_size_override(&"font_size", 40)
	_reset_settings_btn.pressed.connect(_on_reset_db_pressed)
	btn_row.add_child(_reset_settings_btn)

	_close_btn = Button.new()
	_close_btn.text = "X"
	_close_btn.custom_minimum_size = Vector2(72.0, 64.0)
	_close_btn.add_theme_font_size_override(&"font_size", 40)
	_close_btn.pressed.connect(hide_overlay)
	btn_row.add_child(_close_btn)

	_logs_label = Label.new()
	_logs_label.name = "LogsLabel"
	_logs_label.add_theme_font_size_override(&"font_size", 36)
	_logs_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_logs_label.text = "Logs: (empty)"
	vbox.add_child(_logs_label)


func _disconnect_ui_signals() -> void:
	if _guide_btn != null and is_instance_valid(_guide_btn) and _guide_btn.pressed.is_connected(toggle_safe_area_guide):
		_guide_btn.pressed.disconnect(toggle_safe_area_guide)
	if _refresh_logs_btn != null and is_instance_valid(_refresh_logs_btn) and _refresh_logs_btn.pressed.is_connected(refresh_logs_from_file):
		_refresh_logs_btn.pressed.disconnect(refresh_logs_from_file)
	if _sandbox_btn != null and is_instance_valid(_sandbox_btn) and _sandbox_btn.pressed.is_connected(_on_sandbox_pressed):
		_sandbox_btn.pressed.disconnect(_on_sandbox_pressed)
	if _reset_settings_btn != null and is_instance_valid(_reset_settings_btn) and _reset_settings_btn.pressed.is_connected(_on_reset_db_pressed):
		_reset_settings_btn.pressed.disconnect(_on_reset_db_pressed)
	if _close_btn != null and is_instance_valid(_close_btn) and _close_btn.pressed.is_connected(hide_overlay):
		_close_btn.pressed.disconnect(hide_overlay)


func _on_sandbox_pressed() -> void:
	hide_overlay()
	var router: SceneRouterService = get_node_or_null("/root/SceneRouter") as SceneRouterService
	if router == null:
		router = SceneRouterService.instance
	if router != null:
		router.change_scene(SANDBOX_SCENE_PATH)


func reset_db_to_configuration() -> bool:
	var dialogs_svc: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	if dialogs_svc == null:
		dialogs_svc = DialogService.instance
	if dialogs_svc != null:
		dialogs_svc.close_all()
	var gs: GameStateService = get_node_or_null("/root/GameState") as GameStateService
	if gs == null:
		gs = GameStateService.instance
	if gs != null:
		gs.reload_configuration_from_disk()
	var settings_svc: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
	if settings_svc == null:
		settings_svc = AppSettingsService.instance
	var ok: bool = false
	if settings_svc != null:
		ok = settings_svc.reset_all_settings()
	var team_cfg_name: String = "none"
	var member_count: int = 0
	if gs != null:
		var team_cfg: StarterTeamConfig = gs.get_starter_team_config()
		if team_cfg != null:
			team_cfg_name = team_cfg.resource_path.get_file() if not team_cfg.resource_path.is_empty() else "inline"
		var cur_team: Team = gs.get_team()
		if cur_team != null:
			member_count = cur_team.members.size()
	log_message("DB reset to GameConfiguration (team=%s, members=%d)." % [team_cfg_name, member_count])
	var toasts_svc: ToastService = get_node_or_null("/root/Toasts") as ToastService
	if toasts_svc == null:
		toasts_svc = ToastService.instance
	if toasts_svc != null:
		toasts_svc.show_success(tr("SETTINGS_RESET_DONE"))
	refresh_metrics()
	return ok


func _on_reset_db_pressed() -> void:
	reset_db_to_configuration()
