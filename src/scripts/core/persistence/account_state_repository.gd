class_name AccountStateRepository
extends RefCounted

## SQLite v14 persistence repository for AccountState (mastery_exp_pool).

const PLAYER_ACCOUNT_ID: String = "player_account"


static func save_account_state(
	db: DatabaseService,
	state: AccountState,
	account_id: String = PLAYER_ACCOUNT_ID
) -> bool:
	if db == null or not db.is_open() or state == null:
		return false
	if db.get_schema_version() < 14:
		return true

	var resolved_id: String = account_id if not account_id.is_empty() else (state.id if not state.id.is_empty() else PLAYER_ACCOUNT_ID)
	var now_utc: int = int(Time.get_unix_time_from_system())
	var sql: String = (
		"INSERT INTO account_state (id, mastery_exp_pool, updated_at_utc) "
		+ "VALUES (?, ?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET "
		+ "mastery_exp_pool = excluded.mastery_exp_pool, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	return db.execute(sql, [resolved_id, maxi(0, state.mastery_exp_pool), now_utc])


static func load_account_state(
	db: DatabaseService,
	account_id: String = PLAYER_ACCOUNT_ID
) -> AccountState:
	if db == null or not db.is_open() or db.get_schema_version() < 14:
		return null

	var resolved_id: String = account_id if not account_id.is_empty() else PLAYER_ACCOUNT_ID
	var row: Dictionary = db.fetch_one(
		"SELECT id, mastery_exp_pool FROM account_state WHERE id = ? LIMIT 1;",
		[resolved_id]
	)
	if row.is_empty():
		return null

	return AccountState.new(
		maxi(0, int(row.get("mastery_exp_pool", 0))),
		str(row.get("id", resolved_id))
	)


static func delete_account_state(
	db: DatabaseService,
	account_id: String = PLAYER_ACCOUNT_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	if db.get_schema_version() < 14:
		return true
	var resolved_id: String = account_id if not account_id.is_empty() else PLAYER_ACCOUNT_ID
	return db.execute("DELETE FROM account_state WHERE id = ?;", [resolved_id])
