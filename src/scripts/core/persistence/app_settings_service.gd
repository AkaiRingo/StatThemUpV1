class_name AppSettingsService
extends Node

## Central persistent settings & bootstrap coordinator wrapping DatabaseService,
## AudioManager, HapticsService, and TranslationServer locale state.

signal settings_loaded()
signal settings_saved()
signal locale_changed(locale: String)
signal replay_recording_changed(enabled: bool)
signal battle_speed_changed(multiplier: float)
signal data_reset()

const SETTINGS_KEY_LOCALE: String = "app.locale"
const SETTINGS_KEY_REPLAY_RECORDING_ENABLED: String = "combat.replay_recording_enabled"
const SETTINGS_KEY_BATTLE_SPEED_MULTIPLIER: String = "combat.battle_speed_multiplier"
const DEFAULT_BATTLE_SPEED_MULTIPLIER: float = 1.0
const SETTINGS_KEY_INVENTORY_SORT_PRIMARY: String = "inventory.sort_primary"
const SETTINGS_KEY_INVENTORY_SORT_SECONDARY: String = "inventory.sort_secondary"
const SETTINGS_KEY_INVENTORY_SORT_DIRECTION: String = "inventory.sort_direction"
const DEFAULT_LOCALE: String = "en"
const SUPPORTED_LOCALES: Array[String] = ["en", "de"]

static var instance: AppSettingsService = null

var _db_path: String = DatabaseService.DEFAULT_DB_PATH
var _db: DatabaseService = null
var _audio: AudioManager = null
var _haptics: HapticsService = null
var _locale: String = DEFAULT_LOCALE
var _replay_recording_enabled: bool = true
var _battle_speed_multiplier: float = DEFAULT_BATTLE_SPEED_MULTIPLIER
var _ready_ok: bool = false
var _is_loading: bool = false
var _dirty: bool = false


func _init(
	p_db_path: String = DatabaseService.DEFAULT_DB_PATH,
	p_audio: AudioManager = null,
	p_haptics: HapticsService = null
) -> void:
	_db_path = p_db_path
	_audio = p_audio
	_haptics = p_haptics


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/AppSettings"):
		instance = self
	if _audio == null:
		_audio = get_node_or_null("/root/Audio") as AudioManager
	if _haptics == null:
		_haptics = get_node_or_null("/root/Haptics") as HapticsService

	_db = DatabaseService.new(_db_path)
	_ready_ok = _db.open()
	if not _ready_ok:
		push_error("AppSettingsService: failed opening DB '%s': %s" % [_db_path, _db.last_error])
	else:
		load_all()
	_connect_service_signals()


func _exit_tree() -> void:
	_disconnect_service_signals()
	if _db != null and _db.is_open():
		if _dirty:
			save()
		_db.checkpoint_wal()
		_db.close()
	_db = null
	_ready_ok = false
	if instance == self:
		instance = null


func is_ready() -> bool:
	return _ready_ok and _db != null and _db.is_open()


func is_dirty() -> bool:
	return _dirty


func get_database() -> DatabaseService:
	return _db


func load_all() -> bool:
	if _db == null or not _db.is_open():
		return false
	_is_loading = true
	if _audio != null:
		_audio.load_settings_from_db(_db)
	if _haptics != null:
		_haptics.load_settings_from_db(_db)

	var saved_locale: String = ""
	if _db.has_key(SETTINGS_KEY_LOCALE):
		saved_locale = _db.get_value(SETTINGS_KEY_LOCALE)
	else:
		saved_locale = OS.get_locale_language()
	_locale = normalize_locale(saved_locale)
	TranslationServer.set_locale(_locale)

	var default_rec: bool = GameConfiguration.get_replay_recording_enabled_default()
	if _db.has_key(SETTINGS_KEY_REPLAY_RECORDING_ENABLED):
		var raw_rec: String = _db.get_value(SETTINGS_KEY_REPLAY_RECORDING_ENABLED, "1" if default_rec else "0")
		_replay_recording_enabled = (raw_rec == "1" or raw_rec.to_lower() == "true")
	else:
		_replay_recording_enabled = default_rec

	if _db.has_key(SETTINGS_KEY_BATTLE_SPEED_MULTIPLIER):
		var raw_speed: String = _db.get_value(SETTINGS_KEY_BATTLE_SPEED_MULTIPLIER, str(DEFAULT_BATTLE_SPEED_MULTIPLIER)).strip_edges()
		var parsed_speed: float = float(raw_speed) if raw_speed.is_valid_float() else DEFAULT_BATTLE_SPEED_MULTIPLIER
		_battle_speed_multiplier = parsed_speed if (is_finite(parsed_speed) and parsed_speed > 0.0) else DEFAULT_BATTLE_SPEED_MULTIPLIER
	else:
		_battle_speed_multiplier = DEFAULT_BATTLE_SPEED_MULTIPLIER

	_is_loading = false
	_dirty = false
	settings_loaded.emit()
	return true


