extends GutTest

## Unit tests for ToastService, ConfirmDialogView, SettingsDialogView,
## ButtonFeedback, SceneRouterService, and DebugOverlayService.

const SETTINGS_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/settings_dialog_view.tscn")
const TEST_SETTINGS_DIALOG_DB: String = "user://test_settings_dialog_unit.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_SETTINGS_DIALOG_DB)
	Toasts.clear()
	Dialogs.close_all()
	Haptics.reset_defaults()
	DebugOverlay.hide_overlay()
	DebugOverlay.set_safe_area_guide_enabled(false)
	DebugOverlay.clear_logs()
	SafeAreaContainer.set_desktop_simulation(false, SafeAreaContainer.DEFAULT_SIMULATED_INSETS, get_tree())
	TranslationServer.set_locale("en")


func after_each() -> void:
	Toasts.clear()
	Dialogs.close_all()
	Haptics.reset_defaults()
	DebugOverlay.hide_overlay()
	DebugOverlay.set_safe_area_guide_enabled(false)
	DebugOverlay.clear_logs()
	SafeAreaContainer.set_desktop_simulation(false, SafeAreaContainer.DEFAULT_SIMULATED_INSETS, get_tree())
	TranslationServer.set_locale("en")
	DatabaseService.remove_database_files(TEST_SETTINGS_DIALOG_DB)
	await get_tree().process_frame


func _press_confirm_button_next_frame(confirm_btn: bool) -> void:
	await get_tree().process_frame
	var current_dlg: DialogView = Dialogs.get_current_dialog()
	if current_dlg == null:
		return
	var content: Node = current_dlg.get_content_container().get_child(0)
	var btn_name: String = "%ConfirmButton" if confirm_btn else "%CancelButton"
	var btn: Button = content.get_node(btn_name) as Button
	if btn != null:
		btn.pressed.emit()


func _close_current_dialog_next_frame() -> void:
	await get_tree().process_frame
	Dialogs.close_current()


func test_toast_service_autoload_queue_dedup_and_clear() -> void:
	var autoload_node: Node = get_node_or_null("/root/Toasts")
	assert_not_null(autoload_node)
	assert_true(autoload_node is ToastService)
	assert_eq(Toasts.get_canvas_layer().layer, UiLayers.TOAST)
	assert_eq(Toasts.get_safe_area_container().mouse_filter, Control.MOUSE_FILTER_IGNORE)

	var ts: ToastService = ToastService.new()
	add_child_autofree(ts)
	ts.set_animation_duration(0.0)
	watch_signals(ts)

	ts.show_message("   ", 0.5)
	assert_false(ts.is_showing(), "Whitespace-only toast should be ignored.")

	ts.show_message("First", 0.12, ToastService.Kind.INFO)
	assert_true(ts.is_showing())
	assert_eq(ts.get_active_message(), "First")
	assert_signal_emitted_with_parameters(ts, "toast_shown", ["First", int(ToastService.Kind.INFO)])

	# Duplicate active message when queue is empty should not enqueue a second copy.
	ts.show_message("First", 0.12, ToastService.Kind.INFO)
	assert_eq(ts.get_queue_count(), 0)

	ts.show_success("Second", 0.5)
	ts.show_warning("Second", 0.5) # Duplicate tail item should be ignored.
	ts.show_error("Third", 0.5)
	assert_eq(ts.get_queue_count(), 2)

	assert_true(await wait_for_signal(ts.toast_dismissed, 1.0))
	assert_true(ts.is_showing())
	assert_eq(ts.get_active_message(), "Second")
	assert_eq(ts.get_queue_count(), 1)

	ts.clear()
	assert_false(ts.is_showing())
	assert_eq(ts.get_queue_count(), 0)
	assert_eq(ts.get_active_message(), "")


func test_confirm_dialog_returns_true_and_false() -> void:
	_press_confirm_button_next_frame(true)
	var accepted: bool = await Dialogs.confirm("Delete?", "Confirm action", "Yes", "No", true)
	assert_true(accepted)

	_press_confirm_button_next_frame(false)
	var cancelled: bool = await Dialogs.confirm("Delete?", "Confirm action")
	assert_false(cancelled)

	_close_current_dialog_next_frame()
	var dismissed: bool = await Dialogs.confirm("Delete?", "Confirm action")
	assert_false(dismissed, "Dismissing confirm dialog externally should resolve to false.")


func test_settings_dialog_view_syncs_and_updates_services() -> void:
	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_SETTINGS_DIALOG_DB, audio_svc, haptics_svc)
	var toasts_svc: ToastService = ToastService.new()
	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(toasts_svc)

	audio_svc.set_bus_volume(AudioManager.BUS_MUSIC, 0.4)
	settings_svc.save()

	var view: SettingsDialogView = SETTINGS_DIALOG_SCENE.instantiate() as SettingsDialogView
	view.set_services(audio_svc, haptics_svc, settings_svc, toasts_svc)
	add_child_autofree(view)
	view.refresh_from_services()

	var music_slider: HSlider = view.get_node("%MusicSlider") as HSlider
	var haptics_check: CheckButton = view.get_node("%HapticsCheckButton") as CheckButton
	var lang_opt: OptionButton = view.get_node("%LanguageOptionButton") as OptionButton
	var ver_lbl: Label = view.get_node("%VersionLabel") as Label

	assert_almost_eq(music_slider.value, 0.4, 0.001)
	assert_true(haptics_check.button_pressed)
	assert_true("1.0.0" in ver_lbl.text)

	haptics_check.button_pressed = false
	assert_false(haptics_svc.is_enabled(), "Toggling HapticsCheckButton should update HapticsService.")

	lang_opt.select(1)
	lang_opt.item_selected.emit(1)
	assert_eq(settings_svc.get_locale(), "de")
	assert_eq(TranslationServer.get_locale(), "de")


