class_name WorldAfkRepository
extends RefCounted

## SQLite v7 persistence repository for WorldMapProgress and AfkState sessions.

const PLAYER_WORLD_ID: String = "player_world"
const PLAYER_AFK_ID: String = "player_afk"


static func save_world_progress(
	db: DatabaseService,
	progress: WorldMapProgress,
	world_id: String = PLAYER_WORLD_ID
) -> bool:
	if db == null or not db.is_open() or progress == null:
		return false

	var resolved_id: String = world_id if not world_id.is_empty() else PLAYER_WORLD_ID
	var now_utc: int = int(Time.get_unix_time_from_system())
	var cleared_json: String = JSON.stringify(progress.cleared_stage_by_map)

	var sql: String = (
		"INSERT INTO world_map_progress "
		+ "(id, cleared_stages_json, selected_map_id, selected_stage, updated_at_utc) "
		+ "VALUES (?, ?, ?, ?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET "
		+ "cleared_stages_json = excluded.cleared_stages_json, "
		+ "selected_map_id = excluded.selected_map_id, "
		+ "selected_stage = excluded.selected_stage, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	return db.execute(sql, [
		resolved_id,
		cleared_json,
		progress.selected_map_id,
		progress.selected_stage,
		now_utc,
	])


static func load_world_progress(
	db: DatabaseService,
	world_id: String = PLAYER_WORLD_ID
) -> WorldMapProgress:
	if db == null or not db.is_open():
		return null

	var resolved_id: String = world_id if not world_id.is_empty() else PLAYER_WORLD_ID
	var row: Dictionary = db.fetch_one(
		"SELECT cleared_stages_json, selected_map_id, selected_stage FROM world_map_progress WHERE id = ? LIMIT 1;",
		[resolved_id]
	)
	if row.is_empty():
		return null

	var cleared_dict: Dictionary = {}
	var raw_json: String = str(row.get("cleared_stages_json", "{}"))
	if not raw_json.is_empty():
		var parsed: Variant = JSON.parse_string(raw_json)
		if parsed is Dictionary:
			cleared_dict = parsed as Dictionary

	return WorldMapProgress.new(
		cleared_dict,
		str(row.get("selected_map_id", "")),
		maxi(1, int(row.get("selected_stage", 1)))
	)


static func delete_world_progress(
	db: DatabaseService,
	world_id: String = PLAYER_WORLD_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	var resolved_id: String = world_id if not world_id.is_empty() else PLAYER_WORLD_ID
	return db.execute("DELETE FROM world_map_progress WHERE id = ?;", [resolved_id])


static func save_afk_state(
	db: DatabaseService,
	afk_state: AfkState,
	afk_id: String = PLAYER_AFK_ID
) -> bool:
	if db == null or not db.is_open() or afk_state == null:
		return false

	var resolved_id: String = afk_id if not afk_id.is_empty() else PLAYER_AFK_ID
	var now_utc: int = int(Time.get_unix_time_from_system())
	var sql: String = (
		"INSERT INTO afk_sessions "
		+ "(id, is_active, target_map_id, target_stage, last_claim_utc, remainder_seconds, cap_hours, updated_at_utc) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET "
		+ "is_active = excluded.is_active, "
		+ "target_map_id = excluded.target_map_id, "
		+ "target_stage = excluded.target_stage, "
		+ "last_claim_utc = excluded.last_claim_utc, "
		+ "remainder_seconds = excluded.remainder_seconds, "
		+ "cap_hours = excluded.cap_hours, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	return db.execute(sql, [
		resolved_id,
		1 if afk_state.is_away else 0,
		afk_state.target_map_id,
		afk_state.target_stage,
		afk_state.away_since_utc,
		afk_state.accumulated_seconds,
		afk_state.cap_hours,
		now_utc,
	])


static func load_afk_state(
	db: DatabaseService,
	afk_id: String = PLAYER_AFK_ID
) -> AfkState:
	if db == null or not db.is_open():
		return null

	var resolved_id: String = afk_id if not afk_id.is_empty() else PLAYER_AFK_ID
	var row: Dictionary = db.fetch_one(
		"SELECT is_active, target_map_id, target_stage, last_claim_utc, remainder_seconds, cap_hours FROM afk_sessions WHERE id = ? LIMIT 1;",
		[resolved_id]
	)
	if row.is_empty():
		return null

	return AfkState.new({
		"is_away": int(row.get("is_active", 0)) == 1,
		"target_map_id": str(row.get("target_map_id", "")),
		"target_stage": maxi(1, int(row.get("target_stage", 1))),
		"away_since_utc": maxi(0, int(row.get("last_claim_utc", 0))),
		"accumulated_seconds": maxi(0, int(row.get("remainder_seconds", 0))),
		"cap_hours": clampi(int(row.get("cap_hours", AfkState.DEFAULT_CAP_HOURS)), AfkState.MIN_CAP_HOURS, AfkState.MAX_CAP_HOURS),
	})


static func delete_afk_state(
	db: DatabaseService,
	afk_id: String = PLAYER_AFK_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	var resolved_id: String = afk_id if not afk_id.is_empty() else PLAYER_AFK_ID
	return db.execute("DELETE FROM afk_sessions WHERE id = ?;", [resolved_id])
