extends GutTest

## Unit tests for AudioManager, default_bus_layout.tres, Audio autoload,
## pooling/throttling, music/ambient channels, and DatabaseService settings persistence.

const TEST_AUDIO_DB: String = "user://test_audio_settings.db"


static func _make_test_wav(duration_sec: float = 0.1) -> AudioStreamWAV:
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
	DatabaseService.remove_database_files(TEST_AUDIO_DB)
	Audio.reset_defaults()
	Audio.stop_music()
	Audio.stop_ambient()
	Audio.stop_all_one_shots()


func after_each() -> void:
	Audio.stop_music()
	Audio.stop_ambient()
	Audio.stop_all_one_shots()
	Audio.reset_defaults()
	DatabaseService.remove_database_files(TEST_AUDIO_DB)


func test_autoload_and_standard_buses_configured() -> void:
	var autoload_node: Node = get_node_or_null("/root/Audio")
	assert_not_null(autoload_node, "Audio autoload should be registered at /root/Audio.")
	assert_true(autoload_node is AudioManager, "Audio autoload should be an AudioManager instance.")

	for bus_name: StringName in AudioManager.ALL_BUSES:
		var idx: int = AudioServer.get_bus_index(bus_name)
		assert_ne(idx, -1, "Expected audio bus '%s' to exist." % String(bus_name))

	for sub_bus: StringName in AudioManager.SUB_BUSES:
		var sub_idx: int = AudioServer.get_bus_index(sub_bus)
		assert_eq(
			AudioServer.get_bus_send(sub_idx),
			AudioManager.BUS_MASTER,
			"Bus '%s' should route to Master." % String(sub_bus)
		)


func test_bus_volume_mute_signals_and_effective_audibility() -> void:
	var am: AudioManager = AudioManager.new(4)
	add_child_autofree(am)
	watch_signals(am)

	am.set_bus_volume(AudioManager.BUS_SFX, 1.5)
	assert_almost_eq(am.get_bus_volume(AudioManager.BUS_SFX), 1.0, 0.0001)
	assert_signal_emitted_with_parameters(am, "bus_volume_changed", [AudioManager.BUS_SFX, 1.0])

	am.set_bus_volume(AudioManager.BUS_SFX, -0.2)
	assert_almost_eq(am.get_bus_volume(AudioManager.BUS_SFX), 0.0, 0.0001)
	var sfx_idx: int = AudioServer.get_bus_index(AudioManager.BUS_SFX)
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx_idx), AudioManager.SILENT_DB, 0.01)

	am.set_bus_volume(AudioManager.BUS_SFX, 0.5)
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx_idx), linear_to_db(0.5), 0.01)
	assert_true(am.is_bus_effectively_audible(AudioManager.BUS_SFX))

	am.set_bus_muted(AudioManager.BUS_MUSIC, true)
	var music_idx: int = AudioServer.get_bus_index(AudioManager.BUS_MUSIC)
	assert_true(AudioServer.is_bus_mute(music_idx))
	assert_signal_emitted_with_parameters(am, "bus_mute_changed", [AudioManager.BUS_MUSIC, true])
	assert_false(am.is_bus_effectively_audible(AudioManager.BUS_MUSIC))

	am.set_bus_muted(AudioManager.BUS_MASTER, true)
	assert_false(am.is_bus_effectively_audible(AudioManager.BUS_SFX))
	assert_false(am.is_bus_effectively_audible(AudioManager.BUS_UI))

	# UI bus scales user-facing 0..1 volume to a 15% linear ceiling
	am.set_bus_muted(AudioManager.BUS_MASTER, false)
	var ui_idx: int = AudioServer.get_bus_index(AudioManager.BUS_UI)
	am.set_bus_volume(AudioManager.BUS_UI, 1.0)
	assert_almost_eq(am.get_bus_volume(AudioManager.BUS_UI), 1.0, 0.0001)
	assert_almost_eq(AudioServer.get_bus_volume_db(ui_idx), linear_to_db(0.15), 0.01)
	am.set_bus_volume(AudioManager.BUS_UI, 0.5)
	assert_almost_eq(am.get_bus_volume(AudioManager.BUS_UI), 0.5, 0.0001)
	assert_almost_eq(AudioServer.get_bus_volume_db(ui_idx), linear_to_db(0.075), 0.01)


func test_registered_sounds_routing_throttling_and_mute_guard() -> void:
	var am: AudioManager = AudioManager.new(4)
	add_child_autofree(am)

	var wav: AudioStreamWAV = _make_test_wav(0.2)
	am.register_sound("hit", wav, AudioManager.BUS_SFX, 60)
	am.register_sound("click", wav, AudioManager.BUS_UI, 0)
	assert_true(am.has_sound("hit"))
	assert_true(am.has_sound("click"))

	assert_true(am.play_sfx("hit", 0.0))
	assert_eq(am.get_play_count("hit"), 1)
	assert_eq(am.get_last_used_player().bus, AudioManager.BUS_SFX)

	assert_false(am.play_sfx("hit", 0.0), "Immediate repeat within cooldown should be throttled.")
	assert_eq(am.get_play_count("hit"), 1)

	assert_true(am.play_ui("click"))
	assert_eq(am.get_last_used_player().bus, AudioManager.BUS_UI)

	am.set_bus_muted(AudioManager.BUS_UI, true)
	assert_false(am.play_ui("click"), "Muted UI bus should block play_ui.")
	assert_true(am.is_bus_effectively_audible(AudioManager.BUS_SFX))

	OS.delay_msec(70)
	assert_true(am.play_sfx("hit", 0.0), "Sound should play again after cooldown elapses.")
	assert_eq(am.get_play_count("hit"), 2)


