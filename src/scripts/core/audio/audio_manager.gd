class_name AudioManager
extends Node

## Signal-driven AudioManager with pooled one-shot players, bus categories
## (Master, Music, SFX, UI, Ambient, Voice), cooldown throttling, fades,
## and optional DatabaseService settings persistence.

signal bus_volume_changed(bus_name: StringName, linear_volume: float)
signal bus_mute_changed(bus_name: StringName, muted: bool)
signal music_changed(track_id: String)
signal ambient_changed(track_id: String)

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"
const BUS_AMBIENT: StringName = &"Ambient"
const BUS_VOICE: StringName = &"Voice"

const ALL_BUSES: Array[StringName] = [
	BUS_MASTER,
	BUS_MUSIC,
	BUS_SFX,
	BUS_UI,
	BUS_AMBIENT,
	BUS_VOICE,
]
const SUB_BUSES: Array[StringName] = [
	BUS_MUSIC,
	BUS_SFX,
	BUS_UI,
	BUS_AMBIENT,
	BUS_VOICE,
]
const DEFAULT_BUS_VOLUMES: Dictionary = {
	BUS_MASTER: 1.0,
	BUS_MUSIC: 0.7,
	BUS_SFX: 0.8,
	BUS_UI: 0.8,
	BUS_AMBIENT: 0.7,
	BUS_VOICE: 0.9,
}
const BUS_VOLUME_CEILINGS: Dictionary = {
	BUS_UI: 0.15,
}

const DEFAULT_POOL_SIZE: int = 12
const MIN_LINEAR_VOLUME: float = 0.0001
const SILENT_DB: float = -80.0
const SETTINGS_KEY_PREFIX: String = "audio."
const DEFAULT_MANIFEST_PATH: String = "res://assets/audio/audio_manifest.json"

var _pool_size: int = DEFAULT_POOL_SIZE
var _players: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _last_used_player: AudioStreamPlayer = null
var _music_player: AudioStreamPlayer = null
var _ambient_player: AudioStreamPlayer = null
var _music_tween: Tween = null
var _ambient_tween: Tween = null
var _current_music_id: String = ""
var _current_ambient_id: String = ""

var _sounds: Dictionary = {}
var _last_played_ms: Dictionary = {}
var _play_counts: Dictionary = {}
var _bus_volumes: Dictionary = {}
var _bus_muted: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _initialized: bool = false
var _is_suspended: bool = false


func _init(p_pool_size: int = DEFAULT_POOL_SIZE) -> void:
	_pool_size = maxi(1, p_pool_size)


func _ready() -> void:
	_rng.randomize()
	ensure_buses()
	_ensure_players()
	if not _initialized:
		reset_defaults()
	if FileAccess.file_exists(DEFAULT_MANIFEST_PATH):
		load_manifest(DEFAULT_MANIFEST_PATH)


func ensure_buses() -> void:
	for bus_name: StringName in SUB_BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, BUS_MASTER)


func _ensure_players() -> void:
	if _players.is_empty():
		for idx: int in range(_pool_size):
			var player: AudioStreamPlayer = AudioStreamPlayer.new()
			player.name = "OneShotPlayer%d" % idx
			player.bus = BUS_SFX
			add_child(player)
			_players.append(player)
	if _music_player == null:
		_music_player = AudioStreamPlayer.new()
		_music_player.name = "MusicPlayer"
		_music_player.bus = BUS_MUSIC
		add_child(_music_player)
	if _ambient_player == null:
		_ambient_player = AudioStreamPlayer.new()
		_ambient_player.name = "AmbientPlayer"
		_ambient_player.bus = BUS_AMBIENT
		add_child(_ambient_player)


func has_bus(bus_name: StringName) -> bool:
	return AudioServer.get_bus_index(bus_name) != -1


func get_bus_names() -> Array[StringName]:
	return ALL_BUSES.duplicate()


