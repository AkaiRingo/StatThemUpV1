class_name BottomNavigationView
extends Control

## Persistent bottom navigation bar with SafeArea support, ButtonFeedback, and
## DialogService integration opening Team, Inventory, City, WorldMap, and Menu dialogs.

signal team_requested()
signal inventory_requested()
signal city_requested()
signal map_requested()
signal menu_requested()
signal battle_requested(map_id: String, stage_number: int)
signal stage_go_to_requested(map_id: String, stage_number: int)

const DEFAULT_TEAM_SCENE: PackedScene = preload("res://scenes/ui/dialogs/team_view.tscn")
const DEFAULT_INVENTORY_SCENE: PackedScene = preload("res://scenes/ui/dialogs/inventory_view.tscn")
const DEFAULT_CITY_SCENE: PackedScene = preload("res://scenes/ui/dialogs/city_view.tscn")
const DEFAULT_WORLD_MAP_SCENE: PackedScene = preload("res://scenes/ui/dialogs/world_map_view.tscn")
const DEFAULT_MENU_SCENE: PackedScene = preload("res://scenes/ui/dialogs/menu_view.tscn")

@export var team_dialog_scene: PackedScene = DEFAULT_TEAM_SCENE
@export var inventory_dialog_scene: PackedScene = DEFAULT_INVENTORY_SCENE
@export var city_dialog_scene: PackedScene = DEFAULT_CITY_SCENE
@export var world_map_dialog_scene: PackedScene = DEFAULT_WORLD_MAP_SCENE
@export var menu_dialog_scene: PackedScene = DEFAULT_MENU_SCENE
@export var use_internal_safe_area: bool = true:
	set(value):
		use_internal_safe_area = value
		if is_node_ready():
			_sync_safe_area_mode()

@onready var _safe_area: SafeAreaContainer = $SafeArea
@onready var _team_button: BottomNavButton = %TeamButton
@onready var _inventory_button: BottomNavButton = %InventoryButton
@onready var _city_button: BottomNavButton = %CityButton
@onready var _map_button: BottomNavButton = %MapButton
@onready var _menu_button: BottomNavButton = %MenuButton

var _dialogs_override: DialogService = null
var _inventory: Inventory = null
var _team: Team = null
var _game_state_override: GameStateService = null
var _active_map_view: WorldMapView = null
var _connected_inventory: Inventory = null
var _connected_game_state: GameStateService = null
var _connected_team: Team = null
var _connected_game_state_for_team: GameStateService = null
var _account_state_override: AccountState = null
var _connected_account_state: AccountState = null
var _connected_game_state_for_account: GameStateService = null
var _clock_provider: Callable = Callable()
var _city_badge_tick_accum: float = 0.0


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_inventory(inventory: Inventory) -> void:
	_inventory = inventory
	if is_node_ready():
		_bind_inventory_badge_sources()
		_bind_team_badge_sources()


func set_team(team: Team) -> void:
	_team = team
	if is_node_ready():
		_bind_team_badge_sources()


func set_game_state(service: GameStateService) -> void:
	_game_state_override = service
	if is_node_ready():
		_bind_inventory_badge_sources()
		_bind_team_badge_sources()
		_bind_city_badge_sources()


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	if is_node_ready():
		_bind_city_badge_sources()


func set_clock_provider(provider: Callable) -> void:
	_clock_provider = provider
	if is_node_ready():
		_refresh_city_badge()


func get_city_button() -> BottomNavButton:
	return _city_button


func get_team_button() -> BottomNavButton:
	return _team_button


func get_inventory_button() -> BottomNavButton:
	return _inventory_button


func open_team(team: Team = null) -> DialogView:
	var target_team: Team = team
	var game_state: GameStateService = _get_game_state()
	if target_team == null:
		target_team = _team
	if target_team == null and game_state != null:
		target_team = game_state.get_team()
	var target_inventory: Inventory = _inventory
	if target_inventory == null and game_state != null:
		target_inventory = game_state.get_inventory()
	team_requested.emit()
	var dialog: DialogView = _open_dialog(team_dialog_scene, target_team)
	if dialog != null and dialog.get_content_container().get_child_count() > 0:
		var team_view: TeamView = dialog.get_content_container().get_child(0) as TeamView
		if team_view != null and target_inventory != null:
			team_view.set_inventory(target_inventory)
	return dialog