func test_music_and_ambient_channels_and_signals() -> void:
	var am: AudioManager = AudioManager.new(4)
	add_child_autofree(am)
	watch_signals(am)

	var wav_a: AudioStreamWAV = _make_test_wav(1.0)
	var wav_b: AudioStreamWAV = _make_test_wav(1.0)

	assert_true(am.play_music(wav_a, "theme_a"))
	assert_eq(am.get_current_music_id(), "theme_a")
	assert_true(am.is_music_playing())
	assert_signal_emit_count(am, "music_changed", 1)

	assert_true(am.play_music(wav_a, "theme_a"), "Idempotent play_music should return true.")
	assert_signal_emit_count(am, "music_changed", 1, "Idempotent play_music must not re-emit signal.")

	assert_true(am.play_music(wav_b, "theme_b"))
	assert_eq(am.get_current_music_id(), "theme_b")
	assert_signal_emit_count(am, "music_changed", 2)

	am.stop_music()
	assert_eq(am.get_current_music_id(), "")
	assert_false(am.is_music_playing())
	assert_signal_emit_count(am, "music_changed", 3)

	assert_true(am.play_ambient(wav_a, "wind"))
	assert_eq(am.get_current_ambient_id(), "wind")
	assert_true(am.is_ambient_playing())
	assert_signal_emit_count(am, "ambient_changed", 1)

	am.stop_ambient()
	assert_eq(am.get_current_ambient_id(), "")
	assert_false(am.is_ambient_playing())
	assert_signal_emit_count(am, "ambient_changed", 2)


func test_settings_persistence_round_trip_with_database_service() -> void:
	var am: AudioManager = AudioManager.new(4)
	add_child_autofree(am)

	var expected: Dictionary = {
		AudioManager.BUS_MASTER: {"volume": 0.90, "muted": false},
		AudioManager.BUS_MUSIC: {"volume": 0.35, "muted": true},
		AudioManager.BUS_SFX: {"volume": 0.65, "muted": false},
		AudioManager.BUS_UI: {"volume": 0.45, "muted": true},
		AudioManager.BUS_AMBIENT: {"volume": 0.25, "muted": false},
		AudioManager.BUS_VOICE: {"volume": 0.85, "muted": false},
	}
	for bus_name: StringName in AudioManager.ALL_BUSES:
		var cfg: Dictionary = expected[bus_name] as Dictionary
		am.set_bus_volume(bus_name, float(cfg["volume"]))
		am.set_bus_muted(bus_name, bool(cfg["muted"]))

	var exported_snapshot: Dictionary = am.export_settings()

	var db: DatabaseService = DatabaseService.new(TEST_AUDIO_DB)
	assert_true(db.open(), "Database should open cleanly: %s" % db.last_error)
	assert_true(am.save_settings_to_db(db), "Audio settings should save to DatabaseService.")
	db.close()

	am.reset_defaults()
	assert_almost_eq(am.get_bus_volume(AudioManager.BUS_MUSIC), 0.7, 0.001)
	assert_false(am.is_bus_muted(AudioManager.BUS_MUSIC))

	var db_reload: DatabaseService = DatabaseService.new(TEST_AUDIO_DB)
	assert_true(db_reload.open(), "Database should reopen cleanly: %s" % db_reload.last_error)
	assert_true(am.load_settings_from_db(db_reload), "Audio settings should load from DatabaseService.")
	db_reload.close()

	for bus_name: StringName in AudioManager.ALL_BUSES:
		var cfg: Dictionary = expected[bus_name] as Dictionary
		assert_almost_eq(
			am.get_bus_volume(bus_name),
			float(cfg["volume"]),
			0.001,
			"Loaded volume mismatch for bus %s" % String(bus_name)
		)
		assert_eq(
			am.is_bus_muted(bus_name),
			bool(cfg["muted"]),
			"Loaded mute flag mismatch for bus %s" % String(bus_name)
		)

	am.reset_defaults()
	am.apply_settings(exported_snapshot)
	assert_almost_eq(am.get_bus_volume(AudioManager.BUS_MUSIC), 0.35, 0.001)
	assert_true(am.is_bus_muted(AudioManager.BUS_MUSIC))


func test_audio_manifest_loads_starter_sounds() -> void:
	for sound_id: String in ["ui_click", "ui_dialog_open", "ui_dialog_close"]:
		assert_true(Audio.has_sound(sound_id), "Audio autoload should register '%s'." % sound_id)
		assert_eq(Audio.get_sound_bus(sound_id), AudioManager.BUS_UI)
		assert_not_null(Audio.get_sound_stream(sound_id))

	assert_true(Audio.has_sound("vfx_spark_burst"))
	assert_eq(Audio.get_sound_bus("vfx_spark_burst"), AudioManager.BUS_SFX)
	assert_not_null(Audio.get_sound_stream("vfx_spark_burst"))

	for sfx_id: String in CombatVisualProfile.COMBAT_SFX_IDS:
		assert_true(Audio.has_sound(sfx_id), "Audio autoload should register combat SFX '%s'." % sfx_id)
		assert_eq(Audio.get_sound_bus(sfx_id), AudioManager.BUS_SFX)
		assert_not_null(Audio.get_sound_stream(sfx_id))

	var am: AudioManager = AudioManager.new(4)
	add_child_autofree(am)
	assert_eq(am.load_manifest(), 4 + CombatVisualProfile.COMBAT_SFX_IDS.size())
	assert_true(am.play_ui("ui_click"))
	assert_true(am.play_sfx("vfx_spark_burst", 0.0))
	assert_true(am.play_sfx(CombatVisualProfile.SFX_ATTACK_MELEE, 0.0))
