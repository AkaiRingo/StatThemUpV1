class_name CombatReplayRepository
extends RefCounted

## SQLite v17 repository for CombatReplayRecord storage, metadata listing, and pure FIFO pruning per battle_mode.


static func save_replay(
	db: DatabaseService,
	record: CombatReplayRecord,
	max_recent_per_mode: int = -1,
	encoding: String = CombatReplayRecord.ENCODING_JSON
) -> bool:
	if db == null or not db.is_open() or record == null or record.replay_id.is_empty():
		return false
	if db.get_schema_version() < 17:
		return true

	var resolved_encoding: String = encoding if not encoding.is_empty() else CombatReplayRecord.ENCODING_JSON
	var payload_str: String = CombatReplayRecord.encode_payload(record.to_payload_dict(), resolved_encoding)
	var summary_json: String = JSON.stringify(record.summary)
	var mode: String = record.battle_mode if not record.battle_mode.is_empty() else CombatReplayRecord.MODE_PVE_STAGE
	var created_utc: int = record.created_at_utc if record.created_at_utc > 0 else int(Time.get_unix_time_from_system())

	if not db.begin_transaction(true):
		return false

	var has_prestige_col: bool = db.get_schema_version() >= 19
	var inserted: bool = false
	if has_prestige_col:
		var insert_sql_v19: String = (
			"INSERT OR REPLACE INTO combat_replays ("
			+ "replay_id, schema_version, battle_mode, created_at_utc, map_id, stage_number, "
			+ "prestige_level, is_boss_stage, outcome, timed_out, turns_taken, elapsed_seconds, "
			+ "side_a_label, side_b_label, summary_json, payload_encoding, payload_data, is_pinned"
			+ ") VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);"
		)
		inserted = db.execute(insert_sql_v19, [
			record.replay_id,
			record.schema_version,
			mode,
			created_utc,
			record.map_id,
			record.stage_number,
			maxi(0, record.prestige_level),
			1 if record.is_boss_stage else 0,
			record.outcome,
			1 if record.timed_out else 0,
			record.turns_taken,
			record.elapsed_seconds,
			record.side_a_label,
			record.side_b_label,
			summary_json,
			resolved_encoding,
			payload_str,
			1 if record.is_pinned else 0,
		])
	else:
		var insert_sql: String = (
			"INSERT OR REPLACE INTO combat_replays ("
			+ "replay_id, schema_version, battle_mode, created_at_utc, map_id, stage_number, "
			+ "is_boss_stage, outcome, timed_out, turns_taken, elapsed_seconds, "
			+ "side_a_label, side_b_label, summary_json, payload_encoding, payload_data, is_pinned"
			+ ") VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);"
		)
		inserted = db.execute(insert_sql, [
			record.replay_id,
			record.schema_version,
			mode,
			created_utc,
			record.map_id,
			record.stage_number,
			1 if record.is_boss_stage else 0,
			record.outcome,
			1 if record.timed_out else 0,
			record.turns_taken,
			record.elapsed_seconds,
			record.side_a_label,
			record.side_b_label,
			summary_json,
			resolved_encoding,
			payload_str,
			1 if record.is_pinned else 0,
		])
	if not inserted:
		db.rollback()
		return false

	if max_recent_per_mode >= 0:
		var prune_sql: String = (
			"DELETE FROM combat_replays WHERE replay_id IN ("
			+ "SELECT replay_id FROM combat_replays "
			+ "WHERE battle_mode = ? AND is_pinned = 0 "
			+ "ORDER BY created_at_utc DESC, rowid DESC "
			+ "LIMIT -1 OFFSET ?"
			+ ");"
		)
		if not db.execute(prune_sql, [mode, max_recent_per_mode]):
			db.rollback()
			return false

	return db.commit()


