class_name GameStateService
extends Node

## Central game-state coordinator managing the active Inventory, Team, ItemRegistry,
## and SQLite auto-persistence via AppSettingsService's DatabaseService.

signal inventory_loaded(inventory: Inventory)
signal inventory_saved(inventory: Inventory)
signal team_loaded(team: Team)
signal team_saved(team: Team)
signal world_progress_loaded(progress: WorldMapProgress)
signal afk_state_loaded(afk_state: AfkState)
signal afk_offline_session_ended(added_seconds: int, victories_ready: int)
signal account_state_loaded(account_state: AccountState)
signal replays_changed(battle_mode: String)
signal state_reset()

const DEFAULT_GAME_CONFIG_PATH: String = GameConfiguration.DEFAULT_CONFIG_PATH
const DEFAULT_CATALOG_PATH: String = "res://data/item_catalog.tres"
const DEFAULT_STARTER_CONFIG_PATH: String = "res://data/starter_inventory.tres"
const DEFAULT_STARTER_TEAM_CONFIG_PATH: String = "res://data/starter_team_default.tres"
const STARTER_SEEDED_KEY_PREFIX: String = "inventory.starter_seeded."
const TEAM_STARTER_SEEDED_KEY_PREFIX: String = "team.starter_seeded."

static var instance: GameStateService = null

@export var game_configuration: GameConfiguration = null

var auto_save: bool = true

var _settings: AppSettingsService = null
var _registry: ItemRegistry = null
var _starter_config: StarterInventoryConfig = null
var _starter_team_config: StarterTeamConfig = null
var _use_default_resources: bool = true
var _explicit_game_configuration: bool = false
var _explicit_registry: bool = false
var _explicit_starter_config: bool = false
var _explicit_starter_team_config: bool = false
var _game_config_file_mtime: int = 0
var _starter_inv_file_mtime: int = 0
var _starter_team_file_mtime: int = 0
var _inventory_id: String = InventoryRepository.PLAYER_INVENTORY_ID
var _team_id: String = TeamRepository.PLAYER_TEAM_ID
var _world_id: String = WorldAfkRepository.PLAYER_WORLD_ID
var _afk_id: String = WorldAfkRepository.PLAYER_AFK_ID
var _account_id: String = AccountStateRepository.PLAYER_ACCOUNT_ID
var _inventory: Inventory = null
var _team: Team = null
var _world_map_progress: WorldMapProgress = WorldMapProgress.new()
var _afk_state: AfkState = AfkState.new()
var _account_state: AccountState = AccountState.new()
var _is_loading: bool = false
var _is_team_loading: bool = false
var _is_world_loading: bool = false
var _is_afk_loading: bool = false
var _is_account_loading: bool = false
var _dirty: bool = false
var _team_dirty: bool = false
var _world_dirty: bool = false
var _afk_dirty: bool = false
var _account_dirty: bool = false
var _clock_provider: Callable = Callable()
var _has_pending_offline_popup: bool = false


func _init(
	p_settings: AppSettingsService = null,
	p_registry: ItemRegistry = null,
	p_inventory_id: String = InventoryRepository.PLAYER_INVENTORY_ID,
	p_starter_config: StarterInventoryConfig = null,
	p_team_id: String = TeamRepository.PLAYER_TEAM_ID,
	p_starter_team_config: StarterTeamConfig = null,
	p_world_id: String = WorldAfkRepository.PLAYER_WORLD_ID,
	p_afk_id: String = WorldAfkRepository.PLAYER_AFK_ID,
	p_clock_provider: Callable = Callable(),
	p_game_configuration: GameConfiguration = null
) -> void:
	_settings = p_settings
	game_configuration = p_game_configuration
	_explicit_game_configuration = (p_game_configuration != null)
	_explicit_registry = (p_registry != null)
	_explicit_starter_config = (p_starter_config != null)
	_explicit_starter_team_config = (p_starter_team_config != null)
	_registry = p_registry
	_use_default_resources = (p_registry == null and p_game_configuration == null)
	_starter_config = p_starter_config
	_inventory_id = p_inventory_id if not p_inventory_id.is_empty() else InventoryRepository.PLAYER_INVENTORY_ID
	_team_id = p_team_id if not p_team_id.is_empty() else TeamRepository.PLAYER_TEAM_ID
	_starter_team_config = p_starter_team_config
	_world_id = p_world_id if not p_world_id.is_empty() else WorldAfkRepository.PLAYER_WORLD_ID
	_afk_id = p_afk_id if not p_afk_id.is_empty() else WorldAfkRepository.PLAYER_AFK_ID
	_clock_provider = p_clock_provider


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/GameState"):
		instance = self
	if _settings == null:
		var node: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
		_settings = node if node != null else AppSettingsService.instance
	_apply_game_configuration(false)
	if _settings != null and not _settings.data_reset.is_connected(_on_settings_data_reset):
		_settings.data_reset.connect(_on_settings_data_reset)
	load_or_create_inventory()
	load_or_create_team()
	load_or_create_world_progress()
	load_or_create_afk_state()
	load_or_create_account_state()