func get_bus_volume_ceiling(bus_name: StringName) -> float:
	return maxf(MIN_LINEAR_VOLUME, float(BUS_VOLUME_CEILINGS.get(bus_name, 1.0)))


func set_bus_volume(bus_name: StringName, linear_volume: float) -> void:
	ensure_buses()
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped: float = clampf(linear_volume, 0.0, 1.0)
	_bus_volumes[bus_name] = clamped
	var effective_linear: float = clamped * get_bus_volume_ceiling(bus_name)
	var db: float = linear_to_db(effective_linear) if effective_linear > MIN_LINEAR_VOLUME else SILENT_DB
	AudioServer.set_bus_volume_db(idx, db)
	bus_volume_changed.emit(bus_name, clamped)


func get_bus_volume(bus_name: StringName) -> float:
	if _bus_volumes.has(bus_name):
		return float(_bus_volumes[bus_name])
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return 0.0
	var db: float = AudioServer.get_bus_volume_db(idx)
	if db <= SILENT_DB:
		return 0.0
	return clampf(db_to_linear(db) / get_bus_volume_ceiling(bus_name), 0.0, 1.0)


func set_bus_muted(bus_name: StringName, muted: bool) -> void:
	ensure_buses()
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	_bus_muted[bus_name] = muted
	if not (_is_suspended and bus_name == BUS_MASTER):
		AudioServer.set_bus_mute(idx, muted)
	bus_mute_changed.emit(bus_name, muted)


func is_bus_muted(bus_name: StringName) -> bool:
	if _bus_muted.has(bus_name):
		return bool(_bus_muted[bus_name])
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return false
	return AudioServer.is_bus_mute(idx)


func set_suspended(suspended: bool) -> void:
	ensure_buses()
	if _is_suspended == suspended:
		return
	_is_suspended = suspended
	var master_idx: int = AudioServer.get_bus_index(BUS_MASTER)
	if suspended:
		if master_idx != -1:
			AudioServer.set_bus_mute(master_idx, true)
		if _music_player != null:
			_music_player.stream_paused = true
		if _ambient_player != null:
			_ambient_player.stream_paused = true
	else:
		if master_idx != -1:
			AudioServer.set_bus_mute(master_idx, is_bus_muted(BUS_MASTER))
		if _music_player != null:
			_music_player.stream_paused = false
		if _ambient_player != null:
			_ambient_player.stream_paused = false


func is_suspended() -> bool:
	return _is_suspended


func is_bus_effectively_audible(bus_name: StringName) -> bool:
	if _is_suspended:
		return false
	if is_bus_muted(BUS_MASTER) or (get_bus_volume(BUS_MASTER) * get_bus_volume_ceiling(BUS_MASTER)) <= MIN_LINEAR_VOLUME:
		return false
	if bus_name != BUS_MASTER:
		if is_bus_muted(bus_name) or (get_bus_volume(bus_name) * get_bus_volume_ceiling(bus_name)) <= MIN_LINEAR_VOLUME:
			return false
	return true


func reset_defaults() -> void:
	ensure_buses()
	for bus_name: StringName in ALL_BUSES:
		set_bus_volume(bus_name, float(DEFAULT_BUS_VOLUMES.get(bus_name, 1.0)))
		set_bus_muted(bus_name, false)
	_initialized = true


func register_sound(
	sound_id: String,
	stream: AudioStream,
	bus_name: StringName = BUS_SFX,
	cooldown_ms: int = 0
) -> void:
	if sound_id.is_empty() or stream == null:
		return
	_sounds[sound_id] = {
		"stream": stream,
		"bus": bus_name,
		"cooldown_ms": maxi(0, cooldown_ms),
	}


func unregister_sound(sound_id: String) -> void:
	_sounds.erase(sound_id)
	_last_played_ms.erase(sound_id)


