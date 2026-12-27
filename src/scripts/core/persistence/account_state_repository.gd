class_name AccountStateRepository
extends RefCounted

## SQLite v14+ persistence repository for AccountState (mastery_exp_pool & v18 unlocked library nodes).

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
	if db.get_schema_version() >= 18:
		var nodes_json: String = JSON.stringify(state.get_unlocked_library_node_ids())
		var sql_v18: String = (
			"INSERT INTO account_state (id, mastery_exp_pool, unlocked_library_nodes_json, updated_at_utc) "
			+ "VALUES (?, ?, ?, ?) "
			+ "ON CONFLICT(id) DO UPDATE SET "
			+ "mastery_exp_pool = excluded.mastery_exp_pool, "
			+ "unlocked_library_nodes_json = excluded.unlocked_library_nodes_json, "
			+ "updated_at_utc = excluded.updated_at_utc;"
		)
		return db.execute(sql_v18, [resolved_id, maxi(0, state.mastery_exp_pool), nodes_json, now_utc])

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
	if db.get_schema_version() >= 18:
		var row_v18: Dictionary = db.fetch_one(
			"SELECT id, mastery_exp_pool, unlocked_library_nodes_json FROM account_state WHERE id = ? LIMIT 1;",
			[resolved_id]
		)
		if row_v18.is_empty():
			return null
		var unlocked_nodes: Array[String] = []
		var raw_json: String = str(row_v18.get("unlocked_library_nodes_json", "[]"))
		var parsed: Variant = JSON.parse_string(raw_json)
		if parsed is Array:
			for entry: Variant in parsed as Array:
				var nid: String = str(entry).strip_edges()
				if not nid.is_empty() and not unlocked_nodes.has(nid):
					unlocked_nodes.append(nid)
		return AccountState.new(
			maxi(0, int(row_v18.get("mastery_exp_pool", 0))),
			str(row_v18.get("id", resolved_id)),
			unlocked_nodes
		)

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