func _exit_tree() -> void:
	if is_inside_tree() and self == get_node_or_null("/root/GameState") and DisplayServer.get_name() != "headless":
		if _afk_state != null and not _afk_state.is_away and _get_db() != null:
			handle_app_quit()
	if _settings != null and is_instance_valid(_settings) and _settings.data_reset.is_connected(_on_settings_data_reset):
		_settings.data_reset.disconnect(_on_settings_data_reset)
	if _dirty and _get_db() != null:
		save_inventory()
	if _team_dirty and _get_db() != null:
		save_team()
	if _world_dirty and _get_db() != null:
		save_world_progress()
	if _afk_dirty and _get_db() != null:
		save_afk_state()
	if _account_dirty and _get_db() != null:
		save_account_state()
	_disconnect_inventory_signals()
	_disconnect_team_signals()
	_disconnect_world_signals()
	_disconnect_afk_signals()
	_disconnect_account_signals()
	if instance == self:
		instance = null


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			handle_app_paused()
		NOTIFICATION_APPLICATION_RESUMED:
			handle_app_resumed()
		NOTIFICATION_WM_CLOSE_REQUEST:
			handle_app_quit()


func reload_configuration_from_disk() -> bool:
	_apply_game_configuration(true)
	return game_configuration != null


func get_game_configuration() -> GameConfiguration:
	return game_configuration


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


func get_afk_state() -> AfkState:
	return _afk_state


func get_account_state() -> AccountState:
	return _account_state


func get_global_modifiers() -> GlobalModifiers:
	return GlobalModifierResolver.resolve(_account_state, _world_map_progress)


func is_dirty() -> bool:
	return _dirty


func is_team_dirty() -> bool:
	return _team_dirty


func is_world_dirty() -> bool:
	return _world_dirty


func is_afk_dirty() -> bool:
	return _afk_dirty


func is_account_dirty() -> bool:
	return _account_dirty


func set_clock_provider(provider: Callable) -> void:
	_clock_provider = provider


func consume_pending_offline_popup() -> bool:
	var pending: bool = _has_pending_offline_popup
	_has_pending_offline_popup = false
	return pending


func handle_app_paused(now_utc: int = -1) -> bool:
	if _afk_state == null:
		return false
	var resolved_now: int = _now_utc(now_utc)
	var res: Dictionary = AfkService.begin_offline_at_current_stage(
		_afk_state,
		_world_map_progress,
		_team,
		_inventory,
		_registry,
		resolved_now,
		null,
		_account_state
	)
	if _dirty and _get_db() != null:
		save_inventory()
	if _team_dirty and _get_db() != null:
		save_team()
	if _world_dirty and _get_db() != null:
		save_world_progress()
	if _account_dirty and _get_db() != null:
		save_account_state()
	if _get_db() != null:
		save_afk_state()
	if _settings != null and is_instance_valid(_settings):
		_settings.flush_for_background()
	return bool(res.get("ok", false))