func open_inventory(inventory: Inventory = null) -> DialogView:
	var target_inventory: Inventory = inventory
	var game_state: GameStateService = _get_game_state()
	if target_inventory == null:
		target_inventory = _inventory
	if target_inventory == null and game_state != null:
		target_inventory = game_state.get_inventory()
	var target_team: Team = _team
	if target_team == null and game_state != null:
		target_team = game_state.get_team()
	inventory_requested.emit()
	var dialog: DialogView = _open_dialog(inventory_dialog_scene, target_inventory)
	if dialog != null and dialog.get_content_container().get_child_count() > 0:
		var inv_view: InventoryView = dialog.get_content_container().get_child(0) as InventoryView
		if inv_view != null:
			if target_team != null:
				inv_view.set_team(target_team)
			if game_state != null and game_state.get_world_map_progress() != null:
				inv_view.set_world_progress(game_state.get_world_map_progress())
			if _dialogs_override != null:
				inv_view.set_dialog_service(_dialogs_override)
	return dialog


func open_city() -> DialogView:
	city_requested.emit()
	var dialog: DialogView = _open_dialog(city_dialog_scene)
	if dialog != null and dialog.get_content_container().get_child_count() > 0:
		var city_view: CityView = dialog.get_content_container().get_child(0) as CityView
		if city_view != null and _game_state_override != null:
			city_view.set_game_state(_game_state_override)
	return dialog


func open_map(progress: WorldMapProgress = null) -> DialogView:
	var target_progress: WorldMapProgress = progress
	var game_state: GameStateService = _get_game_state()
	if target_progress == null and game_state != null:
		target_progress = game_state.get_world_map_progress()
	map_requested.emit()
	_disconnect_active_map_view()
	var dialog: DialogView = _open_dialog(world_map_dialog_scene, target_progress)
	if dialog != null and dialog.get_content_container().get_child_count() > 0:
		var map_view: WorldMapView = dialog.get_content_container().get_child(0) as WorldMapView
		if map_view != null:
			_active_map_view = map_view
			map_view.set_dialog_service(_get_dialogs())
			if not map_view.stage_go_to_requested.is_connected(_on_world_map_stage_go_to_requested):
				map_view.stage_go_to_requested.connect(_on_world_map_stage_go_to_requested)
			if game_state != null and game_state.get_registry() != null:
				map_view.set_item_registry(game_state.get_registry())
	return dialog


func open_menu() -> DialogView:
	menu_requested.emit()
	return _open_dialog(menu_dialog_scene)


func _ready() -> void:
	_sync_safe_area_mode()
	for entry: Dictionary in _get_button_bindings():
		var btn: BaseButton = entry["button"] as BaseButton
		var handler: Callable = entry["handler"] as Callable
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		if not btn.pressed.is_connected(handler):
			btn.pressed.connect(handler)
	_bind_inventory_badge_sources()
	_bind_team_badge_sources()
	_bind_city_badge_sources()


func _process(delta: float) -> void:
	var acct: AccountState = _resolve_account_state()
	if acct == null or acct.research_state == null or acct.research_state.get_active_slot_count() <= 0:
		return
	_city_badge_tick_accum += delta
	if _city_badge_tick_accum < 0.5:
		return
	_city_badge_tick_accum = 0.0
	_refresh_city_badge()


func _exit_tree() -> void:
	_disconnect_inventory_badge_sources()
	_disconnect_team_badge_sources()
	_disconnect_city_badge_sources()
	_disconnect_active_map_view()
	for entry: Dictionary in _get_button_bindings():
		var btn: BaseButton = entry["button"] as BaseButton
		var handler: Callable = entry["handler"] as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(handler):
			btn.pressed.disconnect(handler)


func _get_button_bindings() -> Array[Dictionary]:
	return [
		{"button": _team_button, "handler": _on_team_button_pressed},
		{"button": _inventory_button, "handler": _on_inventory_button_pressed},
		{"button": _city_button, "handler": _on_city_button_pressed},
		{"button": _map_button, "handler": _on_map_button_pressed},
		{"button": _menu_button, "handler": _on_menu_button_pressed},
	]


func _sync_safe_area_mode() -> void:
	if _safe_area == null:
		return
	var effective_internal: bool = use_internal_safe_area and not _has_ancestor_safe_area()
	if effective_internal:
		_safe_area.apply_left = true
		_safe_area.apply_top = false
		_safe_area.apply_right = true
		_safe_area.apply_bottom = true
		_safe_area.base_margin_left = 24
		_safe_area.base_margin_top = 0
		_safe_area.base_margin_right = 24
		_safe_area.base_margin_bottom = 24
		_safe_area.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_safe_area.grow_vertical = Control.GROW_DIRECTION_BEGIN
	else:
		_safe_area.apply_left = false
		_safe_area.apply_top = false
		_safe_area.apply_right = false
		_safe_area.apply_bottom = false
		_safe_area.base_margin_left = 0
		_safe_area.base_margin_top = 0
		_safe_area.base_margin_right = 0
		_safe_area.base_margin_bottom = 0
		_safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_safe_area.grow_vertical = Control.GROW_DIRECTION_BOTH
	_safe_area.refresh_safe_area()
	custom_minimum_size.y = _safe_area.get_combined_minimum_size().y


