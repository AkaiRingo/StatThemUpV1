class_name SettingsDialogView
extends PanelContainer

## Ready-to-use mobile Settings dialog wired to AudioManager, HapticsService,
## AppSettingsService (SQLite persistence + locale), DialogService, and ToastService.

@onready var _master_slider: HSlider = %MasterSlider
@onready var _master_mute_button: Button = %MasterMuteButton
@onready var _music_slider: HSlider = %MusicSlider
@onready var _music_mute_button: Button = %MusicMuteButton
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _sfx_mute_button: Button = %SfxMuteButton
@onready var _ui_slider: HSlider = %UiSlider
@onready var _ui_mute_button: Button = %UiMuteButton
@onready var _haptics_check_button: CheckButton = %HapticsCheckButton
@onready var _language_option_button: OptionButton = %LanguageOptionButton
@onready var _reset_data_button: Button = %ResetDataButton
@onready var _version_label: Label = %VersionLabel

var _syncing_ui: bool = false
var _bus_bindings: Array[Dictionary] = []
var _audio_override: AudioManager = null
var _haptics_override: HapticsService = null
var _settings_override: AppSettingsService = null
var _toasts_override: ToastService = null


func set_services(
	p_audio: AudioManager,
	p_haptics: HapticsService,
	p_settings: AppSettingsService,
	p_toasts: ToastService = null
) -> void:
	_audio_override = p_audio
	_haptics_override = p_haptics
	_settings_override = p_settings
	_toasts_override = p_toasts
	if is_node_ready():
		_sync_from_services()


func _ready() -> void:
	_setup_language_options()
	_sync_from_services()
	_connect_controls()
	ButtonFeedback.attach(_reset_data_button, "ui_click", HapticsService.Preset.WARNING)


func _exit_tree() -> void:
	_disconnect_controls()
	var settings_svc: AppSettingsService = _get_settings()
	if settings_svc != null and settings_svc.is_dirty():
		settings_svc.save()


func refresh_from_services() -> void:
	_sync_from_services()


func _setup_language_options() -> void:
	_language_option_button.clear()
	_language_option_button.add_item("English", 0)
	_language_option_button.set_item_metadata(0, "en")
	_language_option_button.add_item("Deutsch", 1)
	_language_option_button.set_item_metadata(1, "de")


func _get_bus_rows() -> Array[Dictionary]:
	return [
		{"bus": AudioManager.BUS_MASTER, "slider": _master_slider, "mute": _master_mute_button},
		{"bus": AudioManager.BUS_MUSIC, "slider": _music_slider, "mute": _music_mute_button},
		{"bus": AudioManager.BUS_SFX, "slider": _sfx_slider, "mute": _sfx_mute_button},
		{"bus": AudioManager.BUS_UI, "slider": _ui_slider, "mute": _ui_mute_button},
	]


func _sync_from_services() -> void:
	_syncing_ui = true
	var audio_svc: AudioManager = _get_audio()
	if audio_svc != null:
		for row: Dictionary in _get_bus_rows():
			var bus_name: StringName = row["bus"] as StringName
			var slider: HSlider = row["slider"] as HSlider
			var mute_btn: Button = row["mute"] as Button
			slider.value = audio_svc.get_bus_volume(bus_name)
			var muted: bool = audio_svc.is_bus_muted(bus_name)
			mute_btn.button_pressed = muted
			mute_btn.text = "Muted" if muted else "Mute"

	var haptics_svc: HapticsService = _get_haptics()
	if haptics_svc != null:
		_haptics_check_button.button_pressed = haptics_svc.is_enabled()

	var settings_svc: AppSettingsService = _get_settings()
	var current_locale: String = settings_svc.get_locale() if settings_svc != null else AppSettingsService.normalize_locale(TranslationServer.get_locale())
	for idx: int in range(_language_option_button.item_count):
		if str(_language_option_button.get_item_metadata(idx)) == current_locale:
			_language_option_button.select(idx)
			break

	_update_version_label()
	_syncing_ui = false


func _update_version_label() -> void:
	var settings_svc: AppSettingsService = _get_settings()
	var ver: String = settings_svc.get_app_version() if settings_svc != null else str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	_version_label.text = "%s %s" % [tr("SETTINGS_VERSION"), ver]


func _connect_controls() -> void:
	_bus_bindings.clear()
	for row: Dictionary in _get_bus_rows():
		var bus_name: StringName = row["bus"] as StringName
		var slider: HSlider = row["slider"] as HSlider
		var mute_btn: Button = row["mute"] as Button
		var val_cb: Callable = _on_bus_slider_value_changed.bind(bus_name)
		var drag_cb: Callable = _on_bus_slider_drag_ended
		var mute_cb: Callable = _on_bus_mute_toggled.bind(bus_name, mute_btn)
		slider.value_changed.connect(val_cb)
		slider.drag_ended.connect(drag_cb)
		mute_btn.toggled.connect(mute_cb)
		_bus_bindings.append({
			"slider": slider,
			"mute": mute_btn,
			"val_cb": val_cb,
			"drag_cb": drag_cb,
			"mute_cb": mute_cb,
		})

	if not _haptics_check_button.toggled.is_connected(_on_haptics_toggled):
		_haptics_check_button.toggled.connect(_on_haptics_toggled)
	if not _language_option_button.item_selected.is_connected(_on_language_selected):
		_language_option_button.item_selected.connect(_on_language_selected)
	if not _reset_data_button.pressed.is_connected(_on_reset_pressed):
		_reset_data_button.pressed.connect(_on_reset_pressed)


