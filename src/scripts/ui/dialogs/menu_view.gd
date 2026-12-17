class_name MenuView
extends PanelContainer

## Menu dialog view presenting top-row utility buttons (Account, Settings)
## and a 4-column feature grid (Tavern, Smith) matching StatThemUpMobile's layout.

signal account_requested()
signal settings_requested()
signal tavern_requested()
signal smith_requested()

const DEFAULT_ACCOUNT_SCENE: PackedScene = preload("res://scenes/ui/dialogs/account_view.tscn")
const DEFAULT_SETTINGS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/settings_dialog_view.tscn")
const DEFAULT_TAVERN_SCENE: PackedScene = preload("res://scenes/ui/dialogs/tavern_view.tscn")
const DEFAULT_SMITH_SCENE: PackedScene = preload("res://scenes/ui/dialogs/smith_view.tscn")

@export var account_dialog_scene: PackedScene = DEFAULT_ACCOUNT_SCENE
@export var settings_dialog_scene: PackedScene = DEFAULT_SETTINGS_SCENE
@export var tavern_dialog_scene: PackedScene = DEFAULT_TAVERN_SCENE
@export var smith_dialog_scene: PackedScene = DEFAULT_SMITH_SCENE

@onready var _account_button: Button = %AccountButton
@onready var _settings_button: Button = %SettingsButton
@onready var _tavern_button: Button = %TavernButton
@onready var _smith_button: Button = %SmithButton
@onready var _game_buttons: Control = %GameButtons

var _dialogs_override: DialogService = null
var _intro_tween: Tween = null


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func open_account() -> DialogView:
	account_requested.emit()
	return _open_subdialog(account_dialog_scene)


func open_settings() -> DialogView:
	settings_requested.emit()
	return _open_subdialog(settings_dialog_scene)


func open_tavern() -> DialogView:
	tavern_requested.emit()
	return _open_subdialog(tavern_dialog_scene)


func open_smith() -> DialogView:
	smith_requested.emit()
	return _open_subdialog(smith_dialog_scene)


func _ready() -> void:
	for entry: Dictionary in _get_button_bindings():
		var btn: Button = entry["button"] as Button
		var handler: Callable = entry["handler"] as Callable
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		if not btn.pressed.is_connected(handler):
			btn.pressed.connect(handler)
	_play_intro_animations()


func _exit_tree() -> void:
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()
	_intro_tween = null
	for entry: Dictionary in _get_button_bindings():
		var btn: Button = entry["button"] as Button
		var handler: Callable = entry["handler"] as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(handler):
			btn.pressed.disconnect(handler)


func _play_intro_animations() -> void:
	var buttons: Array[Button] = [_account_button, _settings_button]
	for child: Node in _game_buttons.get_children():
		if child is Button:
			buttons.append(child as Button)

	var ft: FluentTween = FluentTween.new(self)
	var parallel_actions: Array[Callable] = []
	for btn: Button in buttons:
		parallel_actions.append(ft.scale(btn, true, Vector2(0.9, 0.9), null, 0.15))
	_intro_tween = ft.parallel(parallel_actions).play()


func _get_button_bindings() -> Array[Dictionary]:
	return [
		{"button": _account_button, "handler": _on_account_button_pressed},
		{"button": _settings_button, "handler": _on_settings_button_pressed},
		{"button": _tavern_button, "handler": _on_tavern_button_pressed},
		{"button": _smith_button, "handler": _on_smith_button_pressed},
	]


func _open_subdialog(scene: PackedScene) -> DialogView:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		push_warning("MenuView: DialogService not available.")
		return null
	if scene == null:
		push_warning("MenuView: target dialog scene is null.")
		return null
	return dialogs_svc.open_scene(scene, null, true)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _on_account_button_pressed() -> void:
	open_account()


func _on_settings_button_pressed() -> void:
	open_settings()


func _on_tavern_button_pressed() -> void:
	open_tavern()


func _on_smith_button_pressed() -> void:
	open_smith()