func save() -> bool:
	if _db == null or not _db.is_open():
		return false
	var ok: bool = true
	if _audio != null:
		ok = _audio.save_settings_to_db(_db) and ok
	if _haptics != null:
		ok = _haptics.save_settings_to_db(_db) and ok
	ok = _db.set_value(SETTINGS_KEY_LOCALE, _locale) and ok
	ok = _db.set_value(SETTINGS_KEY_REPLAY_RECORDING_ENABLED, "1" if _replay_recording_enabled else "0") and ok
	ok = _db.set_value(SETTINGS_KEY_BATTLE_SPEED_MULTIPLIER, str(_battle_speed_multiplier)) and ok
	if ok:
		_dirty = false
		settings_saved.emit()
	return ok


func flush_for_background() -> bool:
	if _db == null or not _db.is_open():
		return false
	var ok: bool = true
	if _dirty:
		ok = save()
	ok = _db.checkpoint_wal() and ok
	return ok


func get_locale() -> String:
	return _locale


func get_supported_locales() -> Array[String]:
	return SUPPORTED_LOCALES.duplicate()


func set_locale(raw_locale: String, persist_immediately: bool = false) -> bool:
	var normalized: String = normalize_locale(raw_locale)
	var changed: bool = _locale != normalized
	_locale = normalized
	TranslationServer.set_locale(_locale)
	if changed:
		_dirty = true
		locale_changed.emit(_locale)
	if persist_immediately:
		return save()
	return true


func is_replay_recording_enabled() -> bool:
	return _replay_recording_enabled


func set_replay_recording_enabled(enabled: bool, persist_immediately: bool = false) -> bool:
	var changed: bool = _replay_recording_enabled != enabled
	_replay_recording_enabled = enabled
	if changed:
		_dirty = true
		replay_recording_changed.emit(_replay_recording_enabled)
	if persist_immediately:
		return save()
	return true


func get_battle_speed_multiplier() -> float:
	return _battle_speed_multiplier


func set_battle_speed_multiplier(multiplier: float, persist_immediately: bool = false) -> bool:
	var safe_mult: float = multiplier if (is_finite(multiplier) and multiplier > 0.0) else DEFAULT_BATTLE_SPEED_MULTIPLIER
	var changed: bool = not is_equal_approx(_battle_speed_multiplier, safe_mult)
	_battle_speed_multiplier = safe_mult
	if changed:
		_dirty = true
		battle_speed_changed.emit(_battle_speed_multiplier)
	if persist_immediately:
		return save()
	return true


func reset_all_settings() -> bool:
	if _db == null or not _db.is_open():
		return false
	if not _db.execute("DELETE FROM kv_store;"):
		return false
	_is_loading = true
	if _audio != null:
		_audio.reset_defaults()
	if _haptics != null:
		_haptics.reset_defaults()
	_locale = DEFAULT_LOCALE
	_replay_recording_enabled = GameConfiguration.get_replay_recording_enabled_default()
	_battle_speed_multiplier = DEFAULT_BATTLE_SPEED_MULTIPLIER
	TranslationServer.set_locale(_locale)
	_is_loading = false
	var saved_ok: bool = save()
	locale_changed.emit(_locale)
	replay_recording_changed.emit(_replay_recording_enabled)
	battle_speed_changed.emit(_battle_speed_multiplier)
	data_reset.emit()
	return saved_ok


func get_app_version() -> String:
	var raw_ver: String = str(ProjectSettings.get_setting("application/config/version", "1.0.0")).strip_edges()
	return raw_ver if not raw_ver.is_empty() else "1.0.0"


