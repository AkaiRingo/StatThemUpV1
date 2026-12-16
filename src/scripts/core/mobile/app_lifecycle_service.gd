class_name AppLifecycleService
extends Node

## Central OS lifecycle handler for mobile pause/resume, focus changes,
## Android hardware back button routing, WAL checkpoint flushing, and audio suspend.

signal app_paused()
signal app_resumed(paused_duration_sec: float)
signal app_focus_lost()
signal app_focus_gained()
signal back_requested()
signal quit_requested()

static var instance: AppLifecycleService = null

var auto_mute_audio_on_pause: bool = true
var auto_flush_settings_on_pause: bool = true
var auto_handle_back_for_dialogs: bool = true

var _settings: AppSettingsService = null
var _audio: AudioManager = null
var _dialogs: DialogService = null
var _clock_provider: Callable = Callable()

var _is_paused: bool = false
var _has_focus: bool = true
var _paused_at_unix: float = 0.0
var _last_pause_duration_sec: float = 0.0


func _init(
	p_settings: AppSettingsService = null,
	p_audio: AudioManager = null,
	p_dialogs: DialogService = null,
	p_clock_provider: Callable = Callable()
) -> void:
	_settings = p_settings
	_audio = p_audio
	_dialogs = p_dialogs
	_clock_provider = p_clock_provider


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/AppLifecycle"):
		instance = self
	if _settings == null:
		_settings = get_node_or_null("/root/AppSettings") as AppSettingsService
	if _audio == null:
		_audio = get_node_or_null("/root/Audio") as AudioManager
	if _dialogs == null:
		_dialogs = get_node_or_null("/root/Dialogs") as DialogService


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _notification(what: int) -> void:
	handle_notification(what)


func handle_notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_handle_paused()
		NOTIFICATION_APPLICATION_RESUMED:
			_handle_resumed()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_handle_focus_out()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_handle_focus_in()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_handle_go_back()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_handle_close_request()


func is_app_paused() -> bool:
	return _is_paused


func has_app_focus() -> bool:
	return _has_focus


func get_last_pause_duration_sec() -> float:
	return _last_pause_duration_sec


func _now_unix() -> float:
	if _clock_provider.is_valid():
		return float(_clock_provider.call())
	return Time.get_unix_time_from_system()


func _flush_settings() -> void:
	if not auto_flush_settings_on_pause:
		return
	if _settings != null and is_instance_valid(_settings):
		_settings.flush_for_background()


func _handle_paused() -> void:
	if _is_paused:
		return
	_is_paused = true
	_paused_at_unix = _now_unix()
	_flush_settings()
	if auto_mute_audio_on_pause and _audio != null and is_instance_valid(_audio):
		_audio.set_suspended(true)
	app_paused.emit()


func _handle_resumed() -> void:
	if not _is_paused:
		return
	_is_paused = false
	_last_pause_duration_sec = maxf(0.0, _now_unix() - _paused_at_unix)
	if auto_mute_audio_on_pause and _audio != null and is_instance_valid(_audio):
		_audio.set_suspended(false)
	app_resumed.emit(_last_pause_duration_sec)


func _handle_focus_out() -> void:
	if not _has_focus:
		return
	_has_focus = false
	_flush_settings()
	app_focus_lost.emit()


func _handle_focus_in() -> void:
	if _has_focus:
		return
	_has_focus = true
	app_focus_gained.emit()


func _handle_go_back() -> void:
	if auto_handle_back_for_dialogs and _dialogs != null and is_instance_valid(_dialogs) and _dialogs.is_open():
		_dialogs.close_current()
		return
	back_requested.emit()


func _handle_close_request() -> void:
	_flush_settings()
	quit_requested.emit()