func test_button_feedback_triggers_haptics_and_cleans_up() -> void:
	Haptics.clear_history()
	var btn: Button = Button.new()
	btn.size = Vector2(200.0, 80.0)
	add_child_autofree(btn)
	var feedback: ButtonFeedback = ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.CONFIRM)
	assert_not_null(feedback)

	watch_signals(Haptics)
	btn.button_down.emit()
	btn.button_up.emit()
	btn.pressed.emit()

	assert_signal_emitted_with_parameters(
		Haptics,
		"haptic_triggered",
		[int(HapticsService.Preset.CONFIRM), 25, 0.6]
	)


func test_scene_router_sync_threaded_and_failure() -> void:
	var autoload_node: Node = get_node_or_null("/root/SceneRouter")
	assert_not_null(autoload_node)
	assert_true(autoload_node is SceneRouterService)
	assert_eq(SceneRouter.get_canvas_layer().layer, UiLayers.LOADING_SCREEN)

	var host: Node = Node.new()
	var local_dialogs: DialogService = DialogService.new()
	var router: SceneRouterService = SceneRouterService.new(host, local_dialogs)
	add_child_autofree(host)
	add_child_autofree(local_dialogs)
	add_child_autofree(router)
	watch_signals(router)

	local_dialogs.open(Control.new())
	assert_true(local_dialogs.is_open())

	var ok_sync: bool = await router.change_scene("res://scenes/demo_transition.tscn", 0.0, false, true)
	assert_true(ok_sync)
	assert_false(local_dialogs.is_open(), "SceneRouter should close open dialogs on scene change.")
	assert_eq(host.get_child_count(), 1)
	assert_true(host.get_child(0) is DemoTransitionView)
	assert_eq(router.get_current_scene_path(), "res://scenes/demo_transition.tscn")
	assert_false(router.is_transitioning())
	assert_signal_emitted(router, "transition_finished")

	var ok_threaded: bool = await router.change_scene("res://scenes/main.tscn", 0.0, true, true)
	assert_true(ok_threaded)
	assert_eq(host.get_child_count(), 1)
	assert_eq(host.get_child(0).name, "Main")
	assert_signal_emitted(router, "load_progress_changed")

	var ok_reload: bool = await router.reload_current_scene(0.0)
	assert_true(ok_reload)

	var ok_missing: bool = await router.change_scene("res://scenes/does_not_exist.tscn", 0.0, false, true)
	assert_false(ok_missing)
	assert_false(router.is_transitioning())
	assert_signal_emitted(router, "transition_failed")


func test_debug_overlay_gestures_safe_area_guide_and_logs() -> void:
	var autoload_node: Node = get_node_or_null("/root/DebugOverlay")
	assert_not_null(autoload_node)
	assert_true(autoload_node is DebugOverlayService)
	assert_eq(DebugOverlay.get_canvas_layer().layer, UiLayers.DEBUG_OVERLAY)

	var dbg: DebugOverlayService = DebugOverlayService.new()
	dbg.set_force_available_for_tests(true)
	add_child_autofree(dbg)
	dbg.set_process_input(false)
	watch_signals(dbg)

	assert_false(dbg.is_overlay_visible())

	# F12 toggles overlay on/off.
	var key_f12: InputEventKey = InputEventKey.new()
	key_f12.keycode = KEY_F12
	key_f12.pressed = true
	dbg._input(key_f12)
	assert_true(dbg.is_overlay_visible())
	dbg._input(key_f12)
	assert_false(dbg.is_overlay_visible())

	# 5 rapid taps in top-right corner toggle overlay on.
	var vp_size: Vector2 = dbg.get_viewport().get_visible_rect().size
	var corner_pos: Vector2 = Vector2(vp_size.x * 0.92, vp_size.y * 0.06)
	for i: int in range(DebugOverlayService.CORNER_TAP_COUNT):
		var tap_down: InputEventScreenTouch = InputEventScreenTouch.new()
		tap_down.index = 0
		tap_down.pressed = true
		tap_down.position = corner_pos
		dbg._input(tap_down)
		var tap_up: InputEventScreenTouch = InputEventScreenTouch.new()
		tap_up.index = 0
		tap_up.pressed = false
		tap_up.position = corner_pos
		dbg._input(tap_up)
	assert_true(dbg.is_overlay_visible(), "5 corner taps should toggle DebugOverlay visible.")

	# 3-finger simultaneous touch toggles overlay off.
	for finger_idx: int in range(3):
		var touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
		touch_down.index = finger_idx
		touch_down.pressed = true
		touch_down.position = Vector2(200.0 + float(finger_idx) * 40.0, 400.0)
		dbg._input(touch_down)
	assert_false(dbg.is_overlay_visible(), "3-finger touch should toggle DebugOverlay hidden.")
	for finger_idx: int in range(3):
		var touch_up: InputEventScreenTouch = InputEventScreenTouch.new()
		touch_up.index = finger_idx
		touch_up.pressed = false
		dbg._input(touch_up)

	# Safe area guide syncs desktop simulation.
	dbg.set_safe_area_guide_enabled(true)
	assert_true(dbg.is_safe_area_guide_enabled())
	assert_true(SafeAreaContainer.is_desktop_simulation_enabled())
	dbg.set_safe_area_guide_enabled(false)
	assert_false(dbg.is_safe_area_guide_enabled())
	assert_false(SafeAreaContainer.is_desktop_simulation_enabled())

	dbg.log_message("Test log entry 1")
	dbg.log_message("Test log entry 2")
	assert_eq(dbg.get_recent_logs(), ["Test log entry 1", "Test log entry 2"])