func handle_app_resumed(now_utc: int = -1) -> int:
	if _afk_state == null or not _afk_state.is_away:
		return 0
	var resolved_now: int = _now_utc(now_utc)
	var added: int = _afk_state.end_offline_session(resolved_now)
	if _get_db() != null:
		save_afk_state()
	var v_ready: int = _afk_state.get_victories_ready(resolved_now)
	if v_ready > 0:
		_has_pending_offline_popup = true
	afk_offline_session_ended.emit(added, v_ready)
	return added


func handle_app_quit(now_utc: int = -1) -> bool:
	return handle_app_paused(now_utc)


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
	_sync_research_derived_state(true)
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


func save_team_buffs() -> bool:
	if _team == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = TeamRepository.save_team_buffs(db, _team)
	if ok:
		_team_dirty = false
	return ok


func load_or_create_world_progress() -> WorldMapProgress:
	_disconnect_world_signals()
	_is_world_loading = true

	var db: DatabaseService = _get_db()
	var loaded: WorldMapProgress = WorldAfkRepository.load_world_progress(db, _world_id)
	if loaded == null:
		loaded = WorldMapProgress.new()
		if db != null:
			WorldAfkRepository.save_world_progress(db, loaded, _world_id)

	_world_map_progress = loaded
	_connect_world_signals()
	_is_world_loading = false
	_world_dirty = false
	world_progress_loaded.emit(_world_map_progress)
	return _world_map_progress


func load_or_create_afk_state() -> AfkState:
	_disconnect_afk_signals()
	_is_afk_loading = true

	var db: DatabaseService = _get_db()
	var loaded: AfkState = WorldAfkRepository.load_afk_state(db, _afk_id)
	var resumed_added: int = 0
	var ended_offline: bool = false
	if loaded == null:
		loaded = AfkState.new({"cap_hours": GameConfiguration.get_default_afk_cap_hours()})
		if db != null:
			WorldAfkRepository.save_afk_state(db, loaded, _afk_id)
	elif loaded.is_away:
		resumed_added = loaded.end_offline_session(_now_utc())
		ended_offline = true
		if db != null:
			WorldAfkRepository.save_afk_state(db, loaded, _afk_id)

	_afk_state = loaded
	_connect_afk_signals()
	_is_afk_loading = false
	_afk_dirty = false
	afk_state_loaded.emit(_afk_state)
	if ended_offline:
		var v_ready: int = _afk_state.get_victories_ready(_now_utc())
		_has_pending_offline_popup = (v_ready > 0)
		afk_offline_session_ended.emit(resumed_added, v_ready)
	return _afk_state


func save_world_progress() -> bool:
	if _world_map_progress == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = WorldAfkRepository.save_world_progress(db, _world_map_progress, _world_id)
	if ok:
		_world_dirty = false
	return ok


func save_afk_state() -> bool:
	if _afk_state == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = WorldAfkRepository.save_afk_state(db, _afk_state, _afk_id)
	if ok:
		_afk_dirty = false
	return ok


func load_or_create_account_state() -> AccountState:
	_disconnect_account_signals()
	_is_account_loading = true

	var db: DatabaseService = _get_db()
	var loaded: AccountState = AccountStateRepository.load_account_state(db, _account_id)
	if loaded == null:
		loaded = AccountState.new(0, _account_id)
		if db != null:
			AccountStateRepository.save_account_state(db, loaded, _account_id)

	_account_state = loaded
	_sync_research_derived_state(true)
	_connect_account_signals()
	_is_account_loading = false
	_account_dirty = false
	account_state_loaded.emit(_account_state)
	return _account_state


func save_account_state() -> bool:
	if _account_state == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = AccountStateRepository.save_account_state(db, _account_state, _account_id)
	if ok:
		_account_dirty = false
	return ok


func is_replay_recording_enabled() -> bool:
	if _settings != null and is_instance_valid(_settings):
		return _settings.is_replay_recording_enabled()
	return GameConfiguration.get_replay_recording_enabled_default()


func save_combat_replay(record: CombatReplayRecord) -> bool:
	if record == null:
		return false
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var limit: int = GameConfiguration.get_replay_recent_history_limit(record.battle_mode)
	var ok: bool = CombatReplayRepository.save_replay(db, record, limit)
	if ok:
		replays_changed.emit(record.battle_mode)
	return ok


