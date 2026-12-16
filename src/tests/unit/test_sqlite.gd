extends GutTest

## Unit tests for DatabaseService and DatabaseMigrations (WAL mode, KV store, transactions, migrations).

const TEST_DB_PATH: String = "user://test_sqlite_unit.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB_PATH)


func after_each() -> void:
	DatabaseService.remove_database_files(TEST_DB_PATH)


func test_open_sets_wal_mode_and_runs_v1_migration() -> void:
	var db: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(db.open(), "Database should open cleanly: %s" % db.last_error)
	assert_true(db.is_open())
	assert_eq(db.get_journal_mode(), "wal", "Journal mode should be WAL.")
	assert_eq(
		db.get_schema_version(),
		DatabaseMigrations.LATEST_SCHEMA_VERSION,
		"Schema version should match LATEST_SCHEMA_VERSION."
	)
	assert_true(db.checkpoint_wal(), "WAL checkpoint should succeed.")
	db.close()
	assert_false(db.is_open())


func test_kv_persistence_across_reopen() -> void:
	var writer: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(writer.open(), "Writer DB should open: %s" % writer.last_error)
	assert_true(writer.set_value("player_name", "Ada"))
	assert_true(writer.set_value("volume", "0.8"))
	assert_true(writer.set_value("volume", "0.5"))
	assert_true(writer.has_key("player_name"))
	assert_true(writer.has_key("volume"))
	writer.close()

	var reader: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(reader.open(), "Reader DB should open: %s" % reader.last_error)
	assert_eq(reader.get_value("player_name"), "Ada")
	assert_eq(reader.get_value("volume"), "0.5")
	assert_eq(reader.get_value("missing_key", "fallback"), "fallback")
	assert_true(reader.delete_key("volume"))
	assert_false(reader.has_key("volume"))
	reader.close()


func test_transaction_rollback_preserves_prior_state() -> void:
	var db: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(db.open(), "DB should open: %s" % db.last_error)
	assert_true(db.set_value("counter", "1"))

	assert_true(db.begin_transaction())
	assert_true(db.set_value("counter", "99"))
	assert_true(db.rollback())
	db.close()

	var verify_db: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(verify_db.open(), "Verify DB should open: %s" % verify_db.last_error)
	assert_eq(verify_db.get_value("counter"), "1")
	verify_db.close()


func test_custom_multi_step_migration_and_rollback_on_bad_sql() -> void:
	var default_migrations: Dictionary = DatabaseMigrations.get_default_migrations()
	var custom_migrations: Dictionary = {
		1: default_migrations[1],
		2: [
			"CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL);",
		],
	}

	var db: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(db.open(2, custom_migrations), "Custom v2 migration should succeed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 2)
	assert_true(db.execute("INSERT INTO notes (title) VALUES (?);", ["Hello SQLite"]))

	var row: Dictionary = db.fetch_one("SELECT id, title FROM notes WHERE title = ?;", ["Hello SQLite"])
	assert_false(row.is_empty())
	assert_eq(str(row.get("title", "")), "Hello SQLite")
	db.close()

	var bad_migrations: Dictionary = {
		1: default_migrations[1],
		2: custom_migrations[2],
		3: [
			"THIS IS INVALID SQL SYNTAX;",
		],
	}
	var db_bad: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_false(db_bad.open(3, bad_migrations), "Broken v3 migration must fail.")
	assert_engine_error("SQL error")
	assert_false(db_bad.last_error.is_empty(), "Failed migration should populate last_error.")

	var db_verify: DatabaseService = DatabaseService.new(TEST_DB_PATH)
	assert_true(db_verify.open(2, custom_migrations), "Reopening at v2 should still succeed: %s" % db_verify.last_error)
	assert_eq(db_verify.get_schema_version(), 2)
	var persisted_row: Dictionary = db_verify.fetch_one("SELECT title FROM notes WHERE title = ?;", ["Hello SQLite"])
	assert_eq(str(persisted_row.get("title", "")), "Hello SQLite")
	db_verify.close()
