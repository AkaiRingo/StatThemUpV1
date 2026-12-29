extends GutTest

## Unit tests for AppSettingsService (SQLite bootstrap, dirty tracking, i18n locale,
## reset) and AppLifecycleService (pause/resume, transient audio suspend, WAL flush,
## focus, and Android back button handling).

const TEST_SETTINGS_DB: String = "user://test_app_settings_unit.db"
const TEST_LIFECYCLE_DB: String = "user://test_lifecycle_unit.db"


static func _make_test_wav(duration_sec: float = 0.5) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 8000
	wav.stereo = false
	var sample_count: int = maxi(1, int(round(duration_sec * float(wav.mix_rate))))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(sample_count)
	pcm.fill(0)
	wav.data = pcm
	return wav


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_SETTINGS_DB)
	DatabaseService.remove_database_files(TEST_LIFECYCLE_DB)
	TranslationServer.set_locale("en")
	Audio.set_suspended(false)


func after_each() -> void:
	Audio.set_suspended(false)
	TranslationServer.set_locale("en")
	DatabaseService.remove_database_files(TEST_SETTINGS_DB)
	DatabaseService.remove_database_files(TEST_LIFECYCLE_DB)


func test_autoloads_registered() -> void:
	var settings_node: Node = get_node_or_null("/root/AppSettings")
	assert_not_null(settings_node, "AppSettings autoload should exist.")
	assert_true(settings_node is AppSettingsService)
	assert_eq(AppSettingsService.instance, settings_node)

	var lifecycle_node: Node = get_node_or_null("/root/AppLifecycle")
	assert_not_null(lifecycle_node, "AppLifecycle autoload should exist.")
	assert_true(lifecycle_node is AppLifecycleService)
	assert_eq(AppLifecycleService.instance, lifecycle_node)


func test_normalize_locale_variants() -> void:
	assert_eq(AppSettingsService.normalize_locale("en"), "en")
	assert_eq(AppSettingsService.normalize_locale("en_US"), "en")
	assert_eq(AppSettingsService.normalize_locale("de"), "de")
	assert_eq(AppSettingsService.normalize_locale("de_DE"), "de")
	assert_eq(AppSettingsService.normalize_locale("de-AT"), "de")
	assert_eq(AppSettingsService.normalize_locale("fr_FR"), "en")
	assert_eq(AppSettingsService.normalize_locale(""), "en")


func test_app_settings_persistence_locale_and_reset() -> void:
	var audio_a: AudioManager = AudioManager.new(2)
	var haptics_a: HapticsService = HapticsService.new()
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_SETTINGS_DB, audio_a, haptics_a)
	add_child_autofree(audio_a)
	add_child_autofree(haptics_a)
	add_child_autofree(settings_a)

	assert_true(settings_a.is_ready())
	assert_false(settings_a.is_dirty(), "Freshly loaded AppSettingsService should not be dirty.")

	watch_signals(settings_a)
	audio_a.set_bus_volume(AudioManager.BUS_MUSIC, 0.3)
	audio_a.set_bus_muted(AudioManager.BUS_SFX, true)
	haptics_a.set_enabled(false)
	assert_true(settings_a.set_locale("de_DE", false))
	assert_true(settings_a.set_battle_speed_multiplier(2.0, false))

	assert_true(settings_a.is_dirty())
	assert_eq(settings_a.get_locale(), "de")
	assert_eq(TranslationServer.get_locale(), "de")
	assert_eq(TranslationServer.translate("BTN_SETTINGS"), "Einstellungen")
	assert_signal_emitted_with_parameters(settings_a, "locale_changed", ["de"])

	assert_true(settings_a.save())
	assert_false(settings_a.is_dirty())
	assert_signal_emitted(settings_a, "settings_saved")

	var audio_b: AudioManager = AudioManager.new(2)
	var haptics_b: HapticsService = HapticsService.new()
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_SETTINGS_DB, audio_b, haptics_b)
	add_child_autofree(audio_b)
	add_child_autofree(haptics_b)
	add_child_autofree(settings_b)

	assert_almost_eq(audio_b.get_bus_volume(AudioManager.BUS_MUSIC), 0.3, 0.001)
	assert_true(audio_b.is_bus_muted(AudioManager.BUS_SFX))
	assert_false(haptics_b.is_enabled())
	assert_eq(settings_b.get_locale(), "de")
	assert_almost_eq(settings_b.get_battle_speed_multiplier(), 2.0, 0.001)

	assert_true(settings_b.reset_all_settings())
	assert_almost_eq(audio_b.get_bus_volume(AudioManager.BUS_MUSIC), 0.7, 0.001)
	assert_false(audio_b.is_bus_muted(AudioManager.BUS_SFX))
	assert_true(haptics_b.is_enabled())
	assert_eq(settings_b.get_locale(), "en")
	assert_almost_eq(settings_b.get_battle_speed_multiplier(), 1.0, 0.001)
	assert_eq(TranslationServer.translate("BTN_SETTINGS"), "Settings")