func list_combat_replays(battle_mode: String = CombatReplayRecord.MODE_PVE_STAGE) -> Array[Dictionary]:
	var db: DatabaseService = _get_db()
	if db == null:
		return []
	var limit: int = maxi(10, GameConfiguration.get_replay_recent_history_limit(battle_mode) + GameConfiguration.get_replay_max_pinned_count())
	return CombatReplayRepository.list_replay_metas(db, battle_mode, limit)


func load_combat_replay(replay_id: String) -> CombatReplayRecord:
	var db: DatabaseService = _get_db()
	if db == null:
		return null
	return CombatReplayRepository.load_replay(db, replay_id)


func clear_combat_replays(battle_mode: String = "") -> bool:
	var db: DatabaseService = _get_db()
	if db == null:
		return false
	var ok: bool = CombatReplayRepository.clear_replays(db, battle_mode)
	if ok:
		replays_changed.emit(battle_mode)
	return ok


func reset_game_state() -> bool:
	_apply_game_configuration(false)
	_disconnect_inventory_signals()
	_disconnect_team_signals()
	_disconnect_world_signals()
	_disconnect_afk_signals()
	_disconnect_account_signals()
	var db: DatabaseService = _get_db()
	var ok: bool = true
	if db != null:
		ok = InventoryRepository.delete_inventory(db, _inventory_id)
		ok = TeamRepository.delete_team(db, _team_id) and ok
		ok = WorldAfkRepository.delete_world_progress(db, _world_id) and ok
		ok = WorldAfkRepository.delete_afk_state(db, _afk_id) and ok
		ok = AccountStateRepository.delete_account_state(db, _account_id) and ok
		ok = CombatReplayRepository.clear_replays(db) and ok

	_is_loading = true
	_is_team_loading = true
	_is_world_loading = true
	_is_afk_loading = true
	_is_account_loading = true
	_inventory = _create_initial_inventory()
	_team = _create_initial_team()
	_world_map_progress = WorldMapProgress.new()
	_afk_state = AfkState.new({"cap_hours": GameConfiguration.get_default_afk_cap_hours()})
	_account_state = AccountState.new(0, _account_id)
	if db != null:
		ok = InventoryRepository.save_inventory(db, _inventory) and ok
		ok = TeamRepository.save_team(db, _team) and ok
		ok = WorldAfkRepository.save_world_progress(db, _world_map_progress, _world_id) and ok
		ok = WorldAfkRepository.save_afk_state(db, _afk_state, _afk_id) and ok
		ok = AccountStateRepository.save_account_state(db, _account_state, _account_id) and ok
		if _has_starter_content():
			ok = db.set_value(_starter_seeded_key(), "1") and ok
		if _has_starter_team_content():
			ok = db.set_value(_team_starter_seeded_key(), "1") and ok
	_connect_inventory_signals()
	_connect_team_signals()
	_connect_world_signals()
	_connect_afk_signals()
	_connect_account_signals()
	_is_loading = false
	_is_team_loading = false
	_is_world_loading = false
	_is_afk_loading = false
	_is_account_loading = false
	_dirty = false
	_team_dirty = false
	_world_dirty = false
	_afk_dirty = false
	_account_dirty = false
	_has_pending_offline_popup = false
	inventory_loaded.emit(_inventory)
	team_loaded.emit(_team)
	world_progress_loaded.emit(_world_map_progress)
	afk_state_loaded.emit(_afk_state)
	account_state_loaded.emit(_account_state)
	replays_changed.emit("")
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


static func _get_resource_mtime(path: String) -> int:
	if path.is_empty() or not FileAccess.file_exists(path):
		return 0
	return int(FileAccess.get_modified_time(path))


