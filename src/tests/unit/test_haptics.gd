extends GutTest

## Unit tests for HapticsService (/root/Haptics autoload), presets, cooldown
## throttling, enable toggle, and DatabaseService persistence.

const TEST_HAPTICS_DB: String = "user://test_haptics_unit.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_HAPTICS_DB)
	Haptics.reset_defaults()


func after_each() -> void:
	Haptics.reset_defaults()
	DatabaseService.remove_database_files(TEST_HAPTICS_DB)


func test_autoload_registered() -> void:
	var autoload_node: Node = get_node_or_null("/root/Haptics")
	assert_not_null(autoload_node, "Haptics autoload should be registered at /root/Haptics.")
	assert_true(autoload_node is HapticsService)
	assert_eq(HapticsService.instance, autoload_node)


func test_presets_custom_handler_and_signals() -> void:
	var svc: HapticsService = HapticsService.new()
	add_child_autofree(svc)
	svc.set_min_interval_ms(0)
	watch_signals(svc)

	var recorded: Array[Array] = []
	svc.set_vibration_handler(func(duration_ms: int, amplitude: float) -> void:
		recorded.append([duration_ms, amplitude])
	)

	assert_true(svc.tap())
	assert_true(svc.light())
	assert_true(svc.medium())
	assert_true(svc.heavy())
	assert_true(svc.confirm())
	assert_true(svc.warning())
	assert_true(svc.error())

	assert_eq(svc.get_trigger_count(), 7)
	assert_eq(recorded.size(), 7)
	assert_eq(svc.get_last_preset(), int(HapticsService.Preset.ERROR))
	assert_eq(svc.get_last_duration_ms(), 80)
	assert_almost_eq(svc.get_last_amplitude(), 1.0, 0.001)
	assert_signal_emit_count(svc, "haptic_triggered", 7)


func test_disabled_guard_and_cooldown_throttling() -> void:
	var svc: HapticsService = HapticsService.new()
	add_child_autofree(svc)
	svc.set_min_interval_ms(60)
	watch_signals(svc)

	assert_true(svc.tap())
	assert_false(svc.tap(), "Immediate second tap within cooldown should be throttled.")
	assert_true(svc.trigger(HapticsService.Preset.CONFIRM, true), "ignore_cooldown=true should bypass throttle.")
	assert_eq(svc.get_trigger_count(), 2)

	OS.delay_msec(70)
	assert_true(svc.tap(), "Tap should succeed after cooldown elapses.")
	assert_eq(svc.get_trigger_count(), 3)

	svc.set_enabled(false)
	assert_signal_emitted_with_parameters(svc, "enabled_changed", [false])
	assert_false(svc.tap(), "Disabled HapticsService must not trigger.")
	assert_false(svc.vibrate(25, 0.5, -1, true))
	assert_eq(svc.get_trigger_count(), 3)


func test_database_persistence_round_trip() -> void:
	var svc: HapticsService = HapticsService.new()
	add_child_autofree(svc)
	svc.set_enabled(false)

	var db: DatabaseService = DatabaseService.new(TEST_HAPTICS_DB)
	assert_true(db.open(), "Database should open: %s" % db.last_error)
	assert_true(svc.save_settings_to_db(db))
	db.close()

	var reloaded: HapticsService = HapticsService.new()
	add_child_autofree(reloaded)
	assert_true(reloaded.is_enabled())

	var db_read: DatabaseService = DatabaseService.new(TEST_HAPTICS_DB)
	assert_true(db_read.open(), "Database should reopen: %s" % db_read.last_error)
	assert_true(reloaded.load_settings_from_db(db_read))
	db_read.close()

	assert_false(reloaded.is_enabled(), "Disabled haptics setting should persist across DB reopen.")