func _has_ancestor_safe_area() -> bool:
	var p: Node = get_parent()
	while p != null:
		if p is SafeAreaContainer:
			return true
		p = p.get_parent()
	return false


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance


func _get_game_state() -> GameStateService:
	if _game_state_override != null:
		return _game_state_override
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _open_dialog(scene: PackedScene, data: Variant = null, on_close: Callable = Callable()) -> DialogView:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		push_warning("BottomNavigationView: DialogService not available.")
		return null
	if scene == null:
		push_warning("BottomNavigationView: target dialog scene is null.")
		return null
	var dialog: DialogView = dialogs_svc.open_scene(scene, data, true, on_close)
	if dialog != null and _dialogs_override != null and dialog.get_content_container().get_child_count() > 0:
		var content_node: Node = dialog.get_content_container().get_child(0)
		if content_node != null and content_node.has_method("set_dialog_service"):
			content_node.call("set_dialog_service", _dialogs_override)
	return dialog


func _on_team_button_pressed() -> void:
	open_team()


func _on_inventory_button_pressed() -> void:
	open_inventory()


func _on_city_button_pressed() -> void:
	open_city()


func _on_map_button_pressed() -> void:
	open_map()


func _on_menu_button_pressed() -> void:
	open_menu()


func _disconnect_active_map_view() -> void:
	if _active_map_view != null and is_instance_valid(_active_map_view):
		if _active_map_view.stage_go_to_requested.is_connected(_on_world_map_stage_go_to_requested):
			_active_map_view.stage_go_to_requested.disconnect(_on_world_map_stage_go_to_requested)
	_active_map_view = null


func _bind_inventory_badge_sources() -> void:
	_disconnect_inventory_badge_sources()
	if _inventory == null:
		var gs: GameStateService = _get_game_state()
		if gs != null and is_instance_valid(gs):
			_connected_game_state = gs
			if not _connected_game_state.inventory_loaded.is_connected(_on_game_state_inventory_loaded):
				_connected_game_state.inventory_loaded.connect(_on_game_state_inventory_loaded)
	var target_inv: Inventory = _inventory
	if target_inv == null and _connected_game_state != null and is_instance_valid(_connected_game_state):
		target_inv = _connected_game_state.get_inventory()
	if target_inv != null and is_instance_valid(target_inv):
		_connected_inventory = target_inv
		if not _connected_inventory.changed.is_connected(_refresh_inventory_badge):
			_connected_inventory.changed.connect(_refresh_inventory_badge)
		if not _connected_inventory.unseen_changed.is_connected(_refresh_inventory_badge):
			_connected_inventory.unseen_changed.connect(_refresh_inventory_badge)
	_refresh_inventory_badge()


func _disconnect_inventory_badge_sources() -> void:
	if _connected_inventory != null and is_instance_valid(_connected_inventory):
		if _connected_inventory.changed.is_connected(_refresh_inventory_badge):
			_connected_inventory.changed.disconnect(_refresh_inventory_badge)
		if _connected_inventory.unseen_changed.is_connected(_refresh_inventory_badge):
			_connected_inventory.unseen_changed.disconnect(_refresh_inventory_badge)
	_connected_inventory = null
	if _connected_game_state != null and is_instance_valid(_connected_game_state):
		if _connected_game_state.inventory_loaded.is_connected(_on_game_state_inventory_loaded):
			_connected_game_state.inventory_loaded.disconnect(_on_game_state_inventory_loaded)
	_connected_game_state = null


func _on_game_state_inventory_loaded(_inv: Inventory) -> void:
	_bind_inventory_badge_sources()


func _refresh_inventory_badge() -> void:
	if _inventory_button == null or not is_instance_valid(_inventory_button):
		return
	var target_inv: Inventory = _inventory
	if target_inv == null:
		var gs: GameStateService = _get_game_state()
		if gs != null and is_instance_valid(gs):
			target_inv = gs.get_inventory()
	_inventory_button.set_badge_count(target_inv.get_unseen_stack_count() if target_inv != null else 0)
	_refresh_team_badge()


func _bind_team_badge_sources() -> void:
	_disconnect_team_badge_sources()
	if _team == null:
		var gs: GameStateService = _get_game_state()
		if gs != null and is_instance_valid(gs):
			_connected_game_state_for_team = gs
			if not _connected_game_state_for_team.team_loaded.is_connected(_on_game_state_team_loaded):
				_connected_game_state_for_team.team_loaded.connect(_on_game_state_team_loaded)
	var target_team: Team = _team
	if target_team == null and _connected_game_state_for_team != null and is_instance_valid(_connected_game_state_for_team):
		target_team = _connected_game_state_for_team.get_team()
	if target_team != null and is_instance_valid(target_team):
		_connected_team = target_team
		if not _connected_team.changed.is_connected(_refresh_team_badge):
			_connected_team.changed.connect(_refresh_team_badge)
	_refresh_team_badge()