func test_app_lifecycle_pause_resume_focus_and_back() -> void:
	var audio_svc: AudioManager = AudioManager.new(2)
	var haptics_svc: HapticsService = HapticsService.new()
	var settings_svc: AppSettingsService = AppSettingsService.new(TEST_LIFECYCLE_DB, audio_svc, haptics_svc)
	var dialogs_svc: DialogService = DialogService.new()
	var now_box: Array[float] = [1000.0]
	var clock_fn: Callable = func() -> float: return now_box[0]
	var lifecycle: AppLifecycleService = AppLifecycleService.new(settings_svc, audio_svc, dialogs_svc, clock_fn)

	add_child_autofree(audio_svc)
	add_child_autofree(haptics_svc)
	add_child_autofree(settings_svc)
	add_child_autofree(dialogs_svc)
	add_child_autofree(lifecycle)
	watch_signals(lifecycle)

	audio_svc.set_bus_volume(AudioManager.BUS_SFX, 0.45)
	assert_true(settings_svc.is_dirty())
	assert_true(audio_svc.play_music(_make_test_wav(1.0), "loop_theme"))

	lifecycle.handle_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_true(lifecycle.is_app_paused())
	assert_true(audio_svc.is_suspended(), "Audio should be transiently suspended while paused.")
	assert_false(audio_svc.is_bus_muted(AudioManager.BUS_MASTER), "User Master mute flag must remain false.")
	assert_false(audio_svc.is_bus_effectively_audible(AudioManager.BUS_SFX))
	assert_false(settings_svc.is_dirty(), "Dirty settings should be flushed on pause.")
	assert_signal_emit_count(lifecycle, "app_paused", 1)

	# Repeated pause notification should be idempotent.
	lifecycle.handle_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_signal_emit_count(lifecycle, "app_paused", 1)

	now_box[0] = 1012.5
	lifecycle.handle_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_false(lifecycle.is_app_paused())
	assert_false(audio_svc.is_suspended())
	assert_true(audio_svc.is_bus_effectively_audible(AudioManager.BUS_SFX))
	assert_almost_eq(lifecycle.get_last_pause_duration_sec(), 12.5, 0.001)
	assert_signal_emitted_with_parameters(lifecycle, "app_resumed", [12.5])

	audio_svc.set_bus_volume(AudioManager.BUS_UI, 0.25)
	assert_true(settings_svc.is_dirty())
	lifecycle.handle_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(lifecycle.has_app_focus())
	assert_false(settings_svc.is_dirty(), "Focus out should flush dirty settings.")
	assert_signal_emit_count(lifecycle, "app_focus_lost", 1)

	lifecycle.handle_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(lifecycle.has_app_focus())
	assert_signal_emit_count(lifecycle, "app_focus_gained", 1)

	dialogs_svc.open(Control.new())
	assert_true(dialogs_svc.is_open())
	lifecycle.handle_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(dialogs_svc.is_open(), "Back request should close the open dialog first.")
	assert_signal_emit_count(lifecycle, "back_requested", 0)

	lifecycle.handle_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_signal_emit_count(lifecycle, "back_requested", 1, "Back request with no dialogs should emit back_requested.")

	audio_svc.set_bus_volume(AudioManager.BUS_MASTER, 0.9)
	assert_true(settings_svc.is_dirty())
	lifecycle.handle_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(settings_svc.is_dirty(), "Close request should flush dirty settings.")
	assert_signal_emit_count(lifecycle, "quit_requested", 1)
