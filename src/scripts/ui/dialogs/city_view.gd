class_name CityView
extends PanelContainer

## City dialog view presenting a 4-column feature grid (Tavern, Smith, Library)
## with Library research ready-to-claim badge support.

signal tavern_requested()
signal smith_requested()
signal library_requested()

const DEFAULT_TAVERN_SCENE: PackedScene = preload("res://scenes/ui/dialogs/tavern_view.tscn")
const DEFAULT_SMITH_SCENE: PackedScene = preload("res://scenes/ui/dialogs/smith_view.tscn")
const DEFAULT_LIBRARY_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_view.tscn")

@export var tavern_dialog_scene: PackedScene = DEFAULT_TAVERN_SCENE
@export var smith_dialog_scene: PackedScene = DEFAULT_SMITH_SCENE
@export var library_dialog_scene: PackedScene = DEFAULT_LIBRARY_SCENE

@onready var _tavern_button: Button = %TavernButton
@onready var _smith_button: Button = %SmithButton
@onready var _library_button: Button = %LibraryButton
@onready var _library_badge_icon: TextureRect = %LibraryBadgeIcon
@onready var _city_buttons: Control = %CityButtons

var _dialogs_override: DialogService = null
var _game_state_override: GameStateService = null
var _account_state_override: AccountState = null
var _connected_account_state: AccountState = null
var _clock_provider: Callable = Callable()
var _badge_tick_accum: float = 0.0
var _intro_tween: Tween = null


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_game_state(service: GameStateService) -> void:
	_game_state_override = service
	_connect_account_signals()
	if is_node_ready():
		_refresh_library_badge()


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	_connect_account_signals()
	if is_node_ready():
		_refresh_library_badge()


func set_clock_provider(provider: Callable) -> void:
	_clock_provider = provider
	if is_node_ready():
		_refresh_library_badge()


func is_library_badge_visible() -> bool:
	return _library_badge_icon != null and _library_badge_icon.visible


func open_tavern() -> DialogView:
	tavern_requested.emit()
	return _open_subdialog(tavern_dialog_scene)


func open_smith() -> DialogView:
	smith_requested.emit()
	var dlg: DialogView = _open_subdialog(smith_dialog_scene)
	if dlg != null and dlg.get_content_container().get_child_count() > 0:
		var smith_view: SmithView = dlg.get_content_container().get_child(0) as SmithView
		if smith_view != null:
			var gs: GameStateService = _game_state_override if _game_state_override != null else GameStateService.instance
			if gs != null:
				smith_view.set_services(
					_get_dialogs(),
					gs.get_inventory(),
					gs.get_account_state(),
					gs.get_registry(),
					gs.get_world_map_progress(),
					null
				)
			elif _dialogs_override != null:
				smith_view.set_dialog_service(_dialogs_override)
	return dlg


func open_library() -> DialogView:
	library_requested.emit()
	var dlg: DialogView = _open_subdialog(library_dialog_scene)
	if dlg != null and dlg.get_content_container().get_child_count() > 0:
		var lib_view: LibraryView = dlg.get_content_container().get_child(0) as LibraryView
		if lib_view != null:
			var gs: GameStateService = _game_state_override if _game_state_override != null else GameStateService.instance
			if gs != null:
				lib_view.set_services(
					_get_dialogs(),
					gs.get_team(),
					gs.get_inventory(),
					gs.get_account_state(),
					gs.get_registry(),
					gs.get_world_map_progress(),
					null
				)
			elif _dialogs_override != null:
				lib_view.set_dialog_service(_dialogs_override)
			if _clock_provider.is_valid():
				lib_view.set_clock_provider(_clock_provider)
	return dlg


func _ready() -> void:
	for entry: Dictionary in _get_button_bindings():
		var btn: Button = entry["button"] as Button
		var handler: Callable = entry["handler"] as Callable
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		if not btn.pressed.is_connected(handler):
			btn.pressed.connect(handler)
	_connect_account_signals()
	_refresh_library_badge()
	_play_intro_animations()


func _process(delta: float) -> void:
	var acct: AccountState = _resolve_account_state()
	if acct == null or acct.research_state == null or acct.research_state.get_active_slot_count() <= 0:
		return
	_badge_tick_accum += delta
	if _badge_tick_accum < 0.5:
		return
	_badge_tick_accum = 0.0
	_refresh_library_badge()


func _exit_tree() -> void:
	_disconnect_account_signals()
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()
	_intro_tween = null
	for entry: Dictionary in _get_button_bindings():
		var btn: Button = entry["button"] as Button
		var handler: Callable = entry["handler"] as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(handler):
			btn.pressed.disconnect(handler)


func _connect_account_signals() -> void:
	var target_acct: AccountState = _resolve_account_state()
	if target_acct == _connected_account_state:
		return
	_disconnect_account_signals()
	if target_acct != null and is_instance_valid(target_acct):
		_connected_account_state = target_acct
		if not _connected_account_state.changed.is_connected(_refresh_library_badge):
			_connected_account_state.changed.connect(_refresh_library_badge)


func _disconnect_account_signals() -> void:
	if _connected_account_state != null and is_instance_valid(_connected_account_state):
		if _connected_account_state.changed.is_connected(_refresh_library_badge):
			_connected_account_state.changed.disconnect(_refresh_library_badge)
	_connected_account_state = null


func _refresh_library_badge() -> void:
	if _library_badge_icon == null or not is_instance_valid(_library_badge_icon):
		return
	var acct: AccountState = _resolve_account_state()
	_library_badge_icon.visible = (acct != null and LibraryResearchService.has_ready_to_claim(acct, _now_utc()))


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = _game_state_override if _game_state_override != null else GameStateService.instance
	if gs != null and is_instance_valid(gs):
		return gs.get_account_state()
	return null


func _now_utc() -> int:
	if _clock_provider.is_valid():
		return int(_clock_provider.call())
	return int(Time.get_unix_time_from_system())


func _play_intro_animations() -> void:
	var buttons: Array[Button] = []
	for child: Node in _city_buttons.get_children():
		if child is Button:
			buttons.append(child as Button)

	var ft: FluentTween = FluentTween.new(self)
	var parallel_actions: Array[Callable] = []
	for btn: Button in buttons:
		parallel_actions.append(ft.scale(btn, true, Vector2(0.9, 0.9), null, 0.15))
	_intro_tween = ft.parallel(parallel_actions).play()


func _get_button_bindings() -> Array[Dictionary]:
	return [
		{"button": _tavern_button, "handler": _on_tavern_button_pressed},
		{"button": _smith_button, "handler": _on_smith_button_pressed},
		{"button": _library_button, "handler": _on_library_button_pressed},
	]


func _open_subdialog(scene: PackedScene) -> DialogView:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		push_warning("CityView: DialogService not available.")
		return null
	if scene == null:
		push_warning("CityView: target dialog scene is null.")
		return null
	return dialogs_svc.open_scene(scene, null, true)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _on_tavern_button_pressed() -> void:
	open_tavern()


func _on_smith_button_pressed() -> void:
	open_smith()


func _on_library_button_pressed() -> void:
	open_library()