func _disconnect_team_badge_sources() -> void:
	if _connected_team != null and is_instance_valid(_connected_team):
		if _connected_team.changed.is_connected(_refresh_team_badge):
			_connected_team.changed.disconnect(_refresh_team_badge)
	_connected_team = null
	if _connected_game_state_for_team != null and is_instance_valid(_connected_game_state_for_team):
		if _connected_game_state_for_team.team_loaded.is_connected(_on_game_state_team_loaded):
			_connected_game_state_for_team.team_loaded.disconnect(_on_game_state_team_loaded)
	_connected_game_state_for_team = null


func _on_game_state_team_loaded(_team_obj: Team) -> void:
	_bind_team_badge_sources()


func _refresh_team_badge() -> void:
	if _team_button == null or not is_instance_valid(_team_button):
		return
	var gs: GameStateService = _get_game_state()
	var target_team: Team = _team if _team != null else (gs.get_team() if (gs != null and is_instance_valid(gs)) else null)
	var target_inv: Inventory = _inventory if _inventory != null else (gs.get_inventory() if (gs != null and is_instance_valid(gs)) else null)
	var actionable_count: int = _count_actionable_team_members(target_team, target_inv)
	_team_button.set_badge_count(actionable_count)


func _count_actionable_team_members(team: Team, inv: Inventory) -> int:
	if team == null:
		return 0
	var count: int = 0
	for member: Member in team.members:
		if member == null or not member.is_active or member.character == null:
			continue
		var ch: Character = member.character
		var has_stat_pts: bool = (ch.progression != null and ch.progression.available_stat_points > 0)
		var has_skill_pts: bool = (ch.get_available_skill_points() > 0)
		var has_equippable_empty_slot: bool = (inv != null and not CharacterEquipmentController.get_equippable_empty_slot_counts(ch, inv).is_empty())
		var has_empty_active_slot: bool = (
			ch.get_skills().size() < Character.MAX_EQUIPPED_ACTIVE_SKILLS
			and not ch.get_unequipped_unlocked_active_skills().is_empty()
		)
		var has_empty_passive_slot: bool = (
			ch.get_equipped_passives().size() < Character.MAX_EQUIPPED_PASSIVE_SKILLS
			and not ch.get_unequipped_unlocked_passive_skills().is_empty()
		)
		if has_stat_pts or has_skill_pts or has_equippable_empty_slot or has_empty_active_slot or has_empty_passive_slot:
			count += 1
	return count


func _on_world_map_stage_go_to_requested(map_id: String, stage_number: int) -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		dialogs_svc.close_all()
	stage_go_to_requested.emit(map_id, stage_number)


func _bind_city_badge_sources() -> void:
	_disconnect_city_badge_sources()
	if _account_state_override == null:
		var gs: GameStateService = _get_game_state()
		if gs != null and is_instance_valid(gs):
			_connected_game_state_for_account = gs
			if not _connected_game_state_for_account.account_state_loaded.is_connected(_on_game_state_account_loaded):
				_connected_game_state_for_account.account_state_loaded.connect(_on_game_state_account_loaded)
	var target_acct: AccountState = _resolve_account_state()
	if target_acct != null and is_instance_valid(target_acct):
		_connected_account_state = target_acct
		if not _connected_account_state.changed.is_connected(_refresh_city_badge):
			_connected_account_state.changed.connect(_refresh_city_badge)
	_refresh_city_badge()


func _disconnect_city_badge_sources() -> void:
	if _connected_account_state != null and is_instance_valid(_connected_account_state):
		if _connected_account_state.changed.is_connected(_refresh_city_badge):
			_connected_account_state.changed.disconnect(_refresh_city_badge)
	_connected_account_state = null
	if _connected_game_state_for_account != null and is_instance_valid(_connected_game_state_for_account):
		if _connected_game_state_for_account.account_state_loaded.is_connected(_on_game_state_account_loaded):
			_connected_game_state_for_account.account_state_loaded.disconnect(_on_game_state_account_loaded)
	_connected_game_state_for_account = null


func _on_game_state_account_loaded(_acct: AccountState) -> void:
	_bind_city_badge_sources()


func _refresh_city_badge() -> void:
	if _city_button == null or not is_instance_valid(_city_button):
		return
	var acct: AccountState = _resolve_account_state()
	var ready_count: int = LibraryResearchService.get_ready_to_claim_count(acct, _now_utc()) if acct != null else 0
	_city_button.set_badge_count(ready_count)


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = _get_game_state()
	if gs != null and is_instance_valid(gs):
		return gs.get_account_state()
	return null


func _now_utc() -> int:
	if _clock_provider.is_valid():
		return int(_clock_provider.call())
	return int(Time.get_unix_time_from_system())
