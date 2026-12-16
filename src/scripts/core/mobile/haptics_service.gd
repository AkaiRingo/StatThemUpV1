class_name HapticsService
extends Node

## Semantic handheld haptic feedback wrapper with enable toggle, cooldown
## throttling, desktop no-op fallback, and DatabaseService settings persistence.

signal enabled_changed(enabled: bool)
signal haptic_triggered(preset: int, duration_ms: int, amplitude: float)

enum Preset {
	TAP,
	LIGHT,
	MEDIUM,
	HEAVY,
	CONFIRM,
	WARNING,
	ERROR,
}

const SETTINGS_KEY_ENABLED: String = "haptics.enabled"
const DEFAULT_MIN_INTERVAL_MS: int = 20

const PRESET_CONFIG: Dictionary = {
	Preset.TAP: {"duration_ms": 15, "amplitude": 0.35},
	Preset.LIGHT: {"duration_ms": 15, "amplitude": 0.35},
	Preset.MEDIUM: {"duration_ms": 30, "amplitude": 0.65},
	Preset.HEAVY: {"duration_ms": 55, "amplitude": 1.0},
	Preset.CONFIRM: {"duration_ms": 25, "amplitude": 0.6},
	Preset.WARNING: {"duration_ms": 45, "amplitude": 0.8},
	Preset.ERROR: {"duration_ms": 80, "amplitude": 1.0},
}

static var instance: HapticsService = null

var _enabled: bool = true
var _min_interval_ms: int = DEFAULT_MIN_INTERVAL_MS
var _last_triggered_ms: int = -100000
var _trigger_count: int = 0
var _last_preset: int = -1
var _last_duration_ms: int = 0
var _last_amplitude: float = 0.0
var _vibration_handler: Callable = Callable()
var _force_supported_for_tests: bool = false


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/Haptics"):
		instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func is_supported() -> bool:
	return _force_supported_for_tests or OS.has_feature("ios") or OS.has_feature("android")


func set_force_supported_for_tests(enabled: bool) -> void:
	_force_supported_for_tests = enabled


func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	enabled_changed.emit(_enabled)


func is_enabled() -> bool:
	return _enabled


func reset_defaults() -> void:
	set_enabled(true)
	clear_history()


func set_min_interval_ms(interval_ms: int) -> void:
	_min_interval_ms = maxi(0, interval_ms)


func get_min_interval_ms() -> int:
	return _min_interval_ms


func set_vibration_handler(handler: Callable) -> void:
	_vibration_handler = handler


func clear_history() -> void:
	_trigger_count = 0
	_last_preset = -1
	_last_duration_ms = 0
	_last_amplitude = 0.0
	_last_triggered_ms = -100000


func get_trigger_count() -> int:
	return _trigger_count


func get_last_preset() -> int:
	return _last_preset


func get_last_duration_ms() -> int:
	return _last_duration_ms


func get_last_amplitude() -> float:
	return _last_amplitude


func trigger(preset: Preset, ignore_cooldown: bool = false) -> bool:
	var cfg: Dictionary = PRESET_CONFIG.get(preset, {}) as Dictionary
	if cfg.is_empty():
		return false
	var duration_ms: int = int(cfg.get("duration_ms", 15))
	var amplitude: float = float(cfg.get("amplitude", 0.5))
	return vibrate(duration_ms, amplitude, int(preset), ignore_cooldown)


func vibrate(
	duration_ms: int,
	amplitude: float = -1.0,
	preset_tag: int = -1,
	ignore_cooldown: bool = false
) -> bool:
	if not _enabled or duration_ms <= 0:
		return false

	var now_ms: int = Time.get_ticks_msec()
	if not ignore_cooldown and _min_interval_ms > 0:
		if now_ms - _last_triggered_ms < _min_interval_ms:
			return false

	_last_triggered_ms = now_ms
	_trigger_count += 1
	_last_preset = preset_tag
	_last_duration_ms = duration_ms
	_last_amplitude = amplitude

	if _vibration_handler.is_valid():
		_vibration_handler.call(duration_ms, amplitude)
	elif is_supported():
		Input.vibrate_handheld(duration_ms, amplitude)

	haptic_triggered.emit(preset_tag, duration_ms, amplitude)
	return true


func tap() -> bool:
	return trigger(Preset.TAP)


func light() -> bool:
	return trigger(Preset.LIGHT)


func medium() -> bool:
	return trigger(Preset.MEDIUM)


func heavy() -> bool:
	return trigger(Preset.HEAVY)


func confirm() -> bool:
	return trigger(Preset.CONFIRM)


func warning() -> bool:
	return trigger(Preset.WARNING)


func error() -> bool:
	return trigger(Preset.ERROR)


func save_settings_to_db(db: DatabaseService) -> bool:
	if db == null or not db.is_open():
		return false
	return db.set_value(SETTINGS_KEY_ENABLED, "1" if _enabled else "0")


func load_settings_from_db(db: DatabaseService) -> bool:
	if db == null or not db.is_open():
		return false
	if db.has_key(SETTINGS_KEY_ENABLED):
		var raw: String = db.get_value(SETTINGS_KEY_ENABLED).strip_edges().to_lower()
		set_enabled(raw == "1" or raw == "true")
	return true