static func list_replay_metas(
	db: DatabaseService,
	battle_mode: String = CombatReplayRecord.MODE_PVE_STAGE,
	limit: int = 20
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if db == null or not db.is_open() or db.get_schema_version() < 17:
		return out
	var safe_limit: int = maxi(1, limit)
	var has_prestige_col: bool = db.get_schema_version() >= 19
	var select_sql: String = (
		"SELECT replay_id, schema_version, battle_mode, created_at_utc, map_id, stage_number, "
		+ ("prestige_level, " if has_prestige_col else "")
		+ "is_boss_stage, outcome, timed_out, turns_taken, elapsed_seconds, "
		+ "side_a_label, side_b_label, summary_json, is_pinned "
		+ "FROM combat_replays "
		+ "WHERE battle_mode = ? "
		+ "ORDER BY is_pinned DESC, created_at_utc DESC, rowid DESC "
		+ "LIMIT ?;"
	)
	var rows: Array[Dictionary] = db.fetch_all(select_sql, [battle_mode, safe_limit])
	for row: Dictionary in rows:
		var summary_dict: Dictionary = {}
		var raw_sum: String = str(row.get("summary_json", "{}"))
		var parsed_sum: Variant = JSON.parse_string(raw_sum)
		if parsed_sum is Dictionary:
			summary_dict = parsed_sum as Dictionary
		out.append({
			"replay_id": str(row.get("replay_id", "")),
			"schema_version": int(row.get("schema_version", CombatReplayRecord.SCHEMA_VERSION)),
			"battle_mode": str(row.get("battle_mode", battle_mode)),
			"created_at_utc": int(row.get("created_at_utc", 0)),
			"map_id": str(row.get("map_id", "")),
			"stage_number": int(row.get("stage_number", 1)),
			"prestige_level": maxi(0, int(row.get("prestige_level", 0))),
			"is_boss_stage": int(row.get("is_boss_stage", 0)) != 0,
			"outcome": int(row.get("outcome", int(CombatResult.Outcome.ONGOING))),
			"timed_out": int(row.get("timed_out", 0)) != 0,
			"turns_taken": int(row.get("turns_taken", 0)),
			"elapsed_seconds": float(row.get("elapsed_seconds", 0.0)),
			"side_a_label": str(row.get("side_a_label", "")),
			"side_b_label": str(row.get("side_b_label", "")),
			"is_pinned": int(row.get("is_pinned", 0)) != 0,
			"summary": summary_dict,
		})
	return out


static func load_replay(db: DatabaseService, replay_id: String) -> CombatReplayRecord:
	if db == null or not db.is_open() or db.get_schema_version() < 17 or replay_id.is_empty():
		return null
	var has_prestige_col: bool = db.get_schema_version() >= 19
	var row: Dictionary = db.fetch_one(
		"SELECT replay_id, schema_version, battle_mode, created_at_utc, map_id, stage_number, "
		+ ("prestige_level, " if has_prestige_col else "")
		+ "is_boss_stage, outcome, timed_out, turns_taken, elapsed_seconds, "
		+ "side_a_label, side_b_label, summary_json, payload_encoding, payload_data, is_pinned "
		+ "FROM combat_replays WHERE replay_id = ? LIMIT 1;",
		[replay_id]
	)
	if row.is_empty():
		return null
	var encoding: String = str(row.get("payload_encoding", CombatReplayRecord.ENCODING_JSON))
	var payload_data: String = str(row.get("payload_data", ""))
	var payload_dict: Dictionary = CombatReplayRecord.decode_payload(payload_data, encoding)
	var meta_dict: Dictionary = {
		"replay_id": str(row.get("replay_id", "")),
		"schema_version": int(row.get("schema_version", CombatReplayRecord.SCHEMA_VERSION)),
		"battle_mode": str(row.get("battle_mode", CombatReplayRecord.MODE_PVE_STAGE)),
		"created_at_utc": int(row.get("created_at_utc", 0)),
		"map_id": str(row.get("map_id", "")),
		"stage_number": int(row.get("stage_number", 1)),
		"prestige_level": maxi(0, int(row.get("prestige_level", 0))),
		"is_boss_stage": int(row.get("is_boss_stage", 0)) != 0,
		"outcome": int(row.get("outcome", int(CombatResult.Outcome.ONGOING))),
		"timed_out": int(row.get("timed_out", 0)) != 0,
		"turns_taken": int(row.get("turns_taken", 0)),
		"elapsed_seconds": float(row.get("elapsed_seconds", 0.0)),
		"side_a_label": str(row.get("side_a_label", "")),
		"side_b_label": str(row.get("side_b_label", "")),
		"is_pinned": int(row.get("is_pinned", 0)) != 0,
		"summary": str(row.get("summary_json", "{}")),
	}
	return CombatReplayRecord.from_meta_and_payload(meta_dict, payload_dict)


static func delete_replay(db: DatabaseService, replay_id: String) -> bool:
	if db == null or not db.is_open() or replay_id.is_empty():
		return false
	if db.get_schema_version() < 17:
		return true
	return db.execute("DELETE FROM combat_replays WHERE replay_id = ?;", [replay_id])


static func clear_replays(db: DatabaseService, battle_mode: String = "") -> bool:
	if db == null or not db.is_open():
		return false
	if db.get_schema_version() < 17:
		return true
	if battle_mode.is_empty():
		return db.execute("DELETE FROM combat_replays;")
	return db.execute("DELETE FROM combat_replays WHERE battle_mode = ?;", [battle_mode])


static func count_replays(db: DatabaseService, battle_mode: String = "") -> int:
	if db == null or not db.is_open() or db.get_schema_version() < 17:
		return 0
	var row: Dictionary = {}
	if battle_mode.is_empty():
		row = db.fetch_one("SELECT COUNT(*) AS cnt FROM combat_replays;")
	else:
		row = db.fetch_one("SELECT COUNT(*) AS cnt FROM combat_replays WHERE battle_mode = ?;", [battle_mode])
	return int(row.get("cnt", 0))
