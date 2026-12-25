class_name DatabaseService
extends RefCounted

## Generic transactional SQLite service (WAL mode + PRAGMA user_version migrations).

const DEFAULT_DB_PATH: String = "user://app.db"

var db_path: String = DEFAULT_DB_PATH
var last_error: String = ""

var _db: SQLite = null
var _is_open: bool = false
var _schema_version: int = 0


func _init(p_db_path: String = DEFAULT_DB_PATH) -> void:
	db_path = p_db_path


func open(
	target_schema_version: int = DatabaseMigrations.LATEST_SCHEMA_VERSION,
	migrations_override: Dictionary = {}
) -> bool:
	close()
	last_error = ""

	_db = SQLite.new()
	_db.path = db_path
	if not _db.open_db():
		last_error = "Failed to open SQLite DB (%s): %s" % [db_path, _db.error_message]
		_db = null
		return false

	for pragma_sql: String in [
		"PRAGMA busy_timeout=5000;",
		"PRAGMA journal_mode=WAL;",
		"PRAGMA foreign_keys=ON;",
		"PRAGMA synchronous=NORMAL;",
	]:
		if not _db.query(pragma_sql):
			last_error = "Failed executing [%s]: %s" % [pragma_sql, _db.error_message]
			close()
			return false

	var mig: Dictionary = DatabaseMigrations.migrate_to_version(
		_db,
		target_schema_version,
		migrations_override
	)
	if not bool(mig.get("ok", false)):
		last_error = str(mig.get("error", "Migration failed."))
		close()
		return false

	_schema_version = int(mig.get("to_version", 0))
	_is_open = true
	return true


func close() -> void:
	if _db != null:
		_db.close_db()
		_db = null
	_is_open = false
	_schema_version = 0


func is_open() -> bool:
	return _is_open and _db != null


func get_schema_version() -> int:
	if not is_open():
		return 0
	return DatabaseMigrations.get_user_version(_db)


func get_journal_mode() -> String:
	if not is_open():
		return ""
	if not _db.query("PRAGMA journal_mode;"):
		last_error = _db.error_message
		return ""
	var rows: Array = _db.query_result
	if rows.is_empty():
		return ""
	var first_row: Dictionary = rows[0] as Dictionary
	return str(first_row.get("journal_mode", "")).to_lower()


func checkpoint_wal() -> bool:
	if not is_open():
		return false
	return _db.query("PRAGMA wal_checkpoint(TRUNCATE);")


func begin_transaction(immediate: bool = true) -> bool:
	return execute("BEGIN IMMEDIATE;" if immediate else "BEGIN TRANSACTION;")


func commit() -> bool:
	return execute("COMMIT;")


func rollback() -> bool:
	return execute("ROLLBACK;")


func execute(sql: String, bindings: Array = []) -> bool:
	if not is_open():
		last_error = "Cannot execute query: database is not open."
		return false
	last_error = ""
	var ok: bool = _db.query(sql) if bindings.is_empty() else _db.query_with_bindings(sql, bindings)
	if not ok:
		last_error = _db.error_message
	return ok


func fetch_all(sql: String, bindings: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not execute(sql, bindings):
		return out
	var rows: Array = _db.query_result
	for raw_row: Variant in rows:
		if raw_row is Dictionary:
			out.append(raw_row as Dictionary)
	return out


func fetch_one(sql: String, bindings: Array = []) -> Dictionary:
	var rows: Array[Dictionary] = fetch_all(sql, bindings)
	if rows.is_empty():
		return {}
	return rows[0]


func set_value(key: String, value: String) -> bool:
	var now_utc: int = int(Time.get_unix_time_from_system())
	var sql: String = (
		"INSERT INTO kv_store (key, value, updated_at_utc) VALUES (?, ?, ?) "
		+ "ON CONFLICT(key) DO UPDATE SET "
		+ "value = excluded.value, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	return execute(sql, [key, value, now_utc])


func get_value(key: String, default_value: String = "") -> String:
	var row: Dictionary = fetch_one(
		"SELECT value FROM kv_store WHERE key = ? LIMIT 1;",
		[key]
	)
	if row.is_empty():
		return default_value
	return str(row.get("value", default_value))


func has_key(key: String) -> bool:
	var row: Dictionary = fetch_one(
		"SELECT 1 AS present FROM kv_store WHERE key = ? LIMIT 1;",
		[key]
	)
	return not row.is_empty()


func delete_key(key: String) -> bool:
	return execute("DELETE FROM kv_store WHERE key = ?;", [key])


static func remove_database_files(p_db_path: String) -> void:
	var suffixes: Array[String] = ["", "-wal", "-shm"]
	for suffix: String in suffixes:
		var abs_path: String = ProjectSettings.globalize_path(p_db_path + suffix)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