func load_inventory_sorting() -> Dictionary:
	var default_primary: ItemEnums.SortProperty = ItemEnums.SortProperty.NAME
	var default_secondary: ItemEnums.SortProperty = ItemEnums.SortProperty.NAME
	var default_direction: ItemEnums.SortDirection = ItemEnums.SortDirection.ASCENDING

	if _db == null or not _db.is_open():
		return {
			"primary": default_primary,
			"secondary": default_secondary,
			"direction": default_direction,
		}

	var raw_primary: String = _db.get_value(SETTINGS_KEY_INVENTORY_SORT_PRIMARY, str(int(default_primary)))
	var raw_secondary: String = _db.get_value(SETTINGS_KEY_INVENTORY_SORT_SECONDARY, str(int(default_secondary)))
	var raw_direction: String = _db.get_value(SETTINGS_KEY_INVENTORY_SORT_DIRECTION, str(int(default_direction)))

	var valid_props: Array[ItemEnums.SortProperty] = ItemEnums.all_sort_properties()
	var valid_dirs: Array[ItemEnums.SortDirection] = ItemEnums.all_sort_directions()

	var parsed_primary: int = int(raw_primary) if raw_primary.is_valid_int() else int(default_primary)
	var parsed_secondary: int = int(raw_secondary) if raw_secondary.is_valid_int() else int(default_secondary)
	var parsed_direction: int = int(raw_direction) if raw_direction.is_valid_int() else int(default_direction)

	var primary: ItemEnums.SortProperty = parsed_primary as ItemEnums.SortProperty if valid_props.has(parsed_primary as ItemEnums.SortProperty) else default_primary
	var secondary: ItemEnums.SortProperty = parsed_secondary as ItemEnums.SortProperty if valid_props.has(parsed_secondary as ItemEnums.SortProperty) else default_secondary
	var direction: ItemEnums.SortDirection = parsed_direction as ItemEnums.SortDirection if valid_dirs.has(parsed_direction as ItemEnums.SortDirection) else default_direction

	return {
		"primary": primary,
		"secondary": secondary,
		"direction": direction,
	}


func save_inventory_sorting(
	primary: ItemEnums.SortProperty,
	secondary: ItemEnums.SortProperty,
	direction: ItemEnums.SortDirection
) -> bool:
	if _db == null or not _db.is_open():
		return false
	var ok: bool = true
	ok = _db.set_value(SETTINGS_KEY_INVENTORY_SORT_PRIMARY, str(int(primary))) and ok
	ok = _db.set_value(SETTINGS_KEY_INVENTORY_SORT_SECONDARY, str(int(secondary))) and ok
	ok = _db.set_value(SETTINGS_KEY_INVENTORY_SORT_DIRECTION, str(int(direction))) and ok
	return ok


static func normalize_locale(raw_locale: String) -> String:
	var cleaned: String = raw_locale.strip_edges().to_lower()
	if cleaned.is_empty():
		return DEFAULT_LOCALE
	var sep_idx: int = cleaned.find("_")
	if sep_idx == -1:
		sep_idx = cleaned.find("-")
	if sep_idx > 0:
		cleaned = cleaned.substr(0, sep_idx)
	if SUPPORTED_LOCALES.has(cleaned):
		return cleaned
	return DEFAULT_LOCALE


func _connect_service_signals() -> void:
	if _audio != null:
		if not _audio.bus_volume_changed.is_connected(_on_audio_volume_changed):
			_audio.bus_volume_changed.connect(_on_audio_volume_changed)
		if not _audio.bus_mute_changed.is_connected(_on_audio_mute_changed):
			_audio.bus_mute_changed.connect(_on_audio_mute_changed)
	if _haptics != null:
		if not _haptics.enabled_changed.is_connected(_on_haptics_enabled_changed):
			_haptics.enabled_changed.connect(_on_haptics_enabled_changed)


func _disconnect_service_signals() -> void:
	if _audio != null and is_instance_valid(_audio):
		if _audio.bus_volume_changed.is_connected(_on_audio_volume_changed):
			_audio.bus_volume_changed.disconnect(_on_audio_volume_changed)
		if _audio.bus_mute_changed.is_connected(_on_audio_mute_changed):
			_audio.bus_mute_changed.disconnect(_on_audio_mute_changed)
	if _haptics != null and is_instance_valid(_haptics):
		if _haptics.enabled_changed.is_connected(_on_haptics_enabled_changed):
			_haptics.enabled_changed.disconnect(_on_haptics_enabled_changed)


func _on_audio_volume_changed(_bus_name: StringName, _linear_volume: float) -> void:
	if not _is_loading:
		_dirty = true


func _on_audio_mute_changed(_bus_name: StringName, _muted: bool) -> void:
	if not _is_loading:
		_dirty = true


func _on_haptics_enabled_changed(_enabled: bool) -> void:
	if not _is_loading:
		_dirty = true