func load_manifest(manifest_path: String = DEFAULT_MANIFEST_PATH) -> int:
	if manifest_path.is_empty() or not FileAccess.file_exists(manifest_path):
		return 0
	var raw_text: String = FileAccess.get_file_as_string(manifest_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("AudioManager.load_manifest: Invalid JSON object in '%s'." % manifest_path)
		return 0
	var root: Dictionary = parsed as Dictionary
	var sounds_var: Variant = root.get("sounds", null)
	if not (sounds_var is Array):
		return 0

	var registered: int = 0
	for item: Variant in (sounds_var as Array):
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		var sound_id: String = str(entry.get("id", "")).strip_edges()
		var stream_path: String = str(entry.get("path", "")).strip_edges()
		if sound_id.is_empty() or stream_path.is_empty():
			continue
		var res: Resource = ResourceLoader.load(stream_path)
		if not (res is AudioStream):
			push_warning("AudioManager.load_manifest: '%s' is not an AudioStream." % stream_path)
			continue
		var bus_str: String = str(entry.get("bus", String(BUS_SFX))).strip_edges()
		var bus_name: StringName = StringName(bus_str) if not bus_str.is_empty() else BUS_SFX
		var cooldown_ms: int = maxi(0, int(entry.get("cooldown_ms", 0)))
		register_sound(sound_id, res as AudioStream, bus_name, cooldown_ms)
		registered += 1
	return registered


func has_sound(sound_id: String) -> bool:
	return _sounds.has(sound_id)


func get_registered_sound_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in _sounds.keys():
		ids.append(str(key))
	return ids


func get_sound_stream(sound_id: String) -> AudioStream:
	var entry_var: Variant = _sounds.get(sound_id, null)
	if not (entry_var is Dictionary):
		return null
	return (entry_var as Dictionary).get("stream", null) as AudioStream


func get_sound_bus(sound_id: String) -> StringName:
	var entry_var: Variant = _sounds.get(sound_id, null)
	if not (entry_var is Dictionary):
		return &""
	return (entry_var as Dictionary).get("bus", &"" ) as StringName


func get_play_count(sound_id: String) -> int:
	return int(_play_counts.get(sound_id, 0))


func clear_play_counts() -> void:
	_play_counts.clear()


func play_sound(
	sound_id: String,
	pitch_jitter: float = 0.0,
	volume_offset_db: float = 0.0,
	bus_override: StringName = &""
) -> bool:
	var entry_var: Variant = _sounds.get(sound_id, null)
	if not (entry_var is Dictionary):
		return false
	var entry: Dictionary = entry_var as Dictionary
	var stream: AudioStream = entry.get("stream", null) as AudioStream
	if stream == null:
		return false

	var target_bus: StringName = bus_override if bus_override != &"" else (entry.get("bus", BUS_SFX) as StringName)
	ensure_buses()
	_ensure_players()
	if not has_bus(target_bus) or not is_bus_effectively_audible(target_bus):
		return false

	var cooldown_ms: int = int(entry.get("cooldown_ms", 0))
	var now_ms: int = Time.get_ticks_msec()
	if cooldown_ms > 0 and _last_played_ms.has(sound_id):
		if now_ms - int(_last_played_ms[sound_id]) < cooldown_ms:
			return false
	_last_played_ms[sound_id] = now_ms

	_play_on_pool(stream, target_bus, pitch_jitter, volume_offset_db)
	_play_counts[sound_id] = int(_play_counts.get(sound_id, 0)) + 1
	return true


func play_stream(
	stream: AudioStream,
	bus_name: StringName = BUS_SFX,
	pitch_jitter: float = 0.0,
	volume_offset_db: float = 0.0
) -> bool:
	if stream == null:
		return false
	ensure_buses()
	_ensure_players()
	if not has_bus(bus_name) or not is_bus_effectively_audible(bus_name):
		return false
	_play_on_pool(stream, bus_name, pitch_jitter, volume_offset_db)
	return true


func play_sfx(
	sound_id: String,
	pitch_jitter: float = 0.04,
	volume_offset_db: float = 0.0
) -> bool:
	return play_sound(sound_id, pitch_jitter, volume_offset_db)


func play_ui(
	sound_id: String,
	pitch_jitter: float = 0.0,
	volume_offset_db: float = 0.0
) -> bool:
	return play_sound(sound_id, pitch_jitter, volume_offset_db, BUS_UI)


func play_voice(
	sound_id: String,
	pitch_jitter: float = 0.0,
	volume_offset_db: float = 0.0
) -> bool:
	return play_sound(sound_id, pitch_jitter, volume_offset_db, BUS_VOICE)


func stop_all_one_shots() -> void:
	for player: AudioStreamPlayer in _players:
		player.stop()


func get_last_used_player() -> AudioStreamPlayer:
	return _last_used_player


func _play_on_pool(
	stream: AudioStream,
	bus_name: StringName,
	pitch_jitter: float,
	volume_offset_db: float
) -> void:
	var player: AudioStreamPlayer = _acquire_player()
	player.stream = stream
	player.bus = bus_name
	player.volume_db = volume_offset_db
	player.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0
	player.play()
	_last_used_player = player


func _acquire_player() -> AudioStreamPlayer:
	for player: AudioStreamPlayer in _players:
		if not player.playing:
			return player
	var chosen: AudioStreamPlayer = _players[_pool_cursor % _players.size()]
	_pool_cursor = (_pool_cursor + 1) % _players.size()
	return chosen


func play_music(stream: AudioStream, track_id: String = "", fade_seconds: float = 0.0) -> bool:
	return _start_channel(true, stream, track_id, fade_seconds)


func play_registered_music(sound_id: String, fade_seconds: float = 0.0) -> bool:
	var stream: AudioStream = get_sound_stream(sound_id)
	if stream == null:
		return false
	return play_music(stream, sound_id, fade_seconds)


func stop_music(fade_seconds: float = 0.0) -> void:
	_stop_channel(true, fade_seconds)


func get_current_music_id() -> String:
	return _current_music_id


func is_music_playing() -> bool:
	return _music_player != null and _music_player.playing


func play_ambient(stream: AudioStream, track_id: String = "", fade_seconds: float = 0.0) -> bool:
	return _start_channel(false, stream, track_id, fade_seconds)


func play_registered_ambient(sound_id: String, fade_seconds: float = 0.0) -> bool:
	var stream: AudioStream = get_sound_stream(sound_id)
	if stream == null:
		return false
	return play_ambient(stream, sound_id, fade_seconds)


func stop_ambient(fade_seconds: float = 0.0) -> void:
	_stop_channel(false, fade_seconds)


func get_current_ambient_id() -> String:
	return _current_ambient_id


func is_ambient_playing() -> bool:
	return _ambient_player != null and _ambient_player.playing


func _kill_channel_tween(is_music: bool) -> void:
	var tw: Tween = _music_tween if is_music else _ambient_tween
	if tw != null and tw.is_valid():
		tw.kill()
	if is_music:
		_music_tween = null
	else:
		_ambient_tween = null


func _start_channel(
	is_music: bool,
	stream: AudioStream,
	track_id: String,
	fade_seconds: float
) -> bool:
	if stream == null:
		return false
	ensure_buses()
	_ensure_players()

	var player: AudioStreamPlayer = _music_player if is_music else _ambient_player
	var current_id: String = _current_music_id if is_music else _current_ambient_id
	var resolved_id: String = track_id if not track_id.is_empty() else stream.resource_path

	if not track_id.is_empty() and current_id == track_id and player.stream == stream and player.playing:
		return true

	_kill_channel_tween(is_music)
	player.stream = stream
	if is_music:
		_current_music_id = resolved_id
	else:
		_current_ambient_id = resolved_id

	if fade_seconds > 0.0 and is_inside_tree():
		player.volume_db = SILENT_DB
		player.play()
		var tw: Tween = create_tween()
		tw.tween_property(player, "volume_db", 0.0, fade_seconds)
		if is_music:
			_music_tween = tw
		else:
			_ambient_tween = tw
	else:
		player.volume_db = 0.0
		player.play()
	player.stream_paused = _is_suspended

	if is_music:
		music_changed.emit(resolved_id)
	else:
		ambient_changed.emit(resolved_id)
	return true


func _stop_channel(is_music: bool, fade_seconds: float) -> void:
	_kill_channel_tween(is_music)
	var player: AudioStreamPlayer = _music_player if is_music else _ambient_player
	var had_track: bool = (not _current_music_id.is_empty()) if is_music else (not _current_ambient_id.is_empty())
	var was_playing: bool = player != null and player.playing

	if is_music:
		_current_music_id = ""
	else:
		_current_ambient_id = ""

	if player != null and fade_seconds > 0.0 and is_inside_tree() and was_playing:
		var tw: Tween = create_tween()
		tw.tween_property(player, "volume_db", SILENT_DB, fade_seconds)
		tw.tween_callback(Callable(player, "stop"))
		if is_music:
			_music_tween = tw
		else:
			_ambient_tween = tw
	elif player != null:
		player.stop()
		player.volume_db = 0.0

	if had_track or was_playing:
		if is_music:
			music_changed.emit("")
		else:
			ambient_changed.emit("")


func export_settings() -> Dictionary:
	var data: Dictionary = {}
	for bus_name: StringName in ALL_BUSES:
		data[String(bus_name)] = {
			"volume": get_bus_volume(bus_name),
			"muted": is_bus_muted(bus_name),
		}
	return data


func apply_settings(settings: Dictionary) -> void:
	ensure_buses()
	for bus_name: StringName in ALL_BUSES:
		var key_str: String = String(bus_name)
		var entry_var: Variant = null
		if settings.has(key_str):
			entry_var = settings[key_str]
		elif settings.has(bus_name):
			entry_var = settings[bus_name]
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		if entry.has("volume"):
			set_bus_volume(bus_name, float(entry["volume"]))
		if entry.has("muted"):
			set_bus_muted(bus_name, bool(entry["muted"]))


func _bus_setting_key(bus_name: StringName, suffix: String) -> String:
	return "%s%s.%s" % [SETTINGS_KEY_PREFIX, String(bus_name).to_lower(), suffix]


func save_settings_to_db(db: DatabaseService) -> bool:
	if db == null or not db.is_open():
		return false
	if not db.begin_transaction():
		return false
	for bus_name: StringName in ALL_BUSES:
		var vol_key: String = _bus_setting_key(bus_name, "volume")
		var mute_key: String = _bus_setting_key(bus_name, "muted")
		if not db.set_value(vol_key, "%.4f" % get_bus_volume(bus_name)):
			db.rollback()
			return false
		if not db.set_value(mute_key, "1" if is_bus_muted(bus_name) else "0"):
			db.rollback()
			return false
	if not db.commit():
		db.rollback()
		return false
	return true


func load_settings_from_db(db: DatabaseService) -> bool:
	if db == null or not db.is_open():
		return false
	ensure_buses()
	for bus_name: StringName in ALL_BUSES:
		var vol_key: String = _bus_setting_key(bus_name, "volume")
		if db.has_key(vol_key):
			var raw_vol: String = db.get_value(vol_key)
			if raw_vol.is_valid_float():
				set_bus_volume(bus_name, float(raw_vol))
		var mute_key: String = _bus_setting_key(bus_name, "muted")
		if db.has_key(mute_key):
			var raw_mute: String = db.get_value(mute_key).strip_edges().to_lower()
			set_bus_muted(bus_name, raw_mute == "1" or raw_mute == "true")
	return true
