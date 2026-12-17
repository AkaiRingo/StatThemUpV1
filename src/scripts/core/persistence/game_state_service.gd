class_name GameStateService
extends Node

## Central game-state coordinator managing the active Inventory, Team, ItemRegistry,
## and SQLite auto-persistence via AppSettingsService's DatabaseService.

signal inventory_loaded(inventory: Inventory)
signal inventory_saved(inventory: Inventory)
signal team_loaded(team: Team)
signal team_saved(team: Team)
signal state_reset()

const DEFAULT_CATALOG_PATH: String = "res://data/item_catalog.tres"
const DEFAULT_STARTER_CONFIG_PATH: String = "res://data/starter_inventory.tres"
const DEFAULT_STARTER_TEAM_CONFIG_PATH: String = "res://data/starter_team.tres"
const STARTER_SEEDED_KEY_PREFIX: String = "inventory.starter_seeded."
const TEAM_STARTER_SEEDED_KEY_PREFIX: String = "team.starter_seeded."

static var instance: GameStateService = null

var auto_save: bool = true

var _settings: AppSettingsService = null
var _registry: ItemRegistry = null
var _starter_config: StarterInventoryConfig = null
var _starter_team_config: StarterTeamConfig = null
var _use_default_resources: bool = true
var _inventory_id: String = InventoryRepository.PLAYER_INVENTORY_ID
var _team_id: String = TeamRepository.PLAYER_TEAM_ID
var _inventory: Inventory = null
var _team: Team = null
var _world_map_progress: WorldMapProgress = WorldMapProgress.new()
var _is_loading: bool = false
var _is_team_loading: bool = false
var _dirty: bool = false
var _team_dirty: bool = false


func _init(
	p_settings: AppSettingsService = null,
	p_registry: ItemRegistry = null,
	p_inventory_id: String = InventoryRepository.PLAYER_INVENTORY_ID,
	p_starter_config: StarterInventoryConfig = null,
	p_team_id: String = TeamRepository.PLAYER_TEAM_ID,
	p_starter_team_config: StarterTeamConfig = null
) -> void:
	_settings = p_settings
	_registry = p_registry
	_use_default_resources = (p_registry == null)
	_starter_config = p_starter_config
	_inventory_id = p_inventory_id if not p_inventory_id.is_empty() else InventoryRepository.PLAYER_INVENTORY_ID
	_team_id = p_team_id if not p_team_id.is_empty() else TeamRepository.PLAYER_TEAM_ID
	_starter_team_config = p_starter_team_config


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/GameState"):
		instance = self
	if _settings == null:
		var node: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
		_settings = node if node != null else AppSettingsService.instance
	if _registry == null:
		var catalog: ItemCatalog = null
		if ResourceLoader.exists(DEFAULT_CATALOG_PATH):
			catalog = ResourceLoader.load(DEFAULT_CATALOG_PATH) as ItemCatalog
		_registry = ItemRegistry.from_catalog(catalog) if catalog != null else ItemRegistry.create_default()
	if _starter_config == null and _use_default_resources and ResourceLoader.exists(DEFAULT_STARTER_CONFIG_PATH):
		_starter_config = ResourceLoader.load(DEFAULT_STARTER_CONFIG_PATH) as StarterInventoryConfig
	if _starter_team_config == null and _use_default_resources and ResourceLoader.exists(DEFAULT_STARTER_TEAM_CONFIG_PATH):
		_starter_team_config = ResourceLoader.load(DEFAULT_STARTER_TEAM_CONFIG_PATH) as StarterTeamConfig
	if _settings != null and not _settings.data_reset.is_connected(_on_settings_data_reset):
		_settings.data_reset.connect(_on_settings_data_reset)
	load_or_create_inventory()
	load_or_create_team()


func _exit_tree() -> void:
	if _settings != null and is_instance_valid(_settings) and _settings.data_reset.is_connected(_on_settings_data_reset):
		_settings.data_reset.disconnect(_on_settings_data_reset)
	if _dirty and _get_db() != null:
		save_inventory()
	if _team_dirty and _get_db() != null:
		save_team()
	_disconnect_inventory_signals()
	_disconnect_team_signals()
	if instance == self:
		instance = null


func get_registry() -> ItemRegistry:
	return _registry


func get_starter_config() -> StarterInventoryConfig:
	return _starter_config


func get_starter_team_config() -> StarterTeamConfig:
	return _starter_team_config


func get_inventory() -> Inventory:
	return _inventory


func get_team() -> Team:
	return _team


func get_world_map_progress() -> WorldMapProgress:
	return _world_map_progress


func is_dirty() -> bool:
	return _dirty


func is_team_dirty() -> bool:
	return _team_dirty


func load_or_create_inventory() -> Inventory:
	_disconnect_inventory_signals()
	_is_loading = true

	var db: DatabaseService = _get_db()
	var seeded_key: String = _starter_seeded_key()
	var already_seeded: bool = db != null and db.get_value(seeded_key, "") == "1"
	var loaded: Inventory = InventoryRepository.load_inventory(db, _registry, _inventory_id)
	if loaded == null:
		loaded = _create_initial_inventory()
		if db != null:
			InventoryRepository.save_inventory(db, loaded)
			if _has_starter_content():
				db.set_value(seeded_key, "1")
	elif _has_starter_content() and not already_seeded:
		var loaded_aurum: int = loaded.wallet.aurum if loaded.wallet != null else 0
		if loaded.stacks.is_empty() and loaded_aurum == 0:
			loaded = _create_initial_inventory()
			if db != null:
				InventoryRepository.save_inventory(db, loaded)
				db.set_value(seeded_key, "1")
		elif db != null:
			db.set_value(seeded_key, "1")

	_inventory = loaded
	_connect_inventory_signals()
	_is_loading = false
	_dirty = false
	inventory_loaded.emit(_inventory)
	return _inventory