func _apply_game_configuration(force_reload_disk: bool = false) -> void:
	if _use_default_resources:
		var cfg_mtime: int = _get_resource_mtime(DEFAULT_GAME_CONFIG_PATH)
		if force_reload_disk or game_configuration == null or (cfg_mtime > 0 and cfg_mtime != _game_config_file_mtime):
			var reloaded: GameConfiguration = GameConfiguration.reload_default() if (force_reload_disk or game_configuration != null) else GameConfiguration.load_default()
			if reloaded != null:
				game_configuration = reloaded
			_game_config_file_mtime = cfg_mtime
			_starter_inv_file_mtime = _get_resource_mtime(game_configuration.starter_inventory.resource_path) if (game_configuration != null and game_configuration.starter_inventory != null) else 0
			_starter_team_file_mtime = _get_resource_mtime(game_configuration.starter_team.resource_path) if (game_configuration != null and game_configuration.starter_team != null) else 0
		elif game_configuration != null:
			if game_configuration.starter_team != null and not game_configuration.starter_team.resource_path.is_empty():
				var team_path: String = game_configuration.starter_team.resource_path
				var team_mtime: int = _get_resource_mtime(team_path)
				if team_mtime > 0 and team_mtime != _starter_team_file_mtime:
					var reloaded_team: StarterTeamConfig = ResourceLoader.load(team_path, "", ResourceLoader.CACHE_MODE_REPLACE) as StarterTeamConfig
					if reloaded_team != null:
						game_configuration.starter_team = reloaded_team
					_starter_team_file_mtime = team_mtime
			if game_configuration.starter_inventory != null and not game_configuration.starter_inventory.resource_path.is_empty():
				var inv_path: String = game_configuration.starter_inventory.resource_path
				var inv_mtime: int = _get_resource_mtime(inv_path)
				if inv_mtime > 0 and inv_mtime != _starter_inv_file_mtime:
					var reloaded_inv: StarterInventoryConfig = ResourceLoader.load(inv_path, "", ResourceLoader.CACHE_MODE_REPLACE) as StarterInventoryConfig
					if reloaded_inv != null:
						game_configuration.starter_inventory = reloaded_inv
					_starter_inv_file_mtime = inv_mtime
	if game_configuration != null:
		if self == get_node_or_null("/root/GameState") or _explicit_game_configuration or not GameConfiguration.has_active():
			GameConfiguration.set_active(game_configuration)
		if not _explicit_registry and game_configuration.item_catalog != null:
			_registry = ItemRegistry.from_catalog(game_configuration.item_catalog)
		if not _explicit_starter_config and (_use_default_resources or _explicit_game_configuration):
			_starter_config = game_configuration.starter_inventory
		if not _explicit_starter_team_config and (_use_default_resources or _explicit_game_configuration):
			_starter_team_config = game_configuration.starter_team
	if _registry == null:
		var catalog: ItemCatalog = null
		if ResourceLoader.exists(DEFAULT_CATALOG_PATH):
			catalog = ResourceLoader.load(DEFAULT_CATALOG_PATH) as ItemCatalog
		_registry = ItemRegistry.from_catalog(catalog) if catalog != null else ItemRegistry.create_default()
	if game_configuration == null and _use_default_resources:
		if not _explicit_starter_config and _starter_config == null and ResourceLoader.exists(DEFAULT_STARTER_CONFIG_PATH):
			_starter_config = ResourceLoader.load(DEFAULT_STARTER_CONFIG_PATH) as StarterInventoryConfig
		if not _explicit_starter_team_config and _starter_team_config == null and ResourceLoader.exists(DEFAULT_STARTER_TEAM_CONFIG_PATH):
			_starter_team_config = ResourceLoader.load(DEFAULT_STARTER_TEAM_CONFIG_PATH) as StarterTeamConfig


func _create_initial_inventory() -> Inventory:
	if _starter_config != null:
		return _starter_config.create_inventory(_registry, _inventory_id)
	return Inventory.new(GameConfiguration.get_default_inventory_size(), Wallet.new(0), [], _inventory_id)


func _create_initial_team() -> Team:
	if _starter_team_config != null:
		return _starter_team_config.create_team(_team_id, _registry)
	return Team.new([], _team_id)


func _get_db() -> DatabaseService:
	if _settings != null and is_instance_valid(_settings) and _settings.is_ready():
		return _settings.get_database()
	return null