func _disconnect_controls() -> void:
	for binding: Dictionary in _bus_bindings:
		var slider: HSlider = binding["slider"] as HSlider
		var mute_btn: Button = binding["mute"] as Button
		var val_cb: Callable = binding["val_cb"] as Callable
		var drag_cb: Callable = binding["drag_cb"] as Callable
		var mute_cb: Callable = binding["mute_cb"] as Callable
		if slider != null and is_instance_valid(slider):
			if slider.value_changed.is_connected(val_cb):
				slider.value_changed.disconnect(val_cb)
			if slider.drag_ended.is_connected(drag_cb):
				slider.drag_ended.disconnect(drag_cb)
		if mute_btn != null and is_instance_valid(mute_btn):
			if mute_btn.toggled.is_connected(mute_cb):
				mute_btn.toggled.disconnect(mute_cb)
	_bus_bindings.clear()

	if _haptics_check_button != null and _haptics_check_button.toggled.is_connected(_on_haptics_toggled):
		_haptics_check_button.toggled.disconnect(_on_haptics_toggled)
	if _language_option_button != null and _language_option_button.item_selected.is_connected(_on_language_selected):
		_language_option_button.item_selected.disconnect(_on_language_selected)
	if _reset_data_button != null and _reset_data_button.pressed.is_connected(_on_reset_pressed):
		_reset_data_button.pressed.disconnect(_on_reset_pressed)


func _on_bus_slider_value_changed(value: float, bus_name: StringName) -> void:
	if _syncing_ui:
		return
	var audio_svc: AudioManager = _get_audio()
	if audio_svc != null:
		audio_svc.set_bus_volume(bus_name, value)


func _on_bus_slider_drag_ended(_value_changed: bool) -> void:
	if _syncing_ui:
		return
	_save_settings()


func _on_bus_mute_toggled(toggled_on: bool, bus_name: StringName, mute_btn: Button) -> void:
	if _syncing_ui:
		return
	mute_btn.text = "Muted" if toggled_on else "Mute"
	var audio_svc: AudioManager = _get_audio()
	if audio_svc != null:
		audio_svc.set_bus_muted(bus_name, toggled_on)
		if not toggled_on:
			audio_svc.play_ui("ui_click")
	_save_settings()


func _on_haptics_toggled(toggled_on: bool) -> void:
	if _syncing_ui:
		return
	var haptics_svc: HapticsService = _get_haptics()
	if haptics_svc != null:
		haptics_svc.set_enabled(toggled_on)
		if toggled_on:
			haptics_svc.tap()
	_save_settings()


func _on_language_selected(index: int) -> void:
	if _syncing_ui:
		return
	var locale: String = str(_language_option_button.get_item_metadata(index))
	var settings_svc: AppSettingsService = _get_settings()
	if settings_svc != null:
		settings_svc.set_locale(locale, true)
	else:
		TranslationServer.set_locale(locale)
	_update_version_label()


func _on_reset_pressed() -> void:
	var dialogs_svc: DialogService = DialogService.instance
	if dialogs_svc == null:
		return
	var confirmed: bool = await dialogs_svc.confirm(
		"SETTINGS_RESET_CONFIRM_TITLE",
		"SETTINGS_RESET_CONFIRM_BODY",
		"BTN_RESET_DATA",
		"BTN_CANCEL",
		true
	)
	if not confirmed or not is_inside_tree():
		return
	var settings_svc: AppSettingsService = _get_settings()
	if settings_svc != null:
		settings_svc.reset_all_settings()
	_sync_from_services()
	var toasts_svc: ToastService = _get_toasts()
	if toasts_svc != null:
		toasts_svc.show_success(tr("SETTINGS_RESET_DONE"))


func _save_settings() -> void:
	var settings_svc: AppSettingsService = _get_settings()
	if settings_svc != null:
		settings_svc.save()


func _get_audio() -> AudioManager:
	if _audio_override != null:
		return _audio_override
	return get_node_or_null("/root/Audio") as AudioManager


func _get_haptics() -> HapticsService:
	if _haptics_override != null:
		return _haptics_override
	var node: HapticsService = get_node_or_null("/root/Haptics") as HapticsService
	return node if node != null else HapticsService.instance


func _get_settings() -> AppSettingsService:
	if _settings_override != null:
		return _settings_override
	var node: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
	return node if node != null else AppSettingsService.instance


func _get_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = get_node_or_null("/root/Toasts") as ToastService
	return node if node != null else ToastService.instance