func load_or_create_team() -> Team:
	_disconnect_team_signals()
	_is_team_loading = true

	var db: DatabaseService = _get_db()
	var seeded_key: String = _team_starter_seeded_key()
	var already_seeded: bool = db != null and db.get_value(seeded_key, "") == "1"
	var loaded: Team = TeamRepository.load_team(db, _team_id, _registry)
	if loaded == null:
		loaded = _create_initial_team()
		if db != null:
			TeamRepository.save_team(db, loaded)
			if _has_starter_team_content():
				db.set_value(seeded_key, "1")
	elif _has_starter_team_content() and not already_seeded:
		if loaded.members.is_empty():
			loaded = _create_initial_team()
			if db != null:
				TeamRepository.save_team(db, loaded)
				db.set_value(seeded_key, "1")
		elif db != null:
			db.set_value(seeded_key, "1")

	_team = loaded
	_connect_team_signals()
	_is_team_loading = false
	_team_dirty = false
	team_loaded.emit(_team)
	return _team


func save_inventory() -> bool:
	if _inventory == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = InventoryRepository.save_inventory(db, _inventory)
	if ok:
		_dirty = false
		inventory_saved.emit(_inventory)
	return ok


func save_team() -> bool:
	if _team == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = TeamRepository.save_team(db, _team)
	if ok:
		_team_dirty = false
		team_saved.emit(_team)
	return ok


func reset_game_state() -> bool:
	_disconnect_inventory_signals()
	_disconnect_team_signals()
	var db: DatabaseService = _get_db()
	var ok: bool = true
	if db != null:
		ok = InventoryRepository.delete_inventory(db, _inventory_id)
		ok = TeamRepository.delete_team(db, _team_id) and ok

	_is_loading = true
	_is_team_loading = true
	_inventory = _create_initial_inventory()
	_team = _create_initial_team()
	_world_map_progress = WorldMapProgress.new()
	if db != null:
		ok = InventoryRepository.save_inventory(db, _inventory) and ok
		ok = TeamRepository.save_team(db, _team) and ok
		if _has_starter_content():
			ok = db.set_value(_starter_seeded_key(), "1") and ok
		if _has_starter_team_content():
			ok = db.set_value(_team_starter_seeded_key(), "1") and ok
	_connect_inventory_signals()
	_connect_team_signals()
	_is_loading = false
	_is_team_loading = false
	_dirty = false
	_team_dirty = false
	inventory_loaded.emit(_inventory)
	team_loaded.emit(_team)
	state_reset.emit()
	return ok


func _starter_seeded_key() -> String:
	return STARTER_SEEDED_KEY_PREFIX + _inventory_id


func _team_starter_seeded_key() -> String:
	return TEAM_STARTER_SEEDED_KEY_PREFIX + _team_id


func _has_starter_content() -> bool:
	return _starter_config != null and _starter_config.has_starter_content()


func _has_starter_team_content() -> bool:
	return _starter_team_config != null and _starter_team_config.has_starter_content()


func _create_initial_inventory() -> Inventory:
	if _starter_config != null:
		return _starter_config.create_inventory(_registry, _inventory_id)
	return Inventory.new(GameConfig.INVENTORY_DEFAULT_SIZE, Wallet.new(0), [], _inventory_id)


func _create_initial_team() -> Team:
	if _starter_team_config != null:
		return _starter_team_config.create_team(_team_id, _registry)
	return Team.new([], _team_id)


func _get_db() -> DatabaseService:
	if _settings != null and is_instance_valid(_settings) and _settings.is_ready():
		return _settings.get_database()
	return null


func _connect_inventory_signals() -> void:
	if _inventory == null:
		return
	if not _inventory.changed.is_connected(_on_inventory_changed):
		_inventory.changed.connect(_on_inventory_changed)
	if _inventory.wallet != null and not _inventory.wallet.aurum_changed.is_connected(_on_aurum_changed):
		_inventory.wallet.aurum_changed.connect(_on_aurum_changed)


func _disconnect_inventory_signals() -> void:
	if _inventory == null:
		return
	if _inventory.changed.is_connected(_on_inventory_changed):
		_inventory.changed.disconnect(_on_inventory_changed)
	if _inventory.wallet != null and _inventory.wallet.aurum_changed.is_connected(_on_aurum_changed):
		_inventory.wallet.aurum_changed.disconnect(_on_aurum_changed)


func _connect_team_signals() -> void:
	if _team == null:
		return
	if not _team.changed.is_connected(_on_team_changed):
		_team.changed.connect(_on_team_changed)


func _disconnect_team_signals() -> void:
	if _team == null:
		return
	if _team.changed.is_connected(_on_team_changed):
		_team.changed.disconnect(_on_team_changed)


func _on_inventory_changed() -> void:
	if _is_loading:
		return
	_dirty = true
	if auto_save:
		save_inventory()


func _on_aurum_changed(_delta: int) -> void:
	if _is_loading:
		return
	_dirty = true
	if auto_save:
		save_inventory()


func _on_team_changed() -> void:
	if _is_team_loading:
		return
	_team_dirty = true
	if auto_save:
		save_team()


func _on_settings_data_reset() -> void:
	reset_game_state()