func _now_utc(override_utc: int = -1) -> int:
	if override_utc >= 0:
		return override_utc
	if _clock_provider.is_valid():
		return int(_clock_provider.call())
	return int(Time.get_unix_time_from_system())


func _connect_inventory_signals() -> void:
	if _inventory == null:
		return
	if not _inventory.changed.is_connected(_on_inventory_changed):
		_inventory.changed.connect(_on_inventory_changed)
	if not _inventory.unseen_changed.is_connected(_on_inventory_changed):
		_inventory.unseen_changed.connect(_on_inventory_changed)
	if _inventory.wallet != null and not _inventory.wallet.aurum_changed.is_connected(_on_aurum_changed):
		_inventory.wallet.aurum_changed.connect(_on_aurum_changed)


func _disconnect_inventory_signals() -> void:
	if _inventory == null:
		return
	if _inventory.changed.is_connected(_on_inventory_changed):
		_inventory.changed.disconnect(_on_inventory_changed)
	if _inventory.unseen_changed.is_connected(_on_inventory_changed):
		_inventory.unseen_changed.disconnect(_on_inventory_changed)
	if _inventory.wallet != null and _inventory.wallet.aurum_changed.is_connected(_on_aurum_changed):
		_inventory.wallet.aurum_changed.disconnect(_on_aurum_changed)


func _connect_team_signals() -> void:
	if _team == null:
		return
	if not _team.changed.is_connected(_on_team_changed):
		_team.changed.connect(_on_team_changed)
	if not _team.buffs_changed.is_connected(_on_team_buffs_changed):
		_team.buffs_changed.connect(_on_team_buffs_changed)


func _disconnect_team_signals() -> void:
	if _team == null:
		return
	if _team.changed.is_connected(_on_team_changed):
		_team.changed.disconnect(_on_team_changed)
	if _team.buffs_changed.is_connected(_on_team_buffs_changed):
		_team.buffs_changed.disconnect(_on_team_buffs_changed)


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


func _on_team_buffs_changed() -> void:
	if _is_team_loading:
		return
	_team_dirty = true
	if auto_save:
		save_team_buffs()


func _connect_world_signals() -> void:
	if _world_map_progress != null and not _world_map_progress.changed.is_connected(_on_world_progress_changed):
		_world_map_progress.changed.connect(_on_world_progress_changed)


func _disconnect_world_signals() -> void:
	if _world_map_progress != null and _world_map_progress.changed.is_connected(_on_world_progress_changed):
		_world_map_progress.changed.disconnect(_on_world_progress_changed)


func _connect_afk_signals() -> void:
	if _afk_state != null and not _afk_state.changed.is_connected(_on_afk_state_changed):
		_afk_state.changed.connect(_on_afk_state_changed)


func _disconnect_afk_signals() -> void:
	if _afk_state != null and _afk_state.changed.is_connected(_on_afk_state_changed):
		_afk_state.changed.disconnect(_on_afk_state_changed)


func _on_world_progress_changed() -> void:
	if _is_world_loading:
		return
	_world_dirty = true
	if auto_save:
		save_world_progress()


func _on_afk_state_changed() -> void:
	if _is_afk_loading:
		return
	_afk_dirty = true
	if auto_save:
		save_afk_state()


func _connect_account_signals() -> void:
	if _account_state != null and not _account_state.changed.is_connected(_on_account_state_changed):
		_account_state.changed.connect(_on_account_state_changed)


func _disconnect_account_signals() -> void:
	if _account_state != null and _account_state.changed.is_connected(_on_account_state_changed):
		_account_state.changed.disconnect(_on_account_state_changed)


func _sync_research_derived_state(suppress_inventory_save: bool = false) -> void:
	if _inventory == null:
		return
	var prev_loading: bool = _is_loading
	if suppress_inventory_save:
		_is_loading = true
	GlobalModifierResolver.sync_derived_state(_inventory, _account_state, _afk_state)
	_is_loading = prev_loading


func _on_account_state_changed() -> void:
	if _is_account_loading:
		return
	_sync_research_derived_state(true)
	_account_dirty = true
	if auto_save:
		save_account_state()


func _on_settings_data_reset() -> void:
	reset_game_state()
