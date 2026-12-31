class_name AccountStateRepository
extends RefCounted

## SQLite v14+ persistence repository for AccountState (mastery_exp_pool, v18 unlocked library nodes,
## and v21 library_completed_research / library_active_research tables).

const PLAYER_ACCOUNT_ID: String = "player_account"


static func save_account_state(
	db: DatabaseService,
	state: AccountState,
	account_id: String = PLAYER_ACCOUNT_ID
) -> bool:
	if db == null or not db.is_open() or state == null:
		return false
	var ver: int = db.get_schema_version()
	if ver < 14:
		return true

	var resolved_id: String = account_id if not account_id.is_empty() else (state.id if not state.id.is_empty() else PLAYER_ACCOUNT_ID)
	var now_utc: int = int(Time.get_unix_time_from_system())

	if ver >= 21:
		var nodes_json_v20: String = JSON.stringify(state.get_unlocked_library_node_ids())
		var sql_acct_v20: String = (
			"INSERT INTO account_state (id, mastery_exp_pool, unlocked_library_nodes_json, updated_at_utc) "
			+ "VALUES (?, ?, ?, ?) "
			+ "ON CONFLICT(id) DO UPDATE SET "
			+ "mastery_exp_pool = excluded.mastery_exp_pool, "
			+ "unlocked_library_nodes_json = excluded.unlocked_library_nodes_json, "
			+ "updated_at_utc = excluded.updated_at_utc;"
		)
		if not db.begin_transaction():
			return false
		if not db.execute(sql_acct_v20, [resolved_id, maxi(0, state.mastery_exp_pool), nodes_json_v20, now_utc]):
			db.rollback()
			return false
		if not db.execute("DELETE FROM library_completed_research;"):
			db.rollback()
			return false
		if not db.execute("DELETE FROM library_active_research;"):
			db.rollback()
			return false
		if state.research_state != null:
			var insert_completed_sql: String = (
				"INSERT INTO library_completed_research (node_id, completed_at_utc) VALUES (?, ?);"
			)
			for raw_nid: Variant in state.research_state.completed_node_ids.keys():
				var nid: String = str(raw_nid).strip_edges()
				if nid.is_empty():
					continue
				var completed_ts: int = maxi(0, int(state.research_state.completed_node_ids[raw_nid]))
				if not db.execute(insert_completed_sql, [nid, completed_ts]):
					db.rollback()
					return false
			var insert_active_sql: String = (
				"INSERT INTO library_active_research "
				+ "(slot_index, node_id, started_at_utc, duration_seconds, paid_costs_json) "
				+ "VALUES (?, ?, ?, ?, ?);"
			)
			for raw_slot: Variant in state.research_state.active_slots.keys():
				var slot_idx: int = int(raw_slot)
				var entry: Dictionary = state.research_state.active_slots[raw_slot] as Dictionary
				var active_nid: String = str(entry.get("node_id", "")).strip_edges()
				if active_nid.is_empty():
					continue
				var paid_raw: Variant = entry.get("paid_costs", {})
				var paid_json: String = JSON.stringify(paid_raw if paid_raw is Dictionary else {})
				if not db.execute(insert_active_sql, [
					slot_idx,
					active_nid,
					maxi(0, int(entry.get("started_at_utc", 0))),
					maxi(0, int(entry.get("duration_seconds", 0))),
					paid_json,
				]):
					db.rollback()
					return false
		if not db.commit():
			db.rollback()
			return false
		return true

	if ver >= 18:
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
	if db == null or not db.is_open():
		return null
	var ver: int = db.get_schema_version()
	if ver < 14:
		return null

	var resolved_id: String = account_id if not account_id.is_empty() else PLAYER_ACCOUNT_ID
	if ver >= 21:
		var row_v20: Dictionary = db.fetch_one(
			"SELECT id, mastery_exp_pool, unlocked_library_nodes_json FROM account_state WHERE id = ? LIMIT 1;",
			[resolved_id]
		)
		if row_v20.is_empty():
			return null
		var completed_map: Dictionary = {}
		var completed_rows: Array[Dictionary] = db.fetch_all(
			"SELECT node_id, completed_at_utc FROM library_completed_research;"
		)
		for c_row: Dictionary in completed_rows:
			var cid: String = str(c_row.get("node_id", "")).strip_edges()
			if not cid.is_empty():
				completed_map[cid] = maxi(0, int(c_row.get("completed_at_utc", 0)))

		var legacy_nodes: Array[String] = []
		var raw_legacy_json: String = str(row_v20.get("unlocked_library_nodes_json", "[]"))
		var parsed_legacy: Variant = JSON.parse_string(raw_legacy_json)
		if parsed_legacy is Array:
			for entry: Variant in parsed_legacy as Array:
				var lid: String = str(entry).strip_edges()
				if not lid.is_empty():
					legacy_nodes.append(lid)
					if not completed_map.has(lid):
						completed_map[lid] = 0

		var active_map: Dictionary = {}
		var active_rows: Array[Dictionary] = db.fetch_all(
			"SELECT slot_index, node_id, started_at_utc, duration_seconds, paid_costs_json FROM library_active_research ORDER BY slot_index ASC;"
		)
		for a_row: Dictionary in active_rows:
			var s_idx: int = int(a_row.get("slot_index", 0))
			var a_nid: String = str(a_row.get("node_id", "")).strip_edges()
			if a_nid.is_empty():
				continue
			var paid_dict: Dictionary = {}
			var raw_paid: String = str(a_row.get("paid_costs_json", "{}"))
			if not raw_paid.is_empty():
				var parsed_paid: Variant = JSON.parse_string(raw_paid)
				if parsed_paid is Dictionary:
					paid_dict = parsed_paid as Dictionary
			active_map[s_idx] = {
				"node_id": a_nid,
				"started_at_utc": maxi(0, int(a_row.get("started_at_utc", 0))),
				"duration_seconds": maxi(0, int(a_row.get("duration_seconds", 0))),
				"paid_costs": paid_dict,
			}

		var research_state: LibraryResearchState = LibraryResearchState.new(completed_map, active_map)
		return AccountState.new(
			maxi(0, int(row_v20.get("mastery_exp_pool", 0))),
			str(row_v20.get("id", resolved_id)),
			legacy_nodes,
			research_state
		)

	if ver >= 18:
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
	var ver: int = db.get_schema_version()
	if ver < 14:
		return true
	var resolved_id: String = account_id if not account_id.is_empty() else PLAYER_ACCOUNT_ID
	var ok: bool = db.execute("DELETE FROM account_state WHERE id = ?;", [resolved_id])
	if ver >= 21:
		ok = db.execute("DELETE FROM library_completed_research;") and ok
		ok = db.execute("DELETE FROM library_active_research;") and ok
	return ok
